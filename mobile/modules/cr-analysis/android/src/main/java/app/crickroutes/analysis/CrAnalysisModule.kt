package app.crickroutes.analysis

import expo.modules.kotlin.modules.Module
import expo.modules.kotlin.modules.ModuleDefinition
import expo.modules.kotlin.functions.Coroutine
import kotlinx.coroutines.*
import org.json.JSONObject

class CrAnalysisModule : Module() {
  private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
  private val lock = Any()
  private val jobs = mutableMapOf<String, Deferred<String>>()
  private val cancelledBeforeStart = linkedSetOf<String>()
  private var foreground = true

  override fun definition() = ModuleDefinition {
    Name("CrAnalysis")
    AsyncFunction("capabilities") {
      val live=appContext.reactContext?.let{LiveCameraSupport.choose(it)!=null}?:false
      JSONObject().put("available",true).put("platform","android")
        .put("measurements",org.json.JSONArray(listOf("POSE","DELIVERY_SEGMENTATION","BALL_TRACKING","PITCH_LOCATION","BALL_SPEED")))
        .put("unavailable",org.json.JSONArray(listOf("SHOT_CLASSIFICATION","CONTACT_ANALYSIS","OUTCOME")+(if(live)emptyList()else listOf("LIVE_SPEED"))))
        .put("live",live).put("reason","On-device pose and ball analysis beta. Ball readings need calibrated behind-bowler SDR video at 120+ real FPS; confidence is capped pending field validation. "+(if(live)"Live camera verifies actual frame rate and color support before use."else LiveCameraSupport.unavailable)).toString()
    }
    View(CrLiveCameraView::class) {
      Events("onBall","onTrack","onNotice","onFinished")
      Prop("voiceEnabled") { view:CrLiveCameraView,value:Boolean -> view.voiceEnabled=value }
      AsyncFunction("configure") Coroutine { view:CrLiveCameraView -> view.configure() }
      AsyncFunction("snapshot") Coroutine { view:CrLiveCameraView -> view.snapshot() }
      AsyncFunction("calibrate") Coroutine { view:CrLiveCameraView,json:String -> view.calibrate(json) }
      AsyncFunction("start") Coroutine { view:CrLiveCameraView,json:String -> view.start(json) }
      AsyncFunction("stop") Coroutine { view:CrLiveCameraView -> view.stop() }
      AsyncFunction("close") Coroutine { view:CrLiveCameraView -> view.close() }
      AsyncFunction("speak") Coroutine { view:CrLiveCameraView,text:String -> view.speak(text) }
    }
    AsyncFunction("exportVideo") Coroutine { id:String,uri:String,json:String ->
      VideoExport.export(requireNotNull(appContext.reactContext),id,uri,json)
    }
    AsyncFunction("cancelExport") { id:String -> VideoExport.cancel(id) }
    AsyncFunction("metadata") Coroutine { uri: String ->
      withContext(Dispatchers.IO) { NativePoseVideo.metadata(uri).json().toString() }
    }
    AsyncFunction("readLegacyBackup") Coroutine { uri: String ->
      withContext(Dispatchers.IO) { LegacyBackup.read(uri) }
    }
    AsyncFunction("extractPoses") Coroutine { id: String, json: String ->
      require(id.isNotBlank() && id.length <= 256) { "Invalid analysis request identifier." }
      val request = JSONObject(json)
      val factor = request.getDouble("slowMotionFactor")
      require(factor.isFinite() && factor in 1.0..16.0) { "Invalid slow-motion factor." }
      val job: Deferred<String>
      synchronized(lock) {
        check(foreground) { "Return to the app before starting analysis." }
        if (cancelledBeforeStart.remove(id)) throw CancellationException("Analysis cancelled.")
        check(jobs.isEmpty()) { "Another video is being analyzed. Cancel it first." }
        job = scope.async(start = CoroutineStart.LAZY) {
          NativePoseVideo.extract(request.getString("videoUri"), factor).toString()
        }
        jobs[id] = job
      }
      try { job.start(); job.await() } finally { synchronized(lock) { jobs.remove(id); cancelledBeforeStart.remove(id) } }
    }
    AsyncFunction("extractBalls") Coroutine { id: String, json: String ->
      require(id.isNotBlank() && id.length <= 256) { "Invalid analysis request identifier." }
      val request = JSONObject(json)
      val job: Deferred<String>
      synchronized(lock) {
        check(foreground) { "Return to the app before starting analysis." }
        if (cancelledBeforeStart.remove(id)) throw CancellationException("Analysis cancelled.")
        check(jobs.isEmpty()) { "Another video is being analyzed. Cancel it first." }
        job = scope.async(start = CoroutineStart.LAZY) { NativeBallVideo.extract(request).toString() }
        jobs[id] = job
      }
      try { job.start(); job.await() } finally { synchronized(lock) { jobs.remove(id); cancelledBeforeStart.remove(id) } }
    }
    AsyncFunction("cancel") { id: String ->
      synchronized(lock) {
        val job = jobs[id]
        if (job != null) job.cancel() else {
          cancelledBeforeStart.add(id)
          while (cancelledBeforeStart.size > 100) cancelledBeforeStart.remove(cancelledBeforeStart.first())
        }
      }
    }
    OnActivityEntersForeground { synchronized(lock) { foreground = true } }
    OnActivityEntersBackground { cancelAll() }
    OnDestroy { cancelAll(); scope.cancel() }
  }
  private fun cancelAll() = synchronized(lock) {
    foreground = false
    VideoExport.cancelAll()
    CrLiveCameraView.closeAll()
    jobs.values.forEach { it.cancel() }
  }
}
