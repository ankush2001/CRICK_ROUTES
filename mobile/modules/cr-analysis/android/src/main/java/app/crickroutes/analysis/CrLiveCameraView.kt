package app.crickroutes.analysis

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ImageFormat
import android.graphics.Paint
import android.graphics.RectF
import android.hardware.DataSpace
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.camera2.*
import android.media.Image
import android.media.ImageReader
import android.net.Uri
import android.os.*
import android.speech.tts.TextToSpeech
import expo.modules.kotlin.AppContext
import expo.modules.kotlin.views.ExpoView
import expo.modules.kotlin.viewevent.EventDispatcher
import kotlinx.coroutines.*
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID
import java.util.WeakHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlin.math.*

/** A single regular Camera2 YUV stream supplies actual preview, encoder and analysis observations. */
@SuppressLint("MissingPermission")
class CrLiveCameraView(context:Context,appContext:AppContext):ExpoView(context,appContext),SensorEventListener {
  private val onTrack by EventDispatcher<Map<String,Any>>()
  @Suppress("unused") private val onBall by EventDispatcher<Map<String,Any>>()
  private val onNotice by EventDispatcher<Map<String,Any>>()
  private val onFinished by EventDispatcher<Map<String,Any>>()
  private val cameraThread=HandlerThread("CrLiveCamera").apply{start()}
  private val handler=Handler(cameraThread.looper)
  private val main=Handler(Looper.getMainLooper())
  private val worker=Executors.newSingleThreadExecutor()
  private val analysisBusy=AtomicBoolean(false)
  private val dropQueued=AtomicBoolean(false)
  private val scope=CoroutineScope(SupervisorJob()+Dispatchers.IO)
  private val sensors=context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
  private val power=context.getSystemService(Context.POWER_SERVICE) as PowerManager
  private var choice:LiveCameraChoice?=null;private var camera:CameraDevice?=null;private var session:CameraCaptureSession?=null;private var reader:ImageReader?=null
  private var ready:CompletableDeferred<String>?=null;private var snapshotRequest:CompletableDeferred<String>?=null
  private var preview:Bitmap?=null;private val previewQueued=AtomicBoolean(false);private var frameIndex=0
  private var rotation=0;private var uprightWidth=0;private var uprightHeight=0
  private var fullRange=false;private var bt709=false;private var colorKnown=false
  private val observed=ArrayDeque<Long>();private var latestSensorTime=0L
  private var gravity:DoubleArray?=null;private var gyro=DoubleArray(3);private var snapshotGravity:DoubleArray?=null
  private val moved=LiveMotionGuard();private val snapshotGuard=LiveMotionGuard();private var snapshotTaken=false
  private var calibration:JSONObject?=null;private var geometry:JSONObject?=null;private var segments=JSONArray()
  @Volatile private var tracker:LiveBallTracker?=null
  @Volatile private var wantsFrames=false
  private var encoder:LiveVideoEncoder?=null;private var output:File?=null;private var baseTime=0L;private var dropped=0;private var ballNumber=0
  private var tracks=JSONArray();private var recording=false;private var closed=false
  var voiceEnabled=false
  private var speechReady=false
  private val speech=TextToSpeech(context){status->speechReady=status==TextToSpeech.SUCCESS}
  private val thermal=PowerManager.OnThermalStatusChangedListener{status->handler.post{updateThermal(status)}}
  init {setWillNotDraw(false);setBackgroundColor(Color.BLACK);synchronized(instances){instances[this]=true};if(Build.VERSION.SDK_INT>=29)power.addThermalStatusListener(thermal)}
  override fun onDraw(canvas:Canvas){super.onDraw(canvas);val image=preview?:return
    val scale=min(width.toFloat()/image.width,height.toFloat()/image.height);val w=image.width*scale;val h=image.height*scale
    canvas.drawBitmap(image,null,RectF((width-w)/2,(height-h)/2,(width+w)/2,(height+h)/2),Paint(Paint.FILTER_BITMAP_FLAG))
  }
  private suspend fun <T> onCamera(body:()->T):T=suspendCancellableCoroutine{continuation->
    if(closed){continuation.resumeWithException(IllegalStateException("Camera view is closed."));return@suspendCancellableCoroutine}
    handler.post{if(continuation.isActive)try{continuation.resume(body())}catch(e:Exception){continuation.resumeWithException(e)}}
  }
  suspend fun configure():String {
    val pending=onCamera{
      check(!recording){"Finish the current recording first."}
      if(camera!=null){throw IllegalStateException("Camera is already configured.")}
      check(ready==null||ready!!.isCompleted){"Camera setup is already running."}
      require(context.checkSelfPermission(Manifest.permission.CAMERA)==PackageManager.PERMISSION_GRANTED){"Allow camera permission before live capture."}
      val c=LiveCameraSupport.choose(context)?:throw IllegalStateException(LiveCameraSupport.unavailable);choice=c
      val displayRotation=appContext.currentActivity?.windowManager?.defaultDisplay?.rotation?:0
      rotation=(c.orientation-displayRotation*90+360)%360
      val size=PoseSampling.uprightSize(c.size.width,c.size.height,rotation);uprightWidth=size.first;uprightHeight=size.second
      val promise=CompletableDeferred<String>();ready=promise;observed.clear();frameIndex=0;colorKnown=false
      val imageReader=ImageReader.newInstance(c.size.width,c.size.height,ImageFormat.YUV_420_888,3);reader=imageReader
      imageReader.setOnImageAvailableListener({r->val image=runCatching{r.acquireNextImage()}.getOrNull()?:return@setOnImageAvailableListener
        try{onFrame(image)}catch(e:Exception){fatal(e)}finally{image.close()}
      },handler)
      sensors.registerListener(this,sensors.getDefaultSensor(Sensor.TYPE_GRAVITY),SensorManager.SENSOR_DELAY_GAME,handler)
      sensors.registerListener(this,sensors.getDefaultSensor(Sensor.TYPE_GYROSCOPE),SensorManager.SENSOR_DELAY_GAME,handler)
      val manager=context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
      manager.openCamera(c.id,object:CameraDevice.StateCallback(){
        override fun onOpened(device:CameraDevice){if(closed||ready!==promise||promise.isCancelled){device.close();return};camera=device
          device.createCaptureSession(listOf(imageReader.surface),object:CameraCaptureSession.StateCallback(){
            override fun onConfigured(value:CameraCaptureSession){if(closed||ready!==promise||camera!==device){value.close();return};session=value
              try{val request=device.createCaptureRequest(CameraDevice.TEMPLATE_RECORD).apply{addTarget(imageReader.surface)
                set(CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE,c.range);set(CaptureRequest.CONTROL_AF_MODE,CaptureRequest.CONTROL_AF_MODE_CONTINUOUS_VIDEO)
                set(CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE,CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE_OFF)
                set(CaptureRequest.LENS_OPTICAL_STABILIZATION_MODE,CaptureRequest.LENS_OPTICAL_STABILIZATION_MODE_OFF)
              };value.setRepeatingRequest(request.build(),null,handler)}catch(e:Exception){fatal(e)}
            }
            override fun onConfigureFailed(value:CameraCaptureSession){fatal(IllegalStateException("The camera rejected the 120 FPS YUV stream. Use offline video analysis."))}
          },handler)
        }
        override fun onDisconnected(device:CameraDevice){device.close();if(ready===promise)fatal(IllegalStateException("Camera disconnected."))}
        override fun onError(device:CameraDevice,error:Int){device.close();if(ready===promise)fatal(IllegalStateException("Camera could not start (error $error)."))}
      },handler)
      promise
    }
    return try{withTimeout(15_000){pending.await()}}catch(e:Exception){close();throw e}
  }
  private fun onFrame(image:Image){
    val timestamp=image.timestamp;latestSensorTime=timestamp
    require(image.cropRect.width()==choice!!.size.width&&image.cropRect.height()==choice!!.size.height){"Camera changed the calibrated frame dimensions."}
    if(!colorKnown){require(Build.VERSION.SDK_INT>=33)
      val standard=DataSpace.getStandard(image.dataSpace);val range=DataSpace.getRange(image.dataSpace);val transfer=DataSpace.getTransfer(image.dataSpace)
      require(standard in listOf(DataSpace.STANDARD_BT709,DataSpace.STANDARD_BT601_625,DataSpace.STANDARD_BT601_525)&&range in listOf(DataSpace.RANGE_FULL,DataSpace.RANGE_LIMITED)&&transfer!=DataSpace.TRANSFER_ST2084&&transfer!=DataSpace.TRANSFER_HLG){"Camera does not expose supported SDR color metadata for reliable live pixels."}
      fullRange=range==DataSpace.RANGE_FULL;bt709=standard==DataSpace.STANDARD_BT709;colorKnown=true
    }
    observed.addLast(timestamp);if(observed.size>32)observed.removeFirst()
    if(ready?.isCompleted==false&&observed.size>=30){
      val measured=observed.zipWithNext{a,b->(b-a)/1e9}.let{1/(ballMedian(it)?:1.0)}
      if(measured<119){fatal(IllegalStateException("Camera delivers ${measured.toInt()} FPS, below the 120 FPS live requirement. Use offline video analysis."));return}
      ready?.complete(JSONObject().put("fps",choice!!.range.upper).put("width",uprightWidth).put("height",uprightHeight).put("format","Regular Camera2 YUV SDR ${choice!!.size.width}×${choice!!.size.height}").toString())
    }
    if(frameIndex++%8==0&&!previewQueued.getAndSet(true)){
      val bitmap=bitmap(image,min(480,uprightWidth));post{preview=bitmap;previewQueued.set(false);invalidate()}
    }
    snapshotRequest?.let{request->snapshotRequest=null;val bitmap=bitmap(image,uprightWidth);snapshotGravity=gravity?.copyOf();snapshotGravity?.let{snapshotGuard.reset(it)};snapshotTaken=true
      scope.launch{try{val file=File(context.cacheDir,"live-calibration-${UUID.randomUUID()}.jpg");file.outputStream().use{check(bitmap.compress(Bitmap.CompressFormat.JPEG,90,it))};bitmap.recycle()
        request.complete(JSONObject().put("uri",Uri.fromFile(file).toString()).put("width",uprightWidth).put("height",uprightHeight).toString())
      }catch(e:Exception){request.completeExceptionally(e)}}
    }
    if(!recording)return
    if(baseTime==0L)baseTime=timestamp
    val time=(timestamp-baseTime)/1e9
    val accepted=encoder!!.add(image,(timestamp-baseTime)/1000)
    if(!accepted)dropped++
    val current=tracker?:return
    if(!accepted||analysisBusy.get()){if(wantsFrames&&dropQueued.compareAndSet(false,true)){worker.execute{try{current.dropped(time);wantsFrames=current.wantsFrames}finally{dropQueued.set(false)}}};return}
    val scanFrame=if(frameIndex%8==0)scan(image,time)else null
    val region=geometry?.getJSONObject("region")?.let{PixelRect(it.getInt("x0"),it.getInt("y0"),it.getInt("x1"),it.getInt("y1"))}
    val frame=if(wantsFrames&&region!=null)ballFrame(image,time,region)else null
    if(scanFrame==null&&frame==null)return
    analysisBusy.set(true)
    worker.execute{try{if(scanFrame!=null)current.addScan(scanFrame);if(frame!=null)current.addFrame(frame);wantsFrames=current.wantsFrames}catch(e:Exception){current.enabled=false;wantsFrames=false;notice("skipped",e.message?:"Live analysis stopped; recording continues.")}finally{analysisBusy.set(false)}}
  }
  private inner class PixelAccess(image:Image) {
    private val crop=image.cropRect
    private val planes=image.planes
    private val buffers=planes.map{it.buffer}
    private val bases=buffers.map{it.position()}
    fun channels(x:Int,y:Int):Int {
    val p=BallPixels.storedPacked(x,y,choice!!.size.width,choice!!.size.height,rotation);val sx=(p shr 32).toInt()+crop.left;val sy=p.toInt()+crop.top
    fun read(i:Int,xx:Int,yy:Int):Int{val plane=planes[i];val buffer=buffers[i];return buffer.get(bases[i]+yy*plane.rowStride+xx*plane.pixelStride).toInt() and 255}
    return BallPixels.rgb(read(0,sx,sy),read(1,sx/2,sy/2),read(2,sx/2,sy/2),fullRange,bt709)
    }
  }
  private fun bitmap(image:Image,width:Int):Bitmap {val height=swiftRound(uprightHeight.toDouble()*width/uprightWidth).toInt();val pixels=IntArray(width*height);val access=PixelAccess(image)
    for(y in 0 until height)for(x in 0 until width)pixels[y*width+x]=0xff000000.toInt() or access.channels(x*uprightWidth/width,y*uprightHeight/height)
    return Bitmap.createBitmap(pixels,width,height,Bitmap.Config.ARGB_8888)
  }
  private fun scan(image:Image,time:Double):ScanFrame {
    val w=270;val h=(swiftRound(uprightHeight.toDouble()*w/uprightWidth/2)*2).toInt();val luma=ByteArray(w*h)
    val plane=image.planes[0];val buffer=plane.buffer;val base=buffer.position();val sx=max(1,uprightWidth/w);val sy=max(1,uprightHeight/h)
    for(y in 0 until h)for(x in 0 until w){val ux=min(uprightWidth-sx,x*uprightWidth/w);val uy=min(uprightHeight-sy,y*uprightHeight/h);var sum=0
      for(dy in 0 until sy)for(dx in 0 until sx){val p=BallPixels.storedPacked(ux+dx,uy+dy,choice!!.size.width,choice!!.size.height,rotation)
        val raw=buffer.get(base+p.toInt()*plane.rowStride+(p shr 32).toInt()*plane.pixelStride).toInt() and 255;sum+=if(fullRange)raw else swiftRound((raw-16)*255.0/219).toInt().coerceIn(0,255)}
      luma[y*w+x]=(sum/(sx*sy)).toByte()
    };return ScanFrame(time,w,h,luma)
  }
  private fun ballFrame(image:Image,time:Double,region:PixelRect):BallFrame {val value=ByteArray(region.width*region.height);val spread=ByteArray(value.size);var i=0;val access=PixelAccess(image)
    for(y in region.y0 until region.y1)for(x in region.x0 until region.x1){val color=access.channels(x,y);val r=color shr 16 and 255;val g=color shr 8 and 255;val b=color and 255;val hi=max(r,max(g,b));value[i]=hi.toByte();spread[i]=(hi-min(r,min(g,b))).toByte();i++}
    return BallFrame(time,region,value,spread)
  }
  suspend fun snapshot():String {val pending=onCamera{check(camera!=null&&colorKnown){"Configure the camera first."};check(snapshotRequest==null){"A snapshot is already being captured."};CompletableDeferred<String>().also{snapshotRequest=it}};return withTimeout(5000){pending.await()}}
  suspend fun calibrate(json:String):String=onCamera{
    require(snapshotTaken&&snapshotGravity!=null&&!snapshotGuard.hasChanged()){ "The camera moved after the snapshot. Take a fresh calibration snapshot." }
    val currentGravity=gravity?:throw IllegalStateException("Motion sensor is unavailable.")
    val refGravity=snapshotGravity!!;val dot=(0..2).sumOf{currentGravity[it]*refGravity[it]}/sqrt(currentGravity.sumOf{it*it}*refGravity.sumOf{it*it})
    require(dot.isFinite()&&acos(dot.coerceIn(-1.0,1.0))*180/PI<=.3){"The phone moved after the snapshot. Take a new one."}
    val request=JSONObject(json);val g=request.getJSONObject("nativeGeometry");val c=request.getJSONObject("calibration")
    require(g.getInt("width")==uprightWidth&&g.getInt("height")==uprightHeight&&c.getString("method")=="TAP_STUMPS_BOTH_ENDS"){"Calibration does not match the camera."}
    val r=g.getJSONObject("region");val area=(r.getInt("x1")-r.getInt("x0")).toLong()*(r.getInt("y1")-r.getInt("y0"))
    require(r.getInt("x1")>r.getInt("x0")&&r.getInt("y1")>r.getInt("y0")){"Invalid calibration region."}
    val target=g.getJSONObject("target");require(target.getDouble("u").isFinite()&&target.getDouble("v").isFinite()&&target.getDouble("u") in 0.0..uprightWidth.toDouble()&&target.getDouble("v") in 0.0..uprightHeight.toDouble()){ "Invalid calibrated target." }
    require(r.getInt("x0")>=0&&r.getInt("y0")>=0&&r.getInt("x1")<=uprightWidth&&r.getInt("y1")<=uprightHeight&&area in 1..699_050){"Calibration crop is too large for bounded live memory. Use offline analysis."}
    geometry=g;calibration=c;moved.reset(snapshotGravity!!);snapshotTaken=false
    if(!recording)segments=JSONArray()
    val segment=JSONObject().put("start",recordingTime()).put("calibration",c).put("segment",segments.length());segments.put(segment)
    installTracker();segment.toString()
  }
  private fun installTracker(){val g=geometry?:return;val segment=segments.length()-1;val target=g.getJSONObject("target")
    val previous=tracker;worker.execute{previous?.enabled=false}
    val next=LiveBallTracker(choice!!.range.upper.toDouble(),target.getDouble("u"),target.getDouble("v"),{track,published->handler.post{
      if(geometry==null||segment!=segments.length()-1)return@post
      val number=++ballNumber
      val item=JSONObject().put("track",trackJSON(track)).put("number",number).put("segment",segment).put("publishedAt",published);tracks.put(item)
      post{onTrack(mapOf("json" to item.getJSONObject("track").toString(),"number" to number,"segment" to segment,"publishedAt" to published))}
    }},{notice("skipped",it)})
    tracker=next;wantsFrames=false;updateThermal(if(Build.VERSION.SDK_INT>=29)power.currentThermalStatus else 0)
  }
  suspend fun start(json:String)=onCamera{
    JSONObject(json) // parse before starting any recording
    check(!recording&&camera!=null&&colorKnown&&geometry!=null&&calibration!=null){"Calibrate the stationary camera before recording."}
    val measured=observed.zipWithNext{a,b->(b-a)/1e9}.let{1/(ballMedian(it)?:1.0)};check(measured>=119){"Camera frame rate is too low for live speed."}
    val folder=File(context.filesDir,"Videos").apply{mkdirs()};val file=File(folder,"live-${UUID.randomUUID()}.mp4")
    encoder=LiveVideoEncoder(file,choice!!.size.width,choice!!.size.height,choice!!.range.upper,rotation,fullRange,bt709)
    output=file;baseTime=0L;dropped=0;ballNumber=0;tracks=JSONArray();segments=JSONArray().put(JSONObject().put("start",0).put("calibration",calibration).put("segment",0))
    installTracker();recording=true;post{keepScreenOn=true}
  }
  suspend fun stop():String {
    val result=onCamera{
      check(recording){"No live recording is running."};recording=false;val current=encoder!!;encoder=null
      current.finish();post{keepScreenOn=false};current.frames
    }
    // Drain analysis and then its event callbacks before serializing the saved sidecar.
    suspendCancellableCoroutine<Unit>{continuation->worker.execute{handler.post{if(continuation.isActive)continuation.resume(Unit)}}}
    return onCamera{
      val file=output!!;tracker=null;wantsFrames=false
      val value=JSONObject().put("videoUri",Uri.fromFile(file).toString()).put("frames",result).put("dropped",dropped).put("fps",choice!!.range.upper)
        .put("resultsJSON","[]").put("segmentsJSON",segments.toString()).put("tracksJSON",tracks.toString())
      File(file.path+".live.json").writeText(JSONObject().put("calibrationSegments",segments).put("tracks",tracks).put("frames",result).put("dropped",dropped).put("fps",choice!!.range.upper).toString())
      File(file.path+".source.json").writeText(JSONObject().put("source","phone").put("fileName",file.name).toString())
      val text=value.toString();post{onFinished(mapOf("json" to text))};text
    }
  }
  private fun recordingTime()=if(recording&&baseTime>0)max(0.0,(latestSensorTime-baseTime)/1e9)else 0.0
  override fun onSensorChanged(event:SensorEvent){if(event.sensor.type==Sensor.TYPE_GRAVITY)gravity=DoubleArray(3){event.values[it].toDouble()}else if(event.sensor.type==Sensor.TYPE_GYROSCOPE)gyro=DoubleArray(3){event.values[it].toDouble()}
    val g=gravity?:return
    if(snapshotTaken)snapshotGuard.add(g,gyro,event.timestamp/1e9)
    if(geometry!=null&&moved.add(g,gyro,event.timestamp/1e9)){geometry=null;calibration=null;val old=tracker;tracker=null;wantsFrames=false;worker.execute{old?.enabled=false}
      if(recording)segments.put(JSONObject().put("start",recordingTime()).put("calibration",JSONObject.NULL).put("segment",segments.length()))
      notice("moved","Phone moved: live measurements paused. Take a new snapshot and recalibrate.")
    }
  }
  override fun onAccuracyChanged(sensor:Sensor?,accuracy:Int){}
  private fun updateThermal(status:Int){val current=tracker?:return;worker.execute{current.enabled=status<PowerManager.THERMAL_STATUS_MODERATE;wantsFrames=current.wantsFrames};if(status>=PowerManager.THERMAL_STATUS_MODERATE)notice("thermal","Phone is warm: live analysis paused; recording continues.")}
  suspend fun speak(text:String){require(text.length<=200);withContext(Dispatchers.Main){if(voiceEnabled&&speechReady)speech.speak(text,TextToSpeech.QUEUE_ADD,null,UUID.randomUUID().toString())}}
  private fun notice(kind:String,message:String){post{onNotice(mapOf("kind" to kind,"message" to message))}}
  private fun fatal(error:Exception){ready?.completeExceptionally(error);snapshotRequest?.completeExceptionally(error);notice("skipped",error.message?:"Camera failed.");scope.launch{close()}}
  suspend fun close(){if(closed)return
    if(recording)runCatching{stop()}
    onCamera{runCatching{session?.stopRepeating()};session?.close();session=null;camera?.close();camera=null;reader?.close();reader=null;sensors.unregisterListener(this)
      ready?.cancel();snapshotRequest?.cancel();snapshotRequest=null;geometry=null;calibration=null;tracker=null;wantsFrames=false;main.post{keepScreenOn=false;speech.stop()}}
  }
  override fun onDetachedFromWindow(){scope.launch{close();closed=true;handler.post{cameraThread.quitSafely()};worker.shutdown();if(Build.VERSION.SDK_INT>=29)power.removeThermalStatusListener(thermal);main.post{speech.shutdown()};scope.cancel()};super.onDetachedFromWindow()}
  companion object {
    private val instances=WeakHashMap<CrLiveCameraView,Boolean>()
    fun closeAll(){synchronized(instances){instances.keys.toList()}.forEach{view->view.scope.launch{view.close()}}}
    private fun pointJSON(p:BallPoint)=JSONObject().put("time",p.time).put("u",p.u).put("v",p.v).put("diameter",p.diameter?:JSONObject.NULL).put("contrast",p.contrast)
    private fun trackJSON(t:BallTrack)=JSONObject().put("points",JSONArray(t.points.map{pointJSON(it)})).put("extendedCount",t.extendedCount).put("bounce",t.bounce?.let{pointJSON(it)}?:JSONObject.NULL).put("noBounce",t.noBounce?:JSONObject.NULL)
  }
}
