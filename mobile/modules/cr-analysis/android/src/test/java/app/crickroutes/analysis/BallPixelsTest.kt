package app.crickroutes.analysis
import org.junit.Assert.*
import org.junit.Test
class BallPixelsTest {
  @Test fun rotationsMatchStoredPixelMappingAndKeepAllCorners(){
    assertEquals(0 to 2,BallPixels.stored(0,0,4,3,90))
    assertEquals(3 to 0,BallPixels.stored(2,3,4,3,90))
    assertEquals(3 to 0,BallPixels.stored(0,0,4,3,270))
    assertEquals(0 to 2,BallPixels.stored(2,3,4,3,270))
    assertEquals(3 to 2,BallPixels.stored(0,0,4,3,180))
  }
  @Test fun videoAndFullRangeWhiteBlackAndRedDecodeCorrectly(){
    assertEquals(0,BallPixels.rgb(16,128,128,false,true))
    assertEquals(0xffffff,BallPixels.rgb(235,128,128,false,true))
    assertEquals(0x808080,BallPixels.rgb(128,128,128,true,false))
    val red=BallPixels.rgb(81,90,240,false,false)
    assertTrue((red shr 16 and 255)>=253);assertTrue((red shr 8 and 255)<=1);assertTrue((red and 255)<=1)
  }
}
