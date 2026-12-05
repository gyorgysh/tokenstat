// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
//
// Source-available: source sharing and own builds are permitted.
// Store and commercial distribution of builds is reserved. See LICENSE.
// "tokenstat" is a trademark of pueev OU. See TRADEMARK.md.

import Foundation
import Observation
import SwiftUI

/// App-wide launch gate: logo splash until the host is answering, then the
/// real window (wireframes → data).
///
/// Three beats, on purpose:
/// 1. **Splash** — mark only, full window, while launchd / the socket comes up.
/// 2. **Wireframes** — Home draws pulsing skeletons while the archive answers.
/// 3. **Content** — numbers replace skeletons with a short fade.
@MainActor
@Observable
final class LaunchState {
    private(set) var hostReady = false
    #if os(macOS)
    private(set) var hostTakingLonger = false
    private static var hostPreparation: Task<Void, Never>?
    @ObservationIgnored private var transportPrepared = false
    #endif

    #if !os(macOS)
    private static let minimumSplash: Duration = .milliseconds(560)
    #endif

    private static let hostDeadline: Duration = .seconds(8)

    func prepare() async {
        let started = ContinuousClock.now

        #if os(macOS)
        // All windows share preparation. No window can change the host policy
        // through the app while startup is still reconciling it.
        if Self.hostPreparation == nil {
            Self.hostPreparation = Task.detached(priority: .userInitiated) {
                await BridgeLaunch.wait()
                HostAgentInstaller.refreshIfStale()
                Bridge.ensureHosted()
                HostAgentInstaller.reconcileLaunchPolicy()
            }
        }
        await Self.hostPreparation?.value
        guard !Task.isCancelled else { return }
        transportPrepared = true
        let deadline = started + Self.hostDeadline
        while !hostReady, !Task.isCancelled, ContinuousClock.now < deadline {
            if await Bridge.launchHostResponding() { break }
            try? await ContinuousClock().sleep(until: min(deadline, .now + .milliseconds(500)))
        }
        #else
        await BridgeLaunch.wait()

        await Task.detached(priority: .userInitiated) {
            Bridge.ensureHosted()
        }.value

        let deadline = ContinuousClock.now + Self.hostDeadline
        while ContinuousClock.now < deadline {
            if await Bridge.hostSettled() {
                break
            }
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
        }
        let elapsed = ContinuousClock.now - started
        if elapsed < Self.minimumSplash {
            try? await Task.sleep(for: Self.minimumSplash - elapsed)
        }
        #endif
        guard !Task.isCancelled else { return }
        revealWindow()
    }

    private func revealWindow() {
        guard !hostReady else { return }
        // Inserting NavigationSplitView under an animation is what macOS 27
        // aborts on: the hosted column reports a new min/max during the same
        // Update Constraints pass, and AppKit calls abort(). withAnimation(nil)
        // also blocks an ambient transaction from a parent.
        withAnimation(nil) {
            hostReady = true
        }
    }

    #if os(macOS)
    func showSlowStartup() async {
        try? await Task.sleep(for: Self.hostDeadline)
        guard !Task.isCancelled, !hostReady else { return }
        if transportPrepared {
            // The selected transport is safe to use. Existing screen-level
            // recovery can report an offline or incompatible helper.
            revealWindow()
        } else {
            hostTakingLonger = true
        }
    }
    #endif
}

struct LaunchSplashView: View {
    var isFullScreen = false
    var hostTakingLonger = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            #if os(macOS)
            if #available(macOS 26, *) {
                SidebarGlassSurface(isFullScreen: isFullScreen, cornerRadius: 0)
                    .ignoresSafeArea()
            } else {
                Theme.sidebar.ignoresSafeArea()
            }
            #else
            Theme.background.ignoresSafeArea()
            #endif
            VStack(spacing: Theme.Space.m) {
                LogoMark(size: 44, animated: !reduceMotion)
                if hostTakingLonger {
                    Text(L10n.text("apple.hoststatus.reconnecting_to_tokenstat.aab873f3"))
                        .font(Theme.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(hostTakingLonger
            ? L10n.text("apple.hoststatus.reconnecting_to_tokenstat.aab873f3")
            : L10n.text("apple.launchstate.starting_tokenstat.b284c345"))
    }
}

private struct HostReadyKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var hostReady: Bool {
        get { self[HostReadyKey.self] }
        set { self[HostReadyKey.self] = newValue }
    }
}
