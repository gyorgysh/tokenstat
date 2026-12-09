// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
import Foundation
import CryptoKit
import Darwin

actor ChatLocalAttachmentStore {
    static let shared = ChatLocalAttachmentStore()
    static let maximumBytes = 12 * 1024 * 1024
    private let directory: URL
    private let originalAccess: OriginalFileCoordination.Registration
    private struct File: Codable {
        let reference: WorkReference
        let attachment: ChatAttachment
        let data: Data
        var uploaded: ChatAttachment? = nil
        var external: Bool? = nil
        var origin: String? = nil
    }
    private struct Upload {
        let id: UUID
        let task: Task<ChatAttachment, Error>
        var waiters: Set<UUID> = []
    }
    private var uploads: [URL: Upload] = [:]
    private var removals: Set<URL> = []
    enum Failure: LocalizedError {
        case invalid, missing, inUse, removalUnconfirmed
        var errorDescription: String? {
            switch self {
            case .invalid: L10n.text("apple.chatlocalattachmentstore.this_attachment_could_not_be_saved_on_this.57a513e2")
            case .inUse: L10n.text("apple.chatlocalattachmentstore.this_file_is_now_used_by_a_draft_or_pendin.1d6766bc")
            case .missing: L10n.text("apple.chatlocalattachmentstore.an_original_draft_file_is_unavailable_remo.59270bd7")
            case .removalUnconfirmed: L10n.text("apple.chatlocalattachmentstore.the_file_was_removed_but_the_change_could.addb3de7")
            }
        }
    }
    init(directory: URL? = nil) {
        let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("tokenstat-drafts/files", isDirectory: true)
        self.directory = base
        originalAccess = OriginalFileCoordination.Registration(directory: directory == nil ? base.deletingLastPathComponent() : base)
    }
    nonisolated static func isLocal(_ attachment: ChatAttachment) -> Bool { attachment.id.hasPrefix("local-draft:") }
    private func location(_ id: String, reference: WorkReference) throws -> URL {
        _ = try originalAccess.get()
        guard let key = WorkReferenceKey.conversation(reference), !id.isEmpty, id.utf8.count <= 256 else { throw Failure.invalid }
        let digest = SHA256.hash(data: Data((key + "|" + id).utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(digest + ".json")
    }
    func stage(data: Data, name: String, mediaType: String?, reference: WorkReference, origin: String? = nil) throws -> ChatAttachment {
        guard !data.isEmpty, UInt64(data.count) <= ChatFileIO.maximumBytes else { throw Failure.invalid }
        if data.count > Self.maximumBytes {
            _ = try originalAccess.get()
            let temporary = directory.appendingPathComponent("import-" + UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            defer { try? FileManager.default.removeItem(at: temporary) }
            let source = temporary.appendingPathComponent("original")
            #if os(macOS)
            try data.write(to: source, options: .atomic)
            #else
            try data.write(to: source, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #endif
            return try stage(file: source, name: name, mediaType: mediaType, reference: reference, origin: origin)
        }
        let attachment = ChatAttachment(id: "local-draft:" + UUID().uuidString, name: name, mediaType: mediaType, size: UInt64(data.count))
        var owner = reference
        owner.anchor = nil
        let url = try location(attachment.id, reference: owner)
        let encoded = try JSONEncoder().encode(File(reference: owner, attachment: attachment, data: data, origin: origin))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        #if os(macOS)
        try encoded.write(to: url, options: .atomic)
        #else
        try encoded.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #endif
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.synchronize()
        try Self.synchronizeDirectory(directory)
        return attachment
    }
    func stage(file: URL, name: String, mediaType: String?, reference: WorkReference, origin: String? = nil) throws -> ChatAttachment {
        let access = file.startAccessingSecurityScopedResource()
        defer { if access { file.stopAccessingSecurityScopedResource() } }
        let (size, _) = try ChatFileIO.hash(file)
        let attachment = ChatAttachment(id: "local-draft:" + UUID().uuidString, name: name, mediaType: mediaType, size: size)
        return try saveExternal(file: file, attachment: attachment, reference: reference, uploaded: nil, origin: origin)
    }
    func keep(_ attachment: ChatAttachment, file: URL, reference: WorkReference) throws {
        let (size, _) = try ChatFileIO.hash(file)
        guard !Self.isLocal(attachment), size == attachment.size else { throw Failure.invalid }
        _ = try saveExternal(file: file, attachment: attachment, reference: reference, uploaded: attachment, origin: nil)
    }
    private func saveExternal(file: URL, attachment: ChatAttachment, reference: WorkReference, uploaded: ChatAttachment?, origin: String?) throws -> ChatAttachment {
        var owner = reference; owner.anchor = nil
        let url = try location(attachment.id, reference: owner)
        guard !removals.contains(url), uploads[url] == nil,
              !FileManager.default.fileExists(atPath: url.path) else { throw Failure.inUse }
        let activity = OriginalFileCoordination.use(try originalAccess.get(), file: url)
        defer { withExtendedLifetime(activity) {} }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let bytes = url.appendingPathExtension("bytes")
        try ChatFileIO.copy(file, to: bytes)
        do {
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: bytes.path)
            #if !os(macOS)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: bytes.path)
            #endif
            let handle = try FileHandle(forWritingTo: bytes)
            try handle.synchronize(); try handle.close()
            let encoded = try JSONEncoder().encode(File(reference: owner, attachment: attachment, data: Data(), uploaded: uploaded, external: true, origin: origin))
            try encoded.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            let metadata = try FileHandle(forWritingTo: url)
            defer { try? metadata.close() }
            try metadata.synchronize()
            try Self.synchronizeDirectory(directory)
            return attachment
        } catch {
            try? FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(at: bytes)
            throw error
        }
    }
    func resolveStream(_ attachment: ChatAttachment, reference: WorkReference,
        upload: @escaping @Sendable (URL) async throws -> ChatAttachment) async throws -> ChatAttachment {
        try Task.checkCancellation()
        let url = try location(attachment.id, reference: reference)
        guard !removals.contains(url) else { throw Failure.invalid }
        if uploads[url] != nil { return try await waitForUpload(url) }
        let activity = OriginalFileCoordination.use(try originalAccess.get(), file: url)
        defer { withExtendedLifetime(activity) {} }
        let file = try load(attachment, reference: reference)
        if let uploaded = file.uploaded {
            ChatAttachmentOrigins.remember(file.origin, for: uploaded.id)
            return uploaded
        }
        let bytes: URL
        let temporary: Bool
        if file.external == true { bytes = url.appendingPathExtension("bytes"); temporary = false }
        else {
            bytes = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try file.data.write(to: bytes, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: bytes.path)
            temporary = true
        }
        let id = UUID()
        let task = Task {
            defer {
                uploads[url] = nil
                if temporary { try? FileManager.default.removeItem(at: bytes) }
            }
            try Task.checkCancellation()
            let uploaded = try await upload(bytes)
            try Task.checkCancellation()
            guard !Self.isLocal(uploaded) else { throw Failure.invalid }
            ChatAttachmentOrigins.remember(file.origin, for: uploaded.id)
            var updated = file; updated.uploaded = uploaded
            try JSONEncoder().encode(updated).write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            try Self.synchronizeDirectory(directory)
            return uploaded
        }
        uploads[url] = Upload(id: id, task: task)
        return try await waitForUpload(url)
    }
    func keep(_ attachment: ChatAttachment, data: Data, reference: WorkReference) throws {
        guard !Self.isLocal(attachment), !data.isEmpty, data.count <= Self.maximumBytes,
              UInt64(data.count) == attachment.size else { throw Failure.invalid }
        var owner = reference
        owner.anchor = nil
        let url = try location(attachment.id, reference: owner)
        guard !removals.contains(url), uploads[url] == nil else { throw Failure.invalid }
        let activity = OriginalFileCoordination.use(try originalAccess.get(), file: url)
        defer { withExtendedLifetime(activity) {} }
        let encoded = try JSONEncoder().encode(File(reference: owner, attachment: attachment, data: data, uploaded: attachment))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        #if os(macOS)
        try encoded.write(to: url, options: .atomic)
        #else
        try encoded.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #endif
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.synchronize()
        try Self.synchronizeDirectory(directory)
    }
    func resolve(_ attachment: ChatAttachment, reference: WorkReference,
                 upload: @escaping @Sendable (Data) async throws -> ChatAttachment) async throws -> ChatAttachment {
        try Task.checkCancellation()
        let url = try location(attachment.id, reference: reference)
        guard !removals.contains(url) else { throw Failure.invalid }
        if uploads[url] != nil { return try await waitForUpload(url) }
        let activity = OriginalFileCoordination.use(try originalAccess.get(), file: url)
        defer { withExtendedLifetime(activity) {} }
        let file = try load(attachment, reference: reference)
        if let uploaded = file.uploaded {
            ChatAttachmentOrigins.remember(file.origin, for: uploaded.id)
            return uploaded
        }
        let id = UUID()
        let task = Task {
            defer { uploads[url] = nil }
            try Task.checkCancellation()
            let uploaded = try await upload(file.data)
            try Task.checkCancellation()
            guard !Self.isLocal(uploaded) else { throw Failure.invalid }
            var updated = file
            updated.uploaded = uploaded
            let encoded = try JSONEncoder().encode(updated)
            #if os(macOS)
            try encoded.write(to: url, options: .atomic)
            #else
            try encoded.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #endif
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.synchronize()
            try Self.synchronizeDirectory(directory)
            return uploaded
        }
        uploads[url] = Upload(id: id, task: task)
        return try await waitForUpload(url)
    }

    private func waitForUpload(_ url: URL) async throws -> ChatAttachment {
        guard let upload = uploads[url] else { throw Failure.invalid }
        let waiter = UUID()
        uploads[url]?.waiters.insert(waiter)
        return try await withTaskCancellationHandler {
            defer { releaseUploadWaiter(url, uploadID: upload.id, waiter: waiter) }
            try Task.checkCancellation()
            let result = try await upload.task.value
            try Task.checkCancellation()
            return result
        } onCancel: {
            Task { await self.releaseUploadWaiter(url, uploadID: upload.id, waiter: waiter) }
        }
    }

    private func releaseUploadWaiter(_ url: URL, uploadID: UUID, waiter: UUID) {
        guard uploads[url]?.id == uploadID,
              uploads[url]?.waiters.remove(waiter) != nil else { return }
        if let upload = uploads[url], upload.waiters.isEmpty { upload.task.cancel() }
    }

    #if TOKENSTAT_TEST
    func pendingUploadWaiters(_ attachment: ChatAttachment, reference: WorkReference) throws -> Int {
        uploads[try location(attachment.id, reference: reference)]?.waiters.count ?? 0
    }
    #endif
    struct RetainedFile: Identifiable, Sendable {
        let reference: WorkReference
        let attachment: ChatAttachment
        let bytes: Int
        let fingerprint: Data
        var id: String { (WorkReferenceKey.conversation(reference) ?? "") + "|" + attachment.id }
    }
    struct RetainedListing: Sendable {
        var files: [RetainedFile] = []
        var hasUnreadableFiles = false
    }
    func retained(in scope: WorkReference.Scope) throws -> RetainedListing {
        _ = try originalAccess.get()
        guard FileManager.default.fileExists(atPath: directory.path) else { return RetainedListing() }
        let urls = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
        var result = RetainedListing()
        for url in urls where url.pathExtension == "json" {
            try Task.checkCancellation()
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            let handle = try FileHandle(forReadingFrom: url)
            let encoded: Data
            do { encoded = try handle.read(upToCount: 17 * 1024 * 1024) ?? Data(); try handle.close() }
            catch { try? handle.close(); throw error }
            guard encoded.count < 17 * 1024 * 1024, let file = try? JSONDecoder().decode(File.self, from: encoded) else {
                result.hasUnreadableFiles = true
                continue
            }
            guard file.reference.scope == scope, try location(file.attachment.id, reference: file.reference).resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path else { continue }
            result.files.append(RetainedFile(reference: file.reference, attachment: file.attachment, bytes: encoded.count + (file.external == true ? Int(file.attachment.size ?? 0) : 0),
                                       fingerprint: Data(SHA256.hash(data: encoded))))
        }
        result.files.sort { $0.attachment.name.localizedStandardCompare($1.attachment.name) == .orderedAscending }
        return result
    }
    func remove(_ retained: RetainedFile,
                ifUnused check: @escaping @MainActor @Sendable () throws -> Bool) async throws {
        let url = try location(retained.attachment.id, reference: retained.reference)
        guard uploads[url] == nil, removals.insert(url).inserted else { throw Failure.invalid }
        defer { removals.remove(url) }
        _ = try load(retained.attachment, reference: retained.reference)
        let participant = try originalAccess.get()
        try await MainActor.run {
            try OriginalFileCoordination.whileSoleParticipant(participant, removing: url) {
                guard try check() else { throw Failure.inUse }
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                let encoded = try handle.read(upToCount: 17 * 1024 * 1024) ?? Data()
                guard encoded.count < 17 * 1024 * 1024,
                      Data(SHA256.hash(data: encoded)) == retained.fingerprint else { throw Failure.invalid }
                try FileManager.default.removeItem(at: url)
                try? FileManager.default.removeItem(at: url.appendingPathExtension("bytes"))
                do { try Self.synchronizeDirectory(url.deletingLastPathComponent()) }
                catch { throw Failure.removalUnconfirmed }
            }
        }
    }
    private nonisolated static func synchronizeDirectory(_ directory: URL) throws {
        let descriptor = Darwin.open(directory.path, O_RDONLY | O_CLOEXEC)
        guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
        defer { Darwin.close(descriptor) }
        guard Darwin.fsync(descriptor) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    func read(_ attachment: ChatAttachment, reference: WorkReference) throws -> Data {
        let file = try load(attachment, reference: reference)
        guard file.external != true else { throw Failure.invalid }
        return file.data
    }
    func preview(_ attachment: ChatAttachment, reference: WorkReference,
                 render: @Sendable (Data?, URL?) -> Data?) throws -> Data? {
        let metadata = try location(attachment.id, reference: reference)
        let activity = OriginalFileCoordination.use(try originalAccess.get(), file: metadata)
        defer { withExtendedLifetime(activity) {} }
        let file = try load(attachment, reference: reference)
        if file.external == true { return render(nil, metadata.appendingPathExtension("bytes")) }
        return render(file.data, nil)
    }
    func exportURL(_ attachment: ChatAttachment, reference: WorkReference) throws -> URL {
        let metadata = try location(attachment.id, reference: reference)
        let activity = OriginalFileCoordination.use(try originalAccess.get(), file: metadata)
        defer { withExtendedLifetime(activity) {} }
        let file = try load(attachment, reference: reference)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tokenstat-chat-files/" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions:0o700])
        let destination = folder.appendingPathComponent(ChatFileStaging.sanitized(attachment.name))
        if file.external == true { try ChatFileIO.copy(metadata.appendingPathExtension("bytes"), to: destination) }
        else { try file.data.write(to: destination) }
        try FileManager.default.setAttributes([.posixPermissions:0o600], ofItemAtPath: destination.path)
        return destination
    }
    func origin(of attachment: ChatAttachment, reference: WorkReference) -> String? {
        (try? load(attachment, reference: reference))?.origin
    }
    func contains(_ attachment: ChatAttachment, reference: WorkReference) -> Bool {
        (try? load(attachment, reference: reference)) != nil
    }
    private func load(_ attachment: ChatAttachment, reference: WorkReference) throws -> File {
        let url = try location(attachment.id, reference: reference)
        guard let handle = try? FileHandle(forReadingFrom: url) else { throw Failure.missing }
        defer { try? handle.close() }
        let encoded = try handle.read(upToCount: 17 * 1024 * 1024) ?? Data()
        guard encoded.count < 17 * 1024 * 1024, let file = try? JSONDecoder().decode(File.self, from: encoded),
              WorkReferenceKey.conversation(file.reference) == WorkReferenceKey.conversation(reference),
              file.attachment == attachment,
              (file.external == true || (!file.data.isEmpty && file.data.count <= Self.maximumBytes && UInt64(file.data.count) == attachment.size)) else { throw Failure.missing }
        if file.external == true {
            let values = try url.appendingPathExtension("bytes").resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true,
                  values.fileSize.map(UInt64.init) == attachment.size else { throw Failure.missing }
        }
        return file
    }
}

/// Where a file the person attached came from on this machine, by the id the
/// host gave it. Kept on this device only and never sent with a message.
enum ChatAttachmentOrigins {
    private static let key = "chat.attachmentOrigins"
    private static let limit = 1000
    private static let lock = NSLock()

    static func origin(of file: URL?) -> String? {
        #if os(macOS)
        guard let file, file.isFileURL else { return nil }
        let path = file.standardizedFileURL.resolvingSymlinksInPath().path
        let temporary = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path
        return path.hasPrefix(temporary + "/") ? nil : path
        #else
        return nil
        #endif
    }

    static func remember(_ origin: String?, for id: String) {
        guard let origin, !id.isEmpty else { return }
        lock.lock(); defer { lock.unlock() }
        var pairs = (UserDefaults.standard.array(forKey: key) as? [[String]]) ?? []
        pairs.removeAll { $0.first == id }
        pairs.append([id, origin])
        if pairs.count > limit { pairs.removeFirst(pairs.count - limit) }
        UserDefaults.standard.set(pairs, forKey: key)
    }

    static func origin(for id: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        let pairs = (UserDefaults.standard.array(forKey: key) as? [[String]]) ?? []
        return pairs.last { $0.first == id && $0.count == 2 }?[1]
    }
}
