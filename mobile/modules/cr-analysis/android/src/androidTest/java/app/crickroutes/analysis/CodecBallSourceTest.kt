package app.crickroutes.analysis

import android.net.Uri
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test
import java.io.File

/** Runs the actual Android codec against tiny deterministic H.264 VFR clips, never fake decoder frames. */
class CodecBallSourceTest {
  private fun facts(rotated:Boolean):VideoFacts {
    val instrumentation=InstrumentationRegistry.getInstrumentation()
    val name=if(rotated)"codec-vfr-rotated.mp4" else "codec-vfr.mp4"
    val file=File(instrumentation.targetContext.cacheDir,name)
    instrumentation.context.assets.open(name).use{input->file.outputStream().use{input.copyTo(it)}}
    return NativePoseVideo.metadata(Uri.fromFile(file).toString())
  }
  private val expected=listOf(0.0,.01,.025,.04,.06,.09,.12,.14,.16,.2)
  @Test fun codecPreservesActualVfrTimestampsAndUprightPixels()=runBlocking {
    for(rotated in listOf(false,true)){
      val facts=facts(rotated);val frames=mutableListOf<BallFrame>()
      assertEquals(if(rotated)120 else 160,facts.width);assertEquals(if(rotated)160 else 120,facts.height)
      CodecBallSource(facts,1.0).frames(0.0,1.0,PixelRect(0,0,facts.width,facts.height)){frames.add(it);true}
      assertEquals(expected.size,frames.size)
      for((i,frame) in frames.withIndex()){
        assertEquals(expected[i],frame.time,.000002)
        val x=if(rotated)59 else 30+i;val y=if(rotated)30+i else 60
        assertTrue("white pixel in upright frame $i",(frame.value[y*facts.width+x].toInt() and 255)>=230)
        assertTrue("white spread",(frame.spread[y*facts.width+x].toInt() and 255)<6)
        assertTrue("background",(frame.value[5*facts.width+5].toInt() and 255) in 60..68)
      }
    }
  }
  @Test fun slowMotionUsesRealTimeOnceAndSeekingUsesFileTime()=runBlocking {
    val facts=facts(false);val times=mutableListOf<Double>()
    CodecBallSource(facts,8.0).frames(.003, .02, PixelRect(0,0,160,120)){times.add(it.time);true}
    val selected=expected.filter{it>=.024&&it<.184}.map{it/8}
    assertEquals(selected.size,times.size)
    for(i in selected.indices)assertEquals(selected[i],times[i],.000002)
  }
  @Test fun cancellationReleasesDecoderForTheNextRequest()=runBlocking {
    val facts=facts(false)
    try {CodecBallSource(facts,1.0).frames(0.0,1.0,PixelRect(0,0,160,120)){throw CancellationException("test cancellation")};fail("expected cancellation")}
    catch(expected:CancellationException){assertEquals("test cancellation",expected.message)}
    var count=0
    CodecBallSource(facts,1.0).frames(0.0,1.0,PixelRect(0,0,160,120)){count++;true}
    assertEquals(10,count)
  }
  @Test fun actualYuvEncoderRecordsAndDecodesTheSameTimeline()=runBlocking {
    val facts=facts(false);val context=InstrumentationRegistry.getInstrumentation().targetContext
    val output=File(context.cacheDir,"encoder-roundtrip.mp4");var encoder:LiveVideoEncoder?=null
    CodecBallSource(facts,1.0).decode(0.0,1.0,1){time,image,rotation,full,bt709->
      if(encoder==null)encoder=LiveVideoEncoder(output,160,120,30,0,full,bt709)
      assertTrue(encoder!!.add(image,(time*1_000_000).toLong()));true
    }
    encoder!!.finish();assertEquals(10,encoder!!.frames)
    val encoded=NativePoseVideo.metadata(Uri.fromFile(output).toString());val times=mutableListOf<Double>()
    CodecBallSource(encoded,1.0).frames(0.0,1.0,PixelRect(0,0,160,120)){times.add(it.time);true}
    assertEquals(expected.size,times.size)
    for(i in expected.indices)assertEquals(expected[i],times[i],.000002)
  }
  @Test fun bundledMlKitProcessesActualVideoWithoutInventingPeople()=runBlocking {
    val instrumentation=InstrumentationRegistry.getInstrumentation();val file=File(instrumentation.targetContext.cacheDir,"pose-no-person.mp4")
    instrumentation.context.assets.open(file.name).use{input->file.outputStream().use{input.copyTo(it)}}
    val result=NativePoseVideo.extract(Uri.fromFile(file).toString(),16.0);val frames=result.getJSONArray("frames")
    assertTrue(frames.length()>=8)
    for(i in 0 until frames.length())assertEquals(0,frames.getJSONObject(i).getJSONArray("people").length())
  }
}
