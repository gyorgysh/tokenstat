// SPDX-License-Identifier: LicenseRef-tokenstat-source-available

import SwiftUI

struct FadingLine: View {
    let text: String
    var reveal = false
    var fade: CGFloat = DisplayFit.dp(22)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ideal: CGFloat = 0
    @State private var shown: CGFloat = 0
    @State private var slide: CGFloat = 0

    private var overflow: CGFloat { max(0, ideal - shown) }
    private var truncated: Bool { overflow > 0.5 }

    private var revealDistance: CGFloat { reveal && truncated && !reduceMotion ? overflow : 0 }

    var body: some View {
        Text(text)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { ideal = $0 }
            .offset(x: -slide)
            .frame(minWidth: 0, maxWidth: ideal > 0 ? ideal : .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { shown = $0 }
            .clipped()
            .mask { edges }
            .task(id: revealDistance) {
                let distance = revealDistance
                guard distance > 0 else {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { slide = 0 }
                    return
                }
                if slide == 0 {
                    do { try await Task.sleep(for: .milliseconds(550)) } catch { return }
                }
                let duration = min(6, max(0.25, Double(abs(distance - slide)) / 45))
                withAnimation(.linear(duration: duration)) { slide = distance }
            }
            .help(text)
            .accessibilityLabel(text)
    }

    @ViewBuilder
    private var edges: some View {
        if truncated, shown > fade * 2 {
            let width = fade / shown
            let leading = slide > 0.5 ? width : 0
            let trailing = slide >= overflow - 0.5 ? 0 : width
            LinearGradient(
                stops: [
                    .init(color: leading > 0 ? .clear : .black, location: 0),
                    .init(color: .black, location: leading),
                    .init(color: .black, location: 1 - trailing),
                    .init(color: trailing > 0 ? .clear : .black, location: 1),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: slide > 0.5)
        } else {
            Rectangle()
        }
    }
}
