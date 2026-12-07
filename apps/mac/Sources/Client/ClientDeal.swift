// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
//
// Source-available: source sharing and own builds are permitted.
// Store and commercial distribution of builds is reserved. See LICENSE.
// "tokenstat" is a trademark of pueev OU. See TRADEMARK.md.

import SwiftUI

#if !os(macOS)

enum ClientDealCopy {
    static var tag: String { L10n.text("apple.clientdeal.tag") }

    static func headline(_ percent: Int) -> String {
        L10n.text("apple.clientdeal.headline", "\(percent)")
    }

    static var ends: String {
        L10n.text("apple.clientdeal.ends", ClientDeal.end.formatted(date: .abbreviated, time: .shortened))
    }
}

struct ClientDealStrip: View {
    let percent: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ClientDealTag()
            Text(ClientDealCopy.headline(percent))
                .font(ClientType.sectionTitle.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
            Text(L10n.text("apple.clientdeal.strip_body") + " " + ClientDealCopy.ends)
                .font(ClientType.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Theme.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .overlay { ClientDealBorder() }
        .accessibilityElement(children: .combine)
    }
}

struct ClientDealBorder: View {
    var body: some View {
        RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
            .strokeBorder(
                LinearGradient(colors: [Theme.secondary, Theme.accent], startPoint: .leading, endPoint: .trailing),
                lineWidth: 1.5
            )
    }
}

struct ClientDealBadge: View {
    let percent: Int

    var body: some View {
        Text(L10n.text("apple.clientdeal.badge", "\(percent)"))
            .font(ClientType.caption.weight(.bold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                LinearGradient(colors: [Theme.secondary, Theme.accent], startPoint: .leading, endPoint: .trailing),
                in: Capsule()
            )
    }
}

struct ClientDealPrice: View {
    let price: String
    let list: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(price)
                    .font(ClientType.figureSmall)
                    .foregroundStyle(Theme.secondary)
                Text(list)
                    .font(ClientType.label.weight(.semibold))
                    .strikethrough()
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(L10n.text("apple.clientdeal.was", list))
                Text(L10n.text("apple.clientdeal.first_year"))
                    .font(ClientType.caption)
                    .foregroundStyle(.secondary)
            }
            Text(L10n.text("apple.clientdeal.then", list))
                .font(ClientType.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ClientDealTag: View {
    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Theme.secondary)
                .frame(width: 7, height: 7)
            Text(ClientDealCopy.tag)
                .font(Theme.mono(11, weight: .bold))
                .tracking(1.4)
                .foregroundStyle(Theme.secondary)
        }
    }
}

struct ClientDealOffer: ViewModifier {
    let store: ClientStore
    let account: Account?
    let ready: Bool
    @Binding var showing: Bool

    @AppStorage("client.deal.lastOffered") private var lastOffered: Double = 0
    @State private var openPlansAfterClose = false

    private var percent: Int? {
        guard let account, store.dealWanted(by: account) else { return nil }
        return store.dealPercent()
    }

    private var due: Bool {
        guard percent != nil, lastOffered > 0 else { return percent != nil }
        return !Calendar.current.isDateInToday(Date(timeIntervalSince1970: lastOffered))
    }

    func body(content: Content) -> some View {
        content
            .task(id: ready && due) {
                guard ready, due else { return }
                try? await Task.sleep(for: .seconds(1.5))
                guard !Task.isCancelled, ready, due else { return }
                lastOffered = Date.now.timeIntervalSince1970
                showing = true
            }
            .onChange(of: percent) { _, current in
                if current == nil { showing = false }
            }
            .sheet(isPresented: $showing, onDismiss: {
                guard openPlansAfterClose else { return }
                openPlansAfterClose = false
                store.showPaywall = true
            }) {
                if let percent {
                    ClientDealSheet(percent: percent) {
                        openPlansAfterClose = true
                        showing = false
                    } onClose: {
                        showing = false
                    }
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                }
            }
    }
}

private struct ClientDealSheet: View {
    let percent: Int
    let onSee: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            Spacer(minLength: 0)
            ClientDealBurst(percent: percent)
            ClientDealTag()
            Text(ClientDealCopy.headline(percent))
                .font(ClientType.screenTitle.weight(.bold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(L10n.text("apple.clientdeal.sheet_body"))
                .font(ClientType.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(ClientDealCopy.ends)
                .font(ClientType.caption.weight(.semibold))
                .foregroundStyle(Theme.secondary)
            Spacer(minLength: 0)
            Button(action: onSee) {
                ActionIcon.plans.label(L10n.text("apple.clientdeal.see"))
                    .labelStyle(ActionLabelStyle())
                    .font(ClientType.label.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.white)
            .background(
                LinearGradient(colors: [Theme.secondary, Theme.accent], startPoint: .leading, endPoint: .trailing),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            Button(action: onClose) {
                ActionIcon.dismiss.label(L10n.text("apple.clientdeal.not_now"))
                    .labelStyle(ActionLabelStyle())
                    .font(ClientType.label.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.accent)
        }
        .padding(Theme.Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack(alignment: .top) {
                Theme.background
                RadialGradient(
                    colors: [Theme.secondary.opacity(0.28), Theme.accent.opacity(0.08), .clear],
                    center: .top,
                    startRadius: 0,
                    endRadius: 420
                )
            }
            .ignoresSafeArea()
        }
    }
}

struct ClientDealReader<Content: View>: View {
    let account: Account
    @ViewBuilder let content: (Int?) -> Content

    @Environment(ClientStore.self) private var store

    var body: some View {
        content(store.dealWanted(by: account) ? store.dealPercent() : nil)
    }
}

struct ClientDealCornerBadge: View {
    let percent: Int

    var body: some View {
        HStack(spacing: 5) {
            ClientDealStar(points: 4, inner: 0.3)
                .fill(Color.white)
                .frame(width: 10, height: 10)
            Text(L10n.text("apple.clientdeal.corner_badge", "\(percent)"))
                .font(Theme.mono(11, weight: .bold))
                .tracking(0.8)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            LinearGradient(colors: [Theme.secondary, Theme.accent], startPoint: .leading, endPoint: .trailing),
            in: Capsule()
        )
        .shadow(color: Theme.secondary.opacity(0.45), radius: 8, y: 2)
        .accessibilityHidden(true)
    }
}

struct ClientDealLine: View {
    let percent: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(ClientDealCopy.headline(percent))
                .font(ClientType.label.weight(.bold))
                .foregroundStyle(Theme.secondary)
            Text(ClientDealCopy.ends)
                .font(ClientType.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct ClientDealBurst: View {
    let percent: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private static let sparkles: [(x: CGFloat, y: CGFloat, size: CGFloat)] = [
        (-104, -62, 14), (98, -78, 10), (118, 22, 16), (-118, 34, 10), (-62, 92, 12), (70, 96, 9),
    ]

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            ZStack {
                Circle()
                    .fill(RadialGradient(
                        colors: [Theme.secondary.opacity(0.55), Theme.accent.opacity(0.18), .clear],
                        center: .center,
                        startRadius: 8,
                        endRadius: 130
                    ))
                    .frame(width: 260, height: 260)
                    .scaleEffect(1 + 0.06 * sin(t * 2))
                ClientDealRays(count: 18)
                    .fill(AngularGradient(
                        colors: [Theme.secondary.opacity(0.35), Theme.accent.opacity(0.05), Theme.secondary.opacity(0.35)],
                        center: .center
                    ))
                    .frame(width: 250, height: 250)
                    .rotationEffect(.degrees(t * 10))
                ClientDealStar(points: 16, inner: 0.86)
                    .fill(LinearGradient(colors: [Theme.secondary, Theme.accent], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 158, height: 158)
                    .shadow(color: Theme.secondary.opacity(0.55), radius: 20)
                    .rotationEffect(.degrees(-t * 6))
                ClientDealStar(points: 16, inner: 0.86)
                    .stroke(Color.white.opacity(0.35), lineWidth: 1.5)
                    .frame(width: 140, height: 140)
                    .rotationEffect(.degrees(-t * 6))
                VStack(spacing: -6) {
                    Text(L10n.text("apple.clientdeal.burst_percent", "\(percent)"))
                        .font(Theme.font(46, weight: .heavy, relativeTo: .largeTitle))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(L10n.text("apple.clientdeal.burst_off"))
                        .font(Theme.mono(15, weight: .bold))
                        .tracking(4)
                }
                .foregroundStyle(Color.white)
                .frame(width: 120)
                .scaleEffect(1 + 0.035 * sin(t * 3))
                ForEach(Array(Self.sparkles.enumerated()), id: \.offset) { index, sparkle in
                    ClientDealStar(points: 4, inner: 0.28)
                        .fill(index.isMultiple(of: 2) ? Color.white : Theme.secondary)
                        .frame(width: sparkle.size, height: sparkle.size)
                        .offset(x: sparkle.x, y: sparkle.y)
                        .opacity(reduceMotion ? 0.8 : 0.25 + 0.75 * abs(sin(t * 1.7 + Double(index) * 1.1)))
                        .scaleEffect(reduceMotion ? 1 : 0.7 + 0.3 * abs(sin(t * 1.7 + Double(index) * 1.1)))
                }
            }
            .frame(width: 260, height: 256)
        }
        .scaleEffect(appeared ? 1 : 0.55)
        .opacity(appeared ? 1 : 0)
        .onAppear {
            guard !reduceMotion else {
                appeared = true
                return
            }
            withAnimation(.spring(duration: 0.6, bounce: 0.45)) {
                appeared = true
            }
        }
        .accessibilityHidden(true)
    }
}

struct ClientDealStar: Shape {
    var points: Int
    var inner: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        for index in 0..<(points * 2) {
            let length = index.isMultiple(of: 2) ? radius : radius * inner
            let angle = Double(index) * .pi / Double(points) - .pi / 2
            let point = CGPoint(x: center.x + CGFloat(cos(angle)) * length, y: center.y + CGFloat(sin(angle)) * length)
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.closeSubpath()
        return path
    }
}

struct ClientDealRays: Shape {
    var count: Int

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let half = .pi / Double(count) * 0.45
        var path = Path()
        for index in 0..<count {
            let angle = Double(index) * 2 * .pi / Double(count)
            path.move(to: center)
            path.addLine(to: CGPoint(x: center.x + CGFloat(cos(angle - half)) * radius, y: center.y + CGFloat(sin(angle - half)) * radius))
            path.addLine(to: CGPoint(x: center.x + CGFloat(cos(angle + half)) * radius, y: center.y + CGFloat(sin(angle + half)) * radius))
            path.closeSubpath()
        }
        return path
    }
}

#endif
