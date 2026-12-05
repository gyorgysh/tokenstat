// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
// Compile with WorkReference.swift ChatReadingStore.swift ChatReadingPosition.swift
// TranscriptReading.swift ChatReadingAnchor.swift.
import SwiftUI

@MainActor final class ChatModel {
    var selectionGeneration: UInt64 = 0
    var currentReference: WorkReference?
    var openingConversation = false
    var displayItems: [Row] = [ChatModel.Row(id: "text-s1")]
    struct Row { let id: String; var lastSequence: UInt64? = nil; var firstSequence: UInt64? = nil }
    var events: [ChatTimelineEvent] = []
    var hasEarlier = false
    var reachedStart = false
    /// Pages the next fetch reveals, oldest first. Empty means the host
    /// answers with nothing further.
    var earlierPages: [[Row]] = []
    var fetches = 0
    var revealed: [String] = []
    var closedHeader: String?
    func revealRow(_ id: String) -> String {
        closedHeader = nil
        revealed.append(id)
        return id
    }
    func readingRow(_ id: String) -> String {
        if closedHeader == id { return "g:" + id }
        revealed.append(id)
        return id
    }
    func loadEarlier() async {
        fetches += 1
        guard !earlierPages.isEmpty else {
            hasEarlier = false
            reachedStart = true
            return
        }
        displayItems = earlierPages.removeFirst() + displayItems
        if earlierPages.isEmpty {
            hasEarlier = false
            reachedStart = true
        }
    }
}
typealias ChatDisplayItem = ChatModel.Row
struct ChatTimelineEvent {
    var seq: UInt64?
    var event: Event?
    struct Event { var kind: String }
}
@MainActor final class TranscriptFollowState {
    var atEnd = false
    var pinned = false
    var abandoned = false
    var settling = false
    var stops = 0
    func settle(_ value: Bool) { settling = value }
    func stopFollowing() { stops += 1 }
}
@MainActor final class TranscriptWindow {
    var anchor: Anchor?
    var rowFrames: [String: CGRect] = [:]
    var viewportHeight: CGFloat = 800
    struct Anchor { let id: String; let top: CGFloat; let height: CGFloat = 44 }
}

@main struct TranscriptReadingTests {
    @MainActor static func main() async {
        let reference = WorkReference(scope: .local(installationID: "local"),
            hostIdentity: "host", workspaceID: "folder", kind: .conversation, itemID: "chat")
        let mark = ChatReadingMark(eventID: "text-s1", offset: 0, updatedAt: Date())
        let model = ChatModel()
        model.currentReference = reference
        let follow = TranscriptFollowState()
        var placements = 0
        let restored = await TranscriptReading.restore(mark, reference: reference,
            model: model, follow: follow) { _, _ in
                assert(!follow.pinned, "reading restoration must not chase the latest turn")
                placements += 1
            }
        assert(restored == .restored && placements == 4 && follow.stops == 1)
        assert(!follow.settling)
        // Every placement first opens the row's step group, if it has one.
        assert(model.revealed == Array(repeating: "text-s1", count: 4))

        // Navigation during the first placement cannot move the next chat or
        // end the next chat's own settling task, even when row IDs repeat.
        placements = 0
        let switched = await TranscriptReading.restore(mark, reference: reference,
            model: model, follow: follow) { _, _ in
                placements += 1
                model.selectionGeneration += 1
            }
        assert(switched == .interrupted && placements == 1)
        assert(follow.settling && follow.stops == 1)

        // Losing the account scope interrupts before another row is placed.
        placements = 0
        let signedOut = await TranscriptReading.restore(mark, reference: reference,
            model: model, follow: follow) { _, _ in
                placements += 1
                model.currentReference = nil
            }
        assert(signedOut == .interrupted && placements == 1)
        model.currentReference = reference

        // A person scrolling takes ownership from restoration.
        follow.abandoned = true
        let scrolled = await TranscriptReading.restore(mark, reference: reference,
            model: model, follow: follow) { _, _ in assertionFailure("Moved during scrolling") }
        assert(scrolled == .interrupted && !follow.settling)
        follow.abandoned = false

        let cancelled = Task { @MainActor in
            await TranscriptReading.restore(mark, reference: reference,
                model: model, follow: follow) { _, _ in assertionFailure("Moved after cancellation") }
        }
        cancelled.cancel()
        let cancellation = await cancelled.value
        assert(cancellation == .interrupted)

        var running: Task<TranscriptReading.Restoration, Never>?
        placements = 0
        running = Task { @MainActor in
            await TranscriptReading.restore(mark, reference: reference,
                model: model, follow: follow) { _, _ in
                    placements += 1
                    running?.cancel()
                }
        }
        let interrupted = await running!.value
        assert(interrupted == .interrupted && placements == 1 && !follow.settling)

        model.displayItems = []
        let missing = await TranscriptReading.restore(mark, reference: reference,
            model: model, follow: follow) { _, _ in assertionFailure("Placed missing row") }
        assert(missing == .unavailable && !follow.settling)

        // A row above the loaded page is screens away, not gone: restoration
        // pulls older pages until it appears, then lands on it.
        model.displayItems = [ChatModel.Row(id: "text-s9")]
        model.hasEarlier = true
        model.earlierPages = [[ChatModel.Row(id: "text-s1")]]
        var landed: UnitPoint?
        let paged = await TranscriptReading.restore(mark, reference: reference,
            model: model, follow: follow) { id, point in
                assert(id == "text-s1")
                landed = point
                placements += 1
            }
        assert(paged == .restored && model.fetches == 1 && !follow.settling)
        assert(landed == UnitPoint(x: 0.5, y: 0))

        // Inside a long row the placement carries the reader's fraction
        // down it rather than the row's top edge in the viewport.
        let deep = ChatReadingMark(eventID: "text-s1", offset: 0,
                                   updatedAt: Date(), within: 0.5)
        var deepPoint: UnitPoint?
        let deepRestored = await TranscriptReading.restore(deep, reference: reference,
            model: model, follow: follow) { _, point in deepPoint = point }
        assert(deepRestored == .restored && deepPoint == UnitPoint(x: 0.5, y: 0.5))

        var proxyReveals = 0
        var measuredAttempts = 0
        let measured = await TranscriptReading.restore(deep, reference: reference,
            model: model, follow: follow, correct: { _, saved in
                assert(saved == deep && !follow.pinned)
                measuredAttempts += 1
                return measuredAttempts == 1 ? .unavailable : .placed
            }) { _, point in
                proxyReveals += 1
                assert(point == UnitPoint(x: 0.5, y: 0), "Initial reveal must not apply an unmeasured fraction")
            }
        assert(measured == .restored && proxyReveals == 1 && measuredAttempts == 4,
               "Missing geometry must wait without reissuing the proxy reveal")
        let interruptedMeasurement = await TranscriptReading.restore(deep, reference: reference,
            model: model, follow: follow, correct: { _, _ in .interrupted }) { _, _ in }
        assert(interruptedMeasurement == .interrupted && !follow.settling)
        var settledChecks = 0
        let converged = await TranscriptReading.restore(deep, reference: reference,
            model: model, follow: follow, correct: { _, _ in
                settledChecks += 1
                return .settled
            }) { _, _ in }
        assert(converged == .restored && settledChecks == 1,
               "Converged geometry must finish without waiting for another stamp")
        var measuredOrder: [String] = []
        let published = await TranscriptReading.restore(deep, reference: reference,
            model: model, follow: follow, waitForMeasurement: {
                measuredOrder.append("geometry")
            }, correct: { _, _ in
                measuredOrder.append("correction")
                return .settled
            }) { _, _ in measuredOrder.append("place") }
        assert(published == .restored && measuredOrder == ["place", "geometry", "correction"],
               "The initial placement must precede waiting for measured geometry")
        let unmeasured = await TranscriptReading.restore(deep, reference: reference,
            model: model, follow: follow, correct: { _, _ in .unavailable }) { _, _ in }
        assert(unmeasured == .unmeasured && !follow.settling,
               "A proxy reveal is not a measured within-row restoration")
        var current = true
        var obsoletePlacements = 0
        let superseded = await TranscriptReading.restore(deep, reference: reference,
            model: model, follow: follow, isCurrent: { current }, correct: { _, _ in
                assertionFailure("Measured after explicit latest intent")
                return .unavailable
            }) { _, _ in current = false; obsoletePlacements += 1 }
        assert(superseded == .interrupted && obsoletePlacements == 1)
        let firstTicket = UUID()
        var currentTicket = firstTicket
        let stopsBeforeReplacement = follow.stops
        let replacedInSameView = await TranscriptReading.restore(deep, reference: reference,
            model: model, follow: follow, isCurrent: { firstTicket == currentTicket }) { _, _ in
                currentTicket = UUID()
                follow.settle(true)
            }
        assert(replacedInSameView == .interrupted && follow.settling && follow.stops == stopsBeforeReplacement,
               "A canceled same-owner placement must not clear its successor's settling state")

        // Collapsed group headers name their first step. Restore that step
        // rather than treating the drawn header as a missing archive event.
        model.displayItems = [ChatModel.Row(id: "think-s1")]
        let foldedMark = ChatReadingMark(eventID: "g:think-s1", offset: 0, updatedAt: Date())
        let foldedRestored = await TranscriptReading.restore(foldedMark, reference: reference,
            model: model, follow: follow) { id, _ in assert(id == "think-s1") }
        assert(foldedRestored == .restored)
        model.displayItems = [ChatModel.Row(id: "think-s1", lastSequence: 5)]
        model.events = [.init(seq: 3, event: .init(kind: "thinking"))]
        assert(ChatReadingAnchor.resolve("g:think-s3", items: model.displayItems, events: model.events) == "think-s1")
        assert(ChatReadingAnchor.resolve("g:think-s9", items: model.displayItems, events: model.events) == nil)

        // A search hit on a group's first member must reveal its content;
        // a saved header position should keep the same group closed.
        model.displayItems = [ChatModel.Row(id: "tool-s42")]
        model.closedHeader = "tool-s42"
        let headerMark = ChatReadingMark(eventID: "tool-s42", offset: 0, updatedAt: Date())
        _ = await TranscriptReading.restore(headerMark, reference: reference,
            model: model, follow: follow) { id, _ in assert(id == "g:tool-s42") }
        let searchMark = ChatReadingMark(eventID: "tool-s42", offset: 0,
            updatedAt: Date(), revealTarget: true)
        _ = await TranscriptReading.restore(searchMark, reference: reference,
            model: model, follow: follow) { id, _ in
                guard id == "tool-s42" else {
                    print("FAIL: search target stays hidden inside folded group")
                    exit(1)
                }
            }
        assert(model.closedHeader == nil)

        // Pages that never contain the row end at the start of the chat,
        // and the conversation opens at its latest turn instead of waiting.
        model.displayItems = [ChatModel.Row(id: "text-s9")]
        model.hasEarlier = true
        model.reachedStart = false
        model.earlierPages = [[ChatModel.Row(id: "text-s8")]]
        let gone = await TranscriptReading.restore(mark, reference: reference,
            model: model, follow: follow) { _, _ in assertionFailure("Placed missing row") }
        assert(gone == .unavailable && model.fetches == 2 && !follow.settling)

        print("Transcript reading: restoration, navigation, scope changes, scrolling, cancellation, missing rows, earlier pages and within-row places passed")
    }
}
