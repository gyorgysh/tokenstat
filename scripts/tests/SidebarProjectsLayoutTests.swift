// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
// Compile with SidebarProjectsLayout.swift.

import Foundation

struct WorkspaceFolder: Hashable, Sendable {
    let id: String
    let name: String
    var machineLabel: String? = nil
    var isGeneral = false
}

struct ChatConversation: Hashable, Sendable {
    let id: String
    let title: String
    let updatedAtMs: Int64
    var lastMessageAtMs: Int64? = nil
    var running = false
    var branch: String? = nil
    var backend = "codex"
}

enum SidebarProjectsSort { case manual, recent, name }

@main
struct SidebarProjectsLayoutTests {
    static func main() {
        heldFolderHistoryUsesCurrentConversations()
        let app = WorkspaceFolder(id: "app", name: "Appliqué")
        let server = WorkspaceFolder(id: "server", name: "Server", machineLabel: "München")
        let samples: [String: [ChatConversation]] = [
            app.id: [
                .init(id: "draft", title: "Draft", updatedAtMs: 200),
                .init(id: "active", title: "Running", updatedAtMs: 1, running: true),
                .init(id: "same", title: "Chat 9", updatedAtMs: 30),
                .init(id: "later", title: "Chat 12", updatedAtMs: 30),
                .init(id: "last-message", title: "Old message", updatedAtMs: 500, lastMessageAtMs: 4)
            ],
            server.id: [
                .init(id: "same", title: "Chat 9", updatedAtMs: 30),
                .init(id: "branch", title: "Work", updatedAtMs: 20, branch: "café")
            ]
        ]
        func page(_ limit: Int, query: String = "") -> SidebarChatPage {
            SidebarProjectsLayout.chatPage(
                folders: [app, server], chats: { samples[$0.id] ?? [] }, query: query, limit: limit
            ) { chat, _ in chat.id != "draft" }
        }
        let first = page(3)
        precondition(first.totalCount == 6)
        precondition(first.entries.map(\.conversation.id) == ["active", "same", "same"])
        precondition(first.entries.map(\.folder.id) == [app.id, app.id, server.id])
        precondition(page(20).entries.map(\.conversation.id) == ["active", "same", "same", "later", "branch", "last-message"])
        precondition(page(0).entries.isEmpty && page(-1).totalCount == 6)
        precondition(page(1, query: " applique ").totalCount == 4)
        precondition(page(1, query: "MUNCHEN").entries.first?.folder.id == server.id)
        precondition(page(1, query: "cafe").entries.first?.conversation.id == "branch")
        precondition(page(1, query: "unknown").totalCount == 0)

        let folders = (0..<9).map { WorkspaceFolder(id: "project-\($0)", name: "Project \($0)") }
        let histories = folders.enumerated().map { folderIndex, _ in
            (0..<200).map { chatIndex in
                ChatConversation(
                    id: "chat-\(chatIndex)",
                    title: "Chat \(chatIndex % 8)",
                    updatedAtMs: Int64((folderIndex * 3 + chatIndex * 17) % 60),
                    running: chatIndex % 19 == 0
                )
            }
        }
        let historyByFolder = Dictionary(uniqueKeysWithValues: zip(folders.map(\.id), histories))
        let reference = folders.flatMap { folder in
            historyByFolder[folder.id, default: []].map { SidebarChatEntry(folder: folder, conversation: $0) }
        }.sorted {
            if $0.conversation.running != $1.conversation.running { return $0.conversation.running }
            if $0.activityMs != $1.activityMs { return $0.activityMs > $1.activityMs }
            return $0.conversation.title.localizedStandardCompare($1.conversation.title) == .orderedAscending
        }
        for limit in [1, 2, 30, 60, 1800, 2000] {
            let actual = SidebarProjectsLayout.chatPage(
                folders: folders, chats: { historyByFolder[$0.id, default: []] }, query: "", limit: limit,
                eligible: { _, _ in true }
            )
            precondition(actual.totalCount == reference.count)
            precondition(actual.entries == Array(reference.prefix(limit)))
        }
        verifyCachedLayout()
        print("Sidebar chat paging tests passed.")
    }

    static func verifyCachedLayout() {
        let folder = WorkspaceFolder(id: "app", name: "Project")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let day = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: day)!
        let activity = Int64(now.timeIntervalSince1970 * 1000)
        var chats = [ChatConversation(id: "saved", title: "Saved", updatedAtMs: activity),
                     ChatConversation(id: "old", title: "Old", updatedAtMs: activity - 1),
                     ChatConversation(id: "unused", title: "New chat", updatedAtMs: activity + 1)]
        var hasDraft = false
        var eligibilityReads = 0
        let cache = SidebarChatLayoutCache<Bool>()
        func layout(_ id: String?, query: String = "", limit: Int = 2, date: Date? = nil,
                    context: Bool? = nil) -> SidebarChatLayoutCache<Bool>.Layout {
            cache.layout(folders: [folder], chats: { _ in chats }, query: query, limit: limit,
                         visibility: context ?? hasDraft, selectedID: id, now: date ?? now, calendar: calendar) { row, _ in
                eligibilityReads += 1
                return row.id == "unused" && !hasDraft
            }
        }

        let first = layout("saved")
        precondition(first.page.entries.map(\.conversation.id) == ["saved", "old"])
        precondition(first.page.totalCount == 2 && eligibilityReads == 3 && first.groups.first?.day == .today)
        let second = layout("old")
        precondition(second.page.entries == first.page.entries && eligibilityReads == 3)
        precondition(layout("old", date: tomorrow).groups.first?.day == .yesterday && eligibilityReads == 3)

        let selectedUnused = layout("unused")
        precondition(selectedUnused.page.entries.map(\.conversation.id) == ["unused", "saved"])
        precondition(selectedUnused.page.totalCount == 3 && eligibilityReads == 6)
        precondition(layout("saved").page.entries == first.page.entries && eligibilityReads == 9)
        hasDraft = true
        precondition(layout("saved").page.totalCount == 3 && eligibilityReads == 12)
        precondition(layout("saved", context: false).page.totalCount == 3 && eligibilityReads == 15)
        precondition(layout("saved", query: "New").page.entries.map(\.conversation.id) == ["unused"])
        precondition(layout("saved", limit: 1).page.entries.count == 1)
        chats.append(.init(id: "arrived", title: "Imported chat", updatedAtMs: activity, running: true))
        precondition(layout("saved", limit: 1).page.entries.first?.conversation.id == "arrived")
    }
    private static func heldFolderHistoryUsesCurrentConversations() {
        let hold = SidebarChatOrderHold()
        let first = ChatConversation(id: "first", title: "First", updatedAtMs: 1)
        let second = ChatConversation(id: "second", title: "Second", updatedAtMs: 2)
        let renamed = ChatConversation(id: first.id, title: "Renamed", updatedAtMs: 3, running: true)
        let newer = ChatConversation(id: "new", title: "New", updatedAtMs: 4)
        let alsoNew = ChatConversation(id: "other", title: "Other", updatedAtMs: 5)

        hold.hold([first, second, first], in: "app")
        hold.hold([second, first], in: "server")
        let received = [alsoNew, second, renamed, first, newer]
        precondition(hold.ordered(received, in: "app") == [renamed, first, second, alsoNew, newer])
        precondition(hold.ordered([newer, second], in: "app") == [second, newer])
        precondition(hold.ordered([renamed, second], in: "app") == [renamed, second])
        hold.hold(nil, in: "app")
        precondition(hold.ordered(received, in: "app") == received)
        precondition(hold.ordered([renamed, second], in: "server") == [second, renamed])
    }
}
