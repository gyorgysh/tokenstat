// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
#if os(macOS)
import SwiftUI

@MainActor
struct ProjectBrowserView: View {
    let workspaceID: String
    var initialURL = ""
    var waitsForService = false
    var allowsExternalNavigation = false
    var isSurfaceVisible = true
    var isParked = false
    var onURLChange: (String) -> Void = { _ in }

    var body: some View {
        let owner = WorkViewedChange.owner(folderID: workspaceID)
        let route = WorkDestinationResolver.route(folderID: workspaceID)
        let generation = WorkSessionContext.shared.generation
        ProjectBrowserContent(owner: owner, peer: route.peer, initialURL: initialURL, waitsForService: waitsForService,
            allowsExternalNavigation: allowsExternalNavigation, isSurfaceVisible: isSurfaceVisible, isParked: isParked,
            sessionGeneration: generation, onURLChange: onURLChange)
            .id(SessionIdentity(owner: BrowserHistory.key(for: owner) ?? workspaceID, generation: generation))
    }

    private struct SessionIdentity: Hashable {
        let owner: String
        let generation: UInt64
    }
}

@MainActor
private struct ProjectBrowserContent: View {
    let initialURL: String
    let waitsForService: Bool
    let allowsExternalNavigation: Bool
    let isSurfaceVisible: Bool
    let isParked: Bool
    let onURLChange: (String) -> Void
    let owner: WorkReference?
    let peer: String?
    let sessionGeneration: UInt64
    @State private var session: ProjectBrowserSession

    init(owner: WorkReference?, peer: String?, initialURL: String, waitsForService: Bool,
         allowsExternalNavigation: Bool, isSurfaceVisible: Bool, isParked: Bool, sessionGeneration: UInt64,
         onURLChange: @escaping (String) -> Void) {
        self.initialURL = initialURL
        self.waitsForService = waitsForService
        self.allowsExternalNavigation = allowsExternalNavigation
        self.isSurfaceVisible = isSurfaceVisible
        self.isParked = isParked
        self.onURLChange = onURLChange
        self.owner = owner
        self.peer = peer
        self.sessionGeneration = sessionGeneration
        _session = State(initialValue: Self.makeSession(owner: owner, peer: peer, generation: sessionGeneration))
    }

    var body: some View {
        VStack(spacing: 0) {
            if let error = session.error { Banner(text: error, severity: .danger) }
            BrowserView(url: session.transportURL, allowsExternalNavigation: allowsExternalNavigation, isSurfaceVisible: isSurfaceVisible,
                isParked: isParked,
                navigationGeneration: session.navigationGeneration, loadRevision: session.loadRevision,
                displayURL: session.targetURL, recentPorts: session.recentPorts,
                onNavigate: { address in Task { await session.open(address) } },
                displayAddress: session.canonicalURL,
                onLocalNavigation: { request, isMainFrame, traversal in
                    session.intercept(request, isMainFrame: isMainFrame, historyItemID: traversal?.id,
                        historyDirection: traversal?.direction ?? 0)
                },
                canGoBack: session.canGoBack, canGoForward: session.canGoForward,
                onBack: { Task { await session.goBack() } },
                onForward: { Task { await session.goForward() } },
                historyItemToRestore: session.historyItemToRestore,
                onPageHistoryChange: { mutation, items, currentID, generation in
                    session.observedHistory(mutation, items: items, currentID: currentID, generation: generation)
                },
                onPageHistoryTraverse: { delta, generation in session.traverseHistory(delta, generation: generation) },
                onURLChange: { actual, completion in
                    session.observed(actual, generation: completion.generation, registered: completion.registered,
                        nativeHistoryID: completion.nativeHistoryID)
                })
                .id(session.id)
        }
        .task(id: initialURL) {
            if session.isClosed {
                session = Self.makeSession(owner: owner, peer: peer, generation: sessionGeneration)
            }
            if !initialURL.isEmpty, initialURL != session.targetURL || session.transportURL.isEmpty {
                await session.open(initialURL, waitsForService: waitsForService)
            }
        }
        .onChange(of: session.targetURL) { _, target in
            if !session.transportURL.isEmpty { onURLChange(target) }
        }
        .onDisappear { session.close() }
    }

    private static func makeSession(owner: WorkReference?, peer: String?, generation: UInt64) -> ProjectBrowserSession {
        ProjectBrowserSession(owner: owner, peer: peer, isCurrent: {
            WorkSessionContext.shared.generation == generation
                && WorkSessionContext.shared.scope == owner?.scope
                && (peer != nil || WorkSessionContext.shared.localHostIdentity == owner?.hostIdentity)
        })
    }
}
#endif
