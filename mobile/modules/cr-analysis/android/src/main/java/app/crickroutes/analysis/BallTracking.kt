package app.crickroutes.analysis

import kotlin.math.*

/** Upright pixel coordinates and actual presentation seconds, matching CREngines/BallTypes.swift. */
internal data class PixelRect(val x0:Int,val y0:Int,val x1:Int,val y1:Int) {
  val width get()=x1-x0;val height get()=y1-y0
}
internal data class BallFrame(val time:Double,val region:PixelRect,val value:ByteArray,val spread:ByteArray) {
  init {require(region.width>0 && region.height>0 && value.size==region.width*region.height && spread.size==value.size)}
}
internal data class BallDetection(val u:Double,val v:Double,val area:Int,val diameter:Double,val contrast:Double)
internal data class BallPoint(val time:Double,val u:Double,val v:Double,val diameter:Double?,val contrast:Double)
internal data class BallTrack(val points:List<BallPoint>,val extendedCount:Int,val bounce:BallPoint?,val noBounce:String?)
internal fun ballMedian(values:List<Double>):Double? {
  if(values.isEmpty())return null
  val s=values.sorted();val m=s.size/2
  return if(s.size%2==1)s[m] else (s[m-1]+s[m])/2
}
internal fun swiftRound(value:Double)=if(value>=0)floor(value+.5)else ceil(value-.5)

/** Source-equivalent classical white-ball detector. No trained model or synthetic observations. */
internal object BallDetector {
  fun detect(prev:BallFrame,cur:BallFrame,next:BallFrame):List<BallDetection> {
    val w=cur.region.width;val h=cur.region.height;val n=w*h
    require(prev.region==cur.region && next.region==cur.region)
    val d=IntArray(n);val mask=ByteArray(n)
    for(i in 0 until n){val v=cur.value[i].toInt() and 255
      d[i]=v-max(prev.value[i].toInt() and 255,next.value[i].toInt() and 255)
      if(d[i]>30 && v>120 && (cur.spread[i].toInt() and 255)<90)mask[i]=1
    }
    val eroded=ByteArray(n);val opened=ByteArray(n)
    // Preserve OpenCV's even-kernel anchor and compensate centroid by -1 (Swift source behavior).
    for(y in 0 until h)for(x in 0 until w){val i=y*w+x
      if(mask[i].toInt()!=0 && (x==0||mask[i-1].toInt()!=0) && (y==0||mask[i-w].toInt()!=0) && (x==0||y==0||mask[i-w-1].toInt()!=0))eroded[i]=1
    }
    for(y in 0 until h)for(x in 0 until w){val i=y*w+x
      if(eroded[i].toInt()!=0){opened[i]=1;if(x+1<w)opened[i+1]=1;if(y+1<h){opened[i+w]=1;if(x+1<w)opened[i+w+1]=1}}
    }
    val seen=BooleanArray(n);val stack=IntArray(n);val out=mutableListOf<BallDetection>()
    for(start in 0 until n){if(opened[start].toInt()==0||seen[start])continue
      var count=1;stack[0]=start;seen[start]=true
      var area=0;var minX=w;var maxX=0;var minY=h;var maxY=0;var sumX=0.0;var sumY=0.0;var sumD=0.0
      while(count>0){val p=stack[--count];val x=p%w;val y=p/w;area++
        minX=min(minX,x);maxX=max(maxX,x);minY=min(minY,y);maxY=max(maxY,y)
        sumX+=x;sumY+=y;sumD+=d[p]
        for(dy in -1..1){val yy=y+dy;if(yy !in 0 until h)continue
          for(dx in -1..1){val xx=x+dx;if(xx !in 0 until w)continue;val q=yy*w+xx
            if(opened[q].toInt()!=0&&!seen[q]){seen[q]=true;stack[count++]=q}
          }
        }
      }
      if(area !in 4..1500)continue
      val bw=maxX-minX+1;val bh=maxY-minY+1
      if(max(bw,bh)>4*max(1,min(bw,bh)) || area.toDouble()/(bw*bh)<.35)continue
      val contrast=sumD/area;if(contrast<40)continue
      val diameter=minorDiameter(d,w,max(0,minX-3),max(0,minY-3),min(w,maxX+4),min(h,maxY+4))
      out.add(BallDetection(sumX/area-1+cur.region.x0,sumY/area-1+cur.region.y0,area,swiftRound(diameter*100)/100,swiftRound(contrast*10)/10))
    }
    return out
  }
  private fun minorDiameter(d:IntArray,w:Int,x0:Int,y0:Int,x1:Int,y1:Int):Double {
    var peak=0
    for(y in y0 until y1)for(x in x0 until x1)peak=max(peak,d[y*w+x])
    val xs=mutableListOf<Double>();val ys=mutableListOf<Double>();val half=peak*.5
    for(y in y0 until y1)for(x in x0 until x1)if(max(d[y*w+x],0)>=half){xs.add((x-x0).toDouble());ys.add((y-y0).toDouble())}
    if(xs.size<3)return max(1,xs.size).toDouble()
    val n=xs.size.toDouble();val mx=xs.sum()/n;val my=ys.sum()/n
    var sxx=0.0;var syy=0.0;var sxy=0.0
    for(i in xs.indices){val x=xs[i]-mx;val y=ys[i]-my;sxx+=x*x;syy+=y*y;sxy+=x*y}
    sxx=sxx/(n-1)+1.0/12;syy=syy/(n-1)+1.0/12;sxy/=n-1
    val tr=sxx+syy;val det=sxx*syy-sxy*sxy;val lmin=tr/2-sqrt(max(0.0,tr*tr/4-det))
    return 4*sqrt(max(lmin,1e-3))
  }
}
internal object BallTracker {
  private data class Ref(val frame:Int,val index:Int)
  fun ball(detections:List<List<BallDetection>>,times:List<Double>):List<BallPoint>? {
    require(detections.size==times.size && detections.all{it.size<1_048_576})
    val used=HashSet<Long>();var best:List<Ref>?=null;var bestScore=0.0
    fun key(r:Ref)=(r.frame.toLong() shl 20) or r.index.toLong()
    fun det(r:Ref)=detections[r.frame][r.index]
    for(i0 in detections.indices)for(j0 in detections[i0].indices){if(used.contains(key(Ref(i0,j0))))continue
      val track=mutableListOf(Ref(i0,j0));var gap=0;var i=i0
      while(i+1<detections.size&&gap<=3){i++;val a=track.last();val da=det(a)
        var pu=da.u;var pv=da.v;var gate=40.0
        if(track.size>=2){val b=track[track.size-2];val db=det(b);val span=(a.frame-b.frame).toDouble()
          val vu=(da.u-db.u)/span;val vv=(da.v-db.v)/span;val dt=(i-a.frame).toDouble()
          pu+=vu*dt;pv+=vv*dt;gate=5+.5*hypot(vu,vv)*dt
        }
        var chosen:Int?=null;var distance=gate
        for(j in detections[i].indices){val d=detections[i][j];val dist=hypot(d.u-pu,d.v-pv)
          if(dist<distance&&!used.contains(key(Ref(i,j)))){chosen=j;distance=dist}
        }
        if(chosen==null){gap++;continue};gap=0;track.add(Ref(i,chosen))
      }
      if(track.size<15)continue
      val first=det(track.first());val last=det(track.last())
      if(hypot(last.u-first.u,last.v-first.v)<=60)continue
      for(ref in track)used.add(key(ref))
      val ds=track.map{det(it).diameter};val third=ds.size/3
      val near=ballMedian(ds.take(third))!!;val far=ballMedian(ds.takeLast(third))!!
      val shrink=near/max(far,.5);if(shrink<=1.3)continue
      val score=ds.size*min(shrink,3.0)*(if(near>=9)1.0 else .2)
      if(score>bestScore){best=track;bestScore=score}
    }
    return best?.map{r->val d=det(r);BallPoint(times[r.frame],d.u,d.v,d.diameter,d.contrast)}
  }
  fun confirm(track:List<BallPoint>,clutter:Double,targetU:Double,targetV:Double):Boolean {
    if(clutter>8 || track.size<15 || (ballMedian(track.mapNotNull{it.diameter}.take(8))?:0.0)<9)return false
    val a=track.first();val b=track.last();val mu=b.u-a.u;val mv=b.v-a.v;val au=targetU-a.u;val av=targetV-a.v
    val nm=hypot(mu,mv);val na=hypot(au,av)
    return nm>0 && na>0 && (mu*au+mv*av)/(nm*na)>=cos(30*PI/180)
  }
}

/** Weak three-frame search after the strong track, ported from BallExtender.swift. */
internal class BallExtender(private val track:List<BallPoint>) {
  private val times=track.map{it.time}.toMutableList();private val us=track.map{it.u}.toMutableList();private val vs=track.map{it.v}.toMutableList()
  private var fitU=doubleArrayOf();private var fitV=doubleArrayOf();private var origin=0.0
  private val added=mutableListOf<BallPoint>();private val after=mutableListOf<BallPoint>();private val ring=ArrayDeque<BallFrame>()
  private var misses=0;private var leftFrame=false;private var finished=false
  init {require(track.isNotEmpty());refit()}
  private fun refit(){
    val k=min(20,times.size);val ts=times.takeLast(k);origin=ts.last()
    val degree=if(k>=6)2 else if(k>=2)1 else 0
    fitU=fit(ts.map{it-origin},us.takeLast(k),degree)?:doubleArrayOf(us.last())
    fitV=fit(ts.map{it-origin},vs.takeLast(k),degree)?:doubleArrayOf(vs.last())
  }
  fun feed(frame:BallFrame):Boolean {
    if(finished)return false
    ring.addLast(frame);if(ring.size>7)ring.removeFirst()
    if(ring.size==7)process(ring.first(),ring.elementAt(3),ring.last())
    return !finished
  }
  private fun process(prev:BallFrame,cur:BallFrame,next:BallFrame){
    val time=cur.time;if(time<=track.last().time+1e-6)return
    val pu=eval(fitU,time-origin);val pv=eval(fitV,time-origin);val reg=cur.region;val w=reg.width;val h=reg.height
    val r=9.0+2*misses;val cu=pu-reg.x0;val cv=pv-reg.y0
    val ya=max(0.0,cv-r).toInt();val yb=min(h.toDouble(),cv+r+1).toInt();val xa=max(0.0,cu-r).toInt();val xb=min(w.toDouble(),cu+r+1).toInt()
    if(yb-ya<3||xb-xa<3){leftFrame=true;finished=true;return}
    val bx0=max(0,xa-2);val bx1=min(w,xb+2);val by0=max(0,ya-2);val by1=min(h,yb+2)
    val blurred=blurredDifference(prev,cur,next,bx0,by0,bx1,by1);val bw=bx1-bx0
    fun bd(x:Int,y:Int)=blurred[(y-by0)*bw+x-bx0]
    var peak=Double.NEGATIVE_INFINITY;var px=xa;var py=ya
    for(y in ya until yb)for(x in xa until xb)if(bd(x,y)>peak){peak=bd(x,y);px=x;py=y}
    if(peak<10){misses++;if(misses>8)finished=true;return}
    var sw=0.0;var su=0.0;var sv=0.0
    for(y in max(by0,py-2) until min(by1,py+3))for(x in max(bx0,px-2) until min(bx1,px+3)){
      val weight=max(0.0,bd(x,y)-peak/2);sw+=weight;su+=weight*x;sv+=weight*y
    }
    val u=(if(sw>0)su/sw else px.toDouble())+reg.x0;val v=(if(sw>0)sv/sw else py.toDouble())+reg.y0
    val point=BallPoint(time,u,v,null,swiftRound(peak*10)/10);val gate=(if(added.size<4)7 else 4)+.5*misses
    if(hypot(u-pu,v-pv)<=gate){after.clear();added.add(point);times.add(time);us.add(u);vs.add(v);misses=0;refit()}
    else {after.add(point);misses++;if(after.size>=6||misses>8)finished=true}
  }
  fun result():BallTrack {
    var bounce:BallPoint?=null
    if(added.isNotEmpty()&&after.size>=3){val low=added.takeLast(6).maxBy{it.v};val rising=after.filter{it.time>low.time}.take(3)
      if(rising.size==3&&rising.all{it.v<low.v-.5}&&rising.last().v<rising.first().v)bounce=low
    }
    if(bounce==null){val all=track+added;val i=bounceIndex(all);if(i!=null)bounce=all[i]}
    val last=added.lastOrNull()?:track.last();val reg=ring.lastOrNull()?.region
    val edge=reg!=null&&(last.u-reg.x0<9||reg.x1-last.u<9||last.v-reg.y0<9||reg.y1-last.v<9)
    val points=track+added.filter{bounce==null||it.time<=bounce.time}
    return BallTrack(points,points.size-track.size,bounce,if(bounce==null)if(leftFrame||edge)"outOfFrame" else "notSeen" else null)
  }
  companion object {
    fun bounceIndex(track:List<BallPoint>):Int? {
      if(track.size<=5)return null
      val i=track.indices.maxBy{track[it].v}
      if(i+3>=track.size||track[i].v-track.first().v<20)return null
      val rising=track.subList(i+1,i+4)
      return if(rising.all{it.v<track[i].v}&&rising.last().v<rising.first().v&&track[i].v-rising.last().v>=1.5)i else null
    }
    private fun reflect(index:Int,n:Int):Int {if(n<=1)return 0;var i=index;while(i<0||i>=n)i=if(i<0)-i else 2*n-2-i;return i}
    private val kernel=DoubleArray(9){exp(-(it-4.0).pow(2)/2)}.let{raw->val sum=raw.sum();raw.map{it/sum}.toDoubleArray()}
    private fun blurredDifference(prev:BallFrame,cur:BallFrame,next:BallFrame,x0:Int,y0:Int,x1:Int,y1:Int):DoubleArray {
      val w=cur.region.width;val h=cur.region.height;val ew=x1-x0+8;val eh=y1-y0+8
      val raw=DoubleArray(ew*eh);val tmp=DoubleArray(raw.size)
      for(yy in 0 until eh){val y=reflect(y0-4+yy,h);for(xx in 0 until ew){val i=y*w+reflect(x0-4+xx,w)
        raw[yy*ew+xx]=((cur.value[i].toInt() and 255)-max(prev.value[i].toInt() and 255,next.value[i].toInt() and 255)).toDouble()
      }}
      for(yy in 0 until eh)for(xx in 4 until ew-4){var s=0.0;for(k in -4..4)s+=kernel[k+4]*raw[yy*ew+xx+k];tmp[yy*ew+xx]=s}
      val ow=x1-x0;val oh=y1-y0;val out=DoubleArray(ow*oh)
      for(yy in 0 until oh)for(xx in 0 until ow){var s=0.0;for(k in -4..4)s+=kernel[k+4]*tmp[(yy+4+k)*ew+xx+4];out[yy*ow+xx]=s}
      return out
    }
    private fun eval(c:DoubleArray,x:Double):Double {var s=0.0;for(i in c.indices.reversed())s=s*x+c[i];return s}
    private fun fit(x:List<Double>,y:List<Double>,degree:Int):DoubleArray? {
      val n=degree+1;if(x.size!=y.size||x.size<n)return null
      val m=DoubleArray(n*n);val rhs=DoubleArray(n)
      for(i in x.indices){val p=DoubleArray(n){1.0};for(j in 1 until n)p[j]=p[j-1]*x[i]
        for(r in 0 until n){rhs[r]+=p[r]*y[i];for(c in 0 until n)m[r*n+c]+=p[r]*p[c]}
      }
      for(col in 0 until n){var pivot=col;var best=abs(m[col*n+col])
        for(r in col+1 until n)if(abs(m[r*n+col])>best){best=abs(m[r*n+col]);pivot=r}
        if(best<=1e-300)return null
        if(pivot!=col){for(c in 0 until n){val temp=m[col*n+c];m[col*n+c]=m[pivot*n+c];m[pivot*n+c]=temp};val t=rhs[col];rhs[col]=rhs[pivot];rhs[pivot]=t}
        val d=m[col*n+col]
        for(r in col+1 until n){val f=m[r*n+col]/d;if(f==0.0)continue;for(c in col until n)m[r*n+c]-=f*m[col*n+c];rhs[r]-=f*rhs[col]}
      }
      val out=DoubleArray(n)
      for(r in n-1 downTo 0){var s=rhs[r];for(c in r+1 until n)s-=m[r*n+c]*out[c];out[r]=s/m[r*n+r]}
      return if(out.all{it.isFinite()})out else null
    }
  }
}
