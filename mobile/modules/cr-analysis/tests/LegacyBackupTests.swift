import Foundation
import Testing
@testable import CrAnalysisPipeline
struct LegacyBackupTests {
    private func backup(fingerprint:String?=nil,count:Int=0) throws -> Data {
        let content:[String:Any]=["players":(0..<count).map{["id":"player_\($0)","name":"Example cricket player with a repeated name"]},"teams":[],"matches":[]]
        let json=try JSONSerialization.data(withJSONObject:content,options:[.sortedKeys])
        let header:[String:Any]=["format":1,"createdAt":"2026-10-12T00:00:00Z","reason":"manual","players":count,"teams":0,"matches":0,"fingerprint":fingerprint ?? LegacyBackup.fingerprint(json)]
        let h=try JSONSerialization.data(withJSONObject:header,options:[.sortedKeys])
        var file=Data("CRBK".utf8)
        withUnsafeBytes(of:UInt32(h.count).bigEndian){file.append(contentsOf:$0)}
        file.append(h);file.append(try (json as NSData).compressed(using:.lzfse) as Data)
        return file
    }
    @Test func checksumMatchesOriginalFNV1a() {#expect(LegacyBackup.fingerprint(Data("hello".utf8)) == "a430d84680aabd0b")}
    @Test func readsOriginalCompressedFormatPreservingIdentifiers() throws {
        let decoded=try LegacyBackup.decode(backup(count:120))
        let obj=try #require(JSONSerialization.jsonObject(with:Data(decoded.utf8)) as? [String:Any])
        let content=try #require(obj["content"] as? [String:Any]);let players=try #require(content["players"] as? [[String:Any]])
        #expect(players.count == 120);#expect(players[119]["id"] as? String == "player_119")
    }
    @Test func rejectsDamagedChecksum() throws {let data=try backup(fingerprint:"0");#expect(throws: Error.self){try LegacyBackup.decode(data)}}
    @Test func rejectsTruncatedHeaderAndOversizedExpansion() throws {
        #expect(throws: Error.self){try LegacyBackup.decode(Data("CRBK\0\0\0\u{5}".utf8))}
        let data=try backup(count:120);#expect(throws: Error.self){try LegacyBackup.decode(data,maxOutputBytes:64)}
    }
    @Test func readingNeverDeletesTheOriginal() throws {
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".crbackup")
        let data=try backup();try data.write(to:file);defer{try? FileManager.default.removeItem(at:file)}
        _=try LegacyBackup.read(file.absoluteString);#expect(try Data(contentsOf:file) == data)
    }
}
