package app.crickroutes.analysis
import org.junit.Assert.*
import org.junit.Test
class LiveTrackingTest {
  @Test fun stationaryPhoneAndGyroNoiseCannotInvalidateCalibration(){
    val guard=LiveMotionGuard();val gravity=doubleArrayOf(0.0,9.81,0.0);guard.reset(gravity)
    for(i in 0..1000)assertFalse(guard.add(gravity,doubleArrayOf(0.0,.01,0.0),i/30.0))
  }
  @Test fun sustainedTiltOrTurnInvalidatesAndResetRestores(){
    val guard=LiveMotionGuard();guard.reset(doubleArrayOf(0.0,1.0,0.0));var moved=false
    for(i in 0..60)moved=guard.add(doubleArrayOf(.02,1.0,0.0),DoubleArray(3),i/30.0)
    assertTrue(moved);guard.reset(doubleArrayOf(.02,1.0,0.0))
    assertFalse(guard.add(doubleArrayOf(.02,1.0,0.0),DoubleArray(3),3.0))
    for(i in 0..60)moved=guard.add(doubleArrayOf(.02,1.0,0.0),doubleArrayOf(0.0,.1,0.0),3+i/30.0)
    assertTrue(moved)
  }
  @Test fun interruptedLiveFrameSequenceSkipsRatherThanMeasuringAcrossGap(){
    var measured=0;var skipped=0
    val tracker=LiveBallTracker(120.0,100.0,100.0,{_,_->measured++},{skipped++})
    for(n in 0..5){val pixels=ByteArray(270*480){90};if(n%2==1)for(y in 390 until 450)for(x in 90 until 180)pixels[y*270+x]=200.toByte()
      tracker.addScan(ScanFrame(n/15.0,270,480,pixels))
    }
    assertTrue(tracker.wantsFrames)
    val region=PixelRect(0,0,160,120)
    tracker.addFrame(BallFrame(.4,region,ByteArray(160*120),ByteArray(160*120)))
    tracker.addFrame(BallFrame(.5,region,ByteArray(160*120),ByteArray(160*120)))
    assertFalse(tracker.wantsFrames);assertEquals(0,measured);assertEquals(1,skipped)
    tracker.enabled=false;assertFalse(tracker.wantsFrames)
  }
}
