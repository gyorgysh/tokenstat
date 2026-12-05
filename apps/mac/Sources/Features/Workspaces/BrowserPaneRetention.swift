// SPDX-License-Identifier: LicenseRef-tokenstat-source-available

/// Keep the current browser and the most recent still-authorized previous one.
/// Callers own the identities and drop each native view when it leaves the list.
struct BrowserPaneRetention<Pane: Equatable> {
    private var recent: [Pane] = []

    mutating func remember(_ pane: Pane) {
        if recent.first == pane { return }
        recent = [pane] + recent.lazy.filter { $0 != pane }.prefix(1)
    }

    mutating func discard(where shouldDiscard: (Pane) -> Bool) {
        recent.removeAll(where: shouldDiscard)
    }

    func mounted(current: Pane?, mayRetain: (Pane) -> Bool) -> [Pane] {
        var panes = current.map { [$0] } ?? []
        if let previous = recent.first(where: { $0 != current && mayRetain($0) }) {
            panes.append(previous)
        }
        return panes
    }
}
