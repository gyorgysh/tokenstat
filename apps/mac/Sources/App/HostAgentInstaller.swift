// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
//
// Provisions the tokenstat-owned host helper for the current macOS user.

import Foundation

#if os(macOS)
enum HostAgentInstaller {
    enum InstallerError: LocalizedError {
        case helperMissing
        case newerHelper
        case commandFailed(String)

        var errorDescription: String? {
            switch self {
            case .helperMissing:
                return L10n.text("apple.hostagentinstaller.the_bundled_tokenstat_hostd_helper_is_not.22b80396")
            case .newerHelper:
                return L10n.text("apple.hostagentinstaller.a_newer_version_of_tokenstat_manages_the_l.380289a5")
            case let .commandFailed(message):
                return message
            }
        }
    }

    private static let label = "ai.tokenstat.hostd"

    /// Bring the agent up without a full reinstall when the helper is already
    /// on disk.
    ///
    /// A cold app used to call `installAndStart` whenever the socket was quiet,
    /// which always copied the binary and ran `bootout`/`bootstrap`. That is
    /// correct for a missing install, and wrong for the ordinary case where
    /// launchd is simply still starting the agent after login. Kickstarting
    /// the loaded job (or bootstrapping the existing plist once) is enough,
    /// and it avoids thrashing a daemon that owns live terminals.
    static func ensureRunning() throws {
        guard !hasNewerHelper else { throw InstallerError.newerHelper }
        let fileManager = FileManager.default
        guard let helper = installedHelper, fileManager.isExecutableFile(atPath: helper.path) else {
            try installAndStart()
            return
        }
        if fileManager.fileExists(atPath: restartMarker(for: helper).path) {
            try installAndStart()
            return
        }
        let plist = launchAgentPlistURL
        if !fileManager.fileExists(atPath: plist.path) {
            try installAndStart()
            return
        }
        let domain = "gui/\(getuid())"
        let service = "\(domain)/\(label)"
        // Already loaded and running the copy this app manages: ask launchd to
        // start it. No `-k`, so a running host is left alone rather than
        // killed and restarted.
        if let printed = try? run("/bin/launchctl", ["print", service]),
           printed.contains(helper.path)
        {
            _ = try? run("/bin/launchctl", ["kickstart", service])
            return
        }
        _ = try? run("/bin/launchctl", ["bootout", service])
        try run("/bin/launchctl", ["bootstrap", domain, plist.path])
        _ = try? run("/bin/launchctl", ["kickstart", service])
    }

    /// Install the helper and (re)load the launch agent.
    ///
    /// Copies only when the installed binary differs from the one in this
    /// bundle, and prefers `kickstart` over `bootout`/`bootstrap` when the
    /// job is already loaded and matches the plist on disk. A full tear-down
    /// is reserved for a first install, a changed plist, or a job definition
    /// launchd is still running from an older install at another path.
    static func installAndStart() throws {
        try installAndStart(reconcilingPolicy: false)
    }

    private static func installAndStart(reconcilingPolicy: Bool) throws {
        guard !runningProtocolIsNewer(patience: 5) else { throw InstallerError.newerHelper }
        let fileManager = FileManager.default
        let applicationSupport = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ).appendingPathComponent("tokenstat", isDirectory: true)
        let binDirectory = applicationSupport.appendingPathComponent("bin", isDirectory: true)
        let helper = binDirectory.appendingPathComponent("tokenstat-hostd")
        try fileManager.createDirectory(at: binDirectory, withIntermediateDirectories: true)

        guard let bundled = bundledHelper else { throw InstallerError.helperMissing }
        let helperChanged = try replaceHelperIfNeeded(from: bundled, to: helper, fileManager: fileManager)
        let marker = restartMarker(for: helper)
        let needsRestart = helperChanged || fileManager.fileExists(atPath: marker.path)

        let launchAgents = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        let logs = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/tokenstat", isDirectory: true)
        try fileManager.createDirectory(at: launchAgents, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: logs, withIntermediateDirectories: true)
        #if os(macOS)
        try? fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: logs.path)
        for name in ["hostd.out.log", "hostd.err.log"] {
            let file = logs.appendingPathComponent(name)
            if !fileManager.fileExists(atPath: file.path) {
                fileManager.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
            } else {
                try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            }
        }
        #endif

        let plist = launchAgents.appendingPathComponent("\(label).plist")
        // Launch reconciles the latest durable setting, including a change
        // made by another process while this window was opening.
        let alwaysOn = (reconcilingPolicy ? storedAlwaysOn() : nil) ?? resolvedAlwaysOn()
        let contents: [String: Any] = [
            "Label": label,
            "ProgramArguments": [helper.path],
            // Attribute the LaunchAgent's LAN permission to the signed app.
            "AssociatedBundleIdentifiers": ["ai.tokenstat.tokenstat"],
            "KeepAlive": alwaysOn,
            "RunAtLoad": alwaysOn,
            "ProcessType": "Interactive",
            "StandardOutPath": logs.appendingPathComponent("hostd.out.log").path,
            "StandardErrorPath": logs.appendingPathComponent("hostd.err.log").path
        ]
        let plistChanged = try writePlistIfNeeded(contents, to: plist)

        let domain = "gui/\(getuid())"
        let service = "\(domain)/\(label)"
        let printed = try? run("/bin/launchctl", ["print", service])
        let alreadyLoaded = printed != nil
        let loadedRunsManagedHelper = printed?.contains(helper.path) == true

        if alreadyLoaded && !plistChanged && loadedRunsManagedHelper {
            if needsRestart {
                try run("/bin/launchctl", ["kickstart", "-k", service])
            } else {
                try run("/bin/launchctl", ["kickstart", service])
            }
            try? fileManager.removeItem(at: marker)
            return
        }

        if alreadyLoaded {
            _ = try? run("/bin/launchctl", ["bootout", service])
            try run("/bin/launchctl", ["bootstrap", domain, plist.path])
            try run("/bin/launchctl", ["kickstart", service])
            try? fileManager.removeItem(at: marker)
            return
        }

        try run("/bin/launchctl", ["bootstrap", domain, plist.path])
        try run("/bin/launchctl", ["kickstart", service])
        try? fileManager.removeItem(at: marker)
    }

    /// Reinstall the helper when this build carries a different one.
    ///
    /// The daemon outlives the app: launchd keeps it running, so a copy
    /// installed weeks ago answers a window opened today, and a fix shipped in
    /// the app never reaches the process that needed it. That failure is
    /// silent, which is the worst part of it. Called on launch, and it does
    /// nothing at all in the ordinary case where the two already match: same
    /// bytes, same version, and launchd running the copy this app manages.
    static func refreshIfStale() {
        guard let bundled = bundledHelper, let installed = installedHelper else { return }
        let manager = FileManager.default
        guard manager.fileExists(atPath: installed.path) else { return }
        if !manager.fileExists(atPath: restartMarker(for: installed).path),
           manager.isExecutableFile(atPath: installed.path),
           haveSameContents(bundled, installed) {
            // The matching loaded job needs no change, including when a
            // newer protocol is serving the socket. An install checks that
            // protocol before it alters launchd state.
            let service = "gui/\(getuid())/\(label)"
            if let printed = try? run("/bin/launchctl", ["print", service]),
               printed.contains(installed.path)
            {
                return
            }
        }
        try? installAndStart()
    }

    private static var launchAgentPlistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
            .appendingPathComponent("\(label).plist")
    }

    private static var installedHelper: URL? {
        try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        )
        .appendingPathComponent("tokenstat/bin/tokenstat-hostd")
    }

    private static var bundledHelper: URL? {
        let candidates = [
            Bundle.main.url(forResource: "tokenstat-hostd", withExtension: nil),
            Bundle.main.privateFrameworksURL?.appendingPathComponent("tokenstat-hostd"),
            Bundle.main.resourceURL?.appendingPathComponent("tokenstat-hostd")
        ]
        return candidates.compactMap { $0 }.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    @discardableResult
    static func replaceHelperIfNeeded(
        from bundled: URL,
        to helper: URL,
        fileManager: FileManager
    ) throws -> Bool {
        switch compareHelpers(bundled, helper, manager: fileManager) {
        case .identical: return false
        case .installedNewer: throw InstallerError.newerHelper
        case .replace: break
        }
        let staged = helper.deletingLastPathComponent()
            .appendingPathComponent(".tokenstat-hostd-\(UUID().uuidString)")
        defer { try? fileManager.removeItem(at: staged) }
        try fileManager.copyItem(at: bundled, to: staged)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: staged.path)
        try Data().write(to: restartMarker(for: helper), options: .atomic)
        guard rename(staged.path, helper.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        return true
    }

    static func restartMarker(for helper: URL) -> URL {
        helper.appendingPathExtension("restart-required")
    }

    private enum HelperComparison { case identical, installedNewer, replace }

    private static func compareHelpers(_ bundled: URL, _ installed: URL, manager: FileManager) -> HelperComparison {
        guard manager.isExecutableFile(atPath: installed.path),
              manager.isExecutableFile(atPath: bundled.path) else { return .replace }
        // File dates can change during packaging, and distinct builds can
        // share their size, timestamp and reported version.
        if haveSameContents(bundled, installed) { return .identical }
        return isVersionNewer(version(of: installed), than: version(of: bundled)) ? .installedNewer : .replace
    }

    private static func haveSameContents(_ a: URL, _ b: URL) -> Bool {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .fileContentIdentifierKey, .volumeUUIDStringKey]
        // Fresh URLs avoid reusing Foundation resource values from before a
        // staged helper was renamed into this path.
        guard let left = try? URL(fileURLWithPath: a.path).resourceValues(forKeys: keys),
              let right = try? URL(fileURLWithPath: b.path).resourceValues(forKeys: keys),
              left.isRegularFile == true, right.isRegularFile == true,
              let size = left.fileSize, size == right.fileSize else { return false }
        // APFS pure clones on the same volume share a data-stream identifier.
        if let id = left.fileContentIdentifier, id != 0, id == right.fileContentIdentifier,
           let volume = left.volumeUUIDString, !volume.isEmpty, volume == right.volumeUUIDString { return true }

        guard let first = try? FileHandle(forReadingFrom: a) else { return false }
        defer { try? first.close() }
        guard let second = try? FileHandle(forReadingFrom: b) else { return false }
        defer { try? second.close() }
        do {
            // The bundle may be on another volume. Compare bounded blocks so
            // the host does not have to fit into RAM twice.
            let blockSize = 1 << 20
            while true {
                let lhs = try first.read(upToCount: blockSize)
                let rhs = try second.read(upToCount: blockSize)
                guard lhs == rhs else { return false }
                if lhs?.isEmpty != false { return true }
            }
        } catch { return false }
    }

    private static var hasNewerHelper: Bool { hasNewerHelper(patience: 5) }

    private static func hasNewerHelper(patience: TimeInterval) -> Bool {
        if runningProtocolIsNewer(patience: patience) { return true }
        guard let bundled = bundledHelper, let installed = installedHelper else { return false }
        return compareHelpers(bundled, installed, manager: .default) == .installedNewer
    }

    private static func runningProtocolIsNewer(patience: TimeInterval) -> Bool {
        let socketPath = identityDirectory.deletingLastPathComponent().appendingPathComponent("host.sock").path
        if let transport = SocketTransport.connecting(to: socketPath),
           let response = try? transport.call(method: "protocol", params: "{}", patience: patience),
           let object = try? JSONSerialization.jsonObject(with: Data(response.utf8)) as? [String: Any],
           object["ok"] as? Bool == true,
           let result = object["result"] as? [String: Any],
           let raw = result["protocolVersion"] as? String,
           let actual = Int(raw), let expected = Int(InProcessTransport.protocolVersion), actual > expected {
            return true
        }
        return false
    }

    private static var cachedAlwaysOn: Bool?

    static func resolvedAlwaysOn() -> Bool {
        cachedAlwaysOn ?? storedAlwaysOn() ?? loadedPlistKeepAlive() ?? false
    }

    private static func loadedPlistKeepAlive() -> Bool? {
        guard let existing = NSDictionary(contentsOf: launchAgentPlistURL) else { return nil }
        return existing["KeepAlive"] as? Bool
    }

    static func storedAlwaysOn() -> Bool? {
        let url = identityDirectory.appendingPathComponent("host.json")
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let value = object["alwaysOn"] as? Bool
        else { return nil }
        return value
    }

    private static var identityDirectory: URL {
        FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first?
            .appendingPathComponent("ai.tokenstat.tokenstat/identity", isDirectory: true)
            ?? FileManager.default.temporaryDirectory
    }

    static func applyPolicy(alwaysOn: Bool) throws {
        let previous = cachedAlwaysOn
        cachedAlwaysOn = alwaysOn
        do {
            try installAndStart()
        } catch {
            cachedAlwaysOn = previous
            throw error
        }
    }

    /// The host persists its hardware default on first start and saves each
    /// explicit change before acknowledging it. An unchanged loaded policy
    /// does not require an extra install or a launchd restart.
    static func reconcileLaunchPolicy() {
        guard let stored = storedAlwaysOn(), stored != loadedPlistKeepAlive() else { return }
        try? installAndStart(reconcilingPolicy: true)
    }

    private static let quitProbePatience: TimeInterval = 0.5

    /// Stop hostd when Always-on is off. Leaves the job loaded so the next
    /// app launch can kickstart it. KeepAlive must already be false on the
    /// loaded job, or launchd will start it again.
    static func stopIfNotAlwaysOn() {
        guard !resolvedAlwaysOn(), !hasNewerHelper(patience: quitProbePatience) else { return }
        let service = "gui/\(getuid())/\(label)"
        _ = try? run("/bin/launchctl", ["kill", "SIGTERM", service])
    }

    private static func version(of url: URL) -> String? {
        guard FileManager.default.isExecutableFile(atPath: url.path) else { return nil }
        guard let output = try? run(url.path, ["--version"]) else { return nil }
        return output.split(whereSeparator: \.isWhitespace).last.map(String.init)
    }

    private static func isVersionNewer(_ a: String?, than b: String?) -> Bool {
        guard let a, let b else { return false }
        let left = versionNumbers(a)
        let right = versionNumbers(b)
        for index in 0..<max(left.count, right.count) {
            let x = index < left.count ? left[index] : 0
            let y = index < right.count ? right[index] : 0
            if x != y { return x > y }
        }
        let leftSuffix = prerelease(a)
        let rightSuffix = prerelease(b)
        guard let leftSuffix else { return rightSuffix != nil }
        guard let rightSuffix else { return false }
        return leftSuffix.compare(rightSuffix, options: [.literal, .numeric]) == .orderedDescending
    }

    private static func prerelease(_ raw: String) -> String? {
        let release = raw.split(separator: "+", maxSplits: 1).first ?? ""
        let parts = release.split(separator: "-", maxSplits: 1)
        return parts.count == 2 ? String(parts[1]) : nil
    }

    private static func versionNumbers(_ raw: String) -> [UInt64] {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        let withoutV = trimmed.first == "v" || trimmed.first == "V"
            ? String(trimmed.dropFirst())
            : trimmed
        let release = withoutV.split(separator: "+", maxSplits: 1).first.map(String.init) ?? withoutV
        let numeric = release.split(separator: "-", maxSplits: 1).first.map(String.init) ?? release
        return numeric.split(separator: ".").map { UInt64($0) ?? 0 }
    }

    /// Write the plist only when its contents actually changed, so a no-op
    /// install does not touch the file and re-trigger launchd bookkeeping.
    static func writePlistIfNeeded(_ contents: [String: Any], to plist: URL) throws -> Bool {
        let next = contents as NSDictionary
        if let existing = NSDictionary(contentsOf: plist), existing.isEqual(to: next) {
            return false
        }
        let data = try PropertyListSerialization.data(fromPropertyList: contents, format: .xml, options: 0)
        try data.write(to: plist, options: .atomic)
        return true
    }

    @discardableResult
    private static func run(_ executable: String, _ arguments: [String]) throws -> String {
        let result = try ProcessOutput.run(executable, arguments)
        let text = result.output + result.errors
        guard result.status == 0 else {
            throw InstallerError.commandFailed(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? L10n.text("apple.hostagentinstaller.launchctl_failed_with_status_0.03e545fd", "\(result.status)")
                : text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return text
    }
}
#endif
