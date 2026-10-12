package app.crickroutes.analysis
import kotlin.math.*

internal data class ScanFrame(val time:Double,val width:Int,val height:Int,val luma:ByteArray)
internal data class BallCandidate(val start:Double,val end:Double,val trackStart:Double,val trackEnd:Double)
/** Exact source motion bands and camera-shift gates; scan times are real seconds. */
internal class BallDeliveryScan {
  internal data class Sample(val time:Double,val shift:Double,val bands:DoubleArray)
  private var previous:DoubleArray?=null;private var width=0;private var height=0
  private val samples=mutableListOf<Sample>()
  fun add(frame:ScanFrame){
    require(frame.width>0&&frame.height>0&&frame.luma.size==frame.width*frame.height)
    val f=blur5(frame.luma,frame.width,frame.height);val prev=previous
    val same=width==frame.width&&height==frame.height
    previous=f;width=frame.width;height=frame.height
    if(prev==null||!same)return
    require(samples.size<250_000){"Too many motion-scan samples; split this video."}
    val counts=IntArray(16);val totals=IntArray(16)
    for(y in 0 until height){var b=0;while(b<15&&y>=(height*(b+1)/16.0).toInt())b++
      for(x in 0 until width)if(abs(f[y*width+x]-prev[y*width+x])>30)counts[b]++
      totals[b]+=width
    }
    samples.add(Sample(frame.time,globalShift(prev,f,width,height),DoubleArray(16){if(totals[it]>0)counts[it].toDouble()/totals[it]else 0.0}))
  }
  fun candidates():List<BallCandidate> = find(samples)
  fun dropSamples(before:Double){while(samples.isNotEmpty()&&samples.first().time<before)samples.removeAt(0)}
  fun liveHit(time:Double):Boolean {
    val recent=samples.filter{it.time>time-.5-1e-9&&it.time<=time+1e-9};if(recent.isEmpty())return false
    fun maximum(from:Int,to:Int)=recent.maxOf{it.bands.sliceArray(from until to).average()}
    return maximum(12,16)>=.035&&maximum(0,6)<.05&&maximum(6,12)<.08&&(ballMedian(recent.map{it.shift})?:0.0)<2
  }
  companion object {
    fun find(samples:List<Sample>):List<BallCandidate>{
      if(samples.isEmpty())return emptyList()
      val hits=mutableListOf<Double>();var a=samples.first().time;val last=samples.last().time;var cursor=0
      while(a<last){while(cursor<samples.size&&samples[cursor].time<a)cursor++
        var end=cursor;while(end<samples.size&&samples[end].time<a+.5)end++
        val window=samples.subList(cursor,end)
        if(window.isNotEmpty()){
          fun maximum(from:Int,to:Int)=window.maxOf{it.bands.sliceArray(from until to).average()}
          if(maximum(12,16)>=.035&&maximum(0,6)<.05&&maximum(6,12)<.08&&(ballMedian(window.map{it.shift})?:0.0)<2)hits.add(a)
        }
        a+=.5
      }
      val out=mutableListOf<BallCandidate>()
      for(hit in hits){val prev=out.lastOrNull()
        if(prev!=null&&hit-prev.end<=3)out[out.lastIndex]=prev.copy(end=hit+.5,trackEnd=hit+2)
        else out.add(BallCandidate(hit,hit+.5,hit,hit+2))
      }
      return out
    }
    private fun reflect(index:Int,n:Int):Int{if(n<=1)return 0;var i=index;while(i<0||i>=n)i=if(i<0)-i else 2*n-2-i;return i}
    private fun blur5(img:ByteArray,w:Int,h:Int):DoubleArray{
      val xs=IntArray(w+4){reflect(it-2,w)};val ys=IntArray(h+4){reflect(it-2,h)};val tmp=DoubleArray(w*h);val out=DoubleArray(w*h)
      fun v(i:Int)=(img[i].toInt() and 255).toDouble()
      for(y in 0 until h){val row=y*w;for(x in 0 until w)tmp[row+x]=(v(row+xs[x])+v(row+xs[x+4])+4*(v(row+xs[x+1])+v(row+xs[x+3]))+6*v(row+xs[x+2]))/16}
      for(y in 0 until h)for(x in 0 until w)out[y*w+x]=(tmp[ys[y]*w+x]+tmp[ys[y+4]*w+x]+4*(tmp[ys[y+1]*w+x]+tmp[ys[y+3]*w+x])+6*tmp[ys[y+2]*w+x])/16
      return out
    }
    private fun globalShift(a:DoubleArray,b:DoubleArray,w:Int,h:Int):Double{
      if(w<=12||h<=12)return 0.0
      fun stats(img:DoubleArray):Pair<Double,Double>{var s=0.0;var s2=0.0;var n=0.0
        for(y in 3 until h-3 step 3)for(x in 3 until w-3 step 3){val v=img[y*w+x];s+=v;s2+=v*v;n++}
        val m=s/n;return m to max(sqrt(max(0.0,s2/n-m*m)),1e-6)
      }
      val(ma,sa)=stats(a);val(mb,sb)=stats(b);var bx=0;var by=0;var best=Double.POSITIVE_INFINITY
      for(dy in -3..3)for(dx in -3..3){var cost=0.0
        for(y in 3 until h-3 step 3)for(x in 3 until w-3 step 3)cost+=abs((a[y*w+x]-ma)/sa-(b[(y+dy)*w+x+dx]-mb)/sb)
        if(cost<best-1e-9||(abs(cost-best)<=1e-9&&dx*dx+dy*dy<bx*bx+by*by)){best=cost;bx=dx;by=dy}
      }
      return sqrt((bx*bx+by*by).toDouble())
    }
  }
}
