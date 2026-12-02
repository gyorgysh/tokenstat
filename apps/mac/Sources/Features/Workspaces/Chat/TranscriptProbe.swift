// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
//
// Source-available: source sharing and own builds are permitted.
// Store and commercial distribution of builds is reserved. See LICENSE. Read it, study it, run
// your own build.

#if DEBUG
import Foundation
import os

/// Why a transcript stopped, written down while it is stopped.
///
/// Hang reports put the main thread inside SwiftUI's lazy layout. A stackshot
/// names `LazyStack.measureEstimates` and nothing about what the transcript
/// was holding. This logs that: how many rows were loaded, how many the
/// ForEach actually built, whether the window had been trimmed, what follow
/// believed, and how long ago something asked it to scroll.
///
/// It used to wrap every row in a `Layout` to time `sizeThatFits`. That
/// wrapper was itself the hang: a debug build spent thirty seconds in
/// `ProbeTimedRow.sizeThatFits` while the lazy stack measured every row
/// through an extra layout node with no cache. Counters and a run-loop
/// observer do not change what the stack measures.
///
/// Read it back with:
/// `log stream --predicate 'subsystem == "ai.tokenstat.tokenstat"' --level debug`
@MainActor
final class TranscriptProbe {
    static let shared = TranscriptProbe()

    private let log = Logger(subsystem: "ai.tokenstat.tokenstat", category: "transcript")
    private var observer: CFRunLoopObserver?
    private var turnStart: CFAbsoluteTime = 0
    private var metricsThisTurn = 0
    private var recording = false
    private var recordedTurns: [Double] = []
    private var recordedOpens: [[String: Any]] = []
    private var recordingStarted: TimeInterval = 0
    private var resizeCount = 0
    private(set) var viewportResets = 0

    func noteViewportReset() { viewportResets += 1 }

    private var clickAt: TimeInterval = 0
    private var clickTurns: [String] = []

    func noteClick() {
        flushClick()
        clickAt = ProcessInfo.processInfo.systemUptime
    }

    private func flushClick() {
        guard clickAt > 0 else { return }
        if recording, recordedOpens.count < 200 {
            recordedOpens.append(["milliseconds": 0, "preview": false, "phase": "click " + clickTurns.joined(separator: " ")])
        }
        clickAt = 0
        clickTurns.removeAll()
    }

    private var cpuStarted = 0.0

    private static func threadCPUMilliseconds() -> Double {
        var time = timespec()
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &time)
        return Double(time.tv_sec) * 1000 + Double(time.tv_nsec) / 1_000_000
    }

    func startRecording() {
        install()
        recordedTurns.removeAll(keepingCapacity: true)
        recordedOpens.removeAll(keepingCapacity: true)
        recordedOffsets.removeAll(keepingCapacity: true)
        recordedRows.removeAll(keepingCapacity: true)
        recordedTrack.removeAll(keepingCapacity: true)
        rowHeights.removeAll(keepingCapacity: true)
        recordingStarted = ProcessInfo.processInfo.systemUptime
        cpuStarted = Self.threadCPUMilliseconds()
        resizeCount = 0
        recording = true
    }

    func noteResize() { if recording { resizeCount += 1 } }

    private var recordedOffsets: [[Double]] = []
    private var rowHeights: [String: Double] = [:]
    private(set) var measuredHeights: [String: Double] = [:]
    private var recordedRows: [String] = []
    var trackedRow: String?
    private var recordedTrack: [[Double]] = []
    func noteTracked(_ id: String, top: Double) {
        guard recording, id == trackedRow, recordedTrack.count < 20_000 else { return }
        recordedTrack.append([(ProcessInfo.processInfo.systemUptime - recordingStarted) * 1000, top])
    }

    func noteRow(_ id: String, height: Double) {
        measuredHeights[id] = height
        guard recording else { return }
        let before = rowHeights[id]
        rowHeights[id] = height
        guard let before, abs(before - height) > 0.5, recordedRows.count < 5000 else { return }
        let at = (ProcessInfo.processInfo.systemUptime - recordingStarted) * 1000
        recordedRows.append(String(format: "%.1f %@ %.1f -> %.1f", at, id, before, height))
    }
    func noteOffset(top: Double, bottom: Double, content: Double) {
        guard recording, recordedOffsets.count < 20_000 else { return }
        recordedOffsets.append([(ProcessInfo.processInfo.systemUptime - recordingStarted) * 1000, top, bottom, content])
    }

    func noteOpen(milliseconds: Double, preview: Bool, phase: String) {
        guard recording, recordedOpens.count < 200 else { return }
        recordedOpens.append(["milliseconds": milliseconds, "preview": preview, "phase": phase])
    }

    func finishRecording() {
        guard recording else { return }
        flushClick()
        let stopped = ProcessInfo.processInfo.systemUptime
        if recording, turnStart > 0, recordedTurns.count < 60_000 {
            recordedTurns.append(max(0, stopped - max(turnStart, recordingStarted)) * 1000)
        }
        recording = false
        let sorted = recordedTurns.sorted()
        func percentile(_ fraction: Double) -> Double {
            guard !sorted.isEmpty else { return 0 }
            return sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * fraction))]
        }
        let report: [String: Any] = [
            "measurement": "Main run-loop work duration; not rendered frame latency",
            "turns": sorted.count, "p50_ms": percentile(0.5),
            "elapsed_ms": (stopped - recordingStarted) * 1000,
            "total_work_ms": sorted.reduce(0, +), "resize_requests": resizeCount,
            "main_cpu_ms": Self.threadCPUMilliseconds() - cpuStarted,
            "p95_ms": percentile(0.95), "p99_ms": percentile(0.99),
            "max_ms": sorted.last ?? 0,
            "over_16_7_ms": sorted.filter { $0 > 16.7 }.count,
            "over_33_3_ms": sorted.filter { $0 > 33.3 }.count,
            "over_100_ms": sorted.filter { $0 > 100 }.count,
            "chat_opens": recordedOpens,
            "offsets": recordedOffsets,
            "rows": recordedRows,
            "tracked": recordedTrack,
            "trackedRow": trackedRow ?? "",
        ]
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("tokenstat-ui-performance.json"), options: .atomic)
        }
    }

    var rows = 0
    var built = 0
    var pinned = true
    var scrolling = false

    private var lastScroll = "none"
    private var lastScrollAt: CFAbsoluteTime = 0

    private static let slowTurn: CFAbsoluteTime = ProcessInfo.processInfo
        .environment["TOKENSTAT_SLOW_TURN_MS"].flatMap(Double.init).map { $0 / 1000 } ?? 0.25

    func install() {
        guard observer == nil else { return }
        let activities = CFRunLoopActivity.afterWaiting.rawValue
            | CFRunLoopActivity.beforeWaiting.rawValue
        let created = CFRunLoopObserverCreateWithHandler(
            nil, activities, true, 0
        ) { [weak self] _, activity in
            MainActor.assumeIsolated { self?.turn(activity) }
        }
        guard let created else { return }
        CFRunLoopAddObserver(CFRunLoopGetMain(), created, .commonModes)
        observer = created
    }

    func noteScroll(_ what: String) {
        log.info("scroll \(what, privacy: .public) pinned=\(self.pinned, privacy: .public)")
        lastScroll = what
        lastScrollAt = ProcessInfo.processInfo.systemUptime
    }

    func noteMetrics() {
        metricsThisTurn += 1
    }

    private func turn(_ activity: CFRunLoopActivity) {
        if activity.contains(.afterWaiting) {
            turnStart = ProcessInfo.processInfo.systemUptime
            metricsThisTurn = 0
            return
        }
        guard turnStart > 0 else { return }
        let ended = ProcessInfo.processInfo.systemUptime
        let spent = ended - turnStart
        if recording, recordedTurns.count < 60_000 {
            recordedTurns.append(max(0, ended - max(turnStart, recordingStarted)) * 1000)
        }
        if clickAt > 0 {
            let since = (ended - clickAt) * 1000
            if since > 1500 { flushClick() }
            else if spent * 1000 >= 4 { clickTurns.append(String(format: "%.0f@%.0f", spent * 1000, since)) }
        }
        turnStart = 0
        guard spent >= Self.slowTurn, recording || Self.slowTurn >= 0.25 else { return }
        let sinceScroll = lastScrollAt > 0
            ? Int((ProcessInfo.processInfo.systemUptime - lastScrollAt) * 1000)
            : -1
        log.warning(
            """
            slow turn \(Int(spent * 1000), privacy: .public)ms \
            rows=\(self.rows, privacy: .public) \
            built=\(self.built, privacy: .public) \
            pinned=\(self.pinned, privacy: .public) \
            scrolling=\(self.scrolling, privacy: .public) \
            metrics=\(self.metricsThisTurn, privacy: .public) \
            lastScroll=\(self.lastScroll, privacy: .public) \
            +\(sinceScroll, privacy: .public)ms
            """
        )
    }
}
#endif
