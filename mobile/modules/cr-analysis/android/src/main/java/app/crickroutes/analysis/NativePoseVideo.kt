package app.crickroutes.analysis

import android.graphics.Bitmap
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.pose.Pose
import com.google.mlkit.vision.pose.PoseDetection
import com.google.mlkit.vision.pose.PoseDetector
import com.google.mlkit.vision.pose.PoseLandmark
import com.google.mlkit.vision.pose.accurate.AccuratePoseDetectorOptions
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.TimeoutCancellationException
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.concurrent.Executor
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlin.math.abs

internal data class VideoFacts(val file: File, val duration:Double, val width:Int, val height:Int, val fps:Double, val hasAudio:Boolean, val captureFPSHint:Double?, val hasTimedMetadata:Boolean) {
  fun json() = JSONObject().put("durationSeconds",duration).put("width",width).put("height",height)
    .put("fps",fps).put("fileSizeBytes",file.length()).put("hasVideoTrack",true).put("hasAudio",hasAudio)
    .put("fileName",file.name).put("captureFPSHint",captureFPSHint).put("hasTimedMetadataTrack",hasTimedMetadata)
}

internal object NativePoseVideo {
  private const val MAX_SAMPLED_FRAMES = 20_000
  private const val MAX_SOURCE_FRAMES = 2_000_000
  private const val REAL_SAMPLE_RATE = 15.0
  private val immediate = Executor { it.run() }

  private fun localFile(uri:String):File {
    val parsed = Uri.parse(uri)
    require(parsed.scheme == "file" && parsed.host.isNullOrEmpty()) { "Choose a local video saved in this app." }
    val file = File(requireNotNull(parsed.path))
    require(file.isFile && file.canRead()) { "The local video is unreadable. Import it again." }
    return file
  }
  private fun videoTrack(extractor:MediaExtractor):Int = (0 until extractor.trackCount).firstOrNull {
    extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true
  } ?: throw IllegalArgumentException("The file has no video track.")

  fun metadata(uri:String):VideoFacts {
    val file=localFile(uri)
    val retriever=MediaMetadataRetriever();val extractor=MediaExtractor()
    try {
      retriever.setDataSource(file.path);extractor.setDataSource(file.path)
      val format=extractor.getTrackFormat(videoTrack(extractor))
      val rotation=retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
      val encodedWidth=retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: format.getInteger(MediaFormat.KEY_WIDTH)
      val encodedHeight=retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: format.getInteger(MediaFormat.KEY_HEIGHT)
      val (width,height)=PoseSampling.uprightSize(encodedWidth,encodedHeight,rotation)
      val duration=(retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toDoubleOrNull()?.div(1000))
        ?: if(format.containsKey(MediaFormat.KEY_DURATION)) format.getLong(MediaFormat.KEY_DURATION)/1_000_000.0 else 0.0
      var fps=if(format.containsKey(MediaFormat.KEY_FRAME_RATE)) {
        runCatching { format.getInteger(MediaFormat.KEY_FRAME_RATE).toDouble() }.getOrElse { runCatching { format.getFloat(MediaFormat.KEY_FRAME_RATE).toDouble() }.getOrDefault(0.0) }
      } else 0.0
      if(!fps.isFinite() || fps<=0) {
        // Container presentation timestamps, never the camera's capture-rate hint (slow motion differs).
        extractor.selectTrack(videoTrack(extractor));val times=ArrayList<Long>()
        while(times.size<120 && extractor.sampleTime>=0){times.add(extractor.sampleTime);if(!extractor.advance())break}
        val differences=times.distinct().sorted().zipWithNext { a,b->b-a }.filter { it>0 }.sorted()
        if(differences.isNotEmpty())fps=1_000_000.0/differences[differences.size/2]
      }
      require(duration.isFinite() && duration>0 && width>0 && height>0 && fps.isFinite() && fps>0) { "Video metadata cannot be read." }
      val audio=(0 until extractor.trackCount).any { extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/")==true }
      val captureHint=retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_CAPTURE_FRAMERATE)?.toDoubleOrNull()?.takeIf { it.isFinite() && it > 0 }
      val timedMetadata=(0 until extractor.trackCount).any { extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("application/")==true }
      return VideoFacts(file,duration,width,height,fps,audio,captureHint,timedMetadata)
    } finally { extractor.release();retriever.release() }
  }

  suspend fun extract(uri:String,slowMotionFactor:Double):JSONObject {
    val facts=metadata(uri)
    require(facts.duration in 20.0..5400.0) { "Choose a video between 20 seconds and 90 minutes." }
    require(facts.duration / slowMotionFactor * REAL_SAMPLE_RATE <= MAX_SAMPLED_FRAMES) { "This clip is too long for bounded on-device processing. Split it into clips shorter than 22 minutes of real time." }
    val extractor=MediaExtractor();val retriever=MediaMetadataRetriever()
    val detector=PoseDetection.getClient(AccuratePoseDetectorOptions.Builder().setDetectorMode(AccuratePoseDetectorOptions.SINGLE_IMAGE_MODE).build())
    try {
      extractor.setDataSource(facts.file.path);extractor.selectTrack(videoTrack(extractor));retriever.setDataSource(facts.file.path)
      var times=LongArray(4096);var count=0
      // Decode order may differ from presentation order for B-frames; sort PTS before sampling.
      while(extractor.sampleTime>=0) {
        currentCoroutineContext().ensureActive()
        require(count<MAX_SOURCE_FRAMES) { "This video has too many frames; split the session into smaller clips." }
        if(count==times.size)times=times.copyOf(minOf(times.size*2,MAX_SOURCE_FRAMES))
        times[count++]=extractor.sampleTime
        if(!extractor.advance())break
      }
      val rate=REAL_SAMPLE_RATE/slowMotionFactor
      val selected=PoseSampling.select(times.copyOf(count),rate,MAX_SAMPLED_FRAMES)
      require(selected.isNotEmpty()) { "No video frames could be read." }
      val frames=JSONArray();var attempts=0;var failures=0
      for(time in selected) {
        currentCoroutineContext().ensureActive()
        if(time/1_000_000.0>facts.duration+.1)continue
        // Android's retriever already applies track rotation. Applying it twice corrupts pose geometry.
        val bitmap=if(Build.VERSION.SDK_INT>=27) retriever.getScaledFrameAtTime(time,MediaMetadataRetriever.OPTION_CLOSEST,960,960)
          else retriever.getFrameAtTime(time,MediaMetadataRetriever.OPTION_CLOSEST)
        attempts++
        if(bitmap==null){failures++;frames.put(JSONObject().put("time",time/1_000_000.0).put("people",JSONArray()));continue}
        val aspect=bitmap.width.toDouble()/bitmap.height
        if(abs(aspect-facts.width.toDouble()/facts.height)>.04){bitmap.recycle();throw IllegalStateException("Decoded video orientation is inconsistent; export the clip again.")}
        val people=try { detect(detector,bitmap) } catch(error:Exception) {
          currentCoroutineContext().ensureActive()
          if (error is TimeoutCancellationException) throw IllegalStateException("The pose model timed out. Try a shorter clip.", error)
          failures++
          // Timeout/model errors are detector failures, not 'no person'; fail if all attempts fail.
          JSONArray()
        }
        frames.put(JSONObject().put("time",time/1_000_000.0).put("people",people))
      }
      currentCoroutineContext().ensureActive()
      check(attempts>0 && failures<attempts) { "The pose detector could not process this video. Try exporting the video again." }
      return JSONObject().put("frames",frames).put("sampleRate",rate).put("videoFPS",facts.fps)
        .put("width",facts.width).put("height",facts.height).put("durationSeconds",facts.duration)
    } finally { detector.close();retriever.release();extractor.release() }
  }

  private suspend fun detect(detector:PoseDetector,bitmap:Bitmap):JSONArray = withTimeout(30_000) {
    suspendCancellableCoroutine { continuation ->
      val task=try { detector.process(InputImage.fromBitmap(bitmap,0)) } catch(error:Exception) {
        bitmap.recycle();continuation.resumeWithException(error);return@suspendCancellableCoroutine
      }
      task.addOnCompleteListener(immediate) { result ->
        try {
          if(continuation.isActive) {
            if(result.isSuccessful)continuation.resume(toPeople(result.result,bitmap.width,bitmap.height))
            else continuation.resumeWithException(result.exception ?: IllegalStateException("Pose model failed."))
          }
        } catch(error:Exception) {
          if(continuation.isActive)continuation.resumeWithException(error)
        } finally {
          // ML Kit may finish after cancellation; it retains the bitmap until this callback.
          bitmap.recycle()
        }
      }
    }
  }
  private val names=mapOf(
    PoseLandmark.NOSE to "nose",PoseLandmark.LEFT_EYE to "leftEye",PoseLandmark.RIGHT_EYE to "rightEye",
    PoseLandmark.LEFT_EAR to "leftEar",PoseLandmark.RIGHT_EAR to "rightEar",
    PoseLandmark.LEFT_SHOULDER to "leftShoulder",PoseLandmark.RIGHT_SHOULDER to "rightShoulder",
    PoseLandmark.LEFT_ELBOW to "leftElbow",PoseLandmark.RIGHT_ELBOW to "rightElbow",
    PoseLandmark.LEFT_WRIST to "leftWrist",PoseLandmark.RIGHT_WRIST to "rightWrist",
    PoseLandmark.LEFT_HIP to "leftHip",PoseLandmark.RIGHT_HIP to "rightHip",
    PoseLandmark.LEFT_KNEE to "leftKnee",PoseLandmark.RIGHT_KNEE to "rightKnee",
    PoseLandmark.LEFT_ANKLE to "leftAnkle",PoseLandmark.RIGHT_ANKLE to "rightAnkle"
  )
  private fun toPeople(pose:Pose,width:Int,height:Int):JSONArray {
    val joints=JSONObject()
    for((id,name) in names) {
      val landmark=pose.getPoseLandmark(id) ?: continue
      val x=landmark.position.x.toDouble()/width;val y=landmark.position.y.toDouble()/height;val confidence=landmark.inFrameLikelihood.toDouble()
      if(x.isFinite()&&y.isFinite()&&confidence.isFinite()&&x in 0.0..1.0&&y in 0.0..1.0&&confidence>0)
        joints.put(name,JSONObject().put("x",x).put("y",y).put("confidence",confidence.coerceIn(0.0,1.0)))
    }
    // ML Kit has no direct neck/root landmarks; use both endpoints, preserving the weaker confidence.
    fun midpoint(name:String,left:String,right:String){
      val l=joints.optJSONObject(left) ?: return;val r=joints.optJSONObject(right) ?: return
      joints.put(name,JSONObject().put("x",(l.getDouble("x")+r.getDouble("x"))/2).put("y",(l.getDouble("y")+r.getDouble("y"))/2)
        .put("confidence",minOf(l.getDouble("confidence"),r.getDouble("confidence"))))
    }
    midpoint("neck","leftShoulder","rightShoulder");midpoint("root","leftHip","rightHip")
    return if(joints.length()==0)JSONArray() else JSONArray().put(JSONObject().put("joints",joints))
  }
}
