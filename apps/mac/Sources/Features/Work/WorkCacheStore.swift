// SPDX-License-Identifier: LicenseRef-tokenstat-source-available

import Foundation

/// Encrypted copies of opened work, kept on this device.
///
/// Best effort by design: a copy that cannot be sealed (no keychain, no
/// settings, an older helper, a full disk) simply does not exist, and the
/// conversation still opens live. Nothing here throws past the caller, and
/// nothing here reaches a peer: every call rides the local transport, and the
/// host refuses these methods to a machine asking over the tunnel.
///
/// What is kept is the newest page of an opened conversation, with the title
/// it had when it was saved. Earlier pages stay on the host; the copy carries
/// the page's own `hasEarlier` flag so the reader says so honestly.
final class WorkCacheStore {
    static let shared = WorkCacheStore()
    private let settings: WorkCacheSettings

    init(settings: WorkCacheSettings = .shared) { self.settings = settings }

    static func isUnavailable(_ error: Error) -> Bool {
        if case let BridgeError.core(code, _) = error { return code == "unknown_method" }
        return false
    }

    func saveConversation(reference: WorkReference, title: String, page: ChatEventPage, backend: String? = nil, sendRevision: UInt64? = nil) async {
        guard await WorkCacheAccess.canSave(reference), settings.saves(reference), reference.kind == .conversation,
              let recordID = WorkCache.recordID(for: reference),
              let itemID = reference.itemID else { return }
        let scope = WorkCache.scope(for: reference.scope)
        let generation = await WorkCacheMutationQueue.shared.generation(scope: scope)
        guard let key = await WorkCacheAccess.keyForSaving(reference) else { return }
        let revision = WorkCache.revision(
            maxSeq: page.events.lazy.compactMap(\.seq).max() ?? 0,
            count: page.events.count, nextOffset: page.nextOffset
        )
        let record = CachedRecordPayload(sendRevision: sendRevision, backend: backend, title: title,
                                         savedAt: Date(), revision: revision, page: page)
        guard let payload = try? JSONEncoder().encode(record) else { return }
        _ = try? await Bridge.cachePutEncoded(
            key: key, scope: scope, id: recordID, kind: "conversation", itemId: itemID,
            revision: revision, payload: payload, expectedGeneration: generation
        )
    }

    func savedConversation(for reference: WorkReference) async -> CachedRecordPayload? {
        guard await WorkCacheAccess.canRead(reference), reference.kind == .conversation, let recordID = WorkCache.recordID(for: reference) else { return nil }
        let scope = WorkCache.scope(for: reference.scope)
        guard let key = await WorkCacheKey.existingKeyInBackground(for: scope) else { return nil }
        guard let record = try? await Bridge.cacheGet(
            key: WorkCacheKey.encoded(key), scope: scope, id: recordID
        ) else { return nil }
        guard await WorkCacheAccess.canRead(reference), record.scope == scope, record.id == recordID,
              record.kind == "conversation", record.itemId == reference.itemID else { return nil }
        return record.payload
    }

    func removeConversation(for reference: WorkReference) async {
        guard let recordID = WorkCache.recordID(for: reference) else { return }
        _ = try? await Bridge.cacheRemove(scope: WorkCache.scope(for: reference.scope), id: recordID)
    }

}
