package app.crickroutes.analysis

import android.graphics.ImageFormat
import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.SystemClock
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import java.io.File
import kotlin.math.*

/** Sequential decoder; each image belongs to BufferInfo.presentationTimeUs, never an estimated frame index. */
internal class CodecBallSource(private val facts:VideoFacts,private val factor:Double) {
  internal suspend fun decode(start:Double,end:Double,every:Int,body:(Double,Image,Int,Boolean,Boolean)->Boolean){
    val extractor=MediaExtractor();var codec:MediaCodec?=null;var started=false
    try {
      extractor.setDataSource(facts.file.path)
      val track=(0 until extractor.trackCount).firstOrNull{extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("video/")==true}
        ?:throw IllegalArgumentException("No video track.")
      extractor.selectTrack(track);val format=extractor.getTrackFormat(track)
      val rotation=if(format.containsKey(MediaFormat.KEY_ROTATION))format.getInteger(MediaFormat.KEY_ROTATION)else 0
      require(rotation in listOf(0,90,180,270)){"Unsupported video rotation."}
      val mime=requireNotNull(format.getString(MediaFormat.KEY_MIME))
      format.setInteger(MediaFormat.KEY_COLOR_FORMAT,MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
      // Byte-buffer decoding returns stored orientation; rotate coordinates explicitly, once.
      format.setInteger(MediaFormat.KEY_ROTATION,0)
      val decoder=MediaCodec.createDecoderByType(mime);codec=decoder
      decoder.configure(format,null,null,0);decoder.start();started=true
      val beginUs=max(0.0,start*factor*1_000_000).toLong();val endUs=(end*factor*1_000_000).toLong()
      if(beginUs>0)extractor.seekTo(beginUs,MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
      var inputDone=false;var outputDone=false;var lastProgress=SystemClock.elapsedRealtime();var frameCount=0;var sourceCount=0
      var lastTime=Long.MIN_VALUE;val info=MediaCodec.BufferInfo()
      var fullRange=false;var bt709=false;var colorReady=false
      while(!outputDone){
        currentCoroutineContext().ensureActive()
        check(SystemClock.elapsedRealtime()-lastProgress<30_000){"Video decoder stopped responding. Try exporting the clip again."}
        if(!inputDone){val index=decoder.dequeueInputBuffer(10_000)
          if(index>=0){val buffer=requireNotNull(decoder.getInputBuffer(index));val time=extractor.sampleTime
            if(time<0||time>endUs+2_000_000){decoder.queueInputBuffer(index,0,0,0,MediaCodec.BUFFER_FLAG_END_OF_STREAM);inputDone=true}
            else {buffer.clear();val size=extractor.readSampleData(buffer,0)
              if(size<0){decoder.queueInputBuffer(index,0,0,0,MediaCodec.BUFFER_FLAG_END_OF_STREAM);inputDone=true}
              else{decoder.queueInputBuffer(index,0,size,time,0);extractor.advance()}
            };lastProgress=SystemClock.elapsedRealtime()
          }
        }
        val index=decoder.dequeueOutputBuffer(info,10_000)
        if(index==MediaCodec.INFO_OUTPUT_FORMAT_CHANGED){
          val output=decoder.outputFormat
          val standard=if(output.containsKey(MediaFormat.KEY_COLOR_STANDARD))output.getInteger(MediaFormat.KEY_COLOR_STANDARD)else 0
          val range=if(output.containsKey(MediaFormat.KEY_COLOR_RANGE))output.getInteger(MediaFormat.KEY_COLOR_RANGE)else 0
          val transfer=if(output.containsKey(MediaFormat.KEY_COLOR_TRANSFER))output.getInteger(MediaFormat.KEY_COLOR_TRANSFER)else 0
          require(transfer!=MediaFormat.COLOR_TRANSFER_ST2084&&transfer!=MediaFormat.COLOR_TRANSFER_HLG){"HDR ball analysis is unavailable. Export an SDR video."}
          require(standard==MediaFormat.COLOR_STANDARD_BT709||standard==MediaFormat.COLOR_STANDARD_BT601_PAL||standard==MediaFormat.COLOR_STANDARD_BT601_NTSC){"The decoder did not provide a supported SDR color standard. Export a standard SDR video."}
          require(range==MediaFormat.COLOR_RANGE_FULL||range==MediaFormat.COLOR_RANGE_LIMITED){"The decoder did not provide video color range."}
          fullRange=range==MediaFormat.COLOR_RANGE_FULL;bt709=standard==MediaFormat.COLOR_STANDARD_BT709;colorReady=true
          lastProgress=SystemClock.elapsedRealtime()
        }else if(index>=0){
          try {
            lastProgress=SystemClock.elapsedRealtime()
            if(info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM!=0)outputDone=true
            if(info.size>0){
              val time=info.presentationTimeUs
              check(time>=lastTime){"The decoder returned video frames out of presentation order."};lastTime=time
              if(time>=endUs){outputDone=true;continue}
              require(++sourceCount<=2_000_000){"Too many video frames. Split the session."}
              if(time<beginUs)continue
              if(frameCount++%every!=0)continue
              check(colorReady){"The decoder returned frames before color metadata."}
              val image=decoder.getOutputImage(index)?:throw IllegalStateException("This device decoder cannot expose video pixels. Export an H.264 SDR video.")
              try {require(image.format==ImageFormat.YUV_420_888&&image.planes.size==3){"Unsupported decoder pixel format."}
                val crop=image.cropRect;val size=PoseSampling.uprightSize(crop.width(),crop.height(),rotation)
                check(size.first==facts.width&&size.second==facts.height){"Decoded dimensions do not match the calibrated video."}
                if(!body(time/1_000_000.0/factor,image,rotation,fullRange,bt709))outputDone=true
              }finally{image.close()}
            }
          }finally{decoder.releaseOutputBuffer(index,false)}
        }
      }
    }finally{if(started)runCatching{codec?.stop()};codec?.release();extractor.release()}
  }
  suspend fun scan(body:(ScanFrame)->Unit){
    val outW=270;val outH=(swiftRound(facts.height.toDouble()*outW/facts.width/2)*2).toInt().coerceAtLeast(2)
    require(outH<=4096){"Unsupported video aspect ratio."}
    decode(0.0,facts.duration/factor,8){time,image,rotation,full,_ ->
      val crop=image.cropRect;val plane=image.planes[0];val buffer=plane.buffer;val base=buffer.position()
      val scaleX=max(1,facts.width/outW);val scaleY=max(1,facts.height/outH);val luma=ByteArray(outW*outH)
      for(y in 0 until outH)for(x in 0 until outW){
        val ux=min(facts.width-scaleX,x*facts.width/outW);val uy=min(facts.height-scaleY,y*facts.height/outH);var sum=0
        for(dy in 0 until scaleY)for(dx in 0 until scaleX){val packed=BallPixels.storedPacked(ux+dx,uy+dy,crop.width(),crop.height(),rotation);val sx=(packed shr 32).toInt();val sy=packed.toInt()
          val raw=buffer.get(base+(sy+crop.top)*plane.rowStride+(sx+crop.left)*plane.pixelStride).toInt() and 255
          sum+=if(full)raw else swiftRound((raw-16)*255.0/219).toInt().coerceIn(0,255)
        }
        luma[y*outW+x]=(sum/(scaleX*scaleY)).toByte()
      }
      body(ScanFrame(time,outW,outH,luma));true
    }
  }
  suspend fun frames(start:Double,duration:Double,region:PixelRect,body:(BallFrame)->Boolean){
    require(region.x0>=0&&region.y0>=0&&region.x1<=facts.width&&region.y1<=facts.height&&region.width>0&&region.height>0)
    require(region.width.toLong()*region.height<=2_500_000){"Ball tracking region is too large. Export a 1080p video."}
    decode(max(0.0,start),start+duration,1){time,image,rotation,full,bt709 ->
      val crop=image.cropRect;val planes=image.planes;val buffers=planes.map{it.buffer};val bases=buffers.map{it.position()}
      val value=ByteArray(region.width*region.height);val spread=ByteArray(value.size);var i=0
      fun sample(p:Int,x:Int,y:Int)=buffers[p].get(bases[p]+y*planes[p].rowStride+x*planes[p].pixelStride).toInt() and 255
      for(y in region.y0 until region.y1)for(x in region.x0 until region.x1){
        val packed=BallPixels.storedPacked(x,y,crop.width(),crop.height(),rotation);val sx=(packed shr 32).toInt()+crop.left;val sy=packed.toInt()+crop.top
        val rgb=BallPixels.rgb(sample(0,sx,sy),sample(1,sx/2,sy/2),sample(2,sx/2,sy/2),full,bt709)
        val r=rgb shr 16 and 255;val g=rgb shr 8 and 255;val b=rgb and 255;val hi=max(r,max(g,b));val lo=min(r,min(g,b))
        value[i]=hi.toByte();spread[i]=(hi-lo).toByte();i++
      }
      body(BallFrame(time,region,value,spread))
    }
  }
}
