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
            .sheet(isPresented: $showing) {
                ClientDealSheet(percent: percent ?? store.dealPercent() ?? 0) {
                    showing = false
                    Task {
                        try? await Task.sleep(for: .milliseconds(450))
                        store.showPaywall = true
                    }
                } onClose: {
                    showing = false
                }
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
            }
    }
}

private struct ClientDealSheet: View {
    let percent: Int
    let onSee: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            ClientDealTag()
            Text(ClientDealCopy.headline(percent))
                .font(ClientType.screenTitle.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
            Text(L10n.text("apple.clientdeal.sheet_body"))
                .font(ClientType.body)
                .foregroundStyle(.secondary)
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
                    .padding(.vertical, 12)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.white)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background)
    }
}

#endif
