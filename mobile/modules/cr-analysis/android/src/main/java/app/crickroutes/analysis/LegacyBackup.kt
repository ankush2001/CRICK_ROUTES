package app.crickroutes.analysis
import java.io.File
import java.io.ByteArrayOutputStream
import java.net.URI
import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction
import org.json.JSONObject

internal object LegacyBackup {
  private const val limit = 25 * 1024 * 1024
  private fun utf8(bytes: ByteArray): String = Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT).onUnmappableCharacter(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(bytes)).toString()
  private fun fingerprint(bytes: ByteArray): String {
    var hash = 0xcbf29ce484222325UL
    for (b in bytes) { hash = (hash xor b.toUByte().toULong()) * 0x100000001b3UL }
    return hash.toString(16)
  }
  fun read(uri: String): String {
    val url=URI(uri)
    require(url.scheme=="file") { "Choose a local backup file." }
    val file=File(url)
    require(file.isFile && file.length() in 9..limit.toLong()) { "The backup is unreadable or exceeds 25 MB." }
    val data=file.inputStream().use { input ->
      val out=ByteArrayOutputStream();val chunk=ByteArray(8192)
      while(out.size()<=limit) { val n=input.read(chunk,0,minOf(chunk.size,limit+1-out.size()));if(n<0)break;out.write(chunk,0,n);if(out.size()>limit)break }
      out.toByteArray()
    }
    require(data.size in 9..limit && String(data,0,4,Charsets.US_ASCII)=="CRBK") { "Invalid CRBK backup header." }
    val headerLength=ByteBuffer.wrap(data,4,4).int
    require(headerLength in 1..65536 && 8L+headerLength<data.size) { "Invalid backup header size." }
    val header=JSONObject(utf8(data.copyOfRange(8,8+headerLength)))
    require(header.getInt("format")==1) { "Unsupported backup format version." }
    val json=LzfseNative.decode(data.copyOfRange(8+headerLength,data.size),limit)
    require(fingerprint(json)==header.getString("fingerprint")) { "The backup checksum does not match; the original file was left unchanged." }
    val content=JSONObject(utf8(json))
    for(key in listOf("players","teams","matches")) require(header.getInt(key)>=0 && content.getJSONArray(key).length()==header.getInt(key)) { "Backup record counts do not match." }
    return JSONObject().put("header",header).put("content",content).toString()
  }
}
