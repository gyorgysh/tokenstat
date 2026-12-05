#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-tokenstat-source-available
"""Exercise the production recovery and warm transcript caches."""
from pathlib import Path
import subprocess
import tempfile
import sys

mode = sys.argv[1] if len(sys.argv) > 1 else None
benchmark = mode in ('--benchmark', '--warm-fold-benchmark')
root = Path(sys.argv[2]).resolve() if benchmark and len(sys.argv) > 2 else Path(__file__).resolve().parents[2]
chat = root / 'apps/mac/Sources/Features/Workspaces/Chat'
source = (chat / 'ChatModel.swift').read_text()
recovery = source[source.index('    private var signInRecovery:'):source.index('    var signInQueuedMessage:')]
outgoing = source[source.index('    private(set) var outgoing:'):source.index('    var approvals:')]
queued_getter = source[source.index('    var signInQueuedMessage:'):source.index('    var signInGateRowID:')]
key = source[source.index('    private struct DisplayKey:'):source.index('    private var displayCache:')]
preview_fold = source[source.index('    private struct PreviewFoldKey:'):source.index('    @ObservationIgnored private var previewReads:')]
preview_visibility = source[source.index('    var isShowingCachedTranscript:'):source.index('    private struct ChangesKey:')]
presentation = source[source.index('    var transcriptItems:'):source.index('    private(set) var groupsOpen')]
fold_state = source[source.index('    private struct FoldKey:'):source.index('    @discardableResult\n    private func stageOutgoing')]
identity_start = source.find('private extension ChatDisplayItem {\n    static func matchesPreview(')
identity = source[identity_start:] if identity_start >= 0 else ''
auth = (chat / 'ChatAuthenticationFailure.swift').read_text().replace(
    'enum ChatAuthenticationFailure {', 'enum ChatAuthenticationFailure {\n    static var computations = 0')
signature = '    static func latestRecovery(in items: [ChatDisplayItem], backend: String) -> Recovery? {'
assert auth.count(signature) == 1
auth = auth.replace(signature, signature + '\n        computations += 1')
fixture = r'''
import Foundation
import Observation
#if canImport(Darwin)
import Darwin
#endif
struct ChatAttachment: Hashable {
    var id: String
    var name: String = ""
    var mediaType: String?
    var toolCallId: String?
}
struct ChatApproval: Hashable { var id: String; var decision: String? }
struct Conversation { var id: String; var backend: String; var running = false }
struct ChatQueuedMessage {
    enum Delivery { case waiting, sending }
    var id: String
    var signInBackend: String?
    var delivery: Delivery
    var text = ""
    var attachments: [ChatAttachment] = []
}
final class Changes: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func note() { lock.lock(); count += 1; lock.unlock() }
    func reset() { lock.lock(); count = 0; lock.unlock() }
    var value: Int { lock.lock(); defer { lock.unlock() }; return count }
}
@Observable @MainActor final class Model {
    var selected: Conversation? = Conversation(id: "one", backend: "claude")
    var displayRevision: UInt64 = 0
    private var displayCache: [ChatDisplayItem] = []
    @ObservationIgnored private var displayKey: DisplayKey?
    var savedCopy: String?
    var recentMessagePreview: [ChatDisplayItem] = [] { didSet { previewRevision &+= 1 } }
    @ObservationIgnored private var previewRevision: UInt64 = 0
    var selectionGeneration: UInt64 = 1
    var openingConversation = false
    var holdsPreviewOffline = false
    var groupsOpen = false
    var toggledGroups: Set<String> = []
    var queued: [ChatQueuedMessage] = []
    var owns = true
    @ObservationIgnored var ownershipReads = 0
    private var ownsQueue: Bool { ownershipReads += 1; return owns }
OUTGOING
KEY
RECOVERY
QUEUED
PREVIEW_FOLD_STATE
PREVIEW_VISIBILITY
PRESENTATION_BODY
DISPLAY_FOLD_STATE
    private var coalescedItems: [ChatDisplayItem] { displayCache }
    var displayItems: [ChatDisplayItem] { displayCache + outgoing }
    func read() -> ChatAuthenticationFailure.Recovery? { signInRecovery }
    func setRows(_ rows: [ChatDisplayItem], epoch: UInt64) {
        displayCache = rows
        displayKey = DisplayKey(epoch: epoch, count: rows.count, firstSeq: nil,
                                lastSeq: nil, backend: selected?.backend, running: selected?.running == true)
        foldKey = nil
        displayRevision &+= 1
    }
    func clearRows() { displayCache = []; displayKey = nil }
    func stage(_ rows: [ChatDisplayItem]) { outgoing = rows }
}
final class ChatDetailPreference {
    static let shared = ChatDetailPreference()
    var level: ChatDetail = .standard
}
@main struct Test {
    @MainActor static func warmFoldPromotion() {
        let prompt = ChatDisplayItem(id: "prompt", kind: .user("Render a chart"))
        let text = (0..<120).map { "Paragraph \($0) with a stable continuation." }.joined(separator: "\n\n")
            + "\n\n```tokenstat-chart\n{}\n```\n\nCaf\u{e9}"
        let edited = "Z" + text.dropFirst()
        assert(edited.utf8.count == text.utf8.count && edited.suffix(48) == text.suffix(48))

        func rows(_ text: String) -> [ChatDisplayItem] {
            [prompt, ChatDisplayItem(id: "reply", kind: .assistant(text, backend: "codex"))]
        }
        func handoff(_ authoritative: String, revise: (Model) -> Void = { _ in })
            -> (cached: [ChatDisplayItem], live: [ChatDisplayItem]) {
            let model = Model()
            model.openingConversation = true
            model.recentMessagePreview = rows(text)
            let cached = model.transcriptItems
            assert(cached.contains { $0.part != nil }, "fixture must exercise cached reply splitting")
            model.setRows(rows(authoritative), epoch: 1)
            revise(model)
            model.openingConversation = false
            return (cached, model.transcriptItems)
        }
        let exact = handoff(String(decoding: Array(text.utf8), as: UTF8.self))
        assert(sameStorage(exact.cached, exact.live), "identical authoritative rows reuse the mounted preview array")

        let changed = handoff(edited)
        assert(!sameStorage(changed.cached, changed.live))
        assert(changed.live.contains { $0.part?.reply == edited }, "authoritative text replaces a same-length, same-tail cached reply")

        let decomposed = String(text.dropLast()) + "e\u{301}"
        assert(decomposed == text && !decomposed.utf8.elementsEqual(text.utf8))
        let normalized = handoff(decomposed)
        assert(!sameStorage(normalized.cached, normalized.live))
        assert(normalized.live.contains { $0.part?.reply.utf8.elementsEqual(decomposed.utf8) == true },
               "copyable replies keep the authoritative UTF-8 bytes even when Swift strings compare equal")

        let stale = handoff(text) { $0.selectionGeneration += 1 }
        assert(!sameStorage(stale.cached, stale.live), "prepared rows cannot cross selection generations")
        let running = handoff(text) { $0.selected?.running = true }
        assert(!sameStorage(running.cached, running.live), "running authority uses the live fold")
    }

    static func sameStorage(_ cached: [ChatDisplayItem], _ live: [ChatDisplayItem]) -> Bool {
        cached.count == live.count && cached.withUnsafeBufferPointer { before in
            live.withUnsafeBufferPointer { after in before.baseAddress == after.baseAddress }
        }
    }

    @MainActor static func warmFoldMetadata() {
        func rows(_ value: String) -> [ChatDisplayItem] {
            let path = "/workspace/\(value).swift"
            return [
                ChatDisplayItem(id: value, kind: .user("opening")),
                ChatDisplayItem(id: "tool", kind: .tool(.init(callId: "call", verb: "Read", target: path,
                    running: false, failed: false, startedAtMs: 0, snippet: []))),
                ChatDisplayItem(id: "output", kind: .tool(.init(callId: "call", verb: "Bash", target: "ls",
                    running: false, failed: false, detail: value, startedAtMs: 0, snippet: []))),
                ChatDisplayItem(id: "snippet", kind: .tool(.init(callId: "call", verb: "Bash", target: "pwd",
                    running: false, failed: false, startedAtMs: 0, snippet: [value]))),
                ChatDisplayItem(id: "edit", kind: .edit(.init(path: path, added: 1, removed: 0, patch: "+text",
                    revision: 1, running: false, failed: false, startedAtMs: 0))),
                ChatDisplayItem(id: "changes", kind: .changes(.init(id: "changes", files: [.init(path: path, added: 1, removed: 0)]))),
                ChatDisplayItem(id: "asset", kind: .attachment(.init(id: "asset", name: value + ".png", mediaType: "image/png"))),
                ChatDisplayItem(id: "plan", kind: .plan([.init(text: value, status: "completed")]))
            ]
        }
        func reused(_ cached: ChatDisplayItem, _ authoritative: ChatDisplayItem) -> Bool {
            let prompt = ChatDisplayItem(id: "opening", kind: .user("Show these details"))
            let model = Model()
            model.openingConversation = true
            model.recentMessagePreview = [prompt, cached]
            let preview = model.transcriptItems
            model.setRows([prompt, authoritative], epoch: 1)
            model.openingConversation = false
            return sameStorage(preview, model.transcriptItems)
        }
        for (cached, authoritative) in zip(rows("Caf\u{e9}"), rows("Cafe\u{301}")) {
            assert(cached == authoritative)
            assert(reused(cached, cached))
            assert(!reused(cached, authoritative),
                   "row \(cached.id) must keep authoritative ids, paths and output bytes")
        }
        let approval = ChatDisplayItem(id: "approval", kind: .approval(.init(id: "approval")))
        assert(!reused(approval, approval),
               "interactive nested payloads must retain the authoritative fold")
    }

    @MainActor static func benchmarkWarmFold() {
        func clock() -> UInt64 {
            #if canImport(Darwin)
            clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            #else
            DispatchTime.now().uptimeNanoseconds
            #endif
        }
        func input() -> [ChatDisplayItem] {
            var result: [ChatDisplayItem] = []
            for turn in 0..<8 {
                let root = "/workspace/module-\(turn)"
                result.append(.init(id: "prompt-\(turn)", kind: .user("Review the changes to \(root) and describe the result.")))
                for tool in 0..<4 {
                    let detail = "\(root)/Sources/File\(tool).swift\nfunc build() throws {\n    try validate()\n}"
                    result.append(.init(id: "read-\(turn)-\(tool)", kind: .tool(.init(
                        callId: "call-\(turn)-\(tool)", verb: "Read", target: "\(root)/Sources/File\(tool).swift",
                        running: false, failed: false, detail: detail, startedAtMs: 10, endedAtMs: 70,
                        snippet: ChatToolState.makeSnippet(verb: "Read", detail: detail)))))
                }
                let reply = (0..<115).map { "Section \($0) of the \(turn) review considers scope, output, and recovery." }.joined(separator: "\n\n")
                result.append(.init(id: "reply-\(turn)", kind: .assistant(reply, backend: "codex")))
            }
            return result
        }
        let preview = input(), authoritative = input()
        func time(promote: Bool) -> (milliseconds: Double, rows: [ChatDisplayItem]) {
            let model = Model()
            model.openingConversation = true
            model.recentMessagePreview = preview
            let cached = model.transcriptItems
            model.setRows(authoritative, epoch: 1)
            if !promote { model.selectionGeneration += 1 }
            model.openingConversation = false
            let start = clock()
            let live = model.transcriptItems
            let elapsed = Double(clock() - start) / 1_000_000
            precondition(sameStorage(cached, live) == promote)
            return (elapsed, live)
        }
        var promoted: [Double] = [], refolded: [Double] = []
        for round in 0..<32 {
            let retained, rebuilt: (milliseconds: Double, rows: [ChatDisplayItem])
            if round.isMultiple(of: 2) {
                retained = time(promote: true)
                rebuilt = time(promote: false)
            } else {
                rebuilt = time(promote: false)
                retained = time(promote: true)
            }
            precondition(retained.rows == rebuilt.rows)
            promoted.append(retained.milliseconds)
            refolded.append(rebuilt.milliseconds)
        }
        func stats(_ samples: [Double]) -> [String: Double] {
            let ordered = samples.sorted()
            return ["p50_ms": ordered[15], "p95_ms": ordered[30]]
        }
        let report: [String: Any] = ["input_rows": preview.count, "samples": promoted.count,
            "promoted": stats(promoted), "refolded": stats(refolded)]
        print(String(data: try! JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]), encoding: .utf8)!)
    }

    @MainActor static func main() {
        if CommandLine.arguments.contains("--warm-fold-benchmark") {
            benchmarkWarmFold()
            return
        }
        if CommandLine.arguments.contains("--benchmark") {
            let model = Model()
            var rows: [ChatDisplayItem] = []
            for turn in 0..<40 {
                rows.append(ChatDisplayItem(id: "p\(turn)", kind: .user("prompt")))
                for step in 0..<29 {
                    rows.append(ChatDisplayItem(id: "r\(turn)-\(step)", kind: .assistant("A completed agent step.", backend: "claude")))
                }
            }
            rows.append(ChatDisplayItem(id: "fail", kind: .failed("Claude Code is not signed in on this computer.")))
            model.setRows(rows, epoch: 1)
            var times: [Double] = []
            var checksum = 0
            for _ in 0..<21 {
                let start = ProcessInfo.processInfo.systemUptime
                for _ in 0..<100 { checksum += model.read()?.failureID.count ?? 0 }
                times.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
            }
            times.sort()
            let report: [String: Any] = ["rows": rows.count, "reads_per_sample": 100,
                "samples": times.count, "median_ms": times[times.count / 2],
                "p95_ms": times[Int(Double(times.count - 1) * 0.95)], "checksum": checksum]
            print(String(data: try! JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]), encoding: .utf8)!)
            return
        }
        let model = Model()
        for _ in 0..<1000 { assert(model.signInQueuedMessage == nil) }
        assert(model.ownershipReads == 0, "empty queues need no ownership lookup")
        model.queued = [.init(id: "other", signInBackend: "codex", delivery: .waiting)]
        assert(model.signInQueuedMessage == nil && model.ownershipReads == 0)
        model.queued.append(.init(id: "in-flight", signInBackend: "claude", delivery: .sending))
        assert(model.signInQueuedMessage == nil && model.ownershipReads == 0)
        model.queued.append(.init(id: "sign-in", signInBackend: "claude", delivery: .waiting))
        assert(model.signInQueuedMessage?.id == "sign-in" && model.ownershipReads == 1)
        model.owns = false
        assert(model.signInQueuedMessage == nil, "matching sends still require ownership")
        model.owns = true
        let queueChanges = Changes()
        withObservationTracking { _ = model.signInQueuedMessage } onChange: { queueChanges.note() }
        model.owns = false
        assert(queueChanges.value == 1, "matching sends observe ownership changes")
        model.queued = []
        queueChanges.reset()
        withObservationTracking { _ = model.signInQueuedMessage } onChange: { queueChanges.note() }
        model.queued.append(.init(id: "new", signInBackend: "claude", delivery: .waiting))
        assert(queueChanges.value == 1, "empty queues observe new messages")
        model.queued = []
        model.owns = true
        let prompt = ChatDisplayItem(id: "prompt", kind: .user("hello"))
        let failed = ChatDisplayItem(id: "failed", kind: .failed("Claude Code is not signed in on this computer."))
        model.setRows([prompt, failed], epoch: 1)
        assert(model.read()?.failureID == "failed")
        let built = ChatAuthenticationFailure.computations
        assert(built == 1, "the counter observes the production recovery function")
        for _ in 0..<1000 { assert(model.read()?.failureID == "failed") }
        assert(ChatAuthenticationFailure.computations == built, "unchanged rows reuse recovery")
        model.stage([ChatDisplayItem(id: "next", kind: .user("new prompt"))])
        assert(model.read() == nil, "optimistic prompt retires old recovery")
        let missing = ChatAuthenticationFailure.computations
        for _ in 0..<1000 { assert(model.read() == nil) }
        assert(ChatAuthenticationFailure.computations == missing, "nil is cached too")
        model.stage([])
        assert(model.read()?.failureID == "failed")
        model.selected?.backend = "codex"
        assert(model.read() == nil, "handoff cannot reuse another backend's failure")
        model.selected?.backend = "claude"
        model.setRows([prompt, failed], epoch: 2)
        assert(model.read()?.failureID == "failed")
        let changes = Changes()
        withObservationTracking { _ = model.read() } onChange: { changes.note() }
        model.stage([ChatDisplayItem(id: "third", kind: .user("third prompt"))])
        assert(changes.value == 1, "cache hits still observe optimistic prompts")
        assert(model.read() == nil)
        model.stage([])
        assert(model.read()?.failureID == "failed")
        changes.reset()
        withObservationTracking { _ = model.read() } onChange: { changes.note() }
        model.clearRows()
        assert(changes.value == 1 && model.read() == nil, "clearing the window invalidates a cached recovery")
        model.selected = nil
        assert(model.read() == nil)
        model.selected = Conversation(id: "other", backend: "claude")
        model.setRows([prompt, failed], epoch: 2)
        assert(model.read()?.failureID == "failed")
        warmFoldPromotion()
        warmFoldMetadata()
        print("Production recovery cache, observation invalidation, and warm transcript promotion passed")
    }
}
'''.replace('OUTGOING', outgoing).replace('KEY', key).replace('RECOVERY', recovery).replace('QUEUED', queued_getter)
fixture = (fixture.replace('PREVIEW_FOLD_STATE', preview_fold).replace('PREVIEW_VISIBILITY', preview_visibility)
           .replace('PRESENTATION_BODY', presentation).replace('DISPLAY_FOLD_STATE', fold_state))
with tempfile.TemporaryDirectory(prefix='tokenstat-recovery-cache-') as directory:
    path = Path(directory)
    (path / 'Fixture.swift').write_text(fixture + '\n' + identity)
    (path / 'Authentication.swift').write_text(auth)
    subprocess.run(['swiftc', '-O' if benchmark else '-Onone', '-parse-as-library', '-swift-version', '5',
                    '-module-cache-path', str(path / 'ModuleCache'),
                    str(path / 'Fixture.swift'), str(path / 'Authentication.swift'),
                    str(chat / 'ChatDisplayItem.swift'), str(chat / 'ChatTranscriptFold.swift'), str(chat / 'ChatImageGrouping.swift'),
                    str(chat / 'ChatQuestion.swift'), str(root / 'apps/mac/Sources/Design/L10n.swift'),
                    '-o', str(path / 'test')], check=True)
    subprocess.run([str(path / 'test')] + ([mode] if benchmark else []), check=True)
