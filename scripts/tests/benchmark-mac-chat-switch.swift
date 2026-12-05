// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
// Manual macOS benchmark. Build with:
// xcrun swiftc -O -parse-as-library scripts/tests/benchmark-mac-chat-switch.swift -o /tmp/benchmark-mac-chat-switch
// /tmp/benchmark-mac-chat-switch PID COUNT 'First QA chat' 'Second QA chat'
// Use --first-match N or --second-match N for duplicate titles, numbered top to bottom.
// Use two idle chats with visibly different transcripts. Keep the chat sidebar visible,
// the right inspector closed, the composer compact, and the window size fixed.
// Pass --input mouse to exercise real pointer clicks on the two controls in the foreground window.
// Grant Accessibility and Screen Recording to the terminal running the benchmark.

import AppKit
import ApplicationServices
import CoreMedia
import CoreVideo
import ScreenCaptureKit

private let usage = "benchmark-mac-chat-switch PID COUNT 'First QA chat title or prefix' 'Second QA chat title or prefix' [--first-match N] [--second-match N] [--input ax|mouse]"

private struct BenchmarkError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

private struct ChatSelector {
    let title: String
    let option: String
    var match: Int?

    func choose(in frames: [CGRect?], number: Int) throws -> (index: Int, report: String?) {
        let count = frames.count
        guard count > 0 else { throw BenchmarkError("Chat selector \(number) matched no buttons.") }
        if let match, !(1...count).contains(match) {
            throw BenchmarkError("\(option) \(match) is out of range. Chat selector \(number) matched \(count) buttons.")
        }
        if count == 1 { return (0, nil) }
        let positioned = frames.enumerated().compactMap { index, frame in
            frame.map { (index: index, frame: $0) }
        }.sorted { first, second in
            if first.frame.minY != second.frame.minY { return first.frame.minY < second.frame.minY }
            return first.frame.minX < second.frame.minX
        }
        guard positioned.count == count else {
            throw BenchmarkError("Chat selector \(number) matched \(count) buttons without enough screen positions to order them. Use a unique title or prefix.")
        }
        guard let match else {
            let options = positioned.enumerated().map { index, candidate in "\(index + 1): \(rectDescription(candidate.frame))" }
            throw BenchmarkError("Chat selector \(number) matched \(count) buttons. Use \(option) N in visual order. \(options.joined(separator: "; "))")
        }
        let selected = positioned[match - 1]
        guard positioned.filter({ $0.frame.origin == selected.frame.origin }).count == 1 else {
            throw BenchmarkError("Chat selector \(number) has overlapping matches at \(rectDescription(selected.frame)). Use a unique title or prefix.")
        }
        return (selected.index, "Chat \(number), match \(match) of \(count) at \(rectDescription(selected.frame))")
    }
}

private func rectDescription(_ frame: CGRect) -> String {
    String(format: "screen origin (%.1f, %.1f), size %.1f × %.1f pt", frame.minX, frame.minY, frame.width, frame.height)
}

private func axValue(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var result: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, key as CFString, &result) == .success else { return nil }
    return result
}

private func axFrame(_ element: AXUIElement) -> CGRect? {
    guard let position = axValue(element, kAXPositionAttribute), let size = axValue(element, kAXSizeAttribute),
          CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
    var origin = CGPoint.zero
    var dimensions = CGSize.zero
    guard AXValueGetValue(unsafeBitCast(position, to: AXValue.self), .cgPoint, &origin),
          AXValueGetValue(unsafeBitCast(size, to: AXValue.self), .cgSize, &dimensions) else { return nil }
    return CGRect(origin: origin, size: dimensions)
}

private enum BenchmarkInput: String {
    case ax, mouse

    var eventName: String { self == .ax ? "AXPress" : "mouse down" }
    var durationLabel: String { self == .ax ? "AXPress roundtrip" : "mouse down/up dispatch" }
}

private struct ChatButtons {
    struct Press {
        let start: Double
        let roundTripMilliseconds: Double
    }

    let window: AXUIElement
    let selectors: [ChatSelector]
    let input: BenchmarkInput
    private(set) var elements: [AXUIElement]

    init(window: AXUIElement, selectors: [ChatSelector], input: BenchmarkInput) throws {
        self.input = input
        self.window = window
        self.selectors = selectors
        self.elements = try Self.resolve(in: window, selectors: selectors)
    }

    private static func resolve(in window: AXUIElement, selectors: [ChatSelector]) throws -> [AXUIElement] {
        let keys = [kAXRoleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXChildrenAttribute] as CFArray
        var pending = [window]
        var visited: Set<AXUIElement> = []
        var exact = [[AXUIElement]](repeating: [], count: selectors.count)
        var prefixes = exact
        while let element = pending.popLast() {
            guard visited.insert(element).inserted else { continue }
            guard visited.count <= 10_000 else { throw BenchmarkError("Accessibility search exceeded the window inspection limit.") }
            var attributes: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(element, keys, [], &attributes) == .success,
                  let values = attributes as? [Any], values.count == 4 else { continue }
            if values[0] as? String == kAXButtonRole as String {
                let labels = values[1...2].compactMap { $0 as? String }
                for (index, selector) in selectors.enumerated() {
                    if labels.contains(selector.title) { exact[index].append(element) }
                    else if labels.contains(where: { $0.hasPrefix(selector.title) }) { prefixes[index].append(element) }
                }
            }
            if let children = values[3] as? [AXUIElement] { pending.append(contentsOf: children) }
        }
        let matches = try selectors.indices.map { index in
            let candidates = exact[index].isEmpty ? prefixes[index] : exact[index]
            let chosen = try selectors[index].choose(in: candidates.map(axFrame), number: index + 1)
            if let report = chosen.report { print(report) }
            return candidates[chosen.index]
        }
        guard !CFEqual(matches[0], matches[1]) else { throw BenchmarkError("Both selectors matched the same button.") }
        return matches
    }

    mutating func press(_ index: Int) throws -> Press {
        // SwiftUI can replace a sidebar row while retaining its label.
        let labels = [kAXTitleAttribute, kAXDescriptionAttribute].compactMap { axValue(elements[index], $0) as? String }
        if !labels.contains(where: { $0.hasPrefix(selectors[index].title) }) {
            elements = try Self.resolve(in: window, selectors: selectors)
        }
        if input == .mouse { return try click(elements[index]) }
        let start = hostTime()
        let result = AXUIElementPerformAction(elements[index], kAXPressAction as CFString)
        let roundTrip = (hostTime() - start) * 1_000
        guard result == .success else {
            throw BenchmarkError("Could not press chat button \(index + 1). Accessibility error \(result.rawValue).")
        }
        return Press(start: start, roundTripMilliseconds: roundTrip)
    }
    private func click(_ control: AXUIElement) throws -> Press {
        var pid: pid_t = 0
        guard AXUIElementGetPid(control, &pid) == .success,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let frame = axFrame(control) else { throw BenchmarkError("The test control needs a foreground window.") }
        let point = CGPoint(x: frame.midX, y: frame.midY)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit) == .success
        else { throw BenchmarkError("No accessible control at the requested point.") }
        for _ in 0..<16 {
            guard let item = hit, !CFEqual(item, control) else { break }
            guard let parent = axValue(item, kAXParentAttribute), CFGetTypeID(parent) == AXUIElementGetTypeID()
            else { break }
            hit = unsafeBitCast(parent, to: AXUIElement.self)
        }
        guard let hit, CFEqual(hit, control) else { throw BenchmarkError("Another view covers the test control.") }
        guard let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left),
              let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)
        else { throw BenchmarkError("Could not prepare the test click.") }
        down.setIntegerValueField(.mouseEventClickState, value: 1)
        up.setIntegerValueField(.mouseEventClickState, value: 1)
        let start = hostTime()
        down.post(tap: .cghidEventTap)
        usleep(8_000)
        up.post(tap: .cghidEventTap)
        return Press(start: start, roundTripMilliseconds: (hostTime() - start) * 1_000)
    }

}

private func hostTime() -> Double {
    CMTimeGetSeconds(CMClockGetTime(CMClockGetHostTimeClock()))
}

private func distance(_ first: [UInt8], _ second: [UInt8]) -> Double {
    guard !first.isEmpty, first.count == second.count else { return .infinity }
    var difference = 0
    for index in first.indices { difference += abs(Int(first[index]) - Int(second[index])) }
    return Double(difference) / Double(first.count)
}

private final class Capture: NSObject, SCStreamOutput, @unchecked Sendable {
    struct Frame {
        let time: Double
        let pixels: [UInt8]
    }

    private let crop: CGRect
    private let lock = NSLock()
    private var latestFrame: Frame?
    private var pending: [Frame] = []
    private var collecting = false

    init(crop: CGRect) { self.crop = crop }

    func latest() -> Frame? { lock.withLock { latestFrame } }

    func collect(_ enabled: Bool) {
        lock.withLock {
            collecting = enabled
            pending.removeAll()
        }
    }

    func drain() -> [Frame] {
        lock.withLock {
            let frames = pending
            pending = []
            return frames
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of outputType: SCStreamOutputType) {
        guard outputType == .screen, let buffer = CMSampleBufferGetImageBuffer(sample),
              let info = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              let status = info[.status] as? Int, SCFrameStatus(rawValue: status) == .complete else { return }
        let time = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample))
        guard time.isFinite, CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { return }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let address = CVPixelBufferGetBaseAddress(buffer) else { return }
        let bytes = address.assumingMemoryBound(to: UInt8.self)
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let left = Int(Double(width) * crop.minX), right = Int(Double(width) * crop.maxX)
        let top = Int(Double(height) * crop.minY), bottom = Int(Double(height) * crop.maxY)
        var pixels: [UInt8] = []
        pixels.reserveCapacity((right - left + 1) / 2 * ((bottom - top + 1) / 2))
        for row in stride(from: top, to: bottom, by: 2) {
            for column in stride(from: left, to: right, by: 2) {
                pixels.append(bytes[row * rowBytes + column * 4 + 1])
            }
        }
        let frame = Frame(time: time, pixels: pixels)
        lock.withLock {
            guard latestFrame.map({ $0.time < time }) ?? true else { return }
            latestFrame = frame
            if collecting {
                if pending.count == 120 { pending.removeFirst() }
                pending.append(frame)
            }
        }
    }
}

private struct References {
    let pixels: [[UInt8]]
    var separation: Double { distance(pixels[0], pixels[1]) }

    func matches(_ frame: Capture.Frame, target: Int, separation: Double) -> Bool {
        distance(frame.pixels, pixels[target]) < separation * 0.55 &&
            distance(frame.pixels, pixels[1 - target]) > separation * 0.70
    }
}

private func percentile(_ sorted: [Double], _ proportion: Double) -> String {
    guard !sorted.isEmpty else { return "n/a" }
    let rank = max(1, Int((Double(sorted.count) * proportion).rounded(.up)))
    return String(format: "%.1f", sorted[rank - 1])
}

@main private struct ChatSwitchBenchmark {
    @MainActor static func main() async {
        setbuf(stdout, nil)
        let args = Array(CommandLine.arguments.dropFirst())
        if args == ["--help"] { print(usage); return }
        guard args.count >= 4, args.count.isMultiple(of: 2), let pid = Int32(args[0]), pid > 0,
              let count = Int(args[1]), count > 0, !args[2].isEmpty, !args[3].isEmpty else {
            fputs("Usage: \(usage)\n", stderr)
            exit(64)
        }
        var selectors = [ChatSelector(title: args[2], option: "--first-match"),
                         ChatSelector(title: args[3], option: "--second-match")]
        var input: BenchmarkInput?
        for offset in stride(from: 4, to: args.count, by: 2) {
            if args[offset] == "--input" {
                guard input == nil, let choice = BenchmarkInput(rawValue: args[offset + 1]) else {
                    fputs("Use --input once with ax or mouse.\n", stderr)
                    exit(64)
                }
                input = choice
                continue
            }
            guard let selector = selectors.firstIndex(where: { $0.option == args[offset] }),
                  selectors[selector].match == nil, let match = Int(args[offset + 1]), match > 0 else {
                fputs("Use each match option once with a positive, one-based index.\nUsage: \(usage)\n", stderr)
                exit(64)
            }
            selectors[selector].match = match
        }
        do {
            let matched = try await run(pid: pid, count: count, selectors: selectors, input: input ?? .ax)
            if matched == 0 { exit(1) }
        } catch {
            fputs("\(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    @MainActor private static func run(pid: pid_t, count: Int, selectors: [ChatSelector], input: BenchmarkInput) async throws -> Int {
        guard AXIsProcessTrusted() else { throw BenchmarkError("Accessibility permission is required for the benchmark terminal.") }
        _ = NSApplication.shared
        if input == .mouse {
            NSRunningApplication(processIdentifier: pid)?.activate(options: [])
            try await Task.sleep(for: .milliseconds(300))
        }
        _ = NSScreen.screens
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard let window = content.windows
            .filter({ $0.owningApplication?.processID == pid && $0.windowLayer == 0 && $0.frame.width > 0 && $0.frame.height > 0 })
            .max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) else {
            throw BenchmarkError("No visible app window for process \(pid).")
        }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        let windows = (axValue(app, kAXWindowsAttribute) as? [AXUIElement]) ?? []
        let matchingWindows = windows.filter { element in
            guard let frame = axFrame(element) else { return false }
            return abs(frame.minX - window.frame.minX) <= 4 && abs(frame.minY - window.frame.minY) <= 4 &&
                abs(frame.width - window.frame.width) <= 4 && abs(frame.height - window.frame.height) <= 4
        }
        guard matchingWindows.count == 1, let axWindow = matchingWindows.first else {
            throw BenchmarkError("Could not identify one accessibility window matching the captured window.")
        }
        var buttons = try ChatButtons(window: axWindow, selectors: selectors, input: input)
        let sidebarRight = buttons.elements.compactMap(axFrame).map(\.maxX).max() ?? window.frame.minX
        let left = max(0.42, (sidebarRight - window.frame.minX + 12) / window.frame.width)
        let right = 0.84
        guard right - left >= 0.16 else { throw BenchmarkError("Widen the window so the transcript has room beside the sidebar.") }
        let capture = Capture(crop: CGRect(x: left, y: 0.20, width: right - left, height: 0.55))
        let config = SCStreamConfiguration()
        config.width = 640
        config.height = max(1, Int(640 * window.frame.height / window.frame.width))
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.queueDepth = 5
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        config.showsCursor = false
        let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: window), configuration: config, delegate: nil)
        try stream.addStreamOutput(capture, type: .screen, sampleHandlerQueue: DispatchQueue(label: "Tokenstat.ChatSwitchFrames"))
        try await stream.startCapture()
        do {
            let result = try await measure(count: count, buttons: &buttons, capture: capture)
            try await stream.stopCapture()
            return result
        } catch {
            try? await stream.stopCapture()
            throw error
        }
    }

    @MainActor private static func measure(count: Int, buttons: inout ChatButtons, capture: Capture) async throws -> Int {
        // Warm both targets and end calibration on the second chat so the first sample is a switch.
        _ = try buttons.press(1)
        try await Task.sleep(for: .seconds(3))
        var referencePixels: [[UInt8]] = []
        for target in 0..<2 {
            let press = try buttons.press(target)
            try await Task.sleep(for: .seconds(3))
            guard let frame = capture.latest(), frame.time >= press.start else {
                throw BenchmarkError("No fresh captured frame for chat \(target + 1). Check Screen Recording and window visibility.")
            }
            referencePixels.append(frame.pixels)
        }
        let references = References(pixels: referencePixels)
        let separation = references.separation
        guard separation.isFinite, separation > 1 else {
            throw BenchmarkError("The two transcript regions look too similar. Pick two visually distinct QA chats.")
        }
        print(String(format: "Reference separation %.2f", separation))
        print("Visual timing starts at \(buttons.input.eventName) and ends at the first complete capture frame resembling the settled transcript crop after warmup.")
        print("Capture is capped at 60 Hz. It can miss an earlier useful partial frame and cannot time or isolate individual render phases.")

        var times: [Double] = []
        var pressTimes: [Double] = []
        for round in 0..<count {
            let target = round % 2
            if let last = capture.latest(), !references.matches(last, target: 1 - target, separation: separation) {
                // Recover from a missed transition before starting another timed switch.
                _ = try buttons.press(1 - target)
                try await Task.sleep(for: .seconds(2))
                guard let reset = capture.latest(), references.matches(reset, target: 1 - target, separation: separation) else {
                    print("switch \(round + 1) to \(target + 1): unmatched starting transcript")
                    continue
                }
            }
            capture.collect(true)
            let press = try buttons.press(target)
            pressTimes.append(press.roundTripMilliseconds)
            var first: Capture.Frame?
            let deadline = press.start + 4
            repeat {
                first = capture.drain().first { frame in
                    frame.time >= press.start && frame.time <= deadline && references.matches(frame, target: target, separation: separation)
                }
                if first != nil || hostTime() >= deadline { break }
                try await Task.sleep(for: .milliseconds(16))
            } while true
            capture.collect(false)

            if let first {
                let elapsed = (first.time - press.start) * 1_000
                times.append(elapsed)
                print(String(format: "switch %lld to %d: resemblance %.1f ms, \(buttons.input.durationLabel) %.1f ms",
                             round + 1, target + 1, elapsed, press.roundTripMilliseconds))
            } else {
                print(String(format: "switch %lld to %d: no match within 4 s, \(buttons.input.durationLabel) %.1f ms",
                             round + 1, target + 1, press.roundTripMilliseconds))
            }
            try await Task.sleep(for: .milliseconds(550))
        }
        let sorted = times.sorted()
        let sortedPresses = pressTimes.sorted()
        print("Resemblance matched \(times.count)/\(count), unmatched \(count - times.count), p50 \(percentile(sorted, 0.50)) ms, p95 \(percentile(sorted, 0.95)) ms")
        print("\(buttons.input.durationLabel) \(pressTimes.count) samples, p50 \(percentile(sortedPresses, 0.50)) ms, p95 \(percentile(sortedPresses, 0.95)) ms")
        return times.count
    }
}
