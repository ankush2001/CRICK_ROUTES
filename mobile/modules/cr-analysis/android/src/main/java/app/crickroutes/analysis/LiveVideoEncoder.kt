package app.crickroutes.analysis

import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.SystemClock
import java.io.File

/** File and measurements share the same actual sensor timestamp origin. Video-only, local app storage. */
internal class LiveVideoEncoder(private val file:File,width:Int,height:Int,fps:Int,rotation:Int,fullRange:Boolean,bt709:Boolean){
  private val codec=MediaCodec.createEncoderByType("video/avc")
  private val muxer=MediaMuxer(file.path,MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
  private var muxerStarted=false;private var track=-1;private val info=MediaCodec.BufferInfo();private var closed=false
  var frames=0;private set
  init {
    try {
      val format=MediaFormat.createVideoFormat("video/avc",width,height)
      format.setInteger(MediaFormat.KEY_COLOR_FORMAT,MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
      format.setInteger(MediaFormat.KEY_BIT_RATE,40_000_000);format.setInteger(MediaFormat.KEY_FRAME_RATE,fps);format.setInteger(MediaFormat.KEY_I_FRAME_INTERVAL,1)
      format.setInteger(MediaFormat.KEY_COLOR_STANDARD,if(bt709)MediaFormat.COLOR_STANDARD_BT709 else MediaFormat.COLOR_STANDARD_BT601_NTSC)
      format.setInteger(MediaFormat.KEY_COLOR_RANGE,if(fullRange)MediaFormat.COLOR_RANGE_FULL else MediaFormat.COLOR_RANGE_LIMITED)
      format.setInteger(MediaFormat.KEY_COLOR_TRANSFER,MediaFormat.COLOR_TRANSFER_SDR_VIDEO)
      codec.configure(format,null,null,MediaCodec.CONFIGURE_FLAG_ENCODE);codec.start();muxer.setOrientationHint(rotation)
    }catch(error:Exception){codec.release();muxer.release();throw error}
  }
  fun add(image:Image,timeUs:Long):Boolean {
    check(!closed);drain(false)
    val index=codec.dequeueInputBuffer(0);if(index<0)return false
    val destination=codec.getInputImage(index)?:throw IllegalStateException("The video encoder cannot accept camera YUV images.")
    var size=0
    try {
      val crop=image.cropRect
      for(p in 0..2){val from=image.planes[p];val to=destination.planes[p];val source=from.buffer;val output=to.buffer
        val sx=if(p==0)crop.left else crop.left/2;val sy=if(p==0)crop.top else crop.top/2
        val w=if(p==0)crop.width()else crop.width()/2;val h=if(p==0)crop.height()else crop.height()/2
        val sb=source.position();val db=output.position()
        for(y in 0 until h){
          if(from.pixelStride==1&&to.pixelStride==1){val row=source.duplicate();row.position(sb+(sy+y)*from.rowStride+sx);row.limit(row.position()+w);val target=output.duplicate();target.position(db+y*to.rowStride);target.put(row)}
          else for(x in 0 until w)output.put(db+y*to.rowStride+x*to.pixelStride,source.get(sb+(sy+y)*from.rowStride+(sx+x)*from.pixelStride))
        };size+=w*h
      }
    }finally{destination.close()}
    codec.queueInputBuffer(index,0,size,timeUs,0);frames++;drain(false);return true
  }
  private fun drain(untilEnd:Boolean):Boolean {
    val deadline=SystemClock.elapsedRealtime()+10_000
    while(true){val index=codec.dequeueOutputBuffer(info,if(untilEnd)10_000 else 0)
      when {
        index==MediaCodec.INFO_OUTPUT_FORMAT_CHANGED->{check(!muxerStarted);track=muxer.addTrack(codec.outputFormat);muxer.start();muxerStarted=true}
        index>=0->{try {if(info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG!=0)info.size=0
          if(info.size>0){check(muxerStarted);val buffer=requireNotNull(codec.getOutputBuffer(index));buffer.position(info.offset);buffer.limit(info.offset+info.size);muxer.writeSampleData(track,buffer,info)}
          if(info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM!=0)return true
        }finally{codec.releaseOutputBuffer(index,false)}}
        !untilEnd->return false
      }
      check(SystemClock.elapsedRealtime()<deadline){"Video encoder did not finish."}
    }
  }
  fun finish(){
    if(closed)return;closed=true
    try{
      val deadline=SystemClock.elapsedRealtime()+5000;var index=codec.dequeueInputBuffer(10_000)
      while(index<0){drain(false);check(SystemClock.elapsedRealtime()<deadline){"Video encoder stopped responding."};index=codec.dequeueInputBuffer(10_000)}
      codec.queueInputBuffer(index,0,0,0,MediaCodec.BUFFER_FLAG_END_OF_STREAM);drain(true)
      check(frames>0&&muxerStarted){"No camera frames were recorded."};muxer.stop()
    }finally{runCatching{codec.stop()};codec.release();muxer.release()}
  }
}
