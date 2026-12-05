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
    static var pending: [Int: CheckedContinuation<Void, Never>] = [:]

    static func insightsSnapshot(_ query: Query) async throws -> InsightsSnapshot {
        calls += 1
        let request = calls
        let revision = revision
        let shouldFail = shouldFail
        if shouldPause { await withCheckedContinuation { pending[request] = $0 } }
        if shouldFail { throw NSError(domain: "fixture", code: 1) }
        return InsightsSnapshot(totals: .init(revision: revision))
    }

    static func finish(_ request: Int) { pending.removeValue(forKey: request)!.resume() }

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
        await model.refresh()
        precondition(Bridge.calls == 2, "Explicit archive invalidation must bypass navigation freshness")

        Bridge.revision = 3
        model.period = .month
        await model.load()
        precondition(Bridge.calls == 3, "A changed query needs a new snapshot")

        session.generation += 1
        Bridge.revision = 4
        await model.load()
        precondition(Bridge.calls == 4 && model.totals?.revision == 4, "A new session must refresh even in the same scope")

        Bridge.shouldFail = true
        await model.refresh()
        precondition(model.errorMessage != nil)
        Bridge.shouldFail = false
        await model.load()
        precondition(Bridge.calls == 6 && model.errorMessage == nil, "Navigation must retry a failed refresh")

        session.generation += 1
        Bridge.revision = 5
        Bridge.shouldPause = true
        let old = Task { await model.load() }
        await wait { Bridge.pending[7] != nil }
        session.scope = "second"
        session.generation += 1
        Bridge.shouldPause = false
        Bridge.finish(7)
        await old.value
        precondition(model.totals?.revision == 4, "The previous scope published a late result")
        Bridge.revision = 6
        await model.load()
        precondition(Bridge.calls == 8 && model.totals?.revision == 6, "The current scope must read a new snapshot")

        await changesWhileHidden()
        await scanAndFetchNotifications()
        await sharedReadDuringReentry()
        await responseWithoutVisibleReader()
        await retryAfterSharedFailure()
        await supersededRead(changesSession: false)
        await supersededRead(changesSession: true)
        print("Local Insights warm reuse, cancellation/re-entry, forced reload, query/scope/session invalidation and error retry passed")
    }

    private static func changesWhileHidden() async {
        let model = InsightsModel()
        let start = Bridge.calls
        await model.load()
        let oldKey = model.snapshotKey
        model.focusOn(day: "2026-11-15")
        precondition(model.snapshotKey != oldKey)
        model.clearFocusedDay()
        precondition(model.snapshotKey == oldKey && Bridge.calls == start + 1,
                     "Leaving a focused day must not start a hidden full-archive read")
        Bridge.revision = 11
        for _ in 0..<8 { model.archiveDidChange() }
        await Task.yield()
        precondition(model.snapshotKey != oldKey && Bridge.calls == start + 1,
                     "Background scans should invalidate a hidden report without reading the archive")
        await model.load()
        precondition(model.totals?.revision == 11 && Bridge.calls == start + 2,
                     "Re-entry after archive changes must read the current data even inside the freshness window")

        Bridge.shouldPause = true
        model.archiveDidChange()
        Bridge.revision = 13
        let obsolete = Task { await model.load() }
        await wait { Bridge.pending[start + 3] != nil }
        model.archiveDidChange()
        Bridge.revision = 12
        Bridge.finish(start + 3)
        await obsolete.value
        precondition(model.totals?.revision == 11)
        Bridge.shouldPause = false
        await model.load()
        precondition(model.totals?.revision == 12 && Bridge.calls == start + 4)
    }

    private static func scanAndFetchNotifications() async {
        let scanningWindow = InsightsModel()
        let otherWindow = InsightsModel()
        let firstKey = scanningWindow.snapshotKey
        let otherKey = otherWindow.snapshotKey
        let observer = NotificationCenter.default.addObserver(forName: .archiveDidChange, object: nil, queue: nil) { change in
            MainActor.assumeIsolated {
                let source = change.object as? InsightsModel
                scanningWindow.archiveDidChange(from: source)
                otherWindow.archiveDidChange(from: source)
            }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        let start = Bridge.calls
        await scanningWindow.scan()
        precondition(scanningWindow.snapshotKey == firstKey && otherWindow.snapshotKey != otherKey)
        await scanningWindow.load()
        precondition(Bridge.calls == start + 1, "The scanning window read its archive twice")
        let afterScan = otherWindow.snapshotKey
        await scanningWindow.fetchRemotes()
        precondition(scanningWindow.snapshotKey == firstKey && otherWindow.snapshotKey != afterScan)
        await scanningWindow.load()
        await otherWindow.load()
        precondition(Bridge.calls == start + 3, "A fetch must refresh its own view once and invalidate other windows")
    }

    private static func sharedReadDuringReentry() async {
        let model = InsightsModel()
        let start = Bridge.calls
        Bridge.revision = 20
        Bridge.shouldPause = true
        let original = Task { await model.load() }
        await wait { Bridge.pending[start + 1] != nil }
        original.cancel()

        var entered = 0
        let readers = (0..<24).map { _ in Task {
            entered += 1
            await model.load()
        } }
        await wait { entered == readers.count }
        precondition(Bridge.calls == start + 1, "Re-entry queued another read before the first completed")
        Bridge.finish(start + 1)
        await original.value
        for reader in readers { await reader.value }
        await model.load()
        precondition(model.totals?.revision == 20 && Bridge.calls == start + 1,
                     "Live readers did not publish and reuse the shared snapshot")
    }

    private static func responseWithoutVisibleReader() async {
        let model = InsightsModel()
        let start = Bridge.calls
        Bridge.revision = 21
        let departed = Task { await model.load() }
        await wait { Bridge.pending[start + 1] != nil }
        departed.cancel()
        Bridge.finish(start + 1)
        await departed.value
        precondition(model.totals == nil && !model.isLoading, "A canceled reader published after leaving Insights")

        await model.load()
        precondition(model.totals?.revision == 21 && Bridge.calls == start + 1,
                     "Reopening Insights did not display the completed current snapshot")
    }

    private static func supersededRead(changesSession: Bool) async {
        let model = InsightsModel()
        let start = Bridge.calls
        Bridge.revision = 30
        Bridge.shouldFail = !changesSession
        let previous = Task { await model.load() }
        await wait { Bridge.pending[start + 1] != nil }
        Bridge.revision = 31
        Bridge.shouldFail = false
        if changesSession {
            WorkSessionContext.shared.generation += 1
        } else {
            Task { await model.refresh() }
            await wait { Bridge.pending[start + 2] != nil }
        }
        let current = Task { await model.load() }
        await wait { Bridge.pending[start + 2] != nil }
        precondition(Bridge.calls == start + 2, "Re-entry failed to join the replacement read")

        Bridge.finish(start + 1)
        await previous.value
        precondition(model.isLoading && model.errorMessage == nil, "A stale reply ended the current read")
        Bridge.finish(start + 2)
        await current.value
        precondition(model.totals?.revision == 31 && !model.isLoading, "The current request did not finish")
    }

    private static func retryAfterSharedFailure() async {
        let model = InsightsModel()
        let start = Bridge.calls
        Bridge.shouldFail = true
        let first = Task { await model.load() }
        await wait { Bridge.pending[start + 1] != nil }
        var entered = false
        let second = Task {
            entered = true
            await model.load()
        }
        await wait { entered }
        Bridge.finish(start + 1)
        await first.value
        await second.value
        precondition(model.errorMessage != nil && !model.isLoading && Bridge.calls == start + 1)

        Bridge.shouldFail = false
        Bridge.revision = 22
        let retry = Task { await model.load() }
        await wait { Bridge.pending[start + 2] != nil }
        Bridge.finish(start + 2)
        await retry.value
        precondition(model.totals?.revision == 22 && model.errorMessage == nil,
                     "A failed shared read blocked the next navigation request")
    }
}
