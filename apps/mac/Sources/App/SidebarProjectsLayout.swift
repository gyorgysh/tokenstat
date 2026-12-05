// SPDX-License-Identifier: LicenseRef-tokenstat-source-available

import Foundation

struct SidebarChatEntry: Identifiable, Hashable, Sendable {
    let folder: WorkspaceFolder
    let conversation: ChatConversation

    var id: String { "\(folder.id)\u{1f}\(conversation.id)" }

    var activityMs: Int64 {
        conversation.lastMessageAtMs ?? conversation.updatedAtMs
    }
}

enum SidebarChatDay: Hashable, Sendable {
    case working
    case today
    case yesterday
    case day(Date)
    case older

    var id: String {
        switch self {
        case .working: return "working"
        case .today: return "today"
        case .yesterday: return "yesterday"
        case .day(let date): return "day:\(Int64(date.timeIntervalSince1970))"
        case .older: return "older"
        }
    }
}

struct SidebarChatDayGroup: Identifiable, Sendable {
    let day: SidebarChatDay
    let entries: [SidebarChatEntry]

    var id: String { day.id }
}

struct SidebarChatPage {
    let entries: [SidebarChatEntry]
    let totalCount: Int
}

final class SidebarChatOrderHold {
    private var ranks: [String: [String: Int]] = [:]

    func hold(_ conversations: [ChatConversation]?, in folderID: String) {
        ranks[folderID] = conversations.map { list in
            Dictionary(list.indices.lazy.map { (list[$0].id, $0) },
                       uniquingKeysWith: { first, _ in first })
        }
    }

    func ordered(_ conversations: [ChatConversation], in folderID: String) -> [ChatConversation] {
        guard let rank = ranks[folderID] else { return conversations }
        var previous = -1
        for conversation in conversations {
            let position = rank[conversation.id] ?? Int.max
            if position < previous {
                // Sort indices so large conversation records stay in their original buffer.
                return conversations.indices
                    .map { (index: $0, rank: rank[conversations[$0].id] ?? Int.max) }
                    .sorted { $0.rank < $1.rank }
                    .map { conversations[$0.index] }
            }
            previous = position
        }
        return conversations
    }
}

final class SidebarChatLayoutCache<Visibility: Equatable> {
    struct Layout {
        let page: SidebarChatPage
        let groups: [SidebarChatDayGroup]
    }

    private struct Inputs: Equatable {
        let folders: [SidebarProjectsLayout.ChatFolder]
        let query: String
        let limit: Int
        let locale: Locale
        let visibility: Visibility
    }

    private struct CachedPage {
        let inputs: Inputs
        let unusedIDs: Set<String>
        let includedUnusedID: String?
        let page: SidebarChatPage
    }

    private var cachedPage: CachedPage?
    private var cachedGroups: (day: Date, calendar: Calendar, groups: [SidebarChatDayGroup])?

    func clear() {
        cachedPage = nil
        cachedGroups = nil
    }

    func layout(folders: [WorkspaceFolder], chats: (WorkspaceFolder) -> [ChatConversation],
                query: String, limit: Int, visibility: Visibility, selectedID: String?,
                now: Date = Date(), calendar: Calendar = .current,
                isUnused: (ChatConversation, WorkspaceFolder) -> Bool) -> Layout {
        let inputs = Inputs(folders: folders.map { .init(folder: $0, chats: chats($0)) },
                            query: query, limit: limit, locale: .current, visibility: visibility)
        let page: SidebarChatPage
        if let cachedPage, cachedPage.inputs == inputs,
           cachedPage.includedUnusedID == selectedID.flatMap({ cachedPage.unusedIDs.contains($0) ? $0 : nil }) {
            page = cachedPage.page
        } else {
            // Selecting an ordinary conversation only changes row highlighting.
            // Selecting an unused conversation can also make it eligible for the page.
            var unusedIDs: Set<String> = []
            page = SidebarProjectsLayout.chatPage(folders: inputs.folders, query: query, limit: limit) { chat, folder in
                guard isUnused(chat, folder) else { return true }
                unusedIDs.insert(chat.id)
                return chat.id == selectedID
            }
            cachedPage = CachedPage(inputs: inputs, unusedIDs: unusedIDs,
                                    includedUnusedID: selectedID.flatMap { unusedIDs.contains($0) ? $0 : nil }, page: page)
            cachedGroups = nil
        }
        let day = calendar.startOfDay(for: now)
        if let cachedGroups, cachedGroups.day == day, cachedGroups.calendar == calendar {
            return Layout(page: page, groups: cachedGroups.groups)
        }
        let groups = SidebarProjectsLayout.dayGroups(page.entries, now: now, calendar: calendar)
        cachedGroups = (day, calendar, groups)
        return Layout(page: page, groups: groups)
    }
}

/// Pure layout helpers for the Repositories sidebar. Kept free of SwiftUI so
/// the filter, sort and view-mode rules can be checked without a window.
enum SidebarProjectsLayout {
    fileprivate struct ChatFolder: Equatable {
        let folder: WorkspaceFolder
        let chats: [ChatConversation]
    }

    static func matches(_ query: String, folder: WorkspaceFolder, chats: [ChatConversation]) -> Bool {
        let needle = normalized(query)
        guard !needle.isEmpty else { return true }
        if folderMatches(needle, folder) { return true }
        return chats.contains { conversationMatches(needle, $0) }
    }

    static func matches(_ query: String, conversation: ChatConversation) -> Bool {
        let needle = normalized(query)
        guard !needle.isEmpty else { return true }
        return conversationMatches(needle, conversation)
    }

    static func filteredChats(_ chats: [ChatConversation], query: String) -> [ChatConversation] {
        let needle = normalized(query)
        guard !needle.isEmpty else { return chats }
        return chats.filter { conversationMatches(needle, $0) }
    }

    static func orderedFolders(
        _ folders: [WorkspaceFolder],
        sort: SidebarProjectsSort,
        activity: (WorkspaceFolder) -> Int64
    ) -> [WorkspaceFolder] {
        let general = folders.filter { $0.isGeneral && activity($0) > 0 }
        return general + ordered(folders.filter { !$0.isGeneral }, sort: sort, activity: activity)
    }

    private static func ordered(
        _ folders: [WorkspaceFolder],
        sort: SidebarProjectsSort,
        activity: (WorkspaceFolder) -> Int64
    ) -> [WorkspaceFolder] {
        switch sort {
        case .manual:
            return folders
        case .name:
            return folders.sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        case .recent:
            return folders.map { (folder: $0, activity: activity($0)) }.sorted {
                if $0.activity != $1.activity { return $0.activity > $1.activity }
                return $0.folder.name.localizedStandardCompare($1.folder.name) == .orderedAscending
            }.map(\.folder)
        }
    }

    static func chatPage(
        folders: [WorkspaceFolder],
        chats: (WorkspaceFolder) -> [ChatConversation],
        query: String,
        limit: Int,
        eligible: (ChatConversation, WorkspaceFolder) -> Bool
    ) -> SidebarChatPage {
        chatPage(folders: folders.map { ChatFolder(folder: $0, chats: chats($0)) },
                 query: query, limit: limit, eligible: eligible)
    }

    fileprivate static func chatPage(folders: [ChatFolder], query: String, limit: Int,
                                     eligible: (ChatConversation, WorkspaceFolder) -> Bool) -> SidebarChatPage {
        let needle = normalized(query)
        var page = RecentPage(limit: max(0, limit))
        for input in folders {
            let folder = input.folder
            let folderHit = !needle.isEmpty && folderMatches(needle, folder)
            for conversation in input.chats {
                guard needle.isEmpty || folderHit || conversationMatches(needle, conversation),
                      eligible(conversation, folder) else { continue }
                page.offer(conversation, in: folder)
            }
        }
        return page.sortedPage()
    }

    /// The heap holds the visible page, with its least recent row at the root.
    /// Store the original sequence position so equal rows keep stable order.
    private struct RecentPage {
        private struct RankedRow {
            let entry: SidebarChatEntry
            let position: Int
        }

        let limit: Int
        private var count = 0
        private var rows: [RankedRow] = []

        init(limit: Int) { self.limit = limit }

        mutating func offer(_ conversation: ChatConversation, in folder: WorkspaceFolder) {
            let position = count
            count += 1
            guard limit > 0 else { return }
            if rows.count == limit {
                // An equal candidate arrived later than every row already held.
                guard SidebarProjectsLayout.recencyOrder(conversation, rows[0].entry.conversation) == .orderedAscending else {
                    return
                }
                rows[0] = RankedRow(entry: SidebarChatEntry(folder: folder, conversation: conversation), position: position)
                siftDown()
            } else {
                rows.append(RankedRow(entry: SidebarChatEntry(folder: folder, conversation: conversation), position: position))
                siftUp()
            }
        }

        func sortedPage() -> SidebarChatPage {
            SidebarChatPage(entries: rows.sorted(by: Self.precedes).map(\.entry), totalCount: count)
        }

        private static func precedes(_ lhs: RankedRow, _ rhs: RankedRow) -> Bool {
            let order = SidebarProjectsLayout.recencyOrder(lhs.entry.conversation, rhs.entry.conversation)
            return order == .orderedSame ? lhs.position < rhs.position : order == .orderedAscending
        }

        private mutating func siftUp() {
            var child = rows.count - 1
            while child > 0 {
                let parent = (child - 1) / 2
                guard Self.precedes(rows[parent], rows[child]) else { break }
                rows.swapAt(parent, child)
                child = parent
            }
        }

        private mutating func siftDown() {
            var parent = 0
            while parent * 2 + 1 < rows.count {
                let left = parent * 2 + 1
                let right = left + 1
                let child = right < rows.count && Self.precedes(rows[left], rows[right]) ? right : left
                guard Self.precedes(rows[parent], rows[child]) else { break }
                rows.swapAt(parent, child)
                parent = child
            }
        }
    }

    private static func isMoreRecent(_ lhs: SidebarChatEntry, _ rhs: SidebarChatEntry) -> Bool {
        recencyOrder(lhs.conversation, rhs.conversation) == .orderedAscending
    }

    private static func recencyOrder(_ lhs: ChatConversation, _ rhs: ChatConversation) -> ComparisonResult {
        if lhs.running != rhs.running { return lhs.running ? .orderedAscending : .orderedDescending }
        let leftActivity = lhs.lastMessageAtMs ?? lhs.updatedAtMs
        let rightActivity = rhs.lastMessageAtMs ?? rhs.updatedAtMs
        if leftActivity != rightActivity { return leftActivity > rightActivity ? .orderedAscending : .orderedDescending }
        return lhs.title.localizedStandardCompare(rhs.title)
    }

    static func previewTargets(
        folders: [WorkspaceFolder], limit: Int, perFolder: Int,
        chats: (WorkspaceFolder) -> [ChatConversation],
        eligible: (ChatConversation, WorkspaceFolder) -> Bool
    ) -> [SidebarChatEntry] {
        guard limit > 0, perFolder > 0 else { return [] }
        let cap = min(perFolder, limit)
        var candidates: [SidebarChatEntry] = []
        for folder in folders {
            var latest: [SidebarChatEntry] = []
            latest.reserveCapacity(cap)
            for conversation in chats(folder) {
                let entry = SidebarChatEntry(folder: folder, conversation: conversation)
                if latest.count == cap, let last = latest.last, !isMoreRecent(entry, last) { continue }
                guard eligible(conversation, folder) else { continue }
                let index = latest.firstIndex { isMoreRecent(entry, $0) } ?? latest.endIndex
                if latest.count == cap { latest.removeLast() }
                latest.insert(entry, at: index)
            }
            candidates.append(contentsOf: latest)
        }
        return Array(candidates.sorted(by: isMoreRecent).prefix(limit))
    }

    static let chatPageSize = 30
    static let olderAfterDays = 7

    static func dayGroups(
        _ entries: [SidebarChatEntry],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [SidebarChatDayGroup] {
        let today = calendar.startOfDay(for: now)
        var order: [SidebarChatDay] = []
        var buckets: [SidebarChatDay: [SidebarChatEntry]] = [:]
        for entry in entries {
            let day = day(for: entry, today: today, calendar: calendar)
            if buckets[day] == nil { order.append(day) }
            buckets[day, default: []].append(entry)
        }
        return order.map { SidebarChatDayGroup(day: $0, entries: buckets[$0] ?? []) }
    }

    private static func day(for entry: SidebarChatEntry, today: Date, calendar: Calendar) -> SidebarChatDay {
        if entry.conversation.running { return .working }
        let date = Date(timeIntervalSince1970: TimeInterval(entry.activityMs) / 1000)
        let start = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: start, to: today).day ?? 0
        switch days {
        case ...0: return .today
        case 1: return .yesterday
        case ..<olderAfterDays: return .day(start)
        default: return .older
        }
    }

    private static func folderMatches(_ needle: String, _ folder: WorkspaceFolder) -> Bool {
        if contains(folder.name, needle) { return true }
        if let machine = folder.machineLabel, contains(machine, needle) { return true }
        return false
    }

    private static func conversationMatches(_ needle: String, _ conversation: ChatConversation) -> Bool {
        if contains(conversation.title, needle) { return true }
        if let branch = conversation.branch, contains(branch, needle) { return true }
        return contains(conversation.backend, needle)
    }

    private static func contains(_ haystack: String, _ needle: String) -> Bool {
        haystack.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    private static func normalized(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
