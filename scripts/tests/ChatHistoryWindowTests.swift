// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
// Compile with ChatHistoryWindow.swift.
import Foundation

@main
struct ChatHistoryWindowTests {
    static func require(_ condition: Bool, _ message: String) {
        precondition(condition, message)
    }

    static func main() {
        require(ChatHistoryWindow.visible(count: 0, selected: nil, expanded: false) == 0..<0, "empty collapsed")
        require(ChatHistoryWindow.visible(count: 0, selected: nil, expanded: true) == 0..<0, "empty expanded")

        require(ChatHistoryWindow.visible(count: 30, selected: nil, expanded: false) == 0..<5, "collapsed five")
        require(ChatHistoryWindow.visible(count: 30, selected: nil, expanded: true) == 0..<10, "expanded ten")
        require(ChatHistoryWindow.visible(count: 3, selected: nil, expanded: false) == 0..<3, "short list intact")

        // The active conversation consumes one of the ten warm slots.
        // Preparing ten others discarded the first preview when leaving it.
        let chats = Array(0..<30)
        for selected in 0..<10 {
            let previews = ChatHistoryWindow.previews(in: chats, limit: 10) { $0 == selected }
            require(Set(previews + [selected]) == Set(0..<10), "exact warm window for every selection")
        }
        require(ChatHistoryWindow.previews(in: chats, limit: 10) { $0 == 25 } == Array(0..<10), "outside selection keeps recent window")
        require(ChatHistoryWindow.previews(in: chats, limit: 0) { _ in false }.isEmpty, "zero warm budget")
        require(ChatHistoryWindow.previews(in: Array(chats.suffix(3)), limit: 10) { _ in false } == [27, 28, 29], "short preview window")
        var inspected = 0
        let candidates = AnySequence(0..<65_000).lazy.filter { index in
            inspected += 1
            return index >= 4
        }
        require(ChatHistoryWindow.previews(in: candidates, limit: 6) { $0 == 5 } == [4, 6, 7, 8, 9],
                "foreground prewarm takes the first eligible previews")
        require(inspected == 10, "prewarm must stop after the bounded prefix")

        require(ChatHistoryWindow.visible(count: 30, selected: 2, expanded: false) == 0..<5, "shallow selection")

        require(ChatHistoryWindow.visible(count: 30, selected: 7, expanded: false) == 0..<10, "deep selection opens ten")
        require(ChatHistoryWindow.visible(count: 30, selected: 25, expanded: false) == 20..<30, "far selection windows")
        require(ChatHistoryWindow.visible(count: 30, selected: 29, expanded: false) == 20..<30, "last row clamps")

        require(ChatHistoryWindow.visible(count: 30, selected: 99, expanded: false) == 0..<5, "stale selection")

        // Looping stays inside the warm ten, never walks the archive.
        require(ChatHistoryWindow.looped(count: 30, current: 9, step: 1) == 0, "wraps to first")
        require(ChatHistoryWindow.looped(count: 30, current: 0, step: -1) == 9, "wraps to tenth")
        require(ChatHistoryWindow.looped(count: 30, current: 4, step: 1) == 5, "steps forward")
        require(ChatHistoryWindow.looped(count: 30, current: 25, step: 1) == 0, "outside re-enters forward")
        require(ChatHistoryWindow.looped(count: 30, current: 25, step: -1) == 9, "outside re-enters backward")
        require(ChatHistoryWindow.looped(count: 4, current: 3, step: 1) == 0, "short list wraps whole")
        require(ChatHistoryWindow.looped(count: 1, current: 0, step: 1) == 0, "single loops to itself")
        require(ChatHistoryWindow.looped(count: 10, current: nil, step: 1) == 0, "no selection starts newest")
        require(ChatHistoryWindow.looped(count: 10, current: nil, step: -1) == 9, "no selection starts oldest")
        require(ChatHistoryWindow.looped(count: 0, current: nil, step: 1) == nil, "empty has nowhere to land")
        require(ChatHistoryWindow.looped(count: 10, current: 4, step: 0) == nil, "only unit steps")
    }
}
