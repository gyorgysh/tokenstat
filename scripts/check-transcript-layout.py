#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-tokenstat-source-available
"""Check transcript follow and deferred scrolling using the production Swift types.

Run on macOS with the Swift toolchain. No app, host daemon, or signing needed.
"""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / "apps/mac/Sources/Features/Workspaces/Chat/TranscriptFollow.swift").read_text()
metrics = source[source.index("struct TranscriptMetrics:"):source.index("@available(macOS 15.0")]
follow = source[source.index("@Observable\nfinal class TranscriptFollowState"):source.index("struct ChatScrollContentKey:")]
delivery = source[source.index("final class TranscriptScrollDelivery"):source.index("/// Report where the transcript is scrolled,")]
slice = source[source.index("enum TranscriptSlice"):source.index("struct TranscriptMetrics:")]
mounts_start = source.index("@MainActor\nfinal class TranscriptRowMounts")
mounts_end = source.index("\nextension View {", mounts_start)
row_mounts = source[mounts_start:mounts_end].replace("CGRect", "CoreGraphics.CGRect")
window = source[source.index("final class TranscriptWindow {"):source.index("/// What the top of a transcript")]
anchor = (root / "apps/mac/Sources/Features/Workspaces/Chat/TranscriptAnchor.swift").read_text()
anchor = anchor.split("import SwiftUI\n", 1)[1]
load_earlier = source[source.index("@MainActor\nfunc loadEarlier("):]
tests = r'''
@MainActor final class ChatModel {
    var selectionGeneration: UInt64 = 1
    var hasEarlier = true
    var displayItems: [Int] = []
    var advances = true

    func loadEarlier(waitToPrepend: (() async -> Bool)?, beforePrepend: () -> Void,
                     afterPrepend: () -> Void) async -> Bool {
        advances
    }
}

let pagingWindow = TranscriptWindow()
var archiveRequests: [Bool] = []
var sliceReveals = 0
pagingWindow.requestEarlier = { archiveRequests.append($0) }
pagingWindow.revealEarlier = { sliceReveals += 1 }
pagingWindow.hasHiddenEarlierRows = true
pagingWindow.canPage = { false }
pagingWindow.ask()
assert(archiveRequests.isEmpty && sliceReveals == 0, "automatic paging needs resting geometry")
pagingWindow.requestArchivePage()
pagingWindow.requestArchivePage()
assert(archiveRequests == [true] && sliceReveals == 0, "a press claims one archive page without waiting for geometry or cached slice state")
pagingWindow.fetching = false
pagingWindow.active = false
pagingWindow.requestArchivePage()
assert(archiveRequests == [true], "a departed transcript cannot request another page")
pagingWindow.active = true
pagingWindow.requestArchivePage()
assert(archiveRequests == [true, true], "a remounted transcript can page again")

@MainActor func checkEmptyHistoryPage() async {
    let model = ChatModel()
    let window = TranscriptWindow()
    var requests: [Bool] = []
    window.requestEarlier = { requests.append($0) }
    window.requestArchivePage()
    await loadEarlier(model, window: window, manual: true)
    assert(requests == [true, true], "one press must continue past an empty page with an advancing cursor")
    model.advances = false
    await loadEarlier(model, window: window, manual: true)
    assert(requests == [true, true] && !window.fetching, "a failed request must release its claim without retrying")
    window.requestArchivePage()
    assert(requests == [true, true, true], "the reader can retry a failed request")
}
@MainActor func checkRowMounts() {
    let mounts = TranscriptRowMounts()
    let older = TranscriptRowMounts.Row()
    older.frame = CoreGraphics.CGRect(x: 0, y: 800, width: 200, height: 40)
    mounts.appeared(older)
    assert(!mounts.showsRows(viewportHeight: 400), "early geometry must be retained when the row mounts")
    let replacement = TranscriptRowMounts.Row()
    replacement.frame = CoreGraphics.CGRect(x: 0, y: 100, width: 200, height: 40)
    mounts.appeared(replacement)
    mounts.disappeared(older)
    assert(mounts.showsRows(viewportHeight: 400), "a departing row must not erase a replacement's frame")
    replacement.frame = CoreGraphics.CGRect(x: 0, y: 450, width: 200, height: 40)
    assert(!mounts.showsRows(viewportHeight: 400))
}
MainActor.assumeIsolated { checkRowMounts() }
func metrics(_ top: CGFloat, _ height: CGFloat = 1000) -> TranscriptMetrics {
    TranscriptMetrics(distanceFromTop: top, distanceFromBottom: height - top - 400,
                      contentHeight: height, viewportHeight: 400)
}
func drain() { RunLoop.main.run(until: Date().addingTimeInterval(0.03)) }
let delivery = TranscriptScrollDelivery()
var received: [Int] = []
for value in 0..<100 { delivery.submit { received.append(value) } }
assert(received.isEmpty, "must not scroll inside the geometry callback")
drain()
assert(received == [99], "only the newest pending correction should execute")
var depth = 0
var maxDepth = 0
func receive(_ value: Int) {
    depth += 1
    maxDepth = max(depth, maxDepth)
    received.append(value)
    if value == 100 { delivery.submit { receive(101) } }
    depth -= 1
}
delivery.submit { receive(100) }
drain()
assert(received == [99, 100, 101] && maxDepth == 1, "corrections must not re-enter layout")
delivery.submit { receive(102) }
delivery.cancel()
drain()
assert(received == [99, 100, 101], "cancelled corrections must not execute")
delivery.submit { receive(103) }
drain()
assert(received.last == 103, "delivery must work after cancellation")

for driven in [false, true] {
    let state = TranscriptFollowState()
    state.note(metrics(600))
    if driven { state.markDriven() }
    state.note(metrics(500))
    assert(!state.pinned && state.showJump, "one wheel tick must release follow")
}
// Native trace: appending a row in a 150-row slice moved the anchor up
// 54 points at an unchanged height. Neither pane received a scroll event.
func native(_ top: CGFloat, _ height: CGFloat, _ bottom: CGFloat,
            scrolling: Bool, viewport: CGFloat = 519) -> TranscriptMetrics {
    TranscriptMetrics(distanceFromTop: top, distanceFromBottom: bottom,
                      contentHeight: height, viewportHeight: viewport,
                      readerIsScrolling: scrolling)
}
let anchor = TranscriptFollowState()
anchor.note(native(6688.1176, 7240, 32.8824, scrolling: false))
var anchorPins = 0
anchor.repin = { anchorPins += 1; return true }
anchor.note(native(6688, 7270, 63, scrolling: false))
anchor.note(native(6634, 7270, 117, scrolling: false))
assert(anchor.pinned && !anchor.showJump, "layout anchor adjustment must not stop following")
assert(!anchor.scrolling, "layout adjustments must not cycle the reader-only scroll state")
drain()
assert(anchorPins == 1, "anchor adjustment must coalesce with the growth correction")
anchor.note(native(6751, 7270, 0, scrolling: false))
assert(anchor.atEnd && anchor.pinned)

for driven in [false, true] {
    let gesture = TranscriptFollowState()
    gesture.note(native(6751, 7270, 0, scrolling: false))
    if driven { gesture.markDriven() }
    gesture.note(native(6651, 7270, 100, scrolling: true))
    assert(!gesture.pinned && gesture.showJump, "native scroll must release follow, including during a pin")
    assert(gesture.scrolling, "a real gesture gates row hit testing and anchor measurement")
    gesture.note(native(6751, 7270, 0, scrolling: true))
    assert(gesture.pinned && !gesture.showJump, "scrolling back to the bottom must resume follow")
}
let dockedWheel = TranscriptFollowState()
dockedWheel.note(native(6751, 7270, 0, scrolling: false))
var dockedPins = 0
dockedWheel.repin = { dockedPins += 1; return true }
dockedWheel.releaseForReaderWheel()
assert(!dockedWheel.pinned && dockedWheel.abandoned, "a trackpad wheel drops the pin before geometry")
dockedWheel.note(native(6651, 7270, 100, scrolling: false))
drain()
assert(dockedPins == 0 && dockedWheel.showJump && !dockedWheel.pinned,
       "an idle phase after that wheel must not pin the reader back to the end")
dockedWheel.note(native(6751, 7270, 0, scrolling: true))
assert(dockedWheel.pinned && !dockedWheel.showJump, "scrolling back down still resumes follow")

let growingRetreat = TranscriptFollowState()
growingRetreat.note(native(6751, 7270, 0, scrolling: false))
var pinsDuringRetreat = 0
growingRetreat.repin = { pinsDuringRetreat += 1; return true }
growingRetreat.note(native(6751, 7278, 8, scrolling: false))
growingRetreat.note(native(6747, 7281, 15, scrolling: true))
growingRetreat.note(native(6761, 7281, 1, scrolling: false))
drain()
assert(!growingRetreat.pinned && pinsDuringRetreat == 0,
       "growth must not mask the first upward gesture or rearm follow through layout")
growingRetreat.note(native(6762, 7281, 0, scrolling: true))
assert(growingRetreat.pinned, "a deliberate scroll down resumes following")

let settlingAnchor = TranscriptFollowState()
settlingAnchor.note(native(6751, 7270, 0, scrolling: false))
settlingAnchor.settle(true)
settlingAnchor.note(native(6651, 7270, 100, scrolling: false))
assert(!settlingAnchor.abandoned, "layout correction must not abandon opening")
settlingAnchor.note(native(6551, 7270, 200, scrolling: true))
assert(settlingAnchor.abandoned, "native scrollback must interrupt opening")

let nativePause = TranscriptFollowState()
nativePause.note(native(6751, 7270, 0, scrolling: false))
nativePause.pause()
nativePause.note(native(6752, 7271, 0, scrolling: false))
assert(nativePause.paused && !nativePause.pinned, "layout motion at the end must not clear a manual pause")
nativePause.note(native(6751, 7270, 0, scrolling: true))
assert(!nativePause.paused && nativePause.pinned, "a reader returning to the end clears a manual pause")

let resize = TranscriptFollowState()
resize.note(native(6751, 7270, 0, scrolling: false))
var resizePins = 0
resize.repin = { resizePins += 1; return true }
resize.note(native(6751, 7270, 119, scrolling: false, viewport: 400))
drain()
assert(resize.pinned && resizePins == 1, "viewport shrink must preserve follow")

let openingLayout = TranscriptFollowState()
openingLayout.resetViewport()
openingLayout.settle(true)
assert(!openingLayout.exactlyAtEnd, "an unmeasured viewport must not reveal the transcript")
var openingPins = 0
openingLayout.repin = { openingPins += 1; return true }
openingLayout.note(native(6751, 7270, 0, scrolling: false))
let firstBottomLayout = openingLayout.layoutRevision
assert(openingLayout.exactlyAtEnd)
openingLayout.note(native(6751, 7270, 0, scrolling: false))
assert(openingLayout.layoutRevision == firstBottomLayout, "unchanged geometry is one stable layout")
openingLayout.note(native(6751, 7270, 12, scrolling: false, viewport: 507))
assert(!openingLayout.exactlyAtEnd && openingLayout.layoutRevision != firstBottomLayout,
       "a composer resize invalidates the measured bottom even within the follow threshold")
drain()
assert(openingPins == 0, "the opening task alone must correct the viewport")

let reachedAfterResize = TranscriptFollowState()
reachedAfterResize.note(native(6751, 7270, 0, scrolling: false))
var unnecessaryPins = 0
reachedAfterResize.repin = { unnecessaryPins += 1; return true }
reachedAfterResize.note(native(6751, 7270, 12, scrolling: false, viewport: 507))
reachedAfterResize.note(native(6763, 7270, 0, scrolling: false, viewport: 507))
drain()
assert(unnecessaryPins == 0, "a delayed small correction is obsolete once layout reaches the bottom")

// A completed row can shrink while its old offset lies beyond the whole
// document. The clamped bottom distance is zero, but nothing intersects the
// viewport. Correct once, without interpreting a real gesture as layout.
let belowContent = TranscriptFollowState()
belowContent.note(native(600, 1000, 0, scrolling: false, viewport: 400))
var recoveryPins = 0
belowContent.repin = { recoveryPins += 1; return true }
belowContent.note(native(600, 500, 0, scrolling: false, viewport: 400))
assert(!belowContent.atEnd, "a viewport below all content is not at the end")
assert(!belowContent.exactlyAtEnd, "a clamped gap cannot make a blank viewport ready")
drain()
assert(recoveryPins == 1, "a following reader must recover from a blank viewport")
belowContent.note(native(100, 500, 0, scrolling: false, viewport: 400))
assert(belowContent.atEnd, "a valid bottom position ends recovery")

let interactingBelow = TranscriptFollowState()
interactingBelow.note(native(600, 1000, 0, scrolling: false, viewport: 400))
var interactionPins = 0
interactingBelow.repin = { interactionPins += 1; return true }
interactingBelow.note(native(600, 500, 0, scrolling: false, viewport: 400))
interactingBelow.note(native(605, 500, 0, scrolling: true, viewport: 400))
drain()
assert(interactionPins == 0, "a gesture must cancel a pending blank-viewport correction")
interactingBelow.note(native(605, 500, 0, scrolling: false, viewport: 400))
drain()
assert(interactionPins == 1, "correction may resume after interaction ends")

let pausedBelow = TranscriptFollowState()
pausedBelow.note(native(600, 1000, 0, scrolling: false, viewport: 400))
pausedBelow.pause()
var pausedRecoveryPins = 0
pausedBelow.repin = { pausedRecoveryPins += 1; return true }
pausedBelow.note(native(600, 500, 0, scrolling: false, viewport: 400))
drain()
assert(pausedRecoveryPins == 0 && pausedBelow.showJump, "a paused reader keeps control and can jump back")

let growth = TranscriptFollowState()
growth.note(metrics(600))
var repins = 0
growth.repin = { repins += 1; return true }
growth.note(metrics(600, 1100))
assert(growth.pinned && repins == 0, "growth must queue a correction without scrolling inline")
drain()
assert(repins == 1, "stationary growth must still follow")

// A large reply can finish measuring inside the 150 ms pin throttle. Its
// final geometry callback still needs a correction when no more text arrives.
growth.note(metrics(600, 1200))
RunLoop.main.run(until: Date().addingTimeInterval(0.2))
assert(repins == 2, "growth during the throttle must receive a trailing correction")

let reached = TranscriptFollowState()
reached.note(native(600, 1000, 0, scrolling: false))
var reachedPins = 0
reached.repin = { reachedPins += 1; return true }
reached.note(native(600, 1100, 100, scrolling: false))
drain()
reached.note(native(600, 1200, 200, scrolling: false))
reached.note(native(800, 1200, 0, scrolling: false))
RunLoop.main.run(until: Date().addingTimeInterval(0.2))
assert(reachedPins == 1, "arriving before a delayed correction must retire the extra walk")

let delayedPause = TranscriptFollowState()
delayedPause.note(native(600, 1000, 0, scrolling: false))
var delayedPins = 0
delayedPause.repin = { delayedPins += 1; return true }
delayedPause.note(native(600, 1100, 100, scrolling: false))
drain()
delayedPause.note(native(600, 1200, 200, scrolling: false))
delayedPause.pause()
RunLoop.main.run(until: Date().addingTimeInterval(0.2))
assert(delayedPins == 1, "pausing must cancel a throttled correction")

let bounded = TranscriptFollowState()
bounded.note(native(600, 1000, 0, scrolling: false))
var boundedPins = 0
bounded.repin = { boundedPins += 1; return true }
for index in 0..<12 {
    bounded.note(native(600, CGFloat(1100 + index * 100), CGFloat(100 + index * 100), scrolling: false))
    RunLoop.main.run(until: Date().addingTimeInterval(0.17))
}
assert(boundedPins == 6, "a nonconverging lazy stack must retain its six-walk limit")
bounded.note(native(600, 500, 0, scrolling: false, viewport: 400))
RunLoop.main.run(until: Date().addingTimeInterval(0.2))
assert(boundedPins == 7, "a blank viewport gets one rescue even after the ordinary budget is spent")
bounded.note(native(600, 500, 0, scrolling: false, viewport: 400))
RunLoop.main.run(until: Date().addingTimeInterval(0.2))
assert(boundedPins == 7, "a failed blank-viewport rescue must not loop")

let departed = TranscriptFollowState()
departed.note(metrics(600))
var unwanted = 0
departed.repin = { unwanted += 1; return true }
departed.note(metrics(600, 1100))
departed.note(metrics(500, 1100))
assert(!departed.pinned, "user motion must be tracked before deferred corrections execute")
drain()
assert(unwanted == 0, "a queued correction must not pull back a reader who left")

let paused = TranscriptFollowState()
paused.note(metrics(600))
paused.repin = { unwanted += 1; return true }
paused.note(metrics(600, 1100))
paused.pause()
drain()
assert(unwanted == 0, "pause must cancel pending corrections")

let estimate = TranscriptFollowState()
estimate.note(metrics(600))
estimate.note(metrics(500, 1100))
assert(estimate.pinned, "a single lazy-height correction must not release follow")

let restored = TranscriptFollowState()
restored.note(metrics(600))
restored.settle(true)
restored.pinned = false
restored.markDrivenInstant()
restored.note(metrics(500))
assert(!restored.abandoned, "measured reading restoration must not abandon itself")
restored.markDriven(duration: -1)
restored.note(metrics(400))
assert(restored.abandoned, "reader movement must still interrupt reading restoration")

let hidden = TranscriptFollowState()
hidden.note(metrics(600))
hidden.sliceHidesNewest = true
hidden.note(metrics(0, 400))
assert(!hidden.pinned && hidden.showJump, "a slice that hid the newest rows is not the end")

let replaced = TranscriptFollowState()
replaced.note(metrics(600))
assert(replaced.atEnd && replaced.pinned)
replaced.freeze()
replaced.active = true
replaced.resetViewport()
assert(!replaced.atEnd && replaced.pinned, "a new scroll view cannot inherit the old view's at-end measurement")
replaced.settle(true)
assert(!replaced.atEnd && !replaced.arrived, "opening must keep correcting until the new viewport reports its own geometry")
replaced.note(metrics(600))
assert(replaced.atEnd, "the replacement's own geometry can confirm arrival")
replaced.settle(false)

assert(TranscriptSlice.range(count: 10, olderOffset: 0) == 0..<10, "short lists are the whole list")
assert(TranscriptSlice.split((0..<10).map { ChatDisplayItem(id: "\($0)") }).measured.count == 10, "a few short rows are all measured")
assert(TranscriptSlice.split((0..<100).map { ChatDisplayItem(id: "\($0)") }).measured.count == 40, "many short rows stop at the tail cap")
assert(TranscriptSlice.split((0..<10).map { ChatDisplayItem(id: "\($0)", tailHeightFloor: 1200) }).measured.count == 2, "tall rows that cover the end need no more")
assert(TranscriptSlice.split((0..<10).map { ChatDisplayItem(id: "\($0)", tailHeightFloor: 5000) }).measured.count == 2, "the tail never drops below its minimum")
assert(TranscriptSlice.split([ChatDisplayItem(id: "only")]).measured.count == 1, "a one-row list is all tail")
assert(TranscriptSlice.measuredTailStart((0..<10).map { ChatDisplayItem(id: "\($0)", tailHeightFloor: 1200) }, whole: true) == 0, "a short settled slice is measured whole")
assert(TranscriptSlice.measuredTailStart((0..<80).map { ChatDisplayItem(id: "\($0)", tailHeightFloor: 1200) }, whole: true) == 78, "a long slice keeps its lazy head")
assert(TranscriptSlice.split([]).measured.isEmpty, "an empty list has no tail")
// In terms of the slice length, so a change to it needs no edit here.
let sliceLength = TranscriptSlice.length
assert(TranscriptSlice.range(count: sliceLength + 60, olderOffset: 0) == 60..<(sliceLength + 60), "glued to the end is a suffix")
assert(TranscriptSlice.range(count: sliceLength + 60, olderOffset: 60) == 0..<sliceLength, "full slide reaches the start")
assert(TranscriptSlice.hiddenAbove(count: sliceLength + 60, olderOffset: 0) == 60, "suffix hides the prefix")
assert(TranscriptSlice.revealingEarlier(count: sliceLength + 60, olderOffset: 0) == 60, "one tap cannot overshoot")
assert(TranscriptSlice.clampOffset(sliceLength * 10, count: sliceLength + 60) == 60, "offset cannot exceed the slice")
let ids = (0..<(sliceLength + 60)).map { ChatDisplayItem(id: "\($0)") }
let middle = TranscriptSlice.items(ids, olderOffset: 24)
assert(middle.startIndex == 36 && middle.endIndex == ids.count - 24)
let halves = TranscriptSlice.split(middle, measuredFrom: 90)
assert(halves.lazy.first?.id == "36" && halves.lazy.last?.id == "125")
assert(halves.measured.first?.id == "126" && halves.measured.last?.id == middle.last?.id)
let allTail = TranscriptSlice.split(middle, measuredFrom: 0)
assert(allTail.lazy.isEmpty && allTail.measured.count == sliceLength)
assert(ids.withUnsafeBufferPointer { source in
    middle.withUnsafeBufferPointer { $0.baseAddress == source.baseAddress?.advanced(by: middle.startIndex) }
}, "the bounded viewport must reuse the transcript storage")
assert(TranscriptSlice.holding(["0"], in: ids, current: 60) == 60, "holding the first visible row keeps the start")
let grown = (0..<(sliceLength + 70)).map { ChatDisplayItem(id: "\($0)") }
assert(TranscriptSlice.holding(["0"], in: grown, current: 60) == 70, "a turn below must not slide the window")
let earlier = (0..<100).map { ChatDisplayItem(id: "p\($0)") } + ids
assert(TranscriptSlice.holding(["0"], in: earlier, current: 60) == 60, "a page above must not replace the window")
assert(TranscriptSlice.range(count: sliceLength + 160, olderOffset: 60) == 100..<(sliceLength + 100), "held offset after a prepend is the original rows")
assert(TranscriptSlice.holding(["missing"], in: ids, current: 60) == 60, "a gone row keeps the last offset")
assert(TranscriptSlice.holding(["missing", "10", "20"], in: ids, current: 60) == 50, "a refolded start follows the first surviving row")
var historyChecksFinished = false
Task { @MainActor in
    await checkEmptyHistoryPage()
    historyChecksFinished = true
}
for _ in 0..<10 where !historyChecksFinished { drain() }
assert(historyChecksFinished, "manual paging checks must complete")
print("PASS: manual paging, deferred/coalesced corrections, no re-entry, cancellation, wheel gestures, native phases, anchor shifts, viewport resizing, growth, departure, pause, estimate resizing, hidden slice, bounded window")
'''
with tempfile.TemporaryDirectory(prefix="tokenstat-layout-test-") as directory:
    path = Path(directory) / "main.swift"
    path.write_text(
        "import Foundation\nimport Observation\nimport CoreGraphics\nimport struct SwiftUI.UnitPoint\n"
        "enum TranscriptFollow { static let threshold: CGFloat = 56 }\n"
        "struct ChatDisplayItem: Identifiable { let id: String; var tailHeightFloor: Double = 20 }\n"
        + slice + metrics + delivery + follow + row_mounts + anchor + window + load_earlier + tests
    )
    subprocess.run(["swift", str(path)], check=True)

mobile = (root / "apps/mac/Sources/Client/ClientChatView.swift").read_text()
desktop = (root / "apps/mac/Sources/Features/Workspaces/Chat/ChatView.swift").read_text()
for transcript in (desktop, mobile):
    jump = transcript[transcript.index("private func returnToLatest("):transcript.index("private static let chaseFrames")]
    assert "if model.canDiscardPagedHistory" in jump, "even a few rendered rows can hide a large paged archive"
    assert jump.index("await model.reopenAtLatest()\n            return") < jump.index("await chaseLatest(proxy)"), "the replacement viewport must own placement"
    assert "reading == model.readingIdentity" in jump, "a local jump must retire with its viewport"
assert "keepViewport(allowLatest:" not in mobile, "outgoing layouts must not sample transitional rows"
assert "generation == model.selectionGeneration, readerMoved," in mobile, "programmatic settling must not persist reader geometry"
assert "readerInitiated: readerMoved" in mobile, "only a reader or explicit row action replaces the kept viewport"
assert "guard position != .unknown else { return }" in mobile, "unmeasured geometry must retain permission for a fresh sample"
assert "TranscriptReading.record(position, for: model.currentReference)" in mobile, "durable and live reading stores must receive one sample"
assert "view.bounds.inset(by: view.adjustedContentInset)" in mobile, "reading must use the dynamically inset native viewport"
assert "reporter.window === window" in mobile, "coordinate conversion must use the local reporter's own window"
assert "reporterGlobalFrame" not in mobile, "moving calibration and row frames must arrive in one preference payload"
assert "captureID == readingFrames.captureID" in mobile, "a newer gesture must retire an old capture retry"
assert "readingDelivery.submit" in mobile, "passive reading corrections must be deferred and coalesced"
assert "if watched || holdingReading" in mobile, "reading geometry must survive programmatic reflow independently of paging"
assert "ticket == settleTaskID" in mobile, "same-presentation restoration predecessors must not mutate a successor"
assert "viewportContinuity.claim(" not in mobile, "onAppear must not let an unattached presentation steal the viewport"
placement_task = mobile[mobile.index('.task(id: ClientChatViewportTaskIdentity('):mobile.index('.task(id: settleMood)')]
assert "attachment: scrollAccess.attachmentIdentity" in placement_task and "vacancy: model.viewportContinuity.vacancy" in placement_task, "real attachment and owner vacancy must wake restoration"
assert placement_task.index("scrollAccess.matches(attachment)") < placement_task.index("viewportContinuity.beginPlacement"), "attachment must be verified before acquiring a lease"
assert "eligible: scrollAccess.matches(attachment)" in placement_task, "actual acquisition must deny unattached/hidden candidates"
restore_source = mobile[mobile.index('private func restoreReadingPlace('):mobile.index('private func placeRow(')]
assert restore_source.index('scrollAccess.matches(attachment)') < restore_source.index('ChatReadingStore.shared.takeRequest'), "unattached views cannot consume queued reading requests"
assert 'model.viewportContinuity.release(generation: model.selectionGeneration, owner: presenceOwner)' in mobile, "teardown must release only its own lease and preserve the place"
access_source = mobile[mobile.index('private final class ClientTranscriptScrollAccess'):mobile.index('private final class ClientTranscriptReadingFrames')]
assert 'guard !current.isHidden, current.alpha > 0.01' in access_source and 'ChatViewportAttachment.isVisible' in access_source, "attachment must check local ancestor visibility and the local window intersection"
assert 'window.windowScene?.activationState == .foregroundActive' in access_source, "background UIKit attachments cannot claim a foreground reader"
assert 'DispatchQueue.main.async' in access_source and 'let identity = self.liveAttachmentIdentity' in access_source and 'attachment.publish(identity, reporter: reporterID)' in access_source, "attachment publication must be deferred and re-evaluate the live reporter"
assert 'source !== reporter' in access_source and 'self.reporter === reporter' in access_source, "old reporter callbacks and dismantle must not affect a successor"
assert 'model.viewportContinuity.chooseLatest(generation: model.selectionGeneration)' in mobile, "Latest before attachment must retire the old mark without claiming ownership"
capture_source = mobile[mobile.index('private func keepViewport()'):mobile.index('private func captureReadingAfterQuiet()')]
assert 'scenePhase == .active' in capture_source and 'scrollAccess.matches(attachment)' in capture_source, "direct Latest samples must also require the live foreground attachment"
assert 'ChatViewportAttachment.isCurrentPresentation(visible: visible' in mobile, "obsolete folder wrappers cannot acquire a lease"
recent = (root / "apps/mac/Sources/Client/ClientRecentChats.swift").read_text()
assert 'isActive: ChatViewportAttachment.isCurrentPresentation(visible: visible' in recent, "obsolete recent wrappers cannot acquire a lease"
assert 'rootCover: rootChatReference, currentCover: navigation.presentedChat?.reference' in recent, "stable root covers must validate the immutable current cover instead of underlying layout generation"
assert 'scrollAccess.refreshAttachment(retryVisibility: true)' in mobile, "foreground and appearance changes must refresh actual attachment"
assert 'if retryVisibility || readinessSource != sourceIdentity { cancelReadiness() }' in access_source, "a changed attachment or explicit retry must cancel an older readiness task before restarting"
assert 'for _ in 0..<12' in access_source and 'attachment.beginReadiness(identity)' in access_source and 'attachment.takeReadinessAttempt(identity, ticket: ticket)' in access_source, "fade readiness must use a bounded episode that layout frames cannot replenish"
assert 'self.sourceIdentity == identity' in access_source and 'self.readinessTaskID == ticket' in access_source, "deferred visibility probes must belong to their actual reporter/scroll/window and task"
assert 'if liveAttachmentIdentity != nil {\n            cancelReadiness()\n            attachment.resetReadiness()' in access_source, "observed eligibility must end an old probe so a subsequent same-source fade can receive its own episode"
assert 'self?.attachment.finishReadiness(ticket: ticket) == true' in access_source, "stale probe cleanup cannot clear a newer episode"
opening = mobile[mobile.index("private func loadChat() async {"):mobile.index("private func updateLiveActivity() async {")]
assert opening.index("guard !Task.isCancelled, isActive else { return }") < opening.index("navigation.takeSuggestedPrompt"), "hidden or cancelled readers must not consume an offered draft"
assert "if let session { await session.select(chat) }" in opening, "layout replacements must share the retained reader's opening"
model = (root / "apps/mac/Sources/Features/Workspaces/Chat/ChatModel.swift").read_text()
selection = model[model.index("private func select(_ chat: ChatConversation?"):model.index("rememberRecentMessages()", model.index("private func select(_ chat: ChatConversation?"))]
assert "chat.id == selected?.id" in selection and "!events.isEmpty" not in selection, "an empty same-chat opening must refresh without changing selection generation"
client_root = (root / "apps/mac/Sources/Client/ClientRootView.swift").read_text()
assert "navigation.chatHandoff.pending" in client_root and "navigation.chatHandoff.isCurrent" in client_root, "folding must validate the retained source reader"
assert "intent == navigation.chatHandoff.intent" in client_root and "layoutTicket == navigation.layoutGeneration" in client_root, "late layout delivery must reject explicit navigation and obsolete layout owners"
assert client_root.count(".id(navigation.stackGeneration)") == 2, "both incoming layout subtrees must initialize presentation state after the stack epoch is established"
handoff_source = (root / "apps/mac/Sources/Client/ClientChatLayoutHandoff.swift").read_text()
link = handoff_source[handoff_source.index("struct ClientOwnedNavigationLink"):handoff_source.index("struct ClientOwnedPushDestination")]
assert "navigationDestination" not in link and "navigation.pushOwned(ClientOwnedPush" in link, "lazy tiles and removable pins must not own destination registration"
assert client_root.count(".modifier(ClientOwnedPushDestination(tab: tab))") == 2, "both tab implementations need stable root destination registration"
sidebar = (root / "apps/mac/Sources/Client/ClientSidebarRoot.swift").read_text()
assert ".modifier(ClientOwnedPushDestination(tab: navigation.destination))" in sidebar, "sidebar pushes must use their stable detail root"
requested = mobile[mobile.index("private func openRequestedChat() async"):mobile.index("/// The slim strip both chat screens")]
assert "request == navigation.requestedChatGeneration" in requested and "reader.selected?.id == id" in requested, "requested chat publication must reject superseded requests and selections"
chat_menu = (root / "apps/mac/Sources/Client/ClientChatMenu.swift").read_text()
fork_action = chat_menu[chat_menu.index('let ticket = navigation.chatActionTicket()'):chat_menu.index('}.disabled(conversation.teamShare != nil || copying')]
assert fork_action.index('let ticket =') < fork_action.index('Task {'), "Fork must capture navigation ownership before launching its task"
assert "navigation.acceptsChatAction(ticket)" in fork_action and "visible && !Task.isCancelled" in fork_action, "Fork delivery must validate intent, stack, account and visibility"
assert fork_action.index('guard isCurrent() else') > fork_action.index('func isCurrent()'), "Fork must guard before its mutation"
assert fork_action.index('guard isCurrent() else', fork_action.index('await model.fork')) < fork_action.index('onFork?(copied)'), "late Fork cannot navigate after its source leaves"
terminal_screen = (root / "apps/mac/Sources/Client/ClientTerminalSession.swift").read_text()
terminal_teardown = terminal_screen[terminal_screen.index('// Full-screen dismiss:'):terminal_screen.index('.confirmationDialog(', terminal_screen.index('// Full-screen dismiss:'))]
assert 'navigation.leaveTerminal(owner: session.id)' in terminal_teardown and 'scenePhase ==' not in terminal_teardown, "owned terminal teardown must retire its route even while inactive"
terminal_presentation = (root / "apps/mac/Sources/Client/ClientTerminalPresentation.swift").read_text()
assert '.onChange(of: model.activeTerminal?.id)' in terminal_presentation and 'navigation.leaveTerminal(owner: previous)' in terminal_presentation, "authoritative terminal dismissal must clear its owned route"
assert "opened = chat\n        publishChat(id)" in requested, "unchanged opened identifiers still need explicit guarded publication"

# Focused chrome must not subtract width from the mode/permission row. This
# source gate complements native checks of actual SwiftUI intrinsic sizing.
composer = (root / "apps/mac/Sources/Client/ClientChatComposer.swift").read_text()
setup = (root / "apps/mac/Sources/Features/Workspaces/Chat/ChatSetupHeader.swift").read_text()
compact = setup[setup.index("private var compactLayout:"):setup.index("private var content:")]
agent_row, pill_rows = compact.split("ViewThatFits(in: .horizontal)", 1)
assert "agentField" in agent_row and "chrome" in agent_row and "pills(" not in agent_row, "focus/running chrome must share only the flexible agent row"
assert "chrome" not in pill_rows and pill_rows.count("pills(fitsWidth: true)") == 2, "both horizontal and stacked pill candidates must receive the whole row width"
assert "VStack(alignment: .leading, spacing: Theme.Space.s)" in pill_rows, "narrow or large-text controls need a stacked fallback"
pills = setup[setup.index("struct ChatCompactPills:"):setup.index("/// Capture before scheduling")]
assert "var fitsWidth = false" in pills and ".fixedSize(horizontal: !fitsWidth, vertical: true)" in pills, "mobile groups must permit label wrapping while preserving desktop's default intrinsic width"
assert ".frame(maxWidth: fitsWidth ? .infinity : nil, alignment: .leading)" in pills and ".frame(minHeight: 44)" in pills, "wrapping groups must accept their local width and preserve touch targets"
field = composer[composer.index("private var field:"):composer.index("private func hideKeyboard()")]
assert ".frame(minWidth: 0, maxWidth: .infinity," in field, "the writing field must shrink to its local offered width"
assert ".frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)" in composer, "the composer must accept the containing chat's width"
assert "extension ChatComposerControls where Chrome == EmptyView" in setup, "desktop callers must retain a chrome-free default"
