package app.crickroutes.analysis
import android.content.Context
import android.graphics.ImageFormat
import android.hardware.Sensor
import android.hardware.SensorManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.os.Build
import android.util.Range
import android.util.Size
import kotlin.math.*

internal data class LiveCameraChoice(val id:String,val size:Size,val range:Range<Int>,val orientation:Int)
internal object LiveCameraSupport {
  fun choose(context:Context):LiveCameraChoice? {
    if(Build.VERSION.SDK_INT<33)return null // explicit Image.dataSpace required
    val sensors=context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    if(sensors.getDefaultSensor(Sensor.TYPE_GRAVITY)==null||sensors.getDefaultSensor(Sensor.TYPE_GYROSCOPE)==null)return null
    val manager=context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
    return runCatching {
      manager.cameraIdList.flatMap{id->val c=manager.getCameraCharacteristics(id)
        if(c.get(CameraCharacteristics.LENS_FACING)!=CameraCharacteristics.LENS_FACING_BACK)return@flatMap emptyList()
        val map=c.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)?:return@flatMap emptyList()
        val ranges=c.get(CameraCharacteristics.CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES)?.filter{it.upper in 120..240}?:emptyList()
        val orientation=c.get(CameraCharacteristics.SENSOR_ORIENTATION)?:0
        (map.getOutputSizes(ImageFormat.YUV_420_888)?:emptyArray()).filter{min(it.width,it.height)>=1080&&it.width.toLong()*it.height<=2_500_000}.flatMap{size->
          val duration=map.getOutputMinFrameDuration(ImageFormat.YUV_420_888,size)
          ranges.filter{duration>0&&1e9/duration>=it.upper-.5}.map{LiveCameraChoice(id,size,it,orientation)}
        }
      }.minWithOrNull(compareBy<LiveCameraChoice>{it.range.upper}.thenBy{it.size.width*it.size.height})
    }.getOrNull()
  }
  const val unavailable="Live speed needs Android 13+, motion sensors and a camera exposing regular 1080p YUV at 120+ FPS. Constrained slow-motion recording alone cannot supply live analysis pixels. Import a high-FPS video for offline speed on this device."
}

/** Same motion invalidation thresholds/smoothing as Swift PhoneMovedDetector. */
internal class LiveMotionGuard {
  private var reference:DoubleArray?=null;private var smoothed:DoubleArray?=null;private var lastTime:Double?=null
  private var turn=0.0;private var past:Double?=null;private var moved=false
  fun reset(gravity:DoubleArray){reference=unit(gravity);smoothed=reference;lastTime=null;turn=0.0;past=null;moved=false}
  fun hasChanged():Boolean {val ref=reference?:return false;val current=smoothed?:return false;return acos((0..2).sumOf{ref[it]*current[it]}.coerceIn(-1.0,1.0))*180/PI>.3||abs(turn)*180/PI>.5}
  fun add(gravity:DoubleArray,gyro:DoubleArray,time:Double):Boolean {
    val ref=reference?:return false;val g=unit(gravity);val dt=lastTime?.let{(time-it).coerceIn(0.0,.5)}?:0.0;lastTime=time
    val old=smoothed
    if(old!=null&&dt>0){val a=dt/(.25+dt);smoothed=unit(DoubleArray(3){old[it]+a*(g[it]-old[it])})}else if(old==null)smoothed=g
    val rate=(0..2).sumOf{gyro[it]*g[it]};if(abs(rate)>.02)turn+=rate*dt
    if(moved)return true
    val dot=(0..2).sumOf{ref[it]*smoothed!![it]}.coerceIn(-1.0,1.0)
    if(acos(dot)*180/PI>.3||abs(turn)*180/PI>.5){if(past==null)past=time;if(time-past!!>=.5)moved=true}else past=null
    return moved
  }
  private fun unit(a:DoubleArray):DoubleArray{val n=sqrt(a.sumOf{it*it});return if(n>0)DoubleArray(3){a[it]/n}else doubleArrayOf(0.0,-1.0,0.0)}
}
