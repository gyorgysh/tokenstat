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
        print("Sidebar chat paging tests passed.")
    }
}
