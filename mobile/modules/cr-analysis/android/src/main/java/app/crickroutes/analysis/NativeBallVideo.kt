package app.crickroutes.analysis
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.*

/** Source-equivalent scan → confirmed shrinking track → extension/bounce. Measurements remain shared math. */
internal object NativeBallVideo {
  suspend fun extract(request:JSONObject):JSONObject {
    val factor=request.getDouble("slowMotionFactor")
    require(factor.isFinite()&&factor in 1.0..16.0){"Invalid slow-motion factor."}
    val facts=NativePoseVideo.metadata(request.getString("videoUri"))
    require(facts.duration in 20.0..5400.0 && facts.duration/factor<=20_000.0/15){"Split long sessions into clips under 22 minutes of real time."}
    require(facts.fps*factor in 120.0..960.0){"Ball tracking requires 120–960 real frames per second."}
    val rect=request.getJSONObject("region")
    fun coordinate(key:String):Int {val value=rect.getDouble(key);require(value.isFinite()&&value==floor(value)&&value in 0.0..100_000.0){"Invalid tracking region."};return value.toInt()}
    val region=PixelRect(coordinate("x0"),coordinate("y0"),coordinate("x1"),coordinate("y1"))
    require(region.x1<=facts.width&&region.y1<=facts.height&&region.width>0&&region.height>0&&region.width.toLong()*region.height<=2_500_000){"Invalid or oversized tracking region. Export 1080p SDR video."}
    val target=request.getJSONObject("target");val targetU=target.getDouble("u");val targetV=target.getDouble("v")
    require(targetU.isFinite()&&targetV.isFinite()&&targetU in 0.0..facts.width.toDouble()&&targetV in 0.0..facts.height.toDouble()){ "Invalid calibrated target." }
    val source=CodecBallSource(facts,factor);val scan=BallDeliveryScan()
    source.scan{scan.add(it)}
    val candidates=scan.candidates();require(candidates.size<=1000){"Too many motion candidates. Split this video."}
    val found=mutableListOf<BallTrack>();var windowCount=0
    for(candidate in candidates){
      val windows=mutableListOf<Pair<Double,Double>>()
      if(candidate.trackEnd-candidate.trackStart<=2.5)windows.add(candidate.trackStart to candidate.trackEnd)
      else {var start=candidate.trackStart;while(start<candidate.trackEnd-.5){windows.add(start to min(start+2,candidate.trackEnd));start+=1.5}}
      for((start,end) in windows){
        currentCoroutineContext().ensureActive();require(++windowCount<=2000){"Too many delivery windows. Split this video."}
        val ring=ArrayDeque<BallFrame>();val times=mutableListOf<Double>();val detections=mutableListOf<List<BallDetection>>()
        source.frames(start,end-start,region){frame ->
          require(times.size<2400){"Too many frames in a delivery window."}
          ring.addLast(frame);if(ring.size>7)ring.removeFirst()
          times.add(frame.time);detections.add(emptyList())
          if(ring.size==7){val detected=BallDetector.detect(ring.first(),ring.elementAt(3),ring.last())
            require(detected.size<=1000){"The scene is too busy to track a ball reliably."};detections[detections.lastIndex-3]=detected
          };true
        }
        currentCoroutineContext().ensureActive()
        val clutter=detections.sumOf{it.size}.toDouble()/max(1,detections.size)
        if(clutter>8)continue
        val track=BallTracker.ball(detections,times)?:continue
        if(!BallTracker.confirm(track,clutter,targetU,targetV))continue
        if(found.any{abs(it.points.first().time-track.first().time)<.5})continue
        val bounceIndex=BallExtender.bounceIndex(track)
        val ball=if(bounceIndex!=null)BallTrack(track.take(bounceIndex+1),0,track[bounceIndex],null)else{
          val extender=BallExtender(track);val realFPS=facts.fps*factor
          source.frames(track.last().time-4/realFPS,.35,region){extender.feed(it)}
          extender.result()
        }
        found.add(ball)
      }
    }
    currentCoroutineContext().ensureActive()
    return JSONObject().put("timeBase","realSeconds").put("width",facts.width).put("height",facts.height)
      .put("videoFPS",facts.fps).put("durationSeconds",facts.duration).put("candidatesChecked",candidates.size)
      .put("tracks",JSONArray(found.sortedBy{it.points.first().time}.map{track ->
        JSONObject().put("points",JSONArray(track.points.map{point(it)})).put("extendedCount",track.extendedCount)
          .put("bounce",track.bounce?.let{point(it)}?:JSONObject.NULL).put("noBounce",track.noBounce?:JSONObject.NULL)
      }))
  }
  private fun point(p:BallPoint)=JSONObject().put("time",p.time).put("u",p.u).put("v",p.v)
    .put("diameter",p.diameter?:JSONObject.NULL).put("contrast",p.contrast)
}
