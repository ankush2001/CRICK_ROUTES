import Foundation
import Synchronization
import CRContract
import CRDomain

/// Lets the user choose, per analysis, between the simulated engine and the on-device pose
/// engine (Me › Settings), without the rest of the app knowing there are two.
///
/// The choice is read when a job is submitted; each job then stays with the engine it started on.
public actor SelectableAnalyticsEngine: AnalyticsEngine {
    private let simulated: any AnalyticsEngine
    private let onDevice: any AnalyticsEngine
    private let useOnDevice: @Sendable () async -> Bool
    private var routes: [AnalysisJobID: (engine: any AnalyticsEngine, inner: AnalysisJobID)] = [:]
    private nonisolated let lastChoice: Mutex<Bool>

    public init(simulated: any AnalyticsEngine, onDevice: any AnalyticsEngine,
                useOnDevice: @escaping @Sendable () async -> Bool) {
        self.simulated = simulated
        self.onDevice = onDevice
        self.useOnDevice = useOnDevice
        self.lastChoice = Mutex(false)
    }

    /// The engine the most recent analysis used (the simulated one until the first submit).
    public nonisolated var descriptor: EngineDescriptor {
        lastChoice.withLock { $0 } ? onDevice.descriptor : simulated.descriptor
    }

    public func submit(videoURL: URL, context: AnalysisContext) async throws -> AnalysisJobID {
        let pickOnDevice = await useOnDevice()
        lastChoice.withLock { $0 = pickOnDevice }
        let engine = pickOnDevice ? onDevice : simulated
        let inner = try await engine.submit(videoURL: videoURL, context: context)
        let id = AnalysisJobID(rawValue: "\(pickOnDevice ? "ondevice" : "simulated"):\(inner.rawValue)")
        routes[id] = (engine, inner)
        return id
    }

    public nonisolated func progress(of job: AnalysisJobID) -> AsyncThrowingStream<AnalysisProgress, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard let route = await self.route(job) else { throw PoseEngineError.unknownJob }
                    for try await p in route.engine.progress(of: route.inner) { continuation.yield(p) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func result(of job: AnalysisJobID) async throws -> AnalysisResult {
        guard let route = routes[job] else { throw PoseEngineError.unknownJob }
        return try await route.engine.result(of: route.inner)
    }

    public func cancel(_ job: AnalysisJobID) async {
        guard let route = routes[job] else { return }
        await route.engine.cancel(route.inner)
    }

    private func route(_ job: AnalysisJobID) -> (engine: any AnalyticsEngine, inner: AnalysisJobID)? { routes[job] }
}
