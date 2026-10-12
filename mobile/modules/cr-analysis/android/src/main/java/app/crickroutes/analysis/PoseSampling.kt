package app.crickroutes.analysis

/** Pure helpers independently tested without Android or a detector model. */
object PoseSampling {
  fun select(timestamps: LongArray, sampleRate: Double, maxFrames: Int): LongArray {
    require(sampleRate.isFinite() && sampleRate > 0 && maxFrames > 0) { "Invalid sampling limits." }
    val sorted = timestamps.copyOf()
    sorted.sort()
    val step = 1_000_000.0 / sampleRate
    var next = 0.0
    var previous = -1L
    val out = ArrayList<Long>()
    for (time in sorted) {
      if (time < 0 || time == previous) continue
      previous = time
      if (time + 1.0 < next) continue
      require(out.size < maxFrames) { "Too many analyzed frames. Split the video into shorter clips." }
      out.add(time)
      // Match the Swift source's forward-only sampler; every value is a real presentation time.
      next = maxOf(next + step, time + step * 0.5)
    }
    return out.toLongArray()
  }
  fun uprightSize(width: Int, height: Int, rotation: Int): Pair<Int, Int> {
    require(width > 0 && height > 0 && rotation in listOf(0,90,180,270)) { "Unsupported video orientation." }
    return if (rotation == 90 || rotation == 270) Pair(height,width) else Pair(width,height)
  }
}
