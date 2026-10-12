package app.crickroutes.analysis
import kotlin.math.*

/** Pixel transforms are pure so rotation, YUV range and color math can be verified on the JVM. */
internal object BallPixels {
  fun stored(x:Int,y:Int,width:Int,height:Int,rotation:Int):Pair<Int,Int> {
    val packed=storedPacked(x,y,width,height,rotation);return (packed shr 32).toInt() to packed.toInt()
  }
  fun storedPacked(x:Int,y:Int,width:Int,height:Int,rotation:Int):Long {
    val sx:Int;val sy:Int
    when(rotation){0->{sx=x;sy=y};90->{sx=y;sy=height-1-x};180->{sx=width-1-x;sy=height-1-y};270->{sx=width-1-y;sy=x}
      else->throw IllegalArgumentException("Unsupported video rotation.")}
    return (sx.toLong() shl 32) or (sy.toLong() and 0xffffffffL)
  }
  fun rgb(y:Int,u:Int,v:Int,fullRange:Boolean,bt709:Boolean):Int {
    val yy=if(fullRange)y.toDouble()else (y-16)*255.0/219
    val cb=(u-128)*(if(fullRange)1.0 else 255.0/224);val cr=(v-128)*(if(fullRange)1.0 else 255.0/224)
    val r=yy+(if(bt709)1.5748 else 1.402)*cr
    val g=yy-(if(bt709).187324 else .344136)*cb-(if(bt709).468124 else .714136)*cr
    val b=yy+(if(bt709)1.8556 else 1.772)*cb
    fun channel(value:Double)=swiftRound(value).toInt().coerceIn(0,255)
    return (channel(r) shl 16) or (channel(g) shl 8) or channel(b)
  }
}
