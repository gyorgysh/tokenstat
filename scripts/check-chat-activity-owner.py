#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-tokenstat-source-available
"""Exercise the production activity reader across owner and refresh races."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / 'apps/mac/Sources/Features/Workspaces/Chat/ChatActivityView.swift').read_text()


def declaration(signature):
    start = source.index(signature)
    brace = source.index('{', start)
    end, depth = brace + 1, 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    return source[start:end]


pieces = [r'''import Foundation
// Keep snapshot age deterministic while the runner schedules other work.
enum ProcessInfo {
    struct Clock { let systemUptime: TimeInterval = 1000 }
    static let processInfo = Clock()
}
struct WorkReference: Hashable { var scope = "account"; var itemID: String? = "chat" }
struct Conversation { var backend = "codex"; var model: String? = "model"; var runRevision: UInt64? = 1; var running = true }
enum BridgeError: Error { case core(String, String) }
@MainActor final class WorkSessionContext { static let shared = WorkSessionContext(); var generation: UInt64 = 1 }
@MainActor enum WorkCacheAccess {
    static var readable = true
    static func canRead(_ reference: WorkReference) -> Bool { readable && reference.scope == "account" }
}
@MainActor enum Bridge {
    static var pending: CheckedContinuation<ChatInspection, Error>?
    static var calls = 0
    static func chatInspection(id: String, peer: String?) async throws -> ChatInspection {
        calls += 1
        return try await withCheckedThrowingContinuation { pending = $0 }
    }
}
@MainActor final class ChatModel {
    var currentReference: WorkReference? = WorkReference()
    var selected: Conversation? = Conversation()
    var selectionGeneration: UInt64 = 1
    var savedCopy: Bool?
    var peer: String? = "host"
    var activityRead: ChatActivityRead?
    var busy: Bool { selected?.running == true }
}
''']
pieces += [declaration(signature) for signature in [
    'enum ChatActivitySection:', 'struct ChatActivityDisclosureState {',
    'struct ChatActivityOwner:', 'struct ChatActivityRead {', '@MainActor final class ChatActivitySnapshots {', 'extension ChatModel {']]
pieces += [r'''
@main enum Tests {
    @MainActor static func settle() async { for _ in 0..<100 { await Task.yield() } }
    @MainActor static func request() async -> CheckedContinuation<ChatInspection, Error> {
        for _ in 0..<10000 { if Bridge.pending != nil { break }; await Task.yield() }
        guard let next = Bridge.pending else { preconditionFailure("Activity request did not start") }
        Bridge.pending = nil
        return next
    }
    @MainActor static func main() async throws {
        var disclosure = ChatActivityDisclosureState()
        precondition(!disclosure.isExpanded(.plan, requested: nil, hasContent: false))
        precondition(disclosure.isExpanded(.plan, requested: nil, hasContent: true),
                     "A newly reported plan opens automatically")
        disclosure.setExpanded(false, for: .plan)
        precondition(!disclosure.isExpanded(.plan, requested: nil, hasContent: true),
                     "Refresh cannot override a manual collapse")
        disclosure.setExpanded(true, for: .plan)
        precondition(disclosure.isExpanded(.plan, requested: nil, hasContent: false))
        let focused = ChatActivityDisclosureState()
        precondition(focused.isExpanded(.goal, requested: .goal, hasContent: false))
        precondition(!focused.isExpanded(.plan, requested: .goal, hasContent: true),
                     "Explicit commands focus only their requested section")
        let wire = Data(#"{"backend":"codex","model":"model","tools":null,"usedTools":[],"mcpServers":[],"mcpReported":false,"currentRun":true,"activity":{"goal":null,"plan":[],"agents":[{"id":"worker","status":"running","source":"agent"}],"goalReported":false,"planReported":false,"agentsReported":true,"partial":false,"live":true}}"#.utf8)
        let report = try JSONDecoder().decode(ChatInspection.self, from: wire)
        for change in ["chat", "account", "session", "backend", "model", "run", "selection", "running", "saved", "access"] {
            let model = ChatModel()
            let task = Task { await model.watchActivity() }
            let next = await request()
            switch change {
            case "chat": model.currentReference?.itemID = "other"
            case "account": model.currentReference?.scope = "other"
            case "session": WorkSessionContext.shared.generation += 1
            case "backend": model.selected?.backend = "claude"
            case "model": model.selected?.model = "different"
            case "run": model.selected?.runRevision = 2
            case "selection": model.selectionGeneration += 1
            case "running": model.selected?.running = false
            case "saved": model.savedCopy = true
            default: WorkCacheAccess.readable = false
            }
            next.resume(returning: report)
            await task.value
            precondition(model.currentActivityRead?.inspection == nil, "Late activity escaped its captured \(change) owner")
            precondition(!model.activityIsLive)
            WorkCacheAccess.readable = true
        }
        let model = ChatModel()
        let retired = ChatModel()
        let retiredTask = Task { await retired.watchActivity() }
        let retiredReply = await request()
        retired.retireActivityRead()
        retiredReply.resume(returning: report)
        await retiredTask.value
        precondition(retired.currentActivityRead?.inspection == nil && !retired.activityIsLive,
                     "A response begun before backgrounding cannot reacquire live state")
        let task = Task { await model.watchActivity() }
        let next = await request()
        next.resume(returning: report)
        await settle()
        precondition(model.activityIsLive && model.inspectionIsLive && model.currentActivityRead?.inspection?.activity?.agents.count == 1)
        let olderHost = ChatModel()
        olderHost.selected?.runRevision = nil
        var oldReport = report
        oldReport.activity = nil
        olderHost.activityRead = ChatActivityRead(owner: olderHost.activityOwner, inspection: oldReport, loaded: true)
        precondition(olderHost.inspectionIsLive && !olderHost.activityIsLive,
                     "Older hosts can report live MCP connections without an activity payload")
        olderHost.retireActivityRead()
        precondition(!olderHost.inspectionIsLive && olderHost.currentActivityRead?.inspection != nil,
                     "A backgrounded MCP report must remain historical")
        olderHost.activityRead?.failed = false
        olderHost.selected?.running = false
        precondition(!olderHost.inspectionIsLive && olderHost.currentActivityRead == nil,
                     "Run transitions invalidate context even when older hosts omit runRevision")
        model.retireActivityRead()
        precondition(!model.activityIsLive && !model.inspectionIsLive, "Backgrounding must invalidate live state before an in-flight read returns")
        task.cancel(); await task.value
        precondition(!model.activityIsLive && model.currentActivityRead?.inspection != nil,
                     "Stopping visibility polling must revoke live state while retaining the report")
        model.selected?.running = false
        precondition(!model.activityIsLive, "A completed turn cannot keep subagents live")
        model.selected?.running = true
        model.activityRead?.failed = true
        precondition(!model.activityIsLive && !model.inspectionIsLive && model.currentActivityRead?.inspection != nil,
                     "A disconnected report stays readable without claiming live agents")
        model.selectionGeneration += 1
        precondition(model.currentActivityRead?.inspection != nil && !model.inspectionIsLive,
                     "Returning to a recent chat paints its cached inspector immediately, as historical data")
        let revisited = Task { await model.watchActivity() }
        let revisitReply = await request()
        precondition(model.currentActivityRead?.inspection != nil && !model.inspectionIsLive,
                     "Starting the fresh read must not blank a cached inspector or mark it live")
        revisitReply.resume(returning: report)
        await settle()
        precondition(model.inspectionIsLive, "Only a fresh matching reply can restore live status")
        revisited.cancel(); await revisited.value
        WorkSessionContext.shared.generation += 1
        precondition(model.currentActivityRead == nil,
                     "Neither a current report nor a cached report may cross a replacement login")
        let snapshots = ChatActivitySnapshots()
        var owner = model.activityOwner
        snapshots.store(report, for: owner, now: 100)
        owner.selection += 1
        precondition(snapshots.inspection(for: owner, now: 129.9) != nil,
                     "Selection changes alone do not discard an otherwise matching recent snapshot")
        precondition(snapshots.inspection(for: owner, now: 130) == nil
            && snapshots.inspection(for: owner, now: 99) == nil, "Expired or clock-reversed snapshots are not restored")
        for change in ["session", "model", "run", "running", "backend", "account", "saved"] {
            var changed = owner
            switch change {
            case "session": changed.session += 1
            case "model": changed.model = "different"
            case "run": changed.revision = 200
            case "running": changed.running = false
            case "backend": changed.backend = "claude"
            case "account": changed.reference?.scope = "other"
            default: changed.saved = true
            }
            precondition(snapshots.inspection(for: changed, now: 101) == nil,
                         "Inspector snapshot crossed its \(change) boundary")
        }
        var idle = owner
        idle.running = false
        snapshots.store(report, for: idle, now: 100)
        precondition(snapshots.idleRefreshDelay(for: idle, now: 101) == 4)
        precondition(snapshots.idleRefreshDelay(for: idle, now: 105) == 0)
        precondition(snapshots.idleRefreshDelay(for: idle, now: 99) == 0)
        precondition(snapshots.idleRefreshDelay(for: owner, now: 101) == 0)
        let idleModel = ChatModel()
        idleModel.selected?.running = false
        let idleTask = Task { await idleModel.watchActivity() }
        let idleReply = await request()
        idleReply.resume(returning: report)
        await settle()
        idleTask.cancel()
        await idleTask.value
        let count = Bridge.calls
        for _ in 0..<12 {
            idleModel.selectionGeneration += 1
            let reopen = Task { await idleModel.watchActivity() }
            while idleModel.activityRead?.owner != idleModel.activityOwner { await Task.yield() }
            precondition(idleModel.currentActivityRead?.inspection != nil && !idleModel.inspectionIsLive)
            precondition(Bridge.calls == count, "Returning to a recently inspected idle chat repeated its request")
            reopen.cancel()
            await reopen.value
        }
        idleModel.selected?.runRevision = 100
        let revised = Task { await idleModel.watchActivity() }
        let revisedReply = await request()
        revisedReply.resume(returning: report)
        await settle()
        revised.cancel()
        await revised.value
        let firstOwner = owner
        for index in 0..<9 {
            owner.reference?.itemID = "cached-\(index)"
            snapshots.store(report, for: owner, now: 101)
        }
        precondition(snapshots.inspection(for: firstOwner, now: 102) == nil
            && snapshots.inspection(for: owner, now: 102) != nil, "Only eight recent inspector snapshots are retained")
        let saved = ChatModel(); saved.savedCopy = true
        let before = Bridge.calls
        await saved.watchActivity()
        precondition(Bridge.calls == before && saved.currentActivityRead?.loaded == true,
                     "Saved chats must not fetch current backend state")
        print("Chat activity: late owner/account/backend/model/run rejection, saved copies and stale live status passed")
    }
}
''']
with tempfile.TemporaryDirectory(prefix='tokenstat-activity-owner-') as directory:
    directory = Path(directory)
    fixture = directory / 'Check.swift'
    fixture.write_text('\n'.join(pieces))
    subprocess.run(['swiftc', '-parse-as-library', '-swift-version', '5', '-module-cache-path', str(directory / 'cache'),
                    str(fixture), str(root / 'apps/mac/Sources/Bridge/ChatInspection.swift'), str(root / 'apps/mac/Sources/Bridge/SessionIdentities.swift'), '-o', str(directory / 'check')], check=True)
    subprocess.run([str(directory / 'check')], check=True)
