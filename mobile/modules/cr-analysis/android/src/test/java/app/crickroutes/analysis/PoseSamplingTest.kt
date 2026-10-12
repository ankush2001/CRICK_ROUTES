package app.crickroutes.analysis
import org.junit.Assert.*
import org.junit.Test
class PoseSamplingTest {
  @Test fun samplesActualPresentationTimesIncludingVariableRateAndReorderedFrames() {
    assertArrayEquals(longArrayOf(0, 70_000, 145_000, 240_000), PoseSampling.select(longArrayOf(0,40_000,20_000,70_000,100_000,145_000,240_000), 15.0, 20))
  }
  @Test fun slowMotionSamplesByRealTimeWithoutInventingFrameTimestamps() {
    assertArrayEquals(longArrayOf(0,600_000,1_200_000), PoseSampling.select(longArrayOf(0,100_000,300_000,600_000,900_000,1_200_000),15.0/8,20))
  }
  @Test fun rejectsOversizedOutputAndInvalidRates() {
    assertThrows(IllegalArgumentException::class.java) { PoseSampling.select(longArrayOf(0,100_000,200_000),15.0,2) }
    assertThrows(IllegalArgumentException::class.java) { PoseSampling.select(longArrayOf(0),Double.NaN,20) }
  }
  @Test fun uprightDimensionsRotateOnceAndInvalidAnglesAreRejected() {
    assertEquals(Pair(1080,1920), PoseSampling.uprightSize(1920,1080,90))
    assertEquals(Pair(1920,1080), PoseSampling.uprightSize(1920,1080,180))
    assertThrows(IllegalArgumentException::class.java) { PoseSampling.uprightSize(1920,1080,20) }
  }
}
