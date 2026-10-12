package app.crickroutes.analysis
internal object LzfseNative {
  init { System.loadLibrary("cr_lzfse") }
  external fun decode(source: ByteArray, limit: Int): ByteArray
}
