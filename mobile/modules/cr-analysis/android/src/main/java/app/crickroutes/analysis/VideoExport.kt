package app.crickroutes.analysis

import android.content.Context
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import kotlinx.coroutines.CancellableContinuation
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToLong

/** Actual composition/transcode, never a keyframe-only cut mislabeled as an exact trim. */
@UnstableApi
internal object VideoExport {
  private val main = Handler(Looper.getMainLooper())
  private data class Active(val transformer: Transformer, val continuation: CancellableContinuation<Unit>, val output: File)
  private val active = mutableMapOf<String, Active>() // Main looper only.
  private val cancelled = linkedSetOf<String>()
  fun cancel(id: String) { main.post { val job=active.remove(id);if(job!=null){job.transformer.cancel();job.continuation.cancel();job.output.delete()}else{cancelled.add(id);while(cancelled.size>100)cancelled.remove(cancelled.first())} } }
  fun cancelAll() { main.post { active.values.toList().forEach { it.transformer.cancel();it.continuation.cancel();it.output.delete() };active.clear() } }
  suspend fun export(context:Context,id:String,uri:String,json:String):String = withTimeout(30*60_000L) {
    require(id.isNotBlank()&&id.length<=256){"Invalid export identifier."}
    val inputUri=Uri.parse(uri)
    require(inputUri.scheme=="file"){"Export requires a local video."}
    val input=File(requireNotNull(inputUri.path)).canonicalFile
    require(input.isFile&&input.canRead()){ "The source video cannot be read." }
    val (duration,hasAudio)=withContext(Dispatchers.IO){metadata(input)}
    val windows=JSONArray(json)
    require(windows.length() in 1..1000){"Choose between 1 and 1,000 delivery windows."}
    var previous=0.0;var kept=0.0
    val items=(0 until windows.length()).map { i ->
      val cut=windows.getJSONObject(i);val start=cut.getDouble("start");val end=cut.getDouble("end")
      require(start.isFinite()&&end.isFinite()&&start>=previous&&end>start&&end<=duration+0.02){"Delivery windows must be ordered, non-overlapping and inside the video."}
      previous=end;kept+=end-start
      val media=MediaItem.Builder().setUri(Uri.fromFile(input)).setClippingConfiguration(MediaItem.ClippingConfiguration.Builder().setStartPositionMs((start*1000).roundToLong()).setEndPositionMs((minOf(duration,end)*1000).roundToLong()).build()).build()
      EditedMediaItem.Builder(media).build()
    }
    val sequence=if(hasAudio)EditedMediaItemSequence.withAudioAndVideoFrom(items) else EditedMediaItemSequence.withVideoFrom(items)
    val composition=Composition.Builder(sequence).build()
    val output=File(context.cacheDir,"cr-deliveries-${UUID.randomUUID()}.mp4")
    try {
      withContext(Dispatchers.Main.immediate) {
        if(cancelled.remove(id))throw kotlinx.coroutines.CancellationException("Export cancelled.")
        check(!active.containsKey(id)){"This export is already running."}
        suspendCancellableCoroutine<Unit> { continuation ->
          val transformer=Transformer.Builder(context.applicationContext).setVideoMimeType(MimeTypes.VIDEO_H264).setAudioMimeType(MimeTypes.AUDIO_AAC).addListener(object:Transformer.Listener {
            override fun onCompleted(composition:Composition,result:ExportResult){active.remove(id);if(continuation.isActive)continuation.resume(Unit)}
            override fun onError(composition:Composition,result:ExportResult,exception:ExportException){active.remove(id);if(continuation.isActive)continuation.resumeWithException(exception)}
          }).build()
          active[id]=Active(transformer,continuation,output)
          continuation.invokeOnCancellation { main.post { active.remove(id);transformer.cancel();output.delete() } }
          try { transformer.start(composition,output.absolutePath) }catch(e:Exception){active.remove(id);if(continuation.isActive)continuation.resumeWithException(e)}
        }
      }
      withContext(Dispatchers.IO){
        require(output.isFile&&output.length()>0){"The exported video is empty."}
        val (actual,_)=metadata(output)
        require(abs(actual-kept)<max(0.15,windows.length()*0.04)){"The exported duration does not match the delivery windows."}
        JSONObject().put("uri",Uri.fromFile(output).toString()).put("durationSeconds",actual).put("fileSizeBytes",output.length()).toString()
      }
    }catch(e:Throwable){output.delete();throw e}
  }
  private fun metadata(file:File):Pair<Double,Boolean>{val reader=MediaMetadataRetriever();try{reader.setDataSource(file.absolutePath);val duration=(reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toDoubleOrNull()?:0.0)/1000;require(duration.isFinite()&&duration>0){"Video duration is unavailable."};require(reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_VIDEO)=="yes"){"The file has no video track."};return Pair(duration,reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO)=="yes")}finally{reader.release()}}
}
