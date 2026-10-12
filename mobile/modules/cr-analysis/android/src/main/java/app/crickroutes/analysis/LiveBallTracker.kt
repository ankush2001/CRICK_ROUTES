package app.crickroutes.analysis
import kotlin.math.*

/** Bounded streaming counterpart of LiveDeliveryDetector.swift; real observations only. */
internal class LiveBallTracker(private val fps:Double,private val targetU:Double,private val targetV:Double,
  private val onBall:(BallTrack,Double)->Unit,private val onSkipped:(String)->Unit) {
  private var scan=BallDeliveryScan();private var phase=0 // 0 idle, 1 armed, 2 cooldown, 3 ignoring
  private var windowStart=0.0;private var lastHit=0.0;private var until=0.0;private var lastTime=0.0
  private val ring=ArrayDeque<BallFrame>();private val times=mutableListOf<Double>();private val detections=mutableListOf<List<BallDetection>>()
  private var sinceCheck=0;private var extender:BallExtender?=null;private var extensionEnd=0.0
  var enabled=true
    set(value){field=value;if(!value){clear();phase=0}}
  val wantsFrames get()=enabled&&phase==1
  fun addScan(frame:ScanFrame){
    scan.add(frame);scan.dropSamples(frame.time-3)
    if(!enabled)return
    val hit=scan.liveHit(frame.time)
    when(phase){
      0->if(hit){clear();phase=1;windowStart=frame.time;lastHit=frame.time}
      1->{if(hit)lastHit=frame.time;if(extender==null&&(frame.time>lastHit+1.5||frame.time-windowStart>8)){clear();phase=0}}
      2->if(frame.time>=until)phase=0
      3->if(hit)lastHit=frame.time else if(frame.time>lastHit+1.5)phase=0
    }
  }
  fun dropped(time:Double){if(phase==1){clear();phase=3;lastHit=time;onSkipped("Live analysis fell behind. This delivery will be analyzed after recording.")}}
  fun addFrame(frame:BallFrame){
    if(!wantsFrames)return
    if(lastTime>0&&frame.time-lastTime>2.5/fps){dropped(frame.time);return};lastTime=frame.time
    ring.addLast(frame);if(ring.size>48)ring.removeFirst()
    val current=extender
    if(current!=null){if(frame.time>=extensionEnd-1e-6||!current.feed(frame))finish(current.result());return}
    times.add(frame.time);detections.add(emptyList())
    if(ring.size>=7){val recent=ring.takeLast(7);val ds=BallDetector.detect(recent[0],recent[3],recent[6])
      if(ds.size>1000){dropped(frame.time);return};detections[detections.lastIndex-3]=ds}
    if(++sinceCheck>=12){sinceCheck=0;check()}
    if(extender==null){val excess=times.size-(2.5*fps).toInt();if(excess>60){times.subList(0,excess).clear();detections.subList(0,excess).clear()}}
  }
  private fun check(){
    val count=detections.size-3;if(count<=15)return
    val ds=detections.take(count);val ts=times.take(count);val clutter=ds.sumOf{it.size}.toDouble()/count
    if(clutter>8)return
    val track=BallTracker.ball(ds,ts)?:return
    if(!BallTracker.confirm(track,clutter,targetU,targetV)||count-1-ts.lastIndexOf(track.last().time)<=4)return
    val bounce=BallExtender.bounceIndex(track)
    if(bounce!=null){finish(BallTrack(track.take(bounce+1),0,track[bounce],null));return}
    val start=track.last().time-4/fps;extensionEnd=start+.35
    val ext=BallExtender(track);extender=ext
    for(frame in ring.filter{it.time>=start-1e-6}){if(frame.time>=extensionEnd-1e-6||!ext.feed(frame)){finish(ext.result());return}}
  }
  private fun finish(track:BallTrack){val published=lastTime;clear();phase=2;until=track.points.first().time+2;onBall(track,published)}
  private fun clear(){ring.clear();times.clear();detections.clear();sinceCheck=0;extender=null;lastTime=0.0}
}
