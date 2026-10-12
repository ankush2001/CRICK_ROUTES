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
      """{"available":true,"platform":"android","measurements":["POSE","DELIVERY_SEGMENTATION"],"unavailable":["PITCH_LOCATION","BALL_SPEED","SHOT_CLASSIFICATION","CONTACT_ANALYSIS","OUTCOME","LIVE_SPEED"],"live":false,"reason":"On-device ML Kit body pose beta. Ball tracking, speed and live capture analysis are unavailable on Android. Keep the batter largest and fully visible. Long sessions must be split into clips under 22 minutes of real time."}"""
    }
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
    jobs.values.forEach { it.cancel() }
  }
}
