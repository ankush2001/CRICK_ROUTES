import Foundation
import FirebaseCore
import FirebaseFirestore

/// `SyncRemote` on Firestore: the only sync file that imports Firebase. Created only when
/// cloud sign-in is on (`SyncSetup`), after `FirebaseCloudBackend.start` configured Firebase;
/// never in tests or without `GoogleService-Info.plist`.
@MainActor
final class FirestoreSyncRemote: SyncRemote {
    private let db: Firestore

    init() {
        db = Firestore.firestore()
        Self.configureOnce(db)
    }

    /// The outbox (`SyncState`) is the one durable queue of changes, so Firestore keeps its
    /// cache in memory only: no second offline queue on disk that could replay old writes.
    ///
    /// The memory cache uses LRU garbage collection (up to `memoryCacheBytes`) rather than the
    /// default eager one, which drops a document as soon as no listener holds it. Keeping
    /// recently followed matches means reopening one in the same launch shows it at once, and
    /// the listener resumes from where it left off, so Firestore sends (and bills) only what
    /// changed instead of every event again. Sync's own reads ask the server (`source: .server`)
    /// so they never mistake this cache for the cloud.
    static let memoryCacheBytes = 16 * 1024 * 1024
    private static var configured = false
    private static func configureOnce(_ db: Firestore) {
        guard !configured else { return }
        configured = true
        let settings = db.settings
        settings.cacheSettings = MemoryCacheSettings(
            garbageCollectorSettings: MemoryLRUGCSettings(sizeBytes: NSNumber(value: memoryCacheBytes)))
        db.settings = settings
    }

    var followBaseURL: URL {
        let project = FirebaseApp.app()?.options.projectID ?? "crick-routes"
        return URL(string: "https://\(project).web.app")!
    }

    // MARK: Reads

    func get(_ path: String) async throws -> CloudFields? {
        do {
            let snap = try await db.document(path).getDocument(source: .server)
            return snap.exists ? Self.fields(snap.data() ?? [:]) : nil
        } catch { throw SyncRemoteError.map(error) }
    }

    func list(_ collection: String, orderBy: String?) async throws -> [CloudDoc] {
        do {
            var query: Query = db.collection(collection)
            if let orderBy { query = query.order(by: orderBy) }
            return try await query.getDocuments(source: .server).documents.map { CloudDoc(id: $0.documentID, fields: Self.fields($0.data())) }
        } catch { throw SyncRemoteError.map(error) }
    }

    func query(_ collection: String, _ filter: SyncQuery) async throws -> [CloudDoc] {
        do {
            let query: Query = switch filter {
            case .equals(let field, let value): db.collection(collection).whereField(field, isEqualTo: Self.any(value))
            case .arrayContains(let field, let value): db.collection(collection).whereField(field, arrayContains: Self.any(value))
            }
            return try await query.getDocuments(source: .server).documents.map { CloudDoc(id: $0.documentID, fields: Self.fields($0.data())) }
        } catch { throw SyncRemoteError.map(error) }
    }

    // MARK: Writes

    func commit(_ writes: [SyncWrite]) async throws {
        let batch = db.batch()
        for write in writes {
            let ref = db.document(write.path)
            switch write {
            case .set(_, let fields, let merge): batch.setData(Self.data(fields), forDocument: ref, merge: merge)
            case .update(_, let fields): batch.updateData(Self.data(fields), forDocument: ref)
            case .delete: batch.deleteDocument(ref)
            }
        }
        do { try await batch.commit() } catch { throw SyncRemoteError.map(error) }
    }

    // MARK: Listeners

    private final class Registration: SyncListener {
        let registration: ListenerRegistration
        init(_ registration: ListenerRegistration) { self.registration = registration }
        func cancel() { registration.remove() }
    }

    func listen(document path: String, _ onChange: @escaping @MainActor (Result<CloudFields?, SyncRemoteError>) -> Void) -> SyncListener {
        // Firestore calls listeners on the main queue (its default).
        Registration(db.document(path).addSnapshotListener { snap, error in
            MainActor.assumeIsolated {
                if let error {
                    onChange(.failure(SyncRemoteError.map(error)))
                } else if let snap, !snap.exists, snap.metadata.isFromCache {
                    // Offline, Firestore answers from its cache, where a document it hasn't seen
                    // reads as missing. That isn't the server saying "no such document" (which
                    // `LiveMatchFeed` shows as an expired link), so wait for the server's answer.
                    // For a match that answer is the document or an error: the rules refuse a
                    // read of a missing one (permission denied), which arrives as an error.
                    return
                } else {
                    onChange(.success(snap.flatMap { $0.exists ? Self.fields($0.data() ?? [:]) : nil }))
                }
            }
        })
    }

    func listen(collection path: String, orderBy: String?, _ onChange: @escaping @MainActor (Result<[CloudDoc], SyncRemoteError>) -> Void) -> SyncListener {
        var query: Query = db.collection(path)
        if let orderBy { query = query.order(by: orderBy) }
        return Registration(query.addSnapshotListener { snap, error in
            MainActor.assumeIsolated {
                if let error {
                    onChange(.failure(SyncRemoteError.map(error)))
                } else {
                    onChange(.success((snap?.documents ?? []).map { CloudDoc(id: $0.documentID, fields: Self.fields($0.data())) }))
                }
            }
        })
    }

    // MARK: Values

    static func data(_ fields: CloudFields) -> [String: Any] {
        fields.mapValues(any)
    }

    static func any(_ value: CloudValue) -> Any {
        switch value {
        case .null: NSNull()
        case .bool(let b): b
        case .int(let i): Int64(i)
        case .double(let d): d
        case .string(let s): s
        case .date(let d): Timestamp(date: d)
        case .serverTime: FieldValue.serverTimestamp()
        case .array(let a): a.map(any)
        case .map(let m): m.mapValues(any)
        }
    }

    static func fields(_ data: [String: Any]) -> CloudFields {
        data.mapValues(value)
    }

    static func value(_ any: Any) -> CloudValue {
        switch any {
        case let t as Timestamp: return .date(t.dateValue())
        case let d as Date: return .date(d)
        case let a as [Any]: return .array(a.map(value))
        case let m as [String: Any]: return .map(m.mapValues(value))
        default: return CloudJSON.from(any: any)
        }
    }
}
