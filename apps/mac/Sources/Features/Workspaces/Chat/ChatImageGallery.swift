// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct ChatImageResource: Equatable {
    let attachment: ChatAttachment
    var data: Data?
    var file: URL?
    var loading = false
    var error: String?
    var available: Bool { data != nil || file != nil }
}

extension ChatModel {
    func imageResources(for files: [ChatAttachment]) -> [ChatImageResource] {
        files.map { file in
            ChatImageResource(attachment: file, data: responseAttachmentData[file.id],
                file: responseAttachmentFiles[file.id], loading: loadingResponseAttachments.contains(file.id),
                error: responseAttachmentErrors[file.id])
        }
    }
}

private struct PresentChatImagesKey: EnvironmentKey {
    static let defaultValue: (([ChatAttachment], String) -> Void)? = nil
}
struct ChatImageAccess {
    var hostIsLocal: Bool
    var canRead: @MainActor () -> Bool
}
private struct ChatImageAccessKey: EnvironmentKey {
    static let defaultValue: ChatImageAccess? = nil
}
extension EnvironmentValues {
    var presentChatImages: (([ChatAttachment], String) -> Void)? {
        get { self[PresentChatImagesKey.self] }
        set { self[PresentChatImagesKey.self] = newValue }
    }
    var chatImageAccess: ChatImageAccess? {
        get { self[ChatImageAccessKey.self] }
        set { self[ChatImageAccessKey.self] = newValue }
    }
}

struct ChatImageGallery: View {
    let resources: [ChatImageResource]
    var compact = false
    @Environment(\.presentChatImages) private var present
    @Environment(\.chatImageAccess) private var access
    @State private var dimensions: [String: ChatImageDimensions] = [:]
    private struct MetadataRequest: Equatable { let id: String; let file: URL?; let data: Data? }
    private var metadataRequests: [MetadataRequest] {
        resources.prefix(4).map { MetadataRequest(id: $0.attachment.id, file: $0.file, data: $0.data) }
    }

    var body: some View {
        Group {
            if compact {
                HStack(spacing: 6) {
                    ForEach(Array(resources.prefix(4).enumerated()), id: \.element.attachment.id) { index, resource in
                        tile(resource, index: index).frame(width: compactSize, height: compactSize)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    ChatImageRowsLayout(dimensions: resources.prefix(4).map { dimensions[$0.attachment.id] }) {
                        ForEach(Array(resources.prefix(4).enumerated()), id: \.element.attachment.id) { index, resource in
                            tile(resource, index: index)
                        }
                    }
                    Text(resources.count == 1 ? resources[0].attachment.name : L10n.text("common.chat.images.count", "\(resources.count)"))
                        .font(Theme.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                .frame(maxWidth: 640, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: metadataRequests) {
            guard !compact else { return }
            var loaded: [String: ChatImageDimensions] = [:]
            for resource in resources.prefix(4) {
                loaded[resource.attachment.id] = await ChatImageMetadata.shared.dimensions(data: resource.data, file: resource.file)
                guard !Task.isCancelled else { return }
            }
            dimensions = loaded
        }
    }

    private func original(of attachment: ChatAttachment, access: ChatImageAccess) -> URL? {
        let path = (access.hostIsLocal ? attachment.sourcePath : nil) ?? ChatAttachmentOrigins.origin(for: attachment.id)
        return path.map { URL(fileURLWithPath: $0) }
    }

    private var compactSize: CGFloat {
        #if os(macOS)
        64
        #else
        52
        #endif
    }

    private func tile(_ resource: ChatImageResource, index: Int) -> some View {
        Button {
            present?(resources.map(\.attachment), resource.attachment.id)
        } label: {
            ChatImageSurface(resource: resource, maxPixel: compact ? 192 : 1280)
                .overlay(alignment: .bottomTrailing) {
                    if index == 3, resources.count > 4 {
                        Text(L10n.text("common.chat.images.more", "\(resources.count - 4)"))
                            .font(Theme.callout.weight(.semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 8).padding(.vertical, 5)
                            .background(.black.opacity(0.7), in: Capsule()).padding(6)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.border))
                .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(QuietLinkStyle())
        .contextMenu {
            if let access {
                let actions = ChatImageFileActions(resource: resource, canRead: access.canRead)
                #if os(macOS)
                Button(L10n.text("common.chat.images.open_menu"), .preview) { actions.open() }
                    .disabled(!resource.available)
                #endif
                Button(L10n.text("common.chat.images.copy"), .copy) { actions.copy() }
                    .disabled(!resource.available)
                #if os(macOS)
                Button(L10n.text("common.chat.images.save_as"), .download) { actions.save() }
                    .disabled(!resource.available)
                if let original = original(of: resource.attachment, access: access) {
                    Section {
                        Button(L10n.text("common.chat.images.reveal"), .reveal) { ChatImageFileActions.reveal(original) }
                    }
                }
                #endif
            }
        }
        .help(L10n.text("common.chat.images.view", resource.attachment.name))
        .accessibilityLabel(L10n.text("common.chat.images.view", resource.attachment.name))
        .accessibilityValue(L10n.text("common.chat.images.position", "\(index + 1)", "\(resources.count)"))
    }
}

@MainActor
private struct ChatImageFileActions {
    let resource: ChatImageResource
    let canRead: @MainActor () -> Bool

    #if os(macOS)
    func open() { run { NSWorkspace.shared.open($0) } }
    func save() { run(saveFile) }

    static func reveal(_ original: URL) {
        Task {
            let exists = await Task.detached { FileManager.default.fileExists(atPath: original.path) }.value
            if exists { NSWorkspace.shared.activateFileViewerSelecting([original]) } else { NSSound.beep() }
        }
    }
    #endif
    func copy() { run(copyImage) }

    private func run(_ action: @escaping @MainActor (URL) -> Void) {
        let resource = resource
        let canRead = canRead
        Task { @MainActor in
            guard canRead(), let url = try? await Self.file(for: resource, canRead: canRead), canRead() else {
                Self.fail()
                return
            }
            action(url)
        }
    }

    private static func file(for resource: ChatImageResource, canRead: @escaping @MainActor () -> Bool) async throws -> URL {
        if let file = resource.file { return file }
        guard let data = resource.data else { throw CocoaError(.fileNoSuchFile) }
        return try await ChatFileStaging.prepare(data, id: resource.attachment.id, name: resource.attachment.name,
                                                 canUse: canRead)
    }

    private static func fail() {
        #if os(macOS)
        NSSound.beep()
        #endif
    }

    private func copyImage(_ url: URL) {
        Task {
            guard let data = await Task.detached(operation: { try? Data(contentsOf: url) }).value,
                  canRead() else { return Self.fail() }
            #if os(macOS)
            let type = UTType(filenameExtension: url.pathExtension) ?? .png
            let board = NSPasteboard.general
            board.clearContents()
            if type.conforms(to: .png) || type.conforms(to: .tiff) {
                board.setData(data, forType: NSPasteboard.PasteboardType(type.identifier))
            } else if let image = NSImage(data: data) {
                board.writeObjects([image])
            } else { Self.fail() }
            #else
            if let image = UIImage(data: data) { UIPasteboard.general.image = image }
            #endif
        }
    }

    #if os(macOS)
    private func saveFile(_ source: URL) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = resource.attachment.name
        panel.begin { result in
            guard result == .OK, let destination = panel.url,
                  source.standardizedFileURL != destination.standardizedFileURL else { return }
            Task {
                let saved = await Task.detached(priority: .userInitiated) { () -> Bool in
                    let fm = FileManager.default
                    let temporary = destination.deletingLastPathComponent()
                        .appendingPathComponent(".tokenstat-image-\(UUID().uuidString)")
                    defer { try? fm.removeItem(at: temporary) }
                    do {
                        try fm.copyItem(at: source, to: temporary)
                        if fm.fileExists(atPath: destination.path) {
                            _ = try fm.replaceItemAt(destination, withItemAt: temporary)
                        } else {
                            try fm.moveItem(at: temporary, to: destination)
                        }
                        return true
                    } catch { return false }
                }.value
                guard !saved else { return }
                let alert = NSAlert()
                alert.messageText = L10n.text("common.chat.images.save_failed")
                alert.runModal()
            }
        }
    }
    #endif
}

private struct ChatImageRowsLayout: Layout {
    let dimensions: [ChatImageDimensions?]
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        ChatImageGalleryGeometry(width: proposal.width ?? 640, dimensions: dimensions).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let geometry = ChatImageGalleryGeometry(width: bounds.width, dimensions: dimensions)
        for (index, frame) in geometry.frames.enumerated() where index < subviews.count {
            subviews[index].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }
}

struct ChatImageSurface: View {
    let resource: ChatImageResource
    var maxPixel: CGFloat = 3072
    var zoom: Binding<CGFloat>? = nil
    var move: (Int) -> Void = { _ in }
    var pagesAtFit = false
    @State private var decoded: CGImage?
    @State private var decodedSource: Source?
    private struct Source: Equatable { let data: Data?; let file: URL?; let maxPixel: CGFloat }
    private var source: Source { Source(data: resource.data, file: resource.file, maxPixel: maxPixel) }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Theme.panel
                if decodedSource == source, let decoded {
                    if let zoom {
                        ChatImageViewport(image: decoded, zoom: zoom, move: move, pagesAtFit: pagesAtFit)
                    } else {
                        Image(decoded, scale: 1, label: Text(verbatim: resource.attachment.name))
                            .resizable().scaledToFit()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                    }
                } else if resource.loading || (resource.available && decodedSource != source) {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: resource.error == nil && !resource.available ? "photo" : "exclamationmark.triangle")
                        .font(Theme.title3).foregroundStyle(.secondary)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .task(id: source) {
            let requested = source
            let image = await ChatImageDecodeCache.shared.image(data: requested.data, file: requested.file, maxPixel: requested.maxPixel)
            guard !Task.isCancelled else { return }
            decodedSource = requested
            decoded = image
        }
    }
}

private struct ChatImagePresentation: Identifiable {
    let id = UUID()
    let reference: WorkReference?
    let attachments: [ChatAttachment]
    let selectedID: String
}

private struct ChatImageViewerHost: ViewModifier {
    @Bindable var model: ChatModel
    @State private var presentation: ChatImagePresentation?
    func body(content: Content) -> some View {
        content
            .environment(\.chatImageAccess, ChatImageAccess(
                hostIsLocal: model.peer == nil && model.savedCopy == nil,
                canRead: { [reference = model.currentReference] in
                    guard let reference else { return false }
                    return model.currentReference == reference && WorkCacheAccess.canRead(reference)
                }))
            .environment(\.presentChatImages, { files, selected in
                guard !files.isEmpty else { return }
                presentation = ChatImagePresentation(reference: model.currentReference, attachments: files, selectedID: selected)
            })
            .sheet(item: $presentation) { request in
                ChatImageViewer(model: model, request: request)
            }
            .onChange(of: model.currentReference) { _, _ in presentation = nil }
            .onChange(of: WorkSessionContext.shared.scope) { _, _ in presentation = nil }
    }
}
extension View {
    func chatImageViewer(model: ChatModel) -> some View { modifier(ChatImageViewerHost(model: model)) }
}

private struct ChatImageViewer: View {
    @Bindable var model: ChatModel
    let request: ChatImagePresentation
    @State private var selection = 0
    @State private var zoom: CGFloat = 1
    @State private var error: String?
    private struct FileAction: Identifiable {
        enum Kind { case open, save }
        let id = UUID()
        let kind: Kind
        let attachment: ChatAttachment
        let reference: WorkReference
        let generation: UInt64
    }
    @State private var fileAction: FileAction?
    #if os(macOS)
    @State private var enlarged = false
    @State private var viewerAvailable = CGSize(width: 1240, height: 900)
    #endif
    #if !os(macOS)
    @State private var openingFile: ChatPreviewedFile?
    @State private var savingFile: ChatPreviewedFile?
    #endif
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    init(model: ChatModel, request: ChatImagePresentation) {
        self.model = model
        self.request = request
        _selection = State(initialValue: request.attachments.firstIndex(where: { $0.id == request.selectedID }) ?? 0)
    }
    private var attachment: ChatAttachment { request.attachments[min(selection, request.attachments.count - 1)] }
    private var resource: ChatImageResource { model.imageResources(for: [attachment])[0] }

    var body: some View {
        VStack(spacing: 0) {
            header
            ThemeRule()
            viewport
            downloadNotice
            if let error { Text(error).font(Theme.caption).foregroundStyle(Theme.danger).padding(.horizontal, 16) }
            ThemeRule()
            navigationControls
            fileActions
        }
        .background(Theme.background)
        .modifier(ChatFileRelayConsent(model: model, presenter: request.id))
        #if os(macOS)
        .frame(width: ChatImageViewerGeometry.size(available: viewerAvailable, enlarged: enlarged).width,
               height: ChatImageViewerGeometry.size(available: viewerAvailable, enlarged: enlarged).height)
        .background(ChatImageViewerSize(available: $viewerAvailable))
        .background(SheetOutsideDismiss { dismiss() })
        .onExitCommand { dismiss() }
        #else
        .presentationDetents([.large])
        .fullScreenCover(item: $openingFile) { file in ClientFilePreview(file: file) { openingFile = nil } }
        .sheet(item: $savingFile) { file in ChatImageExporter(file: file.url) { savingFile = nil } }
        #endif
        .onAppear { model.fileRelayPresenter = request.id }
        .onDisappear {
            fileAction = nil
            if model.fileRelayPresenter == request.id {
                model.fileRelayPresenter = nil
                model.answerFileRelay(false)
            }
        }
        .task(id: attachment.id) { await loadSelected() }
        .task(id: fileAction?.id) {
            guard let action = fileAction else { return }
            await prepareFileAction(action)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(attachment.name).font(Theme.callout.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                Text(L10n.text("common.chat.images.position", "\(selection + 1)", "\(request.attachments.count)"))
                    .font(Theme.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer(minLength: 8)
            iconButton(L10n.text("common.close"), symbol: "xmark") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }.padding(16)
    }
    @ViewBuilder private var viewport: some View {
        #if os(iOS)
        if request.attachments.count > 1 {
            ChatImagePager(resources: model.imageResources(for: request.attachments), selection: selection,
                           zoom: $zoom, reduceMotion: reduceMotion, onSelect: select)
                .accessibilityLabel(attachment.name)
        } else {
            singleImage
        }
        #else
        singleImage
        #endif
    }
    private var singleImage: some View {
        ChatImageSurface(resource: resource, zoom: $zoom, move: move)
            .id(attachment.id)
            .accessibilityLabel(attachment.name)
    }

    @ViewBuilder private var downloadNotice: some View {
        if !resource.available, !resource.loading {
            HStack {
                Text(resource.error ?? L10n.text("common.chat.images.unavailable"))
                    .font(Theme.caption).foregroundStyle(.secondary)
                if model.savedCopy == nil {
                    Button(L10n.text("common.retry"), .refresh) { Task { await loadSelected() } }
                        .buttonStyle(SecondaryButtonStyle(small: true))
                }
            }.padding(12)
        }
    }
    private var navigationControls: some View {
        HStack(spacing: 8) {
            iconButton(L10n.text("common.chat.images.previous"), symbol: "chevron.left") { move(-1) }
                .disabled(selection == 0).keyboardShortcut(.leftArrow, modifiers: [])
            Spacer(minLength: 0)
            iconButton(L10n.text("common.chat.images.zoom_out"), symbol: "minus.magnifyingglass") { setZoom(zoom - 0.5) }
                .disabled(zoom <= 1)
            #if os(macOS)
            iconButton(L10n.text("common.chat.images.reset_zoom"), symbol: "arrow.counterclockwise") { setZoom(1) }
            iconButton(L10n.text(enlarged ? "common.chat.images.restore_viewer" : "common.chat.images.enlarge_viewer"),
                       symbol: enlarged ? ActionIcon.exitFullScreen.symbol : ActionIcon.enterFullScreen.symbol) {
                enlarged.toggle()
            }
            #else
            iconButton(L10n.text("common.chat.images.reset_zoom"), symbol: "arrow.up.left.and.arrow.down.right") { setZoom(1) }
            #endif
            iconButton(L10n.text("common.chat.images.zoom_in"), symbol: "plus.magnifyingglass") { setZoom(zoom + 0.5) }
                .disabled(zoom >= 4)
            Spacer(minLength: 0)
            iconButton(L10n.text("common.chat.images.next"), symbol: "chevron.right") { move(1) }
                .disabled(selection + 1 >= request.attachments.count).keyboardShortcut(.rightArrow, modifiers: [])
        }
        .labelStyle(.iconOnly).buttonStyle(SecondaryButtonStyle(comfortable: true)).padding(.horizontal, 16).padding(.top, 10)
    }
    private func iconButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 20, height: 20) }
            .buttonStyle(SecondaryButtonStyle(comfortable: true))
            .help(title).accessibilityLabel(title)
    }
    private var fileActions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { openSaveButtons }
            VStack(spacing: 8) { openSaveButtons }
        }
        .buttonStyle(SecondaryButtonStyle(comfortable: true)).disabled(!resource.available || fileAction != nil).padding(12)
    }
    private var openSaveButtons: some View {
        Group {
            Button(L10n.text("common.chat.images.open"), .preview) { openImage() }
            Button(L10n.text("common.chat.images.save"), .download) { saveImage() }
        }
    }

    private func setZoom(_ value: CGFloat) { zoom = min(4, max(1, value)) }
    private func move(_ direction: Int) {
        select(selection + direction)
    }
    private func select(_ next: Int) {
        guard request.attachments.indices.contains(next), next != selection else { return }
        fileAction = nil
        selection = next; setZoom(1); error = nil
    }
    private func loadSelected() async {
        let selected = attachment
        while model.fileTransferInFlight || model.loadingResponseAttachments.contains(selected.id) {
            guard !Task.isCancelled, model.currentReference == request.reference, attachment.id == selected.id else { return }
            do { try await Task.sleep(for: .milliseconds(80)) } catch { return }
        }
        guard !Task.isCancelled, model.currentReference == request.reference,
              attachment.id == selected.id, !resource.available else { return }
        await model.downloadResponseAttachment(selected)
    }
    private func canPerform(_ action: FileAction) -> Bool {
        fileAction?.id == action.id && attachment.id == action.attachment.id && resource.available
            && model.currentReference == action.reference && model.selectionGeneration == action.generation
            && WorkCacheAccess.canRead(action.reference)
    }

    private func sourceFile(_ action: FileAction) async throws -> URL {
        guard canPerform(action) else { throw CancellationError() }
        if let file = resource.file { return file }
        guard let data = resource.data else { throw CocoaError(.fileNoSuchFile) }
        return try await ChatFileStaging.prepare(data, id: action.attachment.id, name: action.attachment.name,
                                                 canUse: { canPerform(action) })
    }

    private func beginFileAction(_ kind: FileAction.Kind) {
        guard fileAction == nil, resource.available, let reference = request.reference,
              model.currentReference == reference, WorkCacheAccess.canRead(reference) else { return }
        error = nil
        fileAction = FileAction(kind: kind, attachment: attachment, reference: reference,
                                generation: model.selectionGeneration)
    }
    private func openImage() { beginFileAction(.open) }
    private func saveImage() { beginFileAction(.save) }

    private func prepareFileAction(_ action: FileAction) async {
        defer { if fileAction?.id == action.id { fileAction = nil } }
        do {
            let source = try await sourceFile(action)
            guard !Task.isCancelled, canPerform(action) else { return }
            switch action.kind {
            case .open:
                #if os(macOS)
                guard NSWorkspace.shared.open(source) else { throw CocoaError(.fileReadUnknown) }
                #else
                openingFile = ChatPreviewedFile(id: action.attachment.id, url: source, name: action.attachment.name)
                #endif
            case .save:
                #if os(macOS)
                let panel = NSSavePanel()
                panel.nameFieldStringValue = action.attachment.name
                panel.begin { result in
                    guard result == .OK, let destination = panel.url,
                          source.standardizedFileURL != destination.standardizedFileURL,
                          model.currentReference == action.reference, model.selectionGeneration == action.generation,
                          WorkCacheAccess.canRead(action.reference) else { return }
                    Task { await copyImage(source, to: destination, reference: action.reference) }
                }
                #else
                savingFile = ChatPreviewedFile(id: action.attachment.id, url: source, name: action.attachment.name)
                #endif
            }
        } catch is CancellationError {
        } catch {
            guard canPerform(action) else { return }
            switch action.kind {
            case .open: self.error = L10n.text("common.chat.images.unavailable")
            case .save: self.error = L10n.text("common.chat.images.save_failed")
            }
        }
    }

    private func copyImage(_ source: URL, to destination: URL, reference: WorkReference) async {
        guard !Task.isCancelled, model.currentReference == reference, WorkCacheAccess.canRead(reference) else { return }
        let temporary = destination.deletingLastPathComponent().appendingPathComponent(".tokenstat-image-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: temporary) }
        do {
            try await Task.detached(priority: .userInitiated) {
                try FileManager.default.copyItem(at: source, to: temporary)
            }.value
            guard !Task.isCancelled, model.currentReference == reference, WorkCacheAccess.canRead(reference) else { return }
            if FileManager.default.fileExists(atPath: destination.path) {
                _ = try FileManager.default.replaceItemAt(destination, withItemAt: temporary)
            } else { try FileManager.default.moveItem(at: temporary, to: destination) }
        } catch {
            if model.currentReference == reference, WorkCacheAccess.canRead(reference) {
                self.error = L10n.text("common.chat.images.save_failed")
            }
        }
    }
}

#if os(macOS)
/// Measure the parent. SwiftUI owns sheet sizing and keeps every control in frame.
private struct ChatImageViewerSize: NSViewRepresentable {
    @Binding var available: CGSize
    func makeNSView(context: Context) -> SizingView { SizingView() }
    func updateNSView(_ view: SizingView, context: Context) {
        view.reportSize = { if available != $0 { available = $0 } }
        view.report()
    }
    final class SizingView: NSView {
        var reportSize: (CGSize) -> Void = { _ in }
        private var observers: [NSObjectProtocol] = []
        private weak var measuredParent: NSWindow?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            measuredParent = nil
            if let window {
                observers.append(NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification,
                    object: window, queue: .main) { [weak self] _ in self?.report() })
            }
            report()
        }
        func report() {
            // AppKit assigns sheetParent after the hosting view joins its window.
            DispatchQueue.main.async { [weak self] in
                guard let self, let parent = self.window?.sheetParent else { return }
                if self.measuredParent !== parent {
                    self.measuredParent = parent
                    for name in [NSWindow.didResizeNotification, NSWindow.didChangeScreenNotification] {
                        self.observers.append(NotificationCenter.default.addObserver(forName: name, object: parent, queue: .main) { [weak self] _ in
                            self?.report()
                        })
                    }
                }
                let frame = parent.contentLayoutRect.size
                let target = CGSize(width: max(1, frame.width - 32), height: max(1, frame.height - 48))
                self.reportSize(target)
            }
        }
        deinit { observers.forEach(NotificationCenter.default.removeObserver) }
    }
}
#endif

#if !os(macOS)
private struct ChatImageExporter: UIViewControllerRepresentable {
    let file: URL
    let onDone: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onDone: () -> Void
        init(onDone: @escaping () -> Void) { self.onDone = onDone }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { onDone() }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { onDone() }
    }
}
#endif
