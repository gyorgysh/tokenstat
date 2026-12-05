#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-tokenstat-source-available
"""Exercise actual workspace refresh methods without a UI, account, or network."""
from pathlib import Path
import subprocess
import tempfile
root = Path(__file__).resolve().parents[1]
source = (root / 'apps/mac/Sources/Client/ClientWorkspacesView.swift').read_text()
def method(signature):
    start = source.index(signature, source.index('final class ClientWorkspacesModel'))
    brace = source.index('{\n', start)
    end, depth = brace + 1, 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    return source[start:end].replace('private func', 'func')
methods = '\n'.join(method(s) for s in [
    '    func refresh(account:', '    func refresh(directory:', '    private func performDirectoryRefresh(',
    '    func connect(', '    func autoConnectLastHost(', '    func deactivate(',
    '    private func reloadRemote(', '    private func performRemoteRefresh(',
])
directory_start = source.index('struct ClientMachineDirectoryInput')
directory = source[directory_start:source.index('@Observable', directory_start)]
host_source = (root / 'apps/mac/Sources/Client/ClientHostWorkspacesView.swift').read_text()
host_start = host_source.index('@MainActor\nfinal class ClientHostWorkspacesModel')
host_end = host_source.index('    func requestAccess(peerKey:', host_start)
host_model = host_source[host_start:host_end].replace('@ObservationIgnored ', '')
swift = r'''import Foundation
struct ClientHost: Hashable { let peerKey: String; let name: String; let online: Bool?; let machineID: String? }
struct Machine {
    var isHost = true
    let publicIdentity: String?
    var label: String?
    var machineID: String?
    var online: Bool? = true
    var telemetry: Int = 0
}
struct Account { var thisMachineID: String?; let machines: [Machine] }
''' + directory + r'''
struct Identity { let key: String; let label: String }
struct Peer { let key: String }
struct GitStatus: Equatable { var files: [String] }
struct WorkspaceFolder: Equatable {
    let id: String
    var gitStatusPending: Bool? = nil
    var git: GitStatus? = nil
    var name: String = ""
}
enum BridgeError: LocalizedError {
    case core(String, String)
    var errorDescription: String? {
        switch self { case .core(_, let message): return message }
    }
}
@MainActor enum ClientRefresh { static func pull(_ key: String, work: () async -> Void) async { await work() } }
struct ClientHostConnectionTiming {
    static func make() -> Self? { nil }
    func mark(_ stage: String) {}
}
struct PtySessionInfo: Equatable { let id: String }
struct ChatRecentConversation: Equatable { let id: String }
struct HostSnapshot {
    let folders: [WorkspaceFolder]
    let sessions: [PtySessionInfo]
    let chats: [ChatRecentConversation]
    let loadedAt: Date
}
final class ClientTerminalSession { func stop() {} }
enum ClientDeviceName {
    static let marketing = "Phone"
    static func publish() async {}
}
@MainActor final class WorkAccessStore { static let shared = WorkAccessStore(); var generation: UInt64 = 0 }
@MainActor final class WorkSessionContext {
    static let shared = WorkSessionContext()
    var scope: String? = "A"
    var generation: UInt64 = 0
}
@MainActor enum EcosystemPublisher { static var lease: Int? = 1 }
@MainActor enum Bridge {
    static var allowed = true
    static var identities: [CheckedContinuation<Identity, Error>?] = []
    static var identityCalls = 0, remoteCalls = 0
    static var includeGitRequests: [Bool] = []
    static var folderWaiters: [CheckedContinuation<[WorkspaceFolder], Error>?] = []
    static func machineIdentity() async throws -> Identity {
        identityCalls += 1; return try await withCheckedThrowingContinuation { identities.append($0) }
    }
    static func identity(_ i: Int) { let held = identities[i]; identities[i] = nil; held?.resume(returning: .init(key: "self", label: "Phone")) }
    static func identityFailure(_ i: Int) { let held = identities[i]; identities[i] = nil; held?.resume(throwing: CancellationError()) }
    static func peers() async throws -> [Peer] { [.init(key: "host")] }
    static func pair(key: String, label: String, address: String) async throws -> Peer { .init(key: key) }
    static func setTunnel(_ enabled: Bool) async throws -> Bool { enabled }
    static func workspaceAccessAllowed(peer: String) async throws -> Bool { allowed }
    static func askWorkspaceAccess(peer: String) async throws -> Bool { true }
    static func remoteWorkspaces(peer: Peer, includeGit: Bool = true) async throws -> [WorkspaceFolder] {
        remoteCalls += 1
        includeGitRequests.append(includeGit)
        return try await withCheckedThrowingContinuation { folderWaiters.append($0) }
    }
    static func folderResult(_ i: Int, _ result: Result<[WorkspaceFolder], Error>) {
        let held = folderWaiters[i]
        folderWaiters[i] = nil
        held?.resume(with: result)
    }
    static func folders(_ i: Int, _ id: String, pending: Bool? = nil) {
        folderResult(i, .success([.init(id: id, gitStatusPending: pending)]))
    }
}
@MainActor enum ClientRemote {
    static var detailsUnavailable = false
    static var holdChats = false
    static var waitingForChats: CheckedContinuation<Void, Never>?
    static func ptyList(peer: String) async throws -> [PtySessionInfo] {
        if detailsUnavailable { throw BridgeError.core("transport", "sessions unavailable") }
        return [.init(id: "terminal")]
    }
    static func recentChats(peer: String) async throws -> [ChatRecentConversation] {
        if holdChats { await withCheckedContinuation { waitingForChats = $0 } }
        if detailsUnavailable { throw BridgeError.core("transport", "chats unavailable") }
        return [.init(id: "chat")]
    }
}
@MainActor final class Model {
    let ownerScope = WorkSessionContext.shared.scope
    var retired = false, remoteLoadGeneration = UUID()
    var directoryRefresh: (ticket: UUID, input: ClientMachineDirectoryInput, generation: UInt64, task: Task<Void, Never>)?
    var hosts: [ClientHost] = [] { didSet { hostWrites += 1 } }; var hostWrites = 0
    var thisDeviceName: String?
    var connectedKey: String?, isConnecting: String?, chosenPeer: String?, pendingPeer: String?
    var hostSnapshots: [String: HostSnapshot] = [:]
    var loadedHostKeys: Set<String> = [], staleHostKeys: Set<String> = [], deniedHostKeys: Set<String> = []
    var backgroundSweep: Task<Void, Never>?, refreshBackgroundAfterSweep = false
    var backgroundTickets: [String: UUID] = [:]
    var activeTerminal: ClientTerminalSession?
    var errorMessage: String?, infoMessage: String?, awaitingAccessHost: String?, awaitingAccessPeerKey: String?
    var lastConnectedHostKey: String? { nil }
    var lastConnectedHost: String?
    var autoConnectEnabled = true
    func isAutoConnectEnabled(for peer: String) -> Bool { autoConnectEnabled }
    func warmRememberedHosts() {}
    func rememberHost(_ peer: String) {}
    func setAutoConnect(_ on: Bool, for peer: String) {}
    func stopWatchingForAccess() {}
    func watchForAccess(_ host: ClientHost) {}
    func dropHostSnapshot(_ peer: String) {
        hostSnapshots.removeValue(forKey: peer)
        loadedHostKeys = Set(hostSnapshots.keys)
        staleHostKeys.remove(peer)
    }
    var dialCount = 0
    func dial(_ host: ClientHost, recovering: Bool) async { dialCount += 1 }
    func autoDial(_ host: ClientHost) async { await dial(host, recovering: false) }
    func disconnect(manual: Bool = true) { remoteLoadGeneration = UUID(); connectedKey = nil }
    func migrateLegacyHost() {}
    var folders: [WorkspaceFolder] = [] { didSet { folderWrites += 1 } }; var folderWrites = 0
    var sessions: [PtySessionInfo] = [], recentChats: [ChatRecentConversation] = []
    var remoteRefresh: (ticket: UUID, peer: String, generation: UUID, task: Task<Void, Never>)?
    func publishEcosystem(_ folders: [WorkspaceFolder], peer: String, host: String, lease: Int?) {}
''' + methods + r'''
}
@MainActor func until(_ predicate: () -> Bool) async {
    for _ in 0..<10000 { if predicate() { return }; await Task.yield() }
    precondition(predicate())
}
''' + host_model + r'''
    static func expireGit() {
        guard let cached = recentGit else { preconditionFailure("Expected primed Git cache") }
        recentGit = RecentGit(peer: cached.peer, session: cached.session, access: cached.access,
                              expires: .now, folders: cached.folders)
    }
    func requestAccess(peerKey: String) async {}
    func watchForAccess(peerKey: String, name: String) {}
}
@MainActor func checkHostDirectoryRecovery() async {
    let model = ClientHostWorkspacesModel()
    let unavailable = BridgeError.core("transport", "git status unavailable")
    func startEnrichment(_ project: String) async -> (Task<Void, Never>, Int) {
        let quick = Bridge.remoteCalls
        let read = Task { await model.connect(peerKey: "host", name: "Host") }
        await until { Bridge.remoteCalls == quick + 1 }
        precondition(!Bridge.includeGitRequests[quick], "Retry skipped the quick directory for a provisional list")
        Bridge.folders(quick, project, pending: true)
        let full = quick + 1
        await until { Bridge.remoteCalls == full + 1 }
        precondition(Bridge.includeGitRequests[full])
        precondition(model.folders.first?.id == project && !model.showsConnectionPlaceholder,
                     "The authorized project must be usable during Git enrichment")
        return (read, full)
    }

    for project in ["first", "refreshed"] {
        let (read, full) = await startEnrichment(project)
        Bridge.folderResult(full, .failure(unavailable)); await read.value
        precondition(model.folders.first?.id == project && model.folders.first?.gitStatusPending == true)
        precondition(model.errorMessage == unavailable.localizedDescription && model.isAllowed == true)
    }

    let (edited, obsolete) = await startEnrichment("original")
    await model.connect(peerKey: "host", name: "Host", refreshAfterChange: true)
    Bridge.folders(obsolete, "old snapshot")
    let afterEdit = obsolete + 1
    await until { Bridge.remoteCalls == afterEdit + 1 }
    precondition(!Bridge.includeGitRequests[afterEdit] && model.folders.first?.id == "original",
                 "Enrichment published a superseded directory or lost the edit's refresh")
    Bridge.folders(afterEdit, "renamed", pending: true)
    await until { Bridge.remoteCalls == afterEdit + 2 }
    Bridge.folders(afterEdit + 1, "renamed"); await edited.value
    precondition(model.folders == [.init(id: "renamed")] && model.errorMessage == nil)

    for invalidation in ["cancel", "session", "scope"] {
        let requestIndex = Bridge.remoteCalls
        let read = Task { await model.connect(peerKey: "host", name: "Host") }
        await until { Bridge.remoteCalls == requestIndex + 1 }
        precondition(Bridge.includeGitRequests[requestIndex], "An enriched directory needs a single refresh")
        switch invalidation {
        case "cancel": read.cancel()
        case "session": WorkSessionContext.shared.generation += 1
        default: WorkSessionContext.shared.scope = "B"
        }
        Bridge.folders(requestIndex, "stale"); await read.value
        precondition(model.folders == [.init(id: "renamed")])
        WorkSessionContext.shared.scope = "A"
    }

    let seed = Bridge.remoteCalls
    let read = Task { await model.connect(peerKey: "host", name: "Host") }
    await until { Bridge.remoteCalls == seed + 1 }
    Bridge.folders(seed, "authorized", pending: true)
    await until { Bridge.remoteCalls == seed + 2 }
    await model.connect(peerKey: "host", name: "Host", refreshAfterChange: true)
    Bridge.folderResult(seed + 1, .failure(BridgeError.core("workspace_not_allowed", "revoked")))
    await read.value
    precondition(model.folders.isEmpty && model.sessions.isEmpty && model.recentChats.isEmpty)
    precondition(model.isAllowed != true && Bridge.remoteCalls == seed + 2,
                 "A queued edit refresh outlived a permission denial")
    print("Host directory recovery preserves successful quick reads, refreshes edits, and rejects stale or revoked results")
}
@MainActor func checkHostSections() async {
    for invalidate in [false, true] {
        let model = ClientHostWorkspacesModel()
        let first = Bridge.remoteCalls
        ClientRemote.holdChats = true
        let read = Task { await model.connect(peerKey: "host", name: "Host", reuseRecentGit: true) }
        await until { Bridge.remoteCalls == first + 1 && ClientRemote.waitingForChats != nil }
        precondition(model.sessions.isEmpty && model.recentChats.isEmpty)
        Bridge.folders(first, "project")
        await until { model.folders == [.init(id: "project")] && model.sessions == [.init(id: "terminal")] }
        precondition(model.recentChats.isEmpty && model.isConnecting && model.isAllowed == true)
        if invalidate { WorkSessionContext.shared.generation += 1 }
        ClientRemote.holdChats = false
        ClientRemote.waitingForChats?.resume()
        ClientRemote.waitingForChats = nil
        await read.value
        precondition(model.recentChats == (invalidate ? [] : [.init(id: "chat")]))
    }
    print("Fresh terminal sessions appear during a slow chat read, and retired connections discard late chats")
}
@MainActor func checkHostGitReopen() async {
    let full = WorkspaceFolder(id: "git", git: GitStatus(files: ["tracked"]))
    let quick = WorkspaceFolder(id: "git", gitStatusPending: true)
    func open(_ peer: String = "host", quickRow: WorkspaceFolder = quick,
              reuse: Bool = true, expectHit: Bool) async {
        let first = Bridge.remoteCalls
        let model = ClientHostWorkspacesModel()
        let read = Task { await model.connect(peerKey: peer, name: "Host", reuseRecentGit: reuse) }
        await until { Bridge.remoteCalls == first + 1 }
        precondition(!Bridge.includeGitRequests[first] && model.folders.isEmpty, "Must read authorized directory first")
        Bridge.folderResult(first, .success([quickRow]))
        var expected = quickRow
        expected.gitStatusPending = nil
        expected.git = full.git
        if expectHit {
            await until { !model.isConnecting || Bridge.remoteCalls > first + 1 }
            precondition(Bridge.remoteCalls == first + 1, "Warm reopen fetched Git again")
        } else {
            await until { Bridge.remoteCalls == first + 2 }
            precondition(Bridge.includeGitRequests[first + 1] && model.folders == [quickRow])
            Bridge.folderResult(first + 1, .success([expected]))
        }
        await read.value
        precondition(model.folders == [expected] && Bridge.remoteCalls == first + (expectHit ? 1 : 2))
    }
    await open(expectHit: false)
    await open(expectHit: true)
    ClientHostWorkspacesModel.expireGit()
    await open(expectHit: false)
    await open(reuse: false, expectHit: false)
    await open(quickRow: .init(id: "git", gitStatusPending: true, name: "renamed"), expectHit: false)
    await open(quickRow: .init(id: "different", gitStatusPending: true), expectHit: false)
    await open("another", expectHit: false)
    WorkSessionContext.shared.generation += 1
    await open("another", expectHit: false)
    WorkAccessStore.shared.generation += 1
    await open("another", expectHit: false)
    Bridge.allowed = false
    let denied = ClientHostWorkspacesModel()
    await denied.connect(peerKey: "another", name: "Host", reuseRecentGit: true)
    precondition(denied.folders.isEmpty && denied.isAllowed == false)
    Bridge.allowed = true
    await open("another", expectHit: false)

    let slow = ClientHostWorkspacesModel()
    let first = Bridge.remoteCalls
    let previous = Task { await slow.connect(peerKey: "host", name: "Host") }
    await until { Bridge.remoteCalls == first + 1 }
    Bridge.folderResult(first, .success([quick]))
    await until { Bridge.remoteCalls == first + 2 }
    await open(reuse: false, expectHit: false)
    let outdated = WorkspaceFolder(id: quick.id, git: GitStatus(files: ["outdated"]))
    Bridge.folderResult(first + 1, .success([outdated]))
    await previous.value
    await open(expectHit: true)

    let returning = ClientHostWorkspacesModel()
    let warmIndex = Bridge.remoteCalls
    let warming = Task { await returning.connect(peerKey: "host", name: "Host", reuseRecentGit: true) }
    await until { Bridge.remoteCalls == warmIndex + 1 }
    await returning.connect(peerKey: "host", name: "Host")
    Bridge.folderResult(warmIndex, .success([quick]))
    await until { Bridge.remoteCalls == warmIndex + 2 }
    precondition(!Bridge.includeGitRequests[warmIndex + 1] && returning.folders.isEmpty)
    Bridge.folderResult(warmIndex + 1, .success([quick]))
    await until { Bridge.remoteCalls == warmIndex + 3 }
    precondition(Bridge.includeGitRequests[warmIndex + 2], "Explicit pull must bypass the cached navigation read")
    let refreshed = WorkspaceFolder(id: quick.id, git: GitStatus(files: ["fresh from pull"]))
    Bridge.folderResult(warmIndex + 2, .success([refreshed]))
    await warming.value
    precondition(returning.folders == [refreshed])

    let partial = ClientHostWorkspacesModel()
    let detailIndex = Bridge.remoteCalls
    ClientRemote.detailsUnavailable = true
    let withFailures = Task { await partial.connect(peerKey: "host", name: "Host", reuseRecentGit: true) }
    await until { Bridge.remoteCalls == detailIndex + 1 }
    Bridge.folderResult(detailIndex, .success([quick]))
    await until { !partial.isConnecting || Bridge.remoteCalls > detailIndex + 1 }
    precondition(Bridge.remoteCalls == detailIndex + 1)
    await withFailures.value
    ClientRemote.detailsUnavailable = false
    precondition(partial.folders == [refreshed] && partial.isAllowed == true &&
                 partial.sessions.isEmpty && partial.recentChats.isEmpty)
    let pulled = ClientHostWorkspacesModel()
    let onScreen = Bridge.remoteCalls
    let nativeHandler = Task { await pulled.refreshFromPull(peerKey: "host", name: "Host") }
    await until { Bridge.remoteCalls == onScreen + 1 }
    nativeHandler.cancel()
    let samePull = Task { await pulled.refreshFromPull(peerKey: "host", name: "Host") }
    for _ in 0..<40 { await Task.yield() }
    precondition(Bridge.remoteCalls == onScreen + 1)
    Bridge.folderResult(onScreen, .success([quick]))
    await until { Bridge.remoteCalls == onScreen + 2 }
    Bridge.folderResult(onScreen + 1, .success([full]))
    await nativeHandler.value
    await samePull.value
    precondition(pulled.folders == [full], "SwiftUI cancelling the gesture lost the user's authorized refresh")

    let leaving = Bridge.remoteCalls
    let abandoned = Task { await pulled.refreshFromPull(peerKey: "host", name: "Host") }
    await until { Bridge.remoteCalls == leaving + 1 }
    pulled.cancelPullRefresh()
    Bridge.folders(leaving, "disappeared")
    await abandoned.value
    precondition(pulled.folders == [full], "A departed page published a cancelled refresh")
    print("Machine reopen uses fresh authorized rows, shares Git only for the same machine and session, and refreshes edits and access changes")
}
func account(_ name: String, telemetry: Int = 0) -> Account {
    .init(machines: [.init(publicIdentity: "host", label: name, machineID: "computer", telemetry: telemetry)])
}
@main struct Check {
    @MainActor static func main() async {
        let m = Model()
        let first = Task { await m.refresh(account: account("old")) }
        await until { Bridge.identityCalls == 1 }
        let startupObservers = (0..<30).map { index in
            Task { await m.refresh(account: account("old", telemetry: index)) }
        }
        for _ in 0..<100 { await Task.yield() }
        precondition(Bridge.identityCalls == 1, "Unrelated machine telemetry split the in-flight refresh")
        let last = Task { await m.refresh(account: account("new")) }
        await until { Bridge.identityCalls == 2 }
        Bridge.identity(1); await last.value
        Bridge.identity(0); await first.value
        for observer in startupObservers { await observer.value }
        precondition(m.hosts.first?.name == "new" && m.hostWrites == 1)
        let equal = Task { await m.refresh(account: account("new")) }
        await until { Bridge.identityCalls == 3 }; Bridge.identityFailure(2); await equal.value
        precondition(m.hostWrites == 1)
        let wrongOwner = Task { await m.refresh(account: account("wrong")) }
        await until { Bridge.identityCalls == 4 }; WorkSessionContext.shared.scope = "B"
        Bridge.identity(3); await wrongOwner.value
        await m.refresh(account: account("wrong"))
        precondition(Bridge.identityCalls == 4 && m.hosts.first?.name == "new")
        WorkSessionContext.shared.scope = "A"; m.connectedKey = "host"
        let reads = (0..<30).map { _ in Task { await m.reloadRemote(peerKey: "host") } }
        await until { Bridge.remoteCalls == 1 }
        for _ in 0..<100 { await Task.yield() }
        precondition(Bridge.remoteCalls == 1)
        Bridge.folders(0, "project"); for read in reads { await read.value }
        precondition(m.folders.first?.id == "project" && m.folderWrites == 1)
        let unchanged = Task { await m.reloadRemote(peerKey: "host") }
        await until { Bridge.remoteCalls == 2 }; Bridge.folders(1, "project"); await unchanged.value
        precondition(m.folderWrites == 1)
        let stale = Task { await m.reloadRemote(peerKey: "host") }
        await until { Bridge.remoteCalls == 3 }; m.remoteLoadGeneration = UUID()
        let successor = Task { await m.reloadRemote(peerKey: "host") }
        await until { Bridge.remoteCalls == 4 }
        Bridge.folders(2, "wrong"); await stale.value
        let joining = Task { await m.reloadRemote(peerKey: "host") }
        for _ in 0..<100 { await Task.yield() }
        precondition(Bridge.remoteCalls == 4, "Predecessor erased successor")
        Bridge.folders(3, "new"); await successor.value; await joining.value
        precondition(m.folders.first?.id == "new")
        let canceled = Task { await Task.yield(); await m.connect(.init(peerKey: "wrong", name: "Wrong", online: true, machineID: nil)) }
        canceled.cancel(); await canceled.value
        precondition(m.chosenPeer == nil && m.pendingPeer == nil && m.dialCount == 0)
        m.connectedKey = nil
        let oldSession = Task { await m.refresh(account: account("previous session")) }
        await until { Bridge.identityCalls == 5 }
        WorkSessionContext.shared.generation += 1
        let newSession = Task { await m.refresh(account: account("previous session")) }
        await until { Bridge.identityCalls == 6 }
        Bridge.identity(4); await oldSession.value
        precondition(m.hosts.first?.name == "new", "Prior session data became visible")
        Bridge.identity(5); await newSession.value
        precondition(m.hosts.first?.name == "previous session")
        m.lastConnectedHost = "host"
        m.autoConnectEnabled = false
        await m.autoConnectLastHost()
        precondition(m.dialCount == 0, "Prewarm dialed a manually disconnected host")
        m.deactivate(); await m.refresh(account: account("wrong")); await m.reloadRemote(peerKey: "host")
        precondition(Bridge.identityCalls == 6 && Bridge.remoteCalls == 4)
        await checkHostDirectoryRecovery()
        await checkHostGitReopen()
        await checkHostSections()
        print("Actual workspace refresh: 31 startup refreshes shared one identity read, 30 shared project reads, fresh retries and session fences")
    }
}
'''
with tempfile.TemporaryDirectory() as directory:
    work = Path(directory)
    (work / 'Check.swift').write_text(swift)
    subprocess.run(['swiftc', '-parse-as-library', '-swift-version', '5', '-module-cache-path', str(work / 'ModuleCache'), str(work / 'Check.swift'), str(root / 'apps/mac/Sources/Design/L10n.swift'), '-o', str(work / 'check')], check=True)
    subprocess.run([str(work / 'check')], check=True)
client = (root / 'apps/mac/Sources/Client/ClientRootView.swift').read_text()
assert 'func deactivate() { workspaces.deactivate(); chats.deactivate(); ssh.deactivate(); setup.deactivate() }' in client
assert client.count('current?.deactivate()') == 2
auth = (root / 'apps/mac/Sources/Client/ClientWebAuth.swift').read_text()
assert 'UIApplication.shared' not in auth and 'connectedScenes' not in auth
assert 'attempts.finish(ticket)' in auth and 'anchors.current == ticket' in auth
assert 'retireAnchor(ticket)' in auth and 'private let window: UIWindow' in auth
assert 'onChanged: { await model.connect(peerKey: peerKey, name: hostName, refreshAfterChange: true) }' in host_source
print('Workspace retirement and local auth ownership integration guards passed')
