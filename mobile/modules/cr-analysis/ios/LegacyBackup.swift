import Foundation
import Compression

enum LegacyBackupError: LocalizedError {
    case unreadable(String)
    var errorDescription: String? { switch self { case .unreadable(let message): message } }
}
enum LegacyBackup {
    static let limit = 25 * 1024 * 1024
    static func fingerprint(_ data: Data) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in data { hash ^= UInt64(byte); hash &*= 0x100000001b3 }
        return String(hash, radix: 16)
    }
    static func read(_ uri: String) throws -> String {
        guard let url=URL(string:uri),url.isFileURL,
              let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,size>8,size<=limit else {
            throw LegacyBackupError.unreadable("The backup is unreadable or exceeds 25 MB.")
        }
        let handle=try FileHandle(forReadingFrom:url)
        defer {try? handle.close()}
        let data=try handle.read(upToCount:limit+1) ?? Data()
        return try decode(data)
    }
    static func decode(_ data:Data,maxOutputBytes:Int=limit) throws -> String {
        func invalid(_ message:String) -> LegacyBackupError { .unreadable(message) }
        guard maxOutputBytes>0,maxOutputBytes<=limit,data.count>8,data.count<=limit,data.prefix(4)==Data("CRBK".utf8) else {throw invalid("Invalid CRBK backup header.")}
        let length=data[4..<8].reduce(0){($0<<8)|Int($1)}
        guard length>0,length<=65536,8+length<data.count else {throw invalid("Invalid backup header size.")}
        guard let header=try JSONSerialization.jsonObject(with:data[8..<(8+length)]) as? [String:Any],header["format"] as? Int == 1 else {throw invalid("Unsupported backup format version.")}
        let packed=data[(8+length)...]
        var output=Data(count:maxOutputBytes+1)
        let count=output.withUnsafeMutableBytes { destination in
            packed.withUnsafeBytes { source in
                compression_decode_buffer(destination.bindMemory(to:UInt8.self).baseAddress!,maxOutputBytes+1,source.bindMemory(to:UInt8.self).baseAddress!,packed.count,nil,COMPRESSION_LZFSE)
            }
        }
        guard count>0,count<=maxOutputBytes else {throw invalid("The backup is corrupt or exceeds the 25 MB expansion limit.")}
        output.count=count
        guard fingerprint(output)==header["fingerprint"] as? String else {throw invalid("The backup checksum does not match; the original file was left unchanged.")}
        guard String(data:output,encoding:.utf8) != nil,let content=try JSONSerialization.jsonObject(with:output) as? [String:Any] else {throw invalid("The backup content is not valid JSON.")}
        for key in ["players","teams","matches"] {
            guard let expected=header[key] as? Int,expected>=0,let values=content[key] as? [Any],expected==values.count else {throw invalid("Backup record counts do not match.")}
        }
        return String(decoding:try JSONSerialization.data(withJSONObject:["header":header,"content":content]),as:UTF8.self)
    }
}
