// SPDX-License-Identifier: LicenseRef-tokenstat-source-available

import Foundation
import CryptoKit

/// The keys and revisions that file saved work under. Pure
/// Foundation, so the standalone tests pin the contract without a bridge, a
/// keychain or a daemon.
///
/// A scope is the account (or the local installation), shared by every folder
/// on every machine under it: signing out removes one scope and takes exactly
/// that account's copies with it. A record id names the machine, the folder
/// and the conversation inside that scope.
enum WorkCache {
    static func recordID(for reference: WorkReference) -> String? {
        guard let prefix = recordPrefix(reference.kind), let item = reference.itemID, !item.isEmpty,
              !reference.hostIdentity.isEmpty, !reference.workspaceID.isEmpty
        else { return nil }
        return [prefix, reference.hostIdentity, reference.workspaceID, item]
            .map(WorkReferenceKey.encode).joined(separator: "|")
    }

    static func reference(recordID: String, scope: WorkReference.Scope) -> WorkReference? {
        let fields = recordID.split(separator: "|", omittingEmptySubsequences: false)
        guard fields.count == 4, let kind = recordKind(String(fields[0])),
              let host = String(fields[1]).removingPercentEncoding, !host.isEmpty,
              let folder = String(fields[2]).removingPercentEncoding, !folder.isEmpty,
              let item = String(fields[3]).removingPercentEncoding, !item.isEmpty else { return nil }
        let reference = WorkReference(scope: scope, hostIdentity: host, workspaceID: folder,
                                      kind: kind, itemID: item)
        guard self.recordID(for: reference) == recordID else { return nil }
        return reference
    }

    private static func recordPrefix(_ kind: WorkReference.Kind) -> String? {
        switch kind {
        case .conversation: "conv"
        case .commit: "commit"
        case .savedDiff: "diff"
        default: nil
        }
    }

    private static func recordKind(_ prefix: String) -> WorkReference.Kind? {
        switch prefix {
        case "conv": .conversation
        case "commit": .commit
        case "diff": .savedDiff
        default: nil
        }
    }

    static func matches(kind: String, reference: WorkReference) -> Bool {
        kind == "conversation" && reference.kind == .conversation
            || kind == "diff" && [.commit, .savedDiff].contains(reference.kind)
    }

    static func scope(for scope: WorkReference.Scope) -> String {
        [scope.kind.rawValue, scope.origin, scope.identity]
            .map(WorkReferenceKey.encode).joined(separator: "|")
    }

    static func revision(maxSeq: UInt64, count: Int, nextOffset: UInt64) -> String {
        "s\(maxSeq):\(count):\(nextOffset)"
    }

    static func matches(_ savedRevision: String, maxSeq: UInt64, count: Int, nextOffset: UInt64) -> Bool {
        savedRevision == revision(maxSeq: maxSeq, count: count, nextOffset: nextOffset)
    }
}

enum WorkCacheError: Error {
    case encoding
}

final class WorkCacheSettings {
    static let shared = WorkCacheSettings()
    private let defaults: UserDefaults
    private let key = "work.cache.enabled.v1"

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    static let retentionChoices = [7, 30, 90]
    static let budgetChoices = [50, 100, 250, 500]
    static let offlineBudgetChoices = [100, 500, 1000]

    var retentionDays: Int {
        get { choice("work.cache.days", allowed: Self.retentionChoices, fallback: 30) }
        set { if Self.retentionChoices.contains(newValue) { defaults.set(newValue, forKey: "work.cache.days") } }
    }
    var budgetMB: Int {
        get { choice("work.cache.mb", allowed: Self.budgetChoices, fallback: 100) }
        set { if Self.budgetChoices.contains(newValue) { defaults.set(newValue, forKey: "work.cache.mb") } }
    }
    var offlineBudgetMB: Int {
        get { choice("work.cache.offline.mb", allowed: Self.offlineBudgetChoices, fallback: 500) }
        set { if Self.offlineBudgetChoices.contains(newValue) { defaults.set(newValue, forKey: "work.cache.offline.mb") } }
    }
    private func choice(_ key: String, allowed: [Int], fallback: Int) -> Int {
        let value = defaults.integer(forKey: key)
        return allowed.contains(value) ? value : fallback
    }

    func saves(_ reference: WorkReference) -> Bool {
        enabled && folderEnabled(reference)
    }

    func folderEnabled(_ reference: WorkReference) -> Bool {
        defaults.object(forKey: folderKey(reference)) as? Bool ?? true
    }

    func setFolderEnabled(_ enabled: Bool, for reference: WorkReference) {
        defaults.set(enabled, forKey: folderKey(reference))
    }

    private func folderKey(_ reference: WorkReference) -> String {
        let identity = WorkReferenceKey.folder(scope: reference.scope,
            hostIdentity: reference.hostIdentity, workspaceID: reference.workspaceID)
        let digest = SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
        return "work.cache.folder.enabled." + digest
    }

    var enabled: Bool {
        get { defaults.object(forKey: key) as? Bool ?? true }
        set { defaults.set(newValue, forKey: key) }
    }
}
