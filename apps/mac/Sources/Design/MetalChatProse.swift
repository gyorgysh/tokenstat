// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
import CoreText
import CryptoKit
import MetalKit
import SwiftUI
import os
#if os(macOS)
import AppKit
typealias ProsePlatformView = NSView
private typealias ProseTextView = NSTextView
private typealias ProseFont = NSFont
private typealias ProseRepresentable = NSViewRepresentable
#else
import UIKit
typealias ProsePlatformView = UIView
private typealias ProseTextView = UITextView
private typealias ProseFont = UIFont
private typealias ProseRepresentable = UIViewRepresentable
#endif

/// Uses TextKit layout and selection with shared Metal drawing for eligible transcript rows.
struct MetalChatProse: ProseRepresentable {
    nonisolated private static let arguments = ProcessInfo.processInfo.arguments
    nonisolated static let nativeComparison = !arguments.contains("--native-chat-rendering")
        && arguments.contains("--metal-chat-native")
    nonisolated private static let individualSurface = arguments.contains("--metal-chat")
        && !arguments.contains("--native-chat-rendering")
    nonisolated static let batched: Bool = {
        guard !arguments.contains("--native-chat-rendering"), !nativeComparison else { return false }
        if arguments.contains("--metal-chat-rendering") || arguments.contains("--metal-chat-batched") { return true }
        return !individualSurface
    }()
    static var standaloneLayout: Bool { nativeComparison || (!batched && individualSurface && ProseMetalPipeline.shared != nil) }
    nonisolated static let trace = ProcessInfo.processInfo.arguments.contains("--metal-chat-log")
    nonisolated private static let cacheDisabled = ProcessInfo.processInfo.arguments.contains("--metal-chat-uncached")
    let text: String
    let selectable: Bool
    @Environment(\.self) private var environment
    @Environment(\.displayScale) private var displayScale
    @Environment(\.proseMetalViewport) private var viewport

    nonisolated static var cachesMeshes: Bool { batched && !cacheDisabled }

    private func update(_ view: MetalChatProseHost) {
        view.attach(to: viewport)
        let color = Color.primary.resolve(in: environment)
        let ink = SIMD4<Float>(
            min(max(color.red, 0), 1),
            min(max(color.green, 0), 1),
            min(max(color.blue, 0), 1),
            min(max(color.opacity, 0), 1)
        )
        view.update(text: text, selectable: selectable, ink: ink)
    }

    #if os(macOS)
    func makeNSView(context: Context) -> MetalChatProseHost { MetalChatProseHost() }
    func updateNSView(_ view: MetalChatProseHost, context: Context) { update(view) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: MetalChatProseHost, context: Context) -> CGSize? {
        nsView.measure(proposal.width, scale: displayScale)
    }
    #else
    func makeUIView(context: Context) -> MetalChatProseHost { MetalChatProseHost() }
    func updateUIView(_ view: MetalChatProseHost, context: Context) { update(view) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: MetalChatProseHost, context: Context) -> CGSize? {
        uiView.measure(proposal.width, scale: displayScale)
    }
    #endif
}

private final class ProseLayoutManager: NSLayoutManager {
    var drawsNativeGlyphs = true
    private static let log = Logger(subsystem: "ai.tokenstat.tokenstat", category: "metal-chat")

    override func drawGlyphs(forGlyphRange glyphsToShow: NSRange, at origin: CGPoint) {
        guard drawsNativeGlyphs else { return }
        if MetalChatProse.nativeComparison && MetalChatProse.trace {
            let started = ProcessInfo.processInfo.systemUptime
            super.drawGlyphs(forGlyphRange: glyphsToShow, at: origin)
            let elapsed = (ProcessInfo.processInfo.systemUptime - started) * 1000
            Self.log.notice("native glyphs=\(glyphsToShow.length, privacy: .public) cpu_ms=\(elapsed, privacy: .public)")
        } else {
            super.drawGlyphs(forGlyphRange: glyphsToShow, at: origin)
        }
    }
}

private final class ProseMetalView: MTKView {
    func syncLayer() {
        #if os(macOS)
        wantsLayer = true
        #endif
        if let metalLayer = layer as? CAMetalLayer {
            metalLayer.isOpaque = false
            metalLayer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
            metalLayer.presentsWithTransaction = true
            #if os(macOS)
            metalLayer.wantsExtendedDynamicRangeContent = false
            #endif
        }
    }

    #if os(macOS)
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        syncLayer()
    }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        syncLayer()
    }
    #endif
}

@MainActor
final class MetalChatProseHost: ProsePlatformView, MTKViewDelegate {
    private let storage = NSTextStorage()
    private let textLayout = ProseLayoutManager()
    private let container = NSTextContainer(size: CGSize(width: 1, height: 100_000))
    private let textView: ProseTextView
    private let surface: ProseMetalView?
    private let font: ProseFont
    private var ink = SIMD4<Float>(0, 0, 0, 1)
    private var atlas: ProseGlyphAtlas?
    private var instances: MTLBuffer?
    private var count = 0
    private var textDigest: SHA256.Digest?
    private var preparedSize: CGSize = .zero
    private var preparedScale: CGFloat = 0
    private weak var viewport: ProseMetalViewport?
    private static let log = Logger(subsystem: "ai.tokenstat.tokenstat", category: "metal-chat")

    init() {
        #if os(macOS)
        font = ProseFont(name: AppFonts.interface, size: 13) ?? .systemFont(ofSize: 13)
        #else
        font = ProseFont(name: AppFonts.interface, size: 15) ?? .preferredFont(forTextStyle: .body)
        #endif
        storage.addLayoutManager(textLayout)
        textLayout.addTextContainer(container)
        textView = ProseTextView(frame: .zero, textContainer: container)
        surface = MetalChatProse.nativeComparison || MetalChatProse.batched ? nil : ProseMetalPipeline.shared.map {
            ProseMetalView(frame: .zero, device: $0.device)
        }
        super.init(frame: .zero)
        container.lineFragmentPadding = 0
        textView.isEditable = false
        #if os(macOS)
        textView.drawsBackground = false
        textView.textContainerInset = .zero
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = false
        #else
        textView.textContainerInset = .zero
        textView.backgroundColor = .clear
        textView.isScrollEnabled = false
        textView.adjustsFontForContentSizeCategory = false
        #endif
        addSubview(textView)
        if let surface {
            configureMetalLayer(surface)
            surface.delegate = self
            addSubview(surface)
        }
    }

    required init?(coder: NSCoder) { nil }

    fileprivate var canDrawMetal: Bool { count > 0 && instances != nil && atlas != nil }

    fileprivate func attach(to viewport: ProseMetalViewport?) {
        guard self.viewport !== viewport else { return }
        self.viewport?.detach(self)
        self.viewport = viewport
        viewport?.attach(self)
        if viewport == nil && surface == nil {
            showMetal(false)
            return
        }
        #if os(macOS)
        if window != nil { viewport?.observeScroll(of: self) }
        #endif
        preparedSize = .zero
        updateSurface()
    }

    fileprivate func scopeChanged() {
        preparedSize = .zero
        updateSurface()
    }

    func update(text: String, selectable: Bool, ink: SIMD4<Float>) {
        if textView.isSelectable != selectable { textView.isSelectable = selectable }
        let textChanged = text != storage.string
        guard textChanged || ink != self.ink else { return }
        if textChanged { textDigest = nil }
        self.ink = ink
        #if os(macOS)
        let color = NSColor(srgbRed: CGFloat(ink.x), green: CGFloat(ink.y), blue: CGFloat(ink.z), alpha: CGFloat(ink.w))
        #else
        let color = UIColor(red: CGFloat(ink.x), green: CGFloat(ink.y), blue: CGFloat(ink.z), alpha: CGFloat(ink.w))
        #endif
        storage.setAttributedString(NSAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: color, .ligature: 0,
        ]))
        if textChanged || !canDrawMetal {
            preparedSize = .zero
            updateSurface()
        } else {
            viewport?.requestFrame()
            if let surface { invalidate(surface) }
        }
    }

    func measure(_ width: CGFloat?, scale: CGFloat) -> CGSize? {
        guard let width, width.isFinite, width > 0 else { return nil }
        // Native selection and fallback drawing use this width even when size is cached.
        setLayoutWidth(width)
        let height = meshKey(width: width, scale: scale)
            .flatMap { ProseMetalPipeline.shared?.meshes.object(forKey: $0)?.height } ?? layoutHeight()
        return CGSize(width: width, height: height)
    }

    private func setLayoutWidth(_ width: CGFloat) {
        if container.size.width != width { container.size = CGSize(width: width, height: 100_000) }
    }

    private func layoutHeight() -> CGFloat {
        textLayout.ensureLayout(for: container)
        return ceil(textLayout.usedRect(for: container).maxY)
    }

    private func meshKey(width: CGFloat, scale: CGFloat) -> ProseKeyBox? {
        guard MetalChatProse.cachesMeshes, let scope = viewport?.scope else { return nil }
        let digest = textDigest ?? SHA256.hash(data: Data(storage.string.utf8))
        textDigest = digest
        return ProseKeyBox(ProseMeshKey(scope: scope, text: digest, font: font.fontName,
                                       points: font.pointSize, width: width, scale: scale))
    }

    #if os(macOS)
    override var isFlipped: Bool { true }
    override func layout() { super.layout(); updateSurface() }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            showMetal(false)
            return
        }
        viewport?.observeScroll(of: self)
        preparedSize = .zero
        updateSurface()
    }
    #else
    override func layoutSubviews() { super.layoutSubviews(); updateSurface() }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            showMetal(false)
            return
        }
        preparedSize = .zero
        updateSurface()
    }
    #endif

    private func updateSurface() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        textView.frame = bounds
        guard surface != nil || viewport != nil, let pipeline = ProseMetalPipeline.shared, window != nil else {
            showMetal(false)
            return
        }
        #if os(macOS)
        let scale = window?.backingScaleFactor ?? 1
        #else
        let scale = traitCollection.displayScale
        #endif
        guard scale > 0, preparedSize != bounds.size || preparedScale != scale else { return }
        let started = ProcessInfo.processInfo.systemUptime
        preparedSize = bounds.size
        preparedScale = scale
        surface?.frame = bounds
        setLayoutWidth(bounds.width)
        let atlas = pipeline.atlas(font: font.fontName, points: font.pointSize, scale: scale)
        self.atlas = atlas
        let key = meshKey(width: bounds.width, scale: scale)
        let cached = key.flatMap { pipeline.meshes.object(forKey: $0) }
        let mesh = cached ?? makeMesh(atlas: atlas, device: pipeline.device, scale: scale)
        if let key, let mesh, cached == nil {
            pipeline.meshes.setObject(mesh, forKey: key, cost: mesh.buffer.length)
        }
        count = mesh?.count ?? 0
        instances = mesh?.buffer
        if MetalChatProse.trace, count > 0 {
            let ms = (ProcessInfo.processInfo.systemUptime - started) * 1000
            Self.log.notice("prepared glyphs=\(self.count, privacy: .public) cached=\(cached != nil, privacy: .public) cpu_ms=\(ms, privacy: .public)")
        }
        showMetal(canDrawMetal && (surface != nil || (viewport?.isReady ?? false)))
        viewport?.requestFrame()
        if let surface { invalidate(surface) }
    }

    private func makeMesh(atlas: ProseGlyphAtlas?, device: MTLDevice, scale: CGFloat) -> ProseMesh? {
        guard let atlas else { return nil }
        let height = layoutHeight()
        let glyphRange = textLayout.glyphRange(for: container)
        var quads: [ProseGlyphInstance] = []
        quads.reserveCapacity(glyphRange.length)
        textLayout.enumerateLineFragments(forGlyphRange: glyphRange) { fragment, _, _, range, _ in
            for index in range.location..<NSMaxRange(range) {
                guard let glyph = atlas.glyphs[self.textLayout.cgGlyph(at: index)] else { continue }
                let point = self.textLayout.location(forGlyphAt: index)
                let x = (fragment.minX + point.x) * scale
                let y = (fragment.minY + point.y) * scale
                var rect = glyph.rect
                rect.x += Float(x.rounded() / scale)
                rect.y += Float(y.rounded() / scale)
                quads.append(ProseGlyphInstance(rect: rect, uv: glyph.uv))
            }
        }
        return quads.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress, !bytes.isEmpty,
                  let buffer = device.makeBuffer(bytes: base, length: bytes.count, options: .storageModeShared) else { return nil }
            return ProseMesh(buffer: buffer, count: quads.count, height: height)
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    fileprivate func encodeGlyphs(in encoder: MTLRenderCommandEncoder, origin: CGPoint) -> Int {
        guard let instances, let atlas, count > 0 else { return 0 }
        var offset = SIMD2(Float(origin.x), Float(origin.y))
        var color = ink
        encoder.setVertexBuffer(instances, offset: 0, index: 0)
        encoder.setVertexBytes(&offset, length: MemoryLayout.size(ofValue: offset), index: 2)
        encoder.setFragmentTexture(atlas.mask, index: 0)
        encoder.setFragmentBytes(&color, length: MemoryLayout.size(ofValue: color), index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count)
        return count
    }

    fileprivate func showMetal(_ shown: Bool) {
        guard textLayout.drawsNativeGlyphs == shown else { return }
        textLayout.drawsNativeGlyphs = !shown
        #if os(macOS)
        textView.needsDisplay = true
        #else
        textView.setNeedsDisplay()
        #endif
    }

    fileprivate func visibleRect(in view: ProseMetalView) -> CGRect? {
        guard count > 0, window != nil, window === view.window else { return nil }
        #if os(macOS)
        guard !isHiddenOrHasHiddenAncestor else { return nil }
        #else
        var ancestor: UIView? = self
        while let current = ancestor {
            if current.isHidden || current.alpha < 0.01 { return nil }
            ancestor = current.superview
        }
        #endif
        let rect = convert(bounds, to: view)
        let intersection = rect.intersection(view.bounds)
        return intersection.isNull || intersection.isEmpty ? nil : rect
    }

    func draw(in view: MTKView) {
        let started = ProcessInfo.processInfo.systemUptime
        guard let pipeline = ProseMetalPipeline.shared,
              let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let command = pipeline.queue.makeCommandBuffer(),
              let encoder = command.makeRenderCommandEncoder(descriptor: pass) else {
            showMetal(false)
            return
        }
        configure(encoder, pipeline: pipeline, size: view.bounds.size)
        let glyphCount = encodeGlyphs(in: encoder, origin: .zero)
        encoder.endEncoding()
        if MetalChatProse.trace, glyphCount > 0 {
            let log = Self.log
            let cpu = (ProcessInfo.processInfo.systemUptime - started) * 1000
            command.addCompletedHandler { finished in
                guard finished.status == .completed else { return }
                let gpu = (finished.gpuEndTime - finished.gpuStartTime) * 1000
                log.notice("drew glyphs=\(glyphCount, privacy: .public) cpu_ms=\(cpu, privacy: .public) gpu_ms=\(gpu, privacy: .public)")
            }
        }
        presentAndCommit(command, drawable: drawable, view: view)
        showMetal(glyphCount > 0)
    }
}

@MainActor
private func configureMetalLayer(_ view: ProseMetalView) {
    view.isPaused = true
    view.enableSetNeedsDisplay = true
    view.colorPixelFormat = .bgra8Unorm
    view.clearColor = MTLClearColorMake(0, 0, 0, 0)
    #if os(macOS)
    view.setAccessibilityElement(false)
    #else
    view.backgroundColor = .clear
    view.isOpaque = false
    view.isUserInteractionEnabled = false
    view.accessibilityElementsHidden = true
    #endif
    view.syncLayer()
}

@MainActor
private func presentAndCommit(_ command: MTLCommandBuffer, drawable: CAMetalDrawable, view: MTKView) {
    if let metalLayer = view.layer as? CAMetalLayer, metalLayer.presentsWithTransaction {
        command.commit()
        command.waitUntilScheduled()
        drawable.present()
    } else {
        command.present(drawable)
        command.commit()
    }
}

@MainActor
private func invalidate(_ view: ProseMetalView) {
    #if os(macOS)
    view.needsDisplay = true
    #else
    view.setNeedsDisplay()
    #endif
}

@MainActor
private func configure(_ encoder: MTLRenderCommandEncoder, pipeline: ProseMetalPipeline, size: CGSize) {
    var viewport = SIMD2(Float(size.width), Float(size.height))
    encoder.setRenderPipelineState(pipeline.state)
    encoder.setVertexBytes(&viewport, length: MemoryLayout.size(ofValue: viewport), index: 1)
}

extension EnvironmentValues {
    @Entry fileprivate var proseMetalViewport: ProseMetalViewport? = nil
    @Entry var metalChatTextLayout = false
}

struct MetalChatViewportModifier: ViewModifier {
    let scope: AnyHashable?

    func body(content: Content) -> some View {
        if MetalChatProse.batched, #available(macOS 15, iOS 18, *), ProseMetalPipeline.shared != nil {
            content.modifier(MountedMetalChatViewport(scope: scope))
        } else {
            content
        }
    }
}

@available(macOS 15, iOS 18, *)
private struct MountedMetalChatViewport: ViewModifier {
    let scope: AnyHashable?
    @State private var viewport = ProseMetalViewport()

    func body(content: Content) -> some View {
        content
            .environment(\.metalChatTextLayout, true)
            .environment(\.proseMetalViewport, viewport)
            .onScrollGeometryChange(for: ScrollGeometry.self, of: { $0 }) { _, _ in
                viewport.requestFrame()
            }
            .overlay {
                ProseViewportSurface(viewport: viewport)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .onChange(of: scope, initial: true) { _, newScope in viewport.setScope(newScope) }
            .onDisappear { viewport.restoreNative() }
    }
}

extension View {
    func metalChatMeasurement() -> some View {
        environment(\.proseMetalViewport, nil)
    }
}

private struct ProseViewportSurface: ProseRepresentable {
    let viewport: ProseMetalViewport

    #if os(macOS)
    func makeNSView(context: Context) -> ProseMetalView { viewport.makeSurface() }
    func updateNSView(_ view: ProseMetalView, context: Context) { viewport.requestFrame() }
    #else
    func makeUIView(context: Context) -> ProseMetalView { viewport.makeSurface() }
    func updateUIView(_ view: ProseMetalView, context: Context) { viewport.requestFrame() }
    #endif
}

@MainActor
fileprivate final class ProseMetalViewport: NSObject, MTKViewDelegate {
    private(set) var scope: AnyHashable?
    private weak var surface: ProseMetalView?
    private let rows = NSHashTable<MetalChatProseHost>.weakObjects()
    private var framePending = false
    private var isDrawing = false
    private var submittedNonempty = false
    #if os(macOS)
    private weak var observedClipView: NSClipView?
    private nonisolated(unsafe) var scrollObserver: NSObjectProtocol?
    #endif
    private static let log = Logger(subsystem: "ai.tokenstat.tokenstat", category: "metal-chat")

    deinit {
        #if os(macOS)
        if let scrollObserver {
            NotificationCenter.default.removeObserver(scrollObserver)
        }
        #endif
    }

    var isReady: Bool {
        guard let surface else { return false }
        return surface.window != nil && surface.bounds.width > 0 && surface.bounds.height > 0
    }

    func makeSurface() -> ProseMetalView {
        let view = ProseMetalView(frame: .zero, device: ProseMetalPipeline.shared?.device)
        configureMetalLayer(view)
        view.delegate = self
        surface = view
        submittedNonempty = false
        return view
    }

    #if os(macOS)
    func observeScroll(of row: MetalChatProseHost) {
        guard let clipView = row.enclosingScrollView?.contentView, clipView !== observedClipView else { return }
        if let scrollObserver {
            NotificationCenter.default.removeObserver(scrollObserver)
            self.scrollObserver = nil
        }
        observedClipView = clipView
        clipView.postsBoundsChangedNotifications = true
        scrollObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: clipView,
            queue: nil
        ) { [weak self] _ in
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.requestFrame() }
            } else {
                DispatchQueue.main.async { [weak self] in self?.requestFrame() }
            }
        }
    }
    #endif

    func setScope(_ scope: AnyHashable?) {
        guard self.scope != scope else { return }
        self.scope = scope
        rows.allObjects.forEach { $0.scopeChanged() }
        requestFrame()
    }

    func attach(_ row: MetalChatProseHost) {
        rows.add(row)
        #if os(macOS)
        if row.window != nil { observeScroll(of: row) }
        #endif
        requestFrame()
    }

    func detach(_ row: MetalChatProseHost) {
        rows.remove(row)
        requestFrame()
    }

    func restoreNative() {
        #if os(macOS)
        if let scrollObserver {
            NotificationCenter.default.removeObserver(scrollObserver)
            self.scrollObserver = nil
        }
        observedClipView = nil
        #endif
        rows.allObjects.forEach { $0.showMetal(false) }
    }

    func requestFrame() {
        guard let surface else { return }
        if isDrawing {
            guard !framePending else { return }
            framePending = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.framePending = false
                if let surface = self.surface { invalidate(surface) }
            }
            return
        }
        invalidate(surface)
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        if isReady {
            for row in rows.allObjects {
                row.showMetal(row.canDrawMetal)
            }
        }
        requestFrame()
    }

    func draw(in view: MTKView) {
        let started = ProcessInfo.processInfo.systemUptime
        guard let view = view as? ProseMetalView, view === surface, view.window != nil,
              view.bounds.width > 0, view.bounds.height > 0 else { return }
        isDrawing = true
        defer { isDrawing = false }
        let visible = rows.allObjects.compactMap { row in row.visibleRect(in: view).map { (row, $0) } }
        guard !visible.isEmpty || submittedNonempty else { return }
        guard let pipeline = ProseMetalPipeline.shared,
              let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let command = pipeline.queue.makeCommandBuffer(),
              let encoder = command.makeRenderCommandEncoder(descriptor: pass) else {
            for (row, _) in visible { row.showMetal(false) }
            return
        }
        configure(encoder, pipeline: pipeline, size: view.bounds.size)
        let scaleX = CGFloat(drawable.texture.width) / view.bounds.width
        let scaleY = CGFloat(drawable.texture.height) / view.bounds.height
        var drawnRows = 0
        var glyphs = 0
        for (row, rect) in visible {
            let clip = rect.intersection(view.bounds)
            let x = max(0, min(drawable.texture.width, Int(floor(clip.minX * scaleX))))
            let y = max(0, min(drawable.texture.height, Int(floor(clip.minY * scaleY))))
            let maxX = max(x, min(drawable.texture.width, Int(ceil(clip.maxX * scaleX))))
            let maxY = max(y, min(drawable.texture.height, Int(ceil(clip.maxY * scaleY))))
            let width = maxX - x
            let height = maxY - y
            guard width > 0, height > 0 else { continue }
            encoder.setScissorRect(MTLScissorRect(x: x, y: y, width: width, height: height))
            let count = row.encodeGlyphs(in: encoder, origin: rect.origin)
            if count > 0 {
                glyphs += count
                drawnRows += 1
                row.showMetal(true)
            } else {
                row.showMetal(false)
            }
        }
        encoder.endEncoding()
        submittedNonempty = drawnRows > 0
        if MetalChatProse.trace, drawnRows > 0 {
            let elapsed = (ProcessInfo.processInfo.systemUptime - started) * 1000
            let log = Self.log
            let rowsCount = drawnRows
            let glyphCount = glyphs
            command.addCompletedHandler { result in
                guard result.status == .completed else { return }
                let gpu = (result.gpuEndTime - result.gpuStartTime) * 1000
                log.notice("batch rows=\(rowsCount, privacy: .public) glyphs=\(glyphCount, privacy: .public) cpu_ms=\(elapsed, privacy: .public) gpu_ms=\(gpu, privacy: .public)")
            }
        }
        presentAndCommit(command, drawable: drawable, view: view)
    }
}

private struct ProseMeshKey: Hashable {
    let scope: AnyHashable
    let text: SHA256.Digest
    let font: String
    let points: CGFloat
    let width: CGFloat
    let scale: CGFloat
}

private final class ProseKeyBox: NSObject {
    let key: ProseMeshKey
    init(_ key: ProseMeshKey) { self.key = key }
    override var hash: Int { key.hashValue }
    override func isEqual(_ object: Any?) -> Bool { key == (object as? ProseKeyBox)?.key }
}

private final class ProseMesh {
    let buffer: MTLBuffer
    let count: Int
    let height: CGFloat

    init(buffer: MTLBuffer, count: Int, height: CGFloat) {
        self.buffer = buffer
        self.count = count
        self.height = height
    }
}

private struct ProseGlyphInstance {
    var rect: SIMD4<Float>
    let uv: SIMD4<Float>
}

private struct ProseGlyphAtlas {
    let mask: MTLTexture
    let glyphs: [CGGlyph: ProseGlyphInstance]

    init?(device: MTLDevice, font: CTFont, scale: CGFloat) {
        let characters = Array(UInt16(33)...126)
        var ids = [CGGlyph](repeating: 0, count: characters.count)
        _ = CTFontGetGlyphsForCharacters(font, characters, &ids, ids.count)
        let unique = Set(ids).subtracting([0]).sorted()
        let metrics: [(id: CGGlyph, bounds: CGRect)] = unique.map { id in
            var glyph = id
            return (id, CTFontGetBoundingRectsForGlyphs(font, .horizontal, &glyph, nil, 1))
        }
        guard let maxExtent = metrics.map({ max($0.bounds.width, $0.bounds.height) }).max() else { return nil }
        let tile = Int(ceil(maxExtent * scale)) + 5
        let side = tile * 10
        guard let bitmap = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                     bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let pixels = bitmap.data else { return nil }
        memset(pixels, 0, side * side)
        bitmap.setFillColor(gray: 1, alpha: 1)
        bitmap.setAllowsFontSmoothing(false)
        var result: [CGGlyph: ProseGlyphInstance] = [:]
        for (index, metric) in metrics.enumerated() {
            let x = CGFloat(index % 10 * tile), y = CGFloat(index / 10 * tile)
            let left = floor(metric.bounds.minX * scale) - 1, top = ceil(metric.bounds.maxY * scale) + 1
            let width = ceil(metric.bounds.maxX * scale) + 1 - left
            let height = top - floor(metric.bounds.minY * scale) + 1
            bitmap.saveGState()
            bitmap.translateBy(x: x - left, y: CGFloat(side) - y - top)
            bitmap.scaleBy(x: scale, y: scale)
            var glyph = metric.id
            var origin = CGPoint.zero
            CTFontDrawGlyphs(font, &glyph, &origin, 1, bitmap)
            bitmap.restoreGState()
            result[metric.id] = ProseGlyphInstance(
                rect: SIMD4(Float(left / scale), Float(-top / scale), Float(width / scale), Float(height / scale)),
                uv: SIMD4(Float(x), Float(y), Float(width), Float(height)) / Float(side)
            )
        }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: side, height: side, mipmapped: false)
        descriptor.usage = .shaderRead
        #if os(macOS) && arch(x86_64)
        descriptor.storageMode = device.hasUnifiedMemory ? .shared : .managed
        #else
        descriptor.storageMode = .shared
        #endif
        guard let mask = device.makeTexture(descriptor: descriptor) else { return nil }
        mask.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: pixels, bytesPerRow: side)
        self.mask = mask
        glyphs = result
    }
}

@MainActor
private final class ProseMetalPipeline {
    static let shared = ProseMetalPipeline()
    let device: MTLDevice
    let queue: MTLCommandQueue
    let state: MTLRenderPipelineState
    private struct Key: Hashable { let name: String; let points: CGFloat; let scale: CGFloat }
    private var atlases: [Key: ProseGlyphAtlas] = [:]
    let meshes: NSCache<ProseKeyBox, ProseMesh> = {
        let cache = NSCache<ProseKeyBox, ProseMesh>()
        cache.countLimit = 512
        cache.totalCostLimit = 16 * 1024 * 1024
        return cache
    }()

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = try? device.makeDefaultLibrary(bundle: .main) else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "proseVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "proseInk")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        descriptor.colorAttachments[0].isBlendingEnabled = true
        descriptor.colorAttachments[0].sourceRGBBlendFactor = .one
        descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[0].sourceAlphaBlendFactor = .one
        descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        guard let state = try? device.makeRenderPipelineState(descriptor: descriptor) else { return nil }
        self.device = device
        self.queue = queue
        self.state = state
    }

    func atlas(font name: String, points: CGFloat, scale: CGFloat) -> ProseGlyphAtlas? {
        let key = Key(name: name, points: points, scale: scale)
        if let atlas = atlases[key] { return atlas }
        let font = CTFontCreateWithName(name as CFString, points, nil)
        guard let atlas = ProseGlyphAtlas(device: device, font: font, scale: scale) else { return nil }
        if atlases.count >= 6 { atlases.removeAll(keepingCapacity: true) }
        atlases[key] = atlas
        return atlas
    }
}
