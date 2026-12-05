// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
// Compile with BrowserPaneRetention.swift using swiftc -parse-as-library, then run.

@main
struct BrowserPaneRetentionTests {
    struct Pane: Equatable {
        let project: String
        let host: String
        let generation: UInt64
    }

    static func main() {
        let a = Pane(project: "one", host: "local", generation: 1)
        let b = Pane(project: "two", host: "remote", generation: 1)
        let c = Pane(project: "three", host: "local", generation: 1)
        var retention = BrowserPaneRetention<Pane>()
        var permitted: Set<String> = ["local", "remote"]
        var generation: UInt64 = 1
        func mayRetain(_ pane: Pane) -> Bool {
            pane.generation == generation && permitted.contains(pane.host)
        }

        retention.remember(a)
        precondition(retention.mounted(current: b, mayRetain: mayRetain) == [b, a],
                     "The old browser stays mounted across the first project-switch update")
        retention.remember(b)
        precondition(retention.mounted(current: a, mayRetain: mayRetain) == [a, b],
                     "Returning to the previous project preserves its mounted browser")
        retention.remember(a)
        retention.remember(c)
        precondition(retention.mounted(current: c, mayRetain: mayRetain) == [c, a],
                     "The least recently used native browser is evicted")
        precondition(retention.mounted(current: nil, mayRetain: mayRetain) == [c],
                     "Only the last browser stays mounted with no current project browser")
        retention.discard { $0.project == c.project }
        precondition(retention.mounted(current: nil, mayRetain: mayRetain) == [a],
                     "Closing a tab releases its session")

        retention.remember(b)
        permitted.remove("remote")
        precondition(retention.mounted(current: a, mayRetain: mayRetain) == [a],
                     "Dropping host access immediately removes the previous browser")
        retention.discard { !permitted.contains($0.host) }
        permitted.insert("remote")
        precondition(retention.mounted(current: a, mayRetain: mayRetain) == [a],
                     "Reconnecting cannot resurrect an evicted host session")
        generation += 1
        let next = Pane(project: "one", host: "local", generation: generation)
        precondition(retention.mounted(current: next, mayRetain: mayRetain) == [next],
                     "A fresh account session cannot reuse a stale browser for the same project")
        print("BrowserPaneRetentionTests passed")
    }
}
