// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
// Compile with InsightsModel.swift.
import Foundation

struct Query: Equatable { var since: String?; var until: String?; var billing: String? }
struct Info {}
struct Totals { let revision: Int }
struct Counters { let total: UInt64 }
struct Bucket { let key: String; let counters: Counters }
struct Block {}
struct SplitBucket { let key: String }
struct ProjectHarnesses { let path: String; let harnesses: [SplitBucket]; let tokens: UInt64 }
struct Money {}
extension Array where Element == Bucket { var totalValue: Money { .init() } }
extension Notification.Name { static let archiveDidChange = Notification.Name("test.archiveChanged") }
enum WorkReference { typealias Scope = String }
enum AgentProfiles { static let system = "system" }

@MainActor final class WorkSessionContext {
    static let shared = WorkSessionContext()
    var scope: WorkReference.Scope? = "first"
    var generation: UInt64 = 0
}

@MainActor final class AgentProfileCatalog {
    static let shared = AgentProfileCatalog()
    func refresh() async throws {}
}

struct InsightsSnapshot {
    let info = Info()
    let totals: Totals
    let daily: [Bucket] = [], byModel: [Bucket] = [], byProject: [Bucket] = []
    let bySource: [Bucket] = [], bySession: [Bucket] = [], byProfile: [Bucket]? = nil
    let activeBlock: Block? = nil
    let projectHarnesses: [SplitBucket] = []
}

@MainActor enum Bridge {
    static var calls = 0
    static var revision = 1
    static var shouldFail = false
    static var shouldPause = false
    static var continuation: CheckedContinuation<Void, Never>?

    static func insightsSnapshot(_ query: Query) async throws -> InsightsSnapshot {
        calls += 1
        let revision = revision
        if shouldPause { await withCheckedContinuation { continuation = $0 } }
        if shouldFail { throw NSError(domain: "fixture", code: 1) }
        return InsightsSnapshot(totals: .init(revision: revision))
    }

    struct ScanResult { let eventsNew = 0; let filesRead = 0 }
    struct RemoteResult { let message: String? = nil; let failed = false; let vendor = ""; let skippedNoToken = false }
    static func scan() async throws -> ScanResult { .init() }
    static func fetchRemotes() async throws -> [RemoteResult] { [] }
}

@main @MainActor struct LocalInsightsNavigationTests {
    static func wait(_ condition: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(3)
        while !condition() && ContinuousClock.now < deadline { await Task.yield() }
        precondition(condition(), "The fixture refresh did not finish")
    }

    static func main() async {
        let model = InsightsModel()
        let session = WorkSessionContext.shared
        await model.load()
        await model.load()
        precondition(Bridge.calls == 1, "Warm navigation repeated the current snapshot")

        Bridge.revision = 2
        model.reload()
        await wait { model.totals?.revision == 2 }
        precondition(Bridge.calls == 2, "Explicit archive invalidation must bypass navigation freshness")

        Bridge.revision = 3
        model.period = .month
        await wait { model.totals?.revision == 3 }
        precondition(Bridge.calls == 3, "A changed query needs a new snapshot")

        session.generation += 1
        Bridge.revision = 4
        await model.load()
        precondition(Bridge.calls == 4 && model.totals?.revision == 4, "A new session must refresh even in the same scope")

        Bridge.shouldFail = true
        model.reload()
        await wait { model.errorMessage != nil }
        Bridge.shouldFail = false
        await model.load()
        precondition(Bridge.calls == 6 && model.errorMessage == nil, "Navigation must retry a failed refresh")

        session.generation += 1
        Bridge.revision = 5
        Bridge.shouldPause = true
        let old = Task { await model.load() }
        await wait { Bridge.continuation != nil }
        session.scope = "second"
        session.generation += 1
        Bridge.shouldPause = false
        Bridge.continuation?.resume()
        Bridge.continuation = nil
        await old.value
        precondition(model.totals?.revision == 4, "The previous scope published a late result")
        Bridge.revision = 6
        await model.load()
        precondition(Bridge.calls == 8 && model.totals?.revision == 6, "The current scope must read a new snapshot")
        print("Local Insights warm reuse, forced reload, query/scope/session invalidation and error retry passed")
    }
}
