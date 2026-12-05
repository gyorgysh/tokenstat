// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
import Foundation

@MainActor
final class WorkContinuityStore {
    static let shared = WorkContinuityStore()
    private let defaults: UserDefaults
    private let key = "work.continuity.v1"
    private let placeKey = "work.place.v1"
    private let capacity = 100

    private struct Visit: Codable {
        let reference: WorkReference
        let openedAt: Date
    }
    private var cached: (data: Data, visits: [Visit])?
    private var cachedPlace: (data: Data, place: WorkPlace)?

    private struct Envelope: Codable {
        let version: Int
        var visits: [Visit]
    }
    private struct PlaceEnvelope: Codable {
        let version: Int
        var place: WorkPlace
    }

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func lastConversation(scope: WorkReference.Scope, hostIdentity: String,
                          workspaceID: String) -> WorkReference? {
        read().first {
            $0.reference.scope == scope && $0.reference.hostIdentity == hostIdentity
                && $0.reference.workspaceID == workspaceID
                && $0.reference.kind == .conversation
        }?.reference
    }

    func recentConversations(scope: WorkReference.Scope, limit: Int = 4) -> [WorkReference] {
        read().lazy.filter { $0.reference.scope == scope }.prefix(max(0, limit)).map(\.reference)
    }

    func remember(_ reference: WorkReference, at date: Date = Date()) {
        guard reference.kind == .conversation, let item = reference.itemID, !item.isEmpty,
              !reference.hostIdentity.isEmpty, !reference.workspaceID.isEmpty else { return }
        var visits = read().filter { !sameFolder($0.reference, reference) }
        visits.insert(Visit(reference: reference, openedAt: date), at: 0)
        write(Array(visits.prefix(capacity)))
    }

    func forget(scope: WorkReference.Scope, hostIdentity: String, workspaceID: String) {
        write(read().filter {
            !($0.reference.scope == scope && $0.reference.hostIdentity == hostIdentity
                && $0.reference.workspaceID == workspaceID)
        })
    }

    func remove(scope: WorkReference.Scope) {
        write(read().filter { $0.reference.scope != scope })
        if place()?.folder?.scope == scope { forgetPlace() }
    }

    func rememberPlace(_ next: WorkPlace) {
        guard next.isWellFormed else { return }
        if let previous = place(), previous.globalSection == next.globalSection,
           previous.folder == next.folder, previous.folderSection == next.folderSection { return }
        guard let data = try? JSONEncoder().encode(PlaceEnvelope(version: 1, place: next)) else { return }
        defaults.set(data, forKey: placeKey)
        cachedPlace = data.count <= 32 * 1024 ? (data, next) : nil
    }

    func forgetPlace() {
        cachedPlace = nil
        defaults.removeObject(forKey: placeKey)
    }

    func place() -> WorkPlace? {
        guard let data = defaults.data(forKey: placeKey), data.count <= 32 * 1024 else {
            cachedPlace = nil
            return nil
        }
        if let cachedPlace, cachedPlace.data == data { return cachedPlace.place }
        guard let stored = try? JSONDecoder().decode(PlaceEnvelope.self, from: data),
              stored.version == 1, stored.place.isWellFormed else {
            cachedPlace = nil
            return nil
        }
        cachedPlace = (data, stored.place)
        return stored.place
    }

    private func sameFolder(_ a: WorkReference, _ b: WorkReference) -> Bool {
        a.scope == b.scope && a.hostIdentity == b.hostIdentity && a.workspaceID == b.workspaceID
    }

    private func read() -> [Visit] {
        guard let data = defaults.data(forKey: key), data.count <= 256 * 1024 else {
            cached = nil
            return []
        }
        if let cached, cached.data == data { return cached.visits }
        guard let stored = try? JSONDecoder().decode(Envelope.self, from: data),
              stored.version == 1 else {
            cached = nil
            return []
        }
        let visits = Array(stored.visits.sorted { $0.openedAt > $1.openedAt }.prefix(capacity))
        cached = (data, visits)
        return visits
    }

    private func write(_ visits: [Visit]) {
        guard let data = try? JSONEncoder().encode(Envelope(version: 1, visits: visits)) else { return }
        defaults.set(data, forKey: key)
        cached = nil
    }
}
