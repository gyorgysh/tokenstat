// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
import Metal
import SwiftUI

struct ChatStartSendingView: View {
    let startedAt: Double
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDimFlashingLights) private var dimFlashingLights
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        GeometryReader { pane in
            let focus = CGPoint(x: pane.size.width * 0.5, y: pane.size.height * 0.46)
            TimelineView(.animation(minimumInterval: 1 / 45, paused: !active || reduceMotion || dimFlashingLights)) { frame in
                ChatStartMeter(elapsed: max(0, frame.date.timeIntervalSinceReferenceDate - startedAt),
                               still: reduceMotion || dimFlashingLights, opaque: reduceTransparency)
            }
            .frame(width: min(600, pane.size.width), height: 180)
            .position(focus)
            .accessibilityHidden(true)
            Text(L10n.text("common.new_chat.preparing"))
                .font(Theme.font(14, weight: .medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(width: max(1, pane.size.width - 48))
                .position(x: focus.x, y: focus.y + 76)
        }
        .accessibilityElement(children: .combine)
        .allowsHitTesting(false)
    }
}

struct ChatStartMeter: View {
    let elapsed: Double
    var still = false
    var opaque = false
    @Environment(\.colorScheme) private var colorScheme

    private static let period = 1.5
    private static let stagger = 0.16
    private static let usesMetal: Bool = {
        let arguments = ProcessInfo.processInfo.arguments
        return !arguments.contains("--native-chat-rendering") && MTLCreateSystemDefaultDevice() != nil
    }()

    var body: some View {
        GeometryReader { pane in
            let t = max(0, elapsed)
            let arrival = still ? 1 : 1 - exp(-t * 6)
            let scale = 1.7 + arrival * 0.15
            let side = TokenstatLogoGeometry.inkSide * scale
            let origin = CGPoint(x: pane.size.width * 0.5 - side * 0.5, y: pane.size.height * 0.5 - side * 0.5 - 12)
            let dark = colorScheme == .dark
            let radius = TokenstatLogoGeometry.cornerRadius * scale
            let bars = TokenstatLogoGeometry.bars.map { bar in
                CGRect(x: origin.x + bar.rect.minX * scale, y: origin.y + bar.rect.minY * scale,
                       width: bar.rect.width * scale, height: bar.rect.height * scale)
            }
            ZStack {
                Canvas { context, _ in
                    if !opaque {
                        var pool = context
                        pool.addFilter(.blur(radius: 26))
                        let floor = CGRect(x: origin.x - 6, y: origin.y + side * 0.55, width: side + 12, height: side * 0.5)
                        pool.fill(Ellipse().path(in: floor), with: .color(Theme.accent.opacity((dark ? 0.30 : 0.16) * arrival)))
                    }

                    for (index, bar) in TokenstatLogoGeometry.bars.enumerated() {
                        let rect = bars[index]
                        let face = RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect)
                        context.fill(face, with: .color(bar.color.opacity(dark ? 0.10 : 0.14)))
                        context.stroke(face, with: .color(bar.color.opacity(dark ? 0.45 : 0.55)), lineWidth: 0.8)

                        if !Self.usesMetal {
                            let phase = (t / Self.period - Double(index) * Self.stagger) * 2 * .pi
                            let wave = 0.5 - 0.5 * cos(phase)
                            let level = still ? 1 : 0.28 + 0.72 * wave
                            let height = rect.height * level * arrival
                            let fill = CGRect(x: rect.minX, y: rect.maxY - height, width: rect.width, height: height)
                            var clipped = context
                            clipped.clip(to: face)
                            clipped.fill(Path(fill), with: .linearGradient(
                                Gradient(colors: [bar.color.opacity(0.95), bar.color.opacity(0.70)]),
                                startPoint: CGPoint(x: fill.midX, y: fill.minY), endPoint: CGPoint(x: fill.midX, y: fill.maxY)))
                            if height > 1 {
                                clipped.fill(Path(CGRect(x: fill.minX, y: fill.minY, width: fill.width, height: 1)),
                                             with: .color(.white.opacity(dark ? 0.55 : 0.70)))
                            }
                        }
                    }
                }
                if Self.usesMetal {
                    let colors = TokenstatLogoGeometry.bars.map { Shader.Argument.color($0.color) }
                    let bounds = bars.map { Shader.Argument.float4($0.minX, $0.minY, $0.width, $0.height) }
                    Path { path in
                        for rect in bars {
                            path.addPath(RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect))
                        }
                    }
                    .fill(Color.white)
                    .colorEffect(ShaderLibrary.chatSendingMeter(
                        .float(t.truncatingRemainder(dividingBy: Self.period)), .float(arrival), .float(still ? 1 : 0),
                        .float(dark ? 0.55 : 0.70), bounds[0], bounds[1], bounds[2],
                        colors[0], colors[1], colors[2]
                    ))
                }
            }
        }
    }
}
