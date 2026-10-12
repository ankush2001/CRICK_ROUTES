package app.crickroutes.analysis
import org.junit.Assert.*
import org.junit.Test
class BallDeliveryScanTest {
  @Test fun renderedMotionMatchesActualSwiftCandidateWindow(){
    val scan=BallDeliveryScan()
    for(n in 0 until 90){val time=n*8/120.0;val luma=ByteArray(270*480){90}
      if(time>2.3&&time<2.9)for(y in 390 until 450)for(x in 90 until 180)luma[y*270+x]=(if(n%2==0)200 else 40).toByte()
      scan.add(ScanFrame(time,270,480,luma))
    }
    val c=scan.candidates().single()
    assertArrayEquals(doubleArrayOf(2.0666666666666664,2.5666666666666664,2.0666666666666664,4.066666666666666),doubleArrayOf(c.start,c.end,c.trackStart,c.trackEnd),1e-12)
  }
  @Test fun noMotionOrMovingCameraProducesNoCandidates(){
    assertTrue(BallDeliveryScan.find(List(20){BallDeliveryScan.Sample(it*.1,0.0,DoubleArray(16))}).isEmpty())
    assertTrue(BallDeliveryScan.find(List(20){BallDeliveryScan.Sample(it*.1,3.0,DoubleArray(16){j->if(j>=12).1 else 0.0})}).isEmpty())
  }
}
