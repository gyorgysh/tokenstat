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

/// Pure layout helpers for the Repositories sidebar. Kept free of SwiftUI so
/// the filter, sort and view-mode rules can be checked without a window.
enum SidebarProjectsLayout {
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

    static func chatEntries(
        folders: [WorkspaceFolder],
        chats: (WorkspaceFolder) -> [ChatConversation],
        query: String,
        sort: SidebarProjectsSort
    ) -> [SidebarChatEntry] {
        let needle = normalized(query)
        var entries: [SidebarChatEntry] = []
        for folder in folders {
            let list = chats(folder)
            let folderHit = !needle.isEmpty && folderMatches(needle, folder)
            for conversation in list {
                if needle.isEmpty || folderHit || conversationMatches(needle, conversation) {
                    entries.append(SidebarChatEntry(folder: folder, conversation: conversation))
                }
            }
        }
        switch sort {
        case .manual, .recent:
            return entries.sorted(by: isMoreRecent)
        case .name:
            return entries.sorted {
                let title = $0.conversation.title.localizedStandardCompare($1.conversation.title)
                if title != .orderedSame { return title == .orderedAscending }
                return $0.folder.name.localizedStandardCompare($1.folder.name) == .orderedAscending
            }
        }
    }

    private static func isMoreRecent(_ lhs: SidebarChatEntry, _ rhs: SidebarChatEntry) -> Bool {
        if lhs.conversation.running != rhs.conversation.running { return lhs.conversation.running }
        if lhs.activityMs != rhs.activityMs { return lhs.activityMs > rhs.activityMs }
        return lhs.conversation.title.localizedStandardCompare(rhs.conversation.title) == .orderedAscending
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
