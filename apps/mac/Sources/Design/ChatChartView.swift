// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
import SwiftUI
import WebKit
import UniformTypeIdentifiers
import CryptoKit

struct ChatChartView: View {
    let source: String
    var pending = false
    @Environment(\.self) private var environment
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var height: CGFloat = 430
    @State private var exportData = Data()
    @State private var exportType = UTType.json
    @State private var exportName = "chart.json"
    @State private var exporting = false
    @State private var failure: String?

    var body: some View {
        Group {
            if pending {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(L10n.text("common.chart.loading")).font(Theme.callout)
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            } else if source.utf8.count > 256 * 1024 {
                Text(L10n.text("common.chart.too_large")).font(Theme.callout).padding(16)
            } else {
                ChartWebView(source: source, dark: colorScheme == .dark, panel: Theme.panel.resolve(in: environment), reduceMotion: reduceMotion,
                             height: $height, onExport: export, onError: { failure = $0 })
                    .frame(idealHeight: height)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(Theme.panel)
                    .accessibilityIdentifier("chat.chart")
            }
        }
        .fileExporter(isPresented: $exporting, document: ChartExportDocument(data: exportData),
                      contentType: exportType, defaultFilename: exportName) { result in
            if case let .failure(error) = result { failure = error.localizedDescription }
            exportData = Data()
        }
        .alert(L10n.text("common.chart.unavailable"), isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button(L10n.text("common.close")) { failure = nil }
        } message: { Text(failure ?? "") }
    }

    private func export(_ format: String, _ data: Data) {
        guard !exporting else { return }
        let types: [String: UTType] = ["png": .png, "svg": .svg, "csv": .commaSeparatedText, "json": .json]
        guard let type = types[format] else { return }
        exportType = type; exportName = "chart.\(format)"; exportData = data; exporting = true
    }
}

private struct ChartExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

#if os(macOS)
private typealias ChartRepresentable = NSViewRepresentable
#else
private typealias ChartRepresentable = UIViewRepresentable
#endif

private struct ChartWebView: ChartRepresentable {
    let source: String
    let dark: Bool
    let panel: Color.Resolved
    let reduceMotion: Bool
    @Binding var height: CGFloat
    let onExport: (String, Data) -> Void
    let onError: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    #if os(macOS)
    func makeNSView(context: Context) -> ChartViewportView { makeViewport(context.coordinator) }
    func updateNSView(_ view: ChartViewportView, context: Context) { context.coordinator.update(self); view.scheduleVisibilityUpdate() }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ChartViewportView, context: Context) -> CGSize? {
        context.coordinator.size(for: proposal.width)
    }
    static func dismantleNSView(_ view: ChartViewportView, coordinator: Coordinator) { view.shutdown(); coordinator.dispose() }
    #else
    func makeUIView(context: Context) -> ChartViewportView { makeViewport(context.coordinator) }
    func updateUIView(_ view: ChartViewportView, context: Context) { context.coordinator.update(self); view.scheduleVisibilityUpdate() }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ChartViewportView, context: Context) -> CGSize? {
        context.coordinator.size(for: proposal.width)
    }
    static func dismantleUIView(_ view: ChartViewportView, coordinator: Coordinator) { view.shutdown(); coordinator.dispose() }
    #endif

    private func makeViewport(_ coordinator: Coordinator) -> ChartViewportView {
        let view = ChartViewportView()
        view.makeContent = { [weak coordinator, weak view] in
            guard let coordinator, let view else { return nil }
            return coordinator.owner.makeView(coordinator, size: view.bounds.size)
        }
        view.releaseContent = { [weak coordinator] view in
            if let surface = view as? ChartSurfaceView { coordinator?.release(surface) }
        }
        return view
    }

    private func makeView(_ coordinator: Coordinator, size: CGSize) -> ChartSurfaceView {
        let surface = ChartSurfaceView(size: size)
        let request = coordinator.prepare()
        surface.prepare(revision: request.revision, key: request.previewKey(width: size.width), panel: panel)
        coordinator.surface = surface
        #if os(macOS)
        if surface.hasPreview {
            surface.mountAfterPreview { [weak coordinator, weak surface] in
                guard let coordinator, let surface, !coordinator.stopped, coordinator.surface === surface else { return }
                coordinator.owner.installBrowser(coordinator, in: surface)
            }
            return surface
        }
        #endif
        installBrowser(coordinator, in: surface)
        return surface
    }

    private func installBrowser(_ coordinator: Coordinator, in surface: ChartSurfaceView) {
        if let url = Bundle.main.url(forResource: "runtime", withExtension: nil)?.appendingPathComponent("index.html"),
           let entry = ChartBrowserCache.shared.take(for: url) {
            coordinator.pendingCheckout = entry
            entry.take { [weak coordinator, weak surface] browser in
                guard let coordinator, !coordinator.stopped, let surface, coordinator.surface === surface else { return }
                coordinator.pendingCheckout = nil
                if let browser {
                    coordinator.owner.attachBrowser(coordinator, in: surface, preparedBrowser: browser)
                } else {
                    coordinator.retryBrowser(in: surface)
                }
            }
            return
        }
        attachBrowser(coordinator, in: surface, preparedBrowser: nil)
    }

    private func attachBrowser(_ coordinator: Coordinator, in surface: ChartSurfaceView, preparedBrowser: WKWebView?) {
        let directory = Bundle.main.url(forResource: "runtime", withExtension: nil)
        #if os(macOS)
        let standby = preparedBrowser == nil && ChartRendererStandby.isEnabled
            ? directory.flatMap { ChartRendererStandby.shared.take(directory: $0) }
            : nil
        let view = preparedBrowser ?? standby?.browser ?? Self.makeBrowser()
        #else
        let view = preparedBrowser ?? Self.makeBrowser()
        #endif
        let controller = view.configuration.userContentController
        controller.add(coordinator, name: "chart")
        controller.addUserScript(WKUserScript(source: themeBootstrap, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        view.navigationDelegate = coordinator
        applyNativeAppearance(view)
        #if os(iOS)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        #endif
        coordinator.webView = view
        surface.install(view)
        guard let directory,
              FileManager.default.fileExists(atPath: directory.appendingPathComponent("index.html").path) else {
            DispatchQueue.main.async { [weak coordinator, weak view] in
                guard let coordinator, !coordinator.stopped, let view, coordinator.webView === view else { return }
                coordinator.owner.onError(L10n.text("common.chart.resources_missing"))
            }
            return
        }
        coordinator.pageURL = directory.appendingPathComponent("index.html")
        if preparedBrowser != nil {
            coordinator.finishThemedPage(view)
            return
        }
        #if os(macOS)
        if let standby {
            coordinator.adoptStandby(view, documentReady: standby.documentReady)
            return
        }
        #endif
        view.loadFileURL(directory.appendingPathComponent("index.html"), allowingReadAccessTo: directory)
    }

    fileprivate static func makeBrowser() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        return WKWebView(frame: .zero, configuration: configuration)
    }

    private func applyNativeAppearance(_ view: WKWebView) {
        #if os(macOS)
        view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        view.underPageBackgroundColor = NSColor(srgbRed: Double(panel.red), green: Double(panel.green), blue: Double(panel.blue), alpha: Double(panel.opacity))
        #else
        view.overrideUserInterfaceStyle = dark ? .dark : .light
        view.underPageBackgroundColor = UIColor(red: CGFloat(panel.red), green: CGFloat(panel.green), blue: CGFloat(panel.blue), alpha: CGFloat(panel.opacity))
        #endif
    }

    private var themeBootstrap: String {
        let scheme = dark ? "dark" : "light"
        let background = "rgba(\(Int((panel.red * 255).rounded())),\(Int((panel.green * 255).rounded())),\(Int((panel.blue * 255).rounded())),\(panel.opacity))"
        return """
        (() => {
            const apply = () => {
                const root = document.documentElement;
                if (!root) return false;
                root.dataset.theme = '\(scheme)';
                root.style.colorScheme = '\(scheme)';
                root.style.backgroundColor = '\(background)';
                return true;
            };
            if (!apply()) {
                const observer = new MutationObserver(() => { if (apply()) observer.disconnect(); });
                observer.observe(document, { childList: true });
            }
        })();
        """
    }

    fileprivate struct RenderInputs: Equatable {
        let source: String
        let dark: Bool
        let panel: Color.Resolved
        let reduceMotion: Bool
        let locale: String

        static func sameSource(_ lhs: String, _ rhs: String) -> Bool {
            let equal: Bool? = lhs.utf8.withContiguousStorageIfAvailable { left in
                rhs.utf8.withContiguousStorageIfAvailable { right in
                    guard left.count == right.count else { return false }
                    if left.baseAddress == right.baseAddress || left.isEmpty { return true }
                    return memcmp(left.baseAddress!, right.baseAddress!, left.count) == 0
                }
            } ?? nil
            return equal ?? lhs.utf8.elementsEqual(rhs.utf8)
        }

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.dark == rhs.dark && lhs.panel == rhs.panel && lhs.reduceMotion == rhs.reduceMotion
                && lhs.locale == rhs.locale && sameSource(lhs.source, rhs.source)
        }
    }

    fileprivate final class RenderRequest {
        private static let plotRenderer: String = {
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("--native-chat-rendering") { return "svg" }
            if arguments.contains("--metal-chat-rendering") || arguments.contains("--canvas-chat-charts") { return "canvas" }
            return "auto"
        }()
        let inputs: RenderInputs
        let payload: String
        let revision: String
        let paintToken: String
        let settingsText: String?
        private var lastPreview: (width: Int, key: String)?

        private static func digest(_ text: String) -> String {
            SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
        }

        init(_ inputs: RenderInputs, previous: RenderRequest?) {
            self.inputs = inputs
            if let previous, RenderInputs.sameSource(previous.inputs.source, inputs.source) { payload = previous.payload }
            else { payload = Data(inputs.source.utf8).base64EncodedString() }
            revision = Self.digest(inputs.source + "\u{0}" + String(inputs.dark) + String(describing: inputs.panel)
                                   + String(inputs.reduceMotion) + inputs.locale)
            paintToken = Self.digest(revision + "\u{0}0")
            let settings: [String: Any] = ["dark": inputs.dark, "reducedMotion": inputs.reduceMotion, "skipEntryAnimation": true,
                                          "plotRenderer": Self.plotRenderer,
                                          "paintToken": paintToken, "locale": inputs.locale.replacingOccurrences(of: "_", with: "-"), "strings": ChartWords.all]
            settingsText = (try? JSONSerialization.data(withJSONObject: settings, options: [.sortedKeys]))
                .flatMap { String(data: $0, encoding: .utf8) }
        }

        func previewKey(width: CGFloat) -> String {
            let width = Int(width.rounded())
            if width == 0 { return paintToken }
            if let lastPreview, lastPreview.width == width { return lastPreview.key }
            let key = Self.digest(revision + "\u{0}" + String(width))
            lastPreview = (width, key)
            return key
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var owner: ChartWebView
        private var retryObserver: NSObjectProtocol?
        weak var webView: WKWebView?
        fileprivate weak var surface: ChartSurfaceView?
        private var capturing = false
        private var pendingCapture = false
        var pageURL: URL?
        private var loaded = false
        fileprivate var pendingCheckout: RetiredChartBrowser?
        #if os(macOS)
        private var standbyNeedsTheme = false
        #endif
        private var rendered = ""
        private var renderGeneration = 0
        private var prepared: RenderRequest?
        private var measured: (token: String, width: CGFloat, height: CGFloat)?
        fileprivate var stopped = false
        init(_ owner: ChartWebView) { self.owner = owner }
        fileprivate func prepare() -> RenderRequest {
            let inputs = RenderInputs(source: owner.source, dark: owner.dark, panel: owner.panel,
                                      reduceMotion: owner.reduceMotion, locale: Locale.current.identifier)
            if let prepared, prepared.inputs == inputs { return prepared }
            let request = RenderRequest(inputs, previous: prepared)
            prepared = request
            return request
        }
        func size(for width: CGFloat?) -> CGSize? {
            guard let width, width.isFinite, width > 0 else { return nil }
            let height: CGFloat
            if let measured, measured.token == prepared?.paintToken, measured.width == width {
                height = measured.height
            } else if ChartPreviewCache.hasEntries,
                      let cached = ChartPreviewCache.height(for: prepare().previewKey(width: width)) {
                height = cached
            } else {
                height = owner.height
            }
            return CGSize(width: width, height: height)
        }
        func update(_ owner: ChartWebView) {
            let appearanceChanged = self.owner.dark != owner.dark || self.owner.panel != owner.panel
            self.owner = owner
            if let surface {
                let request = prepare()
                surface.prepare(revision: request.revision, key: request.previewKey(width: surface.bounds.width), panel: owner.panel)
                #if os(macOS)
                if !surface.hasPreview { surface.mountPendingBrowser() }
                #endif
            }
            if appearanceChanged, let webView {
                owner.applyNativeAppearance(webView)
                let controller = webView.configuration.userContentController
                controller.removeAllUserScripts()
                controller.addUserScript(WKUserScript(source: owner.themeBootstrap, injectionTime: .atDocumentStart, forMainFrameOnly: true))
                webView.evaluateJavaScript(owner.themeBootstrap, completionHandler: nil)
            }
            render()
        }
        fileprivate func retryBrowser(in surface: ChartSurfaceView) {
            guard !stopped, self.surface === surface else { return }
            if ChartBrowserCache.shared.isForeground {
                owner.attachBrowser(self, in: surface, preparedBrowser: nil)
            } else if retryObserver == nil {
                retryObserver = NotificationCenter.default.addObserver(
                    forName: ChartBrowserCache.activeNotification, object: nil, queue: .main
                ) { [weak self, weak surface] _ in
                    MainActor.assumeIsolated {
                        guard let self, let surface else { return }
                        self.cancelRetry()
                        guard !self.stopped, self.surface === surface else { return }
                        self.owner.attachBrowser(self, in: surface, preparedBrowser: nil)
                    }
                }
            }
        }
        private func cancelRetry() {
            if let retryObserver { NotificationCenter.default.removeObserver(retryObserver) }
            retryObserver = nil
        }
        func dispose() {
            cancelRetry()
            stopped = true
            if let surface { release(surface) }
            else if let webView { unmount(webView) }
        }
        fileprivate func release(_ surface: ChartSurfaceView) {
            guard surface === self.surface else { return }
            cancelRetry()
            #if os(macOS)
            surface.cancelPendingBrowser()
            #endif
            if let entry = pendingCheckout {
                pendingCheckout = nil
                self.surface = nil
                entry.cancel()
            }
            if let webView { unmount(webView) }
            else { self.surface = nil; prepared = nil }
        }
        func unmount(_ browser: WKWebView) {
            guard webView === browser else { return }
            // A first-time chart leaves immediately. Reserve a renderer only when
            // a previously rendered preview proved that a chart was revisited.
            let reusablePage = loaded && surface?.hasPreview == true && surface?.isWaitingForPaint == false ? pageURL : nil
            loaded = false; rendered = ""; prepared = nil; pageURL = nil; webView = nil; surface = nil; capturing = false; pendingCapture = false
            #if os(macOS)
            standbyNeedsTheme = false
            #endif
            browser.stopLoading()
            browser.configuration.userContentController.removeScriptMessageHandler(forName: "chart")
            browser.navigationDelegate = nil
            if let reusablePage { ChartBrowserCache.shared.park(browser, url: reusablePage) }
        }
        #if os(macOS)
        fileprivate func adoptStandby(_ browser: WKWebView, documentReady: Bool) {
            standbyNeedsTheme = true
            if documentReady { finishStandby(browser) }
        }
        private func finishStandby(_ browser: WKWebView) {
            standbyNeedsTheme = false
            finishThemedPage(browser)
        }
        #endif
        fileprivate func finishThemedPage(_ browser: WKWebView) {
            browser.evaluateJavaScript(owner.themeBootstrap) { [weak self, weak browser] _, error in
                guard let self, !self.stopped, let browser, self.webView === browser else { return }
                if let error { self.owner.onError(error.localizedDescription); return }
                self.loaded = true
                self.render()
            }
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !stopped, self.webView === webView else { return }
            #if os(macOS)
            if standbyNeedsTheme { finishStandby(webView); return }
            #endif
            loaded = true; render()
        }
        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            guard !stopped, self.webView === webView else { return }
            webView.evaluateJavaScript(owner.themeBootstrap, completionHandler: nil)
        }
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            decisionHandler(!stopped && self.webView === webView && navigationAction.targetFrame?.isMainFrame == true && navigationAction.request.url == pageURL ? .allow : .cancel)
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            if !stopped, self.webView === webView { owner.onError(error.localizedDescription) }
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if !stopped, self.webView === webView { owner.onError(error.localizedDescription) }
        }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            if !stopped, self.webView === webView { owner.onError(L10n.text("common.chart.unavailable")) }
        }
        private func render() {
            guard loaded, !stopped, let webView, owner.source.utf8.count <= 256 * 1024 else { return }
            let request = prepare()
            guard request.revision != rendered, let settingsText = request.settingsText else { return }
            rendered = request.revision
            renderGeneration += 1
            let generation = renderGeneration
            let script = "window.TokenstatChart.render(new TextDecoder().decode(Uint8Array.from(atob('\(request.payload)'), c => c.charCodeAt(0))), \(settingsText));"
            webView.evaluateJavaScript(script) { [weak self, weak webView] _, error in
                guard let self, !self.stopped, let webView, self.webView === webView,
                      self.renderGeneration == generation else { return }
                if let error { self.owner.onError(error.localizedDescription) }
            }
        }
        private func capturePaint() {
            guard loaded, !stopped, let webView, let surface, surface.isWaitingForPaint else { return }
            guard !capturing else { pendingCapture = true; return }
            capturing = true
            pendingCapture = false
            let revision = rendered
            let request = prepare()
            let width = webView.bounds.width
            let key = request.previewKey(width: width)
            let configuration = WKSnapshotConfiguration()
            configuration.afterScreenUpdates = true
            configuration.snapshotWidth = NSNumber(value: Double(min(webView.bounds.width, 900)))
            webView.takeSnapshot(with: configuration) { [weak self, weak webView, weak surface] image, _ in
                guard let self, !self.stopped, let webView, self.webView === webView,
                      let surface, self.surface === surface else { return }
                self.capturing = false
                guard self.rendered == revision else {
                    if self.pendingCapture { self.capturePaint() }
                    return
                }
                guard let image else {
                    #if DEBUG && os(macOS)
                    ChartPaintDiagnostics.record(surface, event: "snapshot-error")
                    #endif
                    self.owner.onError(L10n.text("common.chart.unavailable"))
                    return
                }
                let measured = self.measured
                let height = measured?.token == request.paintToken && measured?.width == width ? measured?.height : nil
                ChartPreviewCache.store(image, key: key, height: height)
                surface.reveal()
                #if os(macOS)
                if ChartRendererStandby.isEnabled {
                    ChartRendererStandby.shared.schedule(afterPaintIn: surface)
                }
                #endif
                #if DEBUG && os(macOS)
                ChartPaintDiagnostics.capture(surface, image: image, event: "painted")
                #endif
            }
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard !stopped, message.frameInfo.isMainFrame, message.webView === webView,
                  message.frameInfo.request.url == pageURL, let body = message.body as? [String: Any],
                  let type = body["type"] as? String else { return }
            switch type {
            case "ready", "error":
                if let token = body["paintToken"] as? String, token == prepared?.paintToken {
                    #if DEBUG && os(macOS)
                    if let surface { ChartPaintDiagnostics.record(surface, event: type) }
                    #endif
                    DispatchQueue.main.async { [weak self, weak browser = message.webView] in
                        guard let self, !self.stopped, let browser, self.webView === browser,
                              self.prepared?.paintToken == token else { return }
                        self.capturePaint()
                    }
                }
            case "height":
                guard let token = body["paintToken"] as? String, token == prepared?.paintToken else { return }
                if let value = body["height"] as? Double, value.isFinite, (180...2200).contains(value) {
                    DispatchQueue.main.async { [weak self, weak browser = message.webView] in
                        guard let self, !self.stopped, let browser, self.webView === browser,
                              self.prepared?.paintToken == token else { return }
                        self.measured = (token, browser.bounds.width, CGFloat(value))
                        self.owner.height = CGFloat(value)
                    }
                }
            case "copy":
                if let text = body["text"] as? String, text.utf8.count <= 64 * 1024 {
                    #if os(macOS)
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
                    #else
                    UIPasteboard.general.string = text
                    #endif
                }
            case "export":
                guard let format = body["format"] as? String, ["png", "svg", "csv", "json"].contains(format),
                      (body["base64"] as? Bool == true) == (format == "png"),
                      let content = body["content"] as? String, content.utf8.count <= 12 * 1024 * 1024 else { return }
                let data = body["base64"] as? Bool == true ? Data(base64Encoded: content) : Data(content.utf8)
                if let data, data.count <= 8 * 1024 * 1024 { owner.onExport(format, data) }
            default: break
            }
        }
    }
}

#if os(macOS)
private typealias ChartPreviewImage = NSImage
private final class ChartPreviewImageView: NSImageView {
    var panelColor = NSColor.clear
    var afterPreviewDraw: (() -> Void)?
    override var isOpaque: Bool { panelColor.alphaComponent == 1 }
    override func draw(_ dirtyRect: NSRect) {
        panelColor.setFill(); bounds.fill()
        super.draw(dirtyRect)
        if image != nil, let callback = afterPreviewDraw {
            afterPreviewDraw = nil
            callback()
        }
    }
}
#else
private typealias ChartPreviewImage = UIImage
private typealias ChartPreviewImageView = UIImageView
#endif

private enum ChartPreviewCache {
    private final class Entry: NSObject {
        let image: ChartPreviewImage
        let height: CGFloat?
        init(_ image: ChartPreviewImage, height: CGFloat?) { self.image = image; self.height = height }
    }
    private static let images: NSCache<NSString, Entry> = {
        let cache = NSCache<NSString, Entry>()
        cache.countLimit = 12
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()
    private static var costs: [String: Int] = [:]
    private static var order: [String] = []
    private static var bytes = 0
    private static func remove(_ key: String) {
        images.removeObject(forKey: key as NSString)
        bytes -= costs.removeValue(forKey: key) ?? 0
        order.removeAll { $0 == key }
    }
    #if DEBUG
    static var statistics: (count: Int, bytes: Int) { (order.count, bytes) }
    #endif
    static func image(for key: String) -> ChartPreviewImage? {
        guard let image = images.object(forKey: key as NSString)?.image else { remove(key); return nil }
        order.removeAll { $0 == key }; order.append(key)
        return image
    }
    static var hasEntries: Bool { !order.isEmpty }
    static func height(for key: String) -> CGFloat? { images.object(forKey: key as NSString)?.height }
    static func store(_ image: ChartPreviewImage, key: String, height: CGFloat? = nil) {
        #if os(macOS)
        let pixels = image.representations.map { $0.pixelsWide * $0.pixelsHigh }.max() ?? 0
        #else
        let pixels = (image.cgImage?.width ?? 0) * (image.cgImage?.height ?? 0)
        #endif
        guard pixels > 0, pixels <= 2 * 1024 * 1024 else { return }
        let cost = pixels * 4
        remove(key)
        while (bytes + cost > 32 * 1024 * 1024 || order.count >= 12), let oldest = order.first { remove(oldest) }
        images.setObject(Entry(image, height: height), forKey: key as NSString, cost: cost)
        costs[key] = cost; bytes += cost; order.append(key)
    }
}

private final class ChartSurfaceView: ChartViewportContent {
    private let preview = ChartPreviewImageView()
    private var revision = ""
    private(set) var isWaitingForPaint = true
    fileprivate var hasPreview: Bool { preview.image != nil }
    #if os(macOS)
    private var panelColor = NSColor.clear
    private var pendingBrowser: (() -> Void)?
    private var displayTick: CADisplayLink?
    private var previewHadFrame = false
    private var wasAttachedToWindow = false
    override var isOpaque: Bool { panelColor.alphaComponent == 1 }
    override func draw(_ dirtyRect: NSRect) { panelColor.setFill(); bounds.fill() }
    #endif
    #if DEBUG && os(macOS)
    fileprivate let diagnosticID = UUID().uuidString
    fileprivate var diagnosticKey: String {
        SHA256.hash(data: Data(revision.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    #endif
    init(browser: WKWebView? = nil, size: CGSize) {
        super.init(frame: CGRect(origin: .zero, size: size))
        #if os(macOS)
        wantsLayer = true
        preview.imageScaling = .scaleAxesIndependently
        preview.wantsLayer = true
        preview.setAccessibilityElement(false)
        #else
        preview.contentMode = .scaleToFill
        preview.isAccessibilityElement = false
        #endif
        addSubview(preview)
        pin(preview)
        if let browser { install(browser) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func pin(_ child: ChartViewportContent) {
        child.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            child.leadingAnchor.constraint(equalTo: leadingAnchor), child.trailingAnchor.constraint(equalTo: trailingAnchor),
            child.topAnchor.constraint(equalTo: topAnchor), child.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }
    fileprivate func install(_ browser: WKWebView) {
        #if os(macOS)
        addSubview(browser, positioned: .below, relativeTo: preview)
        #else
        insertSubview(browser, belowSubview: preview)
        #endif
        pin(browser)
    }

    #if os(macOS)
    fileprivate func mountAfterPreview(_ mount: @escaping () -> Void) {
        pendingBrowser = mount
        preview.afterPreviewDraw = { [weak self] in
            guard let self, self.window != nil else { return }
            // Give the cached image one refresh before doing synchronous WebKit work.
            let link = self.displayLink(target: self, selector: #selector(self.previewFrame(_:)))
            self.displayTick = link
            link.add(to: .main, forMode: .common)
        }
        scheduleMountWhenAttached()
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            wasAttachedToWindow = true
            scheduleMountWhenAttached()
        } else if wasAttachedToWindow {
            wasAttachedToWindow = false
            cancelPendingBrowser()
        }
    }
    private func scheduleMountWhenAttached() {
        guard window != nil, pendingBrowser != nil else { return }
        if !hasPreview {
            mountPendingBrowser()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(100)) { [weak self] in
            self?.mountPendingBrowser()
        }
    }
    @objc private func previewFrame(_ link: CADisplayLink) {
        if previewHadFrame { mountPendingBrowser() }
        else { previewHadFrame = true }
    }
    fileprivate func mountPendingBrowser() {
        guard window != nil, let mount = pendingBrowser else { return }
        cancelPendingBrowser()
        mount()
    }
    fileprivate func cancelPendingBrowser() {
        pendingBrowser = nil
        preview.afterPreviewDraw = nil
        displayTick?.invalidate()
        displayTick = nil
        previewHadFrame = false
    }
    #endif
    func prepare(revision: String, key: String, panel: Color.Resolved) {
        guard revision != self.revision else { return }
        self.revision = revision
        isWaitingForPaint = true
        preview.image = ChartPreviewCache.image(for: key)
        preview.isHidden = false
        #if os(macOS)
        panelColor = NSColor(srgbRed: Double(panel.red), green: Double(panel.green), blue: Double(panel.blue), alpha: Double(panel.opacity))
        layer?.backgroundColor = panelColor.cgColor
        preview.panelColor = panelColor
        preview.layer?.backgroundColor = panelColor.cgColor
        preview.needsDisplay = true
        needsDisplay = true
        #else
        backgroundColor = UIColor(red: CGFloat(panel.red), green: CGFloat(panel.green), blue: CGFloat(panel.blue), alpha: CGFloat(panel.opacity))
        preview.backgroundColor = backgroundColor
        preview.isOpaque = panel.opacity == 1
        #endif
        #if DEBUG && os(macOS)
        DispatchQueue.main.async { [weak self] in
            if let self, self.isWaitingForPaint { ChartPaintDiagnostics.capture(self, event: "covered") }
        }
        #endif
    }
    func reveal() {
        isWaitingForPaint = false
        preview.isHidden = true
    }
}

#if DEBUG && os(macOS)
private enum ChartPaintDiagnostics {
    private static var count = 0
    private static var records = 0
    private static let started = ProcessInfo.processInfo.systemUptime
    private static var chartCounts: [String: Int] = [:]
    private static func directory() -> URL? {
        guard let path = ProcessInfo.processInfo.environment["TOKENSTAT_CHART_QA_DIR"],
              path.hasPrefix("/tmp/tokenstat-chart-") else { return nil }
        let target = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
        guard target.deletingLastPathComponent().path == "/tmp" else { return nil }
        do {
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let attributes = try FileManager.default.attributesOfItem(atPath: target.path)
            guard attributes[.type] as? FileAttributeType == .typeDirectory else { return nil }
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: target.path)
            return target
        } catch { return nil }
    }
    static func record(_ surface: ChartSurfaceView, event: String, file: String? = nil) {
        guard records < 96, let target = directory() else { return }
        let entry: [String: Any] = ["seconds": max(0, ProcessInfo.processInfo.systemUptime - started),
                                   "event": event, "chart": surface.diagnosticKey, "instance": surface.diagnosticID,
                                   "covered": surface.isWaitingForPaint, "cachedPreview": surface.hasPreview,
                                   "width": surface.bounds.width, "height": surface.bounds.height, "file": file ?? "",
                                   "previewCacheBytes": ChartPreviewCache.statistics.bytes, "previewCacheCount": ChartPreviewCache.statistics.count]
        guard var data = try? JSONSerialization.data(withJSONObject: entry, options: [.sortedKeys]) else { return }
        data.append(10)
        let log = target.appendingPathComponent("events.jsonl")
        do {
            if !FileManager.default.fileExists(atPath: log.path) { try Data().write(to: log) }
            let handle = try FileHandle(forWritingTo: log)
            defer { try? handle.close() }
            try handle.seekToEnd(); try handle.write(contentsOf: data)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: log.path)
            records += 1
        } catch { }
    }
    static func capture(_ surface: ChartSurfaceView, image: NSImage? = nil, event: String) {
        guard count < 24, let target = directory(), !surface.bounds.isEmpty else { return }
        let key = surface.diagnosticKey
        guard chartCounts[key, default: 0] < 4 else { return }
        do {
            let bitmap: NSBitmapImageRep?
            if let image, let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                bitmap = NSBitmapImageRep(cgImage: cgImage)
            } else {
                bitmap = surface.bitmapImageRepForCachingDisplay(in: surface.bounds)
                if let bitmap { surface.cacheDisplay(in: surface.bounds, to: bitmap) }
            }
            guard let bitmap, let cgImage = bitmap.cgImage else { return }
            let scale = min(1, 640 / CGFloat(bitmap.pixelsWide), 480 / CGFloat(bitmap.pixelsHigh))
            let width = max(1, Int(CGFloat(bitmap.pixelsWide) * scale)), height = max(1, Int(CGFloat(bitmap.pixelsHigh) * scale))
            guard let small = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                                              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                              colorSpaceName: .deviceRGB, bytesPerRow: width * 4, bitsPerPixel: 32),
                  let context = NSGraphicsContext(bitmapImageRep: small) else { return }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            NSImage(cgImage: cgImage, size: .zero).draw(in: NSRect(x: 0, y: 0, width: width, height: height))
            NSGraphicsContext.restoreGraphicsState()
            guard let data = small.representation(using: .png, properties: [:]) else { return }
            let name = String(format: "%03d-%@.png", count, event)
            count += 1; chartCounts[key, default: 0] += 1
            let file = target.appendingPathComponent(name)
            try data.write(to: file, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            record(surface, event: event + "-frame", file: name)
        } catch { }
    }
}
#endif

// A retired renderer may be checked out only after its old page and data have been cleared.
@MainActor
private final class RetiredChartBrowser: NSObject, WKNavigationDelegate {
    private(set) var browser: WKWebView?
    let url: URL
    private let idlePageURL: URL
    private var expectedURL: URL
    private var didClearData = false
    private var completion: ((WKWebView?) -> Void)?

    init(_ browser: WKWebView, url: URL) {
        self.browser = browser
        self.url = url
        let idlePageURL = url.deletingLastPathComponent().appendingPathComponent("idle.html")
        self.idlePageURL = idlePageURL
        self.expectedURL = idlePageURL
        super.init()
        browser.navigationDelegate = self
        browser.configuration.userContentController.removeAllUserScripts()
        // Replacing the current page discards its JS heap and history entry. No chart
        // runtime is loaded again until another viewport needs it.
        let retire = """
        (() => {
            window.TokenstatChart.dispose();
            window.name = '';
            sessionStorage.clear();
            location.replace('idle.html');
        })()
        """
        browser.evaluateJavaScript(retire) { [weak self] _, error in
            if error != nil, self?.browser?.url != self?.idlePageURL { self?.cancel() }
        }
    }
    func take(_ callback: @escaping (WKWebView?) -> Void) {
        guard browser != nil else { callback(nil); return }
        completion = callback
        loadIfNeeded()
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(150)) { [weak self] in
            if self?.completion != nil { self?.cancel() }
        }
    }
    private func loadIfNeeded() {
        guard didClearData, expectedURL == idlePageURL, completion != nil, let browser else { return }
        expectedURL = url
        browser.evaluateJavaScript("location.replace('index.html')") { [weak self] _, error in
            if error != nil, self?.browser?.url != self?.url { self?.cancel() }
        }
    }
    func cancel() {
        let callback = completion
        completion = nil
        browser?.navigationDelegate = nil
        browser?.stopLoading()
        browser = nil
        callback?(nil)
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(webView === browser && action.targetFrame?.isMainFrame == true && action.request.url == expectedURL ? .allow : .cancel)
    }
    func webView(_ webView: WKWebView, didFinish nav: WKNavigation!) {
        guard webView === browser, webView.url == expectedURL, !webView.canGoBack, !webView.canGoForward else { cancel(); return }
        if expectedURL == idlePageURL {
            webView.configuration.websiteDataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                                              modifiedSince: .distantPast) { [weak self] in
                guard let self, self.browser != nil else { return }
                self.didClearData = true
                self.loadIfNeeded()
            }
        } else {
            let callback = completion
            completion = nil
            browser = nil
            webView.navigationDelegate = nil
            callback?(webView)
        }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { cancel() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { cancel() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { cancel() }
}

@MainActor
private final class ChartBrowserCache: NSObject {
    static let shared = ChartBrowserCache()
    private var idle: RetiredChartBrowser?
    private(set) var isForeground: Bool
    private var pressureUntil: TimeInterval = 0
    private let memoryPressure = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)

    #if os(macOS)
    static let activeNotification = NSApplication.didBecomeActiveNotification
    #else
    static let activeNotification = UIApplication.didBecomeActiveNotification
    #endif

    override init() {
        #if os(macOS)
        isForeground = NSApplication.shared.isActive
        let inactive = [NSApplication.didResignActiveNotification, NSApplication.didHideNotification]
        #else
        isForeground = UIApplication.shared.applicationState == .active
        let inactive = [UIApplication.willResignActiveNotification, UIApplication.didEnterBackgroundNotification]
        #endif
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(activate), name: Self.activeNotification, object: nil)
        for name in inactive {
            NotificationCenter.default.addObserver(self, selector: #selector(deactivate), name: name, object: nil)
        }
        memoryPressure.setEventHandler { [weak self] in self?.releaseForPressure() }
        memoryPressure.activate()
        #if os(iOS)
        NotificationCenter.default.addObserver(self, selector: #selector(releaseForPressure),
                                              name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        #endif
    }
    @objc private func activate() { isForeground = true }
    @objc private func deactivate() { isForeground = false; discard() }
    @objc private func releaseForPressure() {
        pressureUntil = ProcessInfo.processInfo.systemUptime + 30
        discard()
    }
    private func discard() {
        idle?.cancel()
        idle = nil
    }
    func park(_ browser: WKWebView, url: URL) {
        guard isForeground, ProcessInfo.processInfo.systemUptime >= pressureUntil, idle?.browser == nil,
              browser.url == url, !browser.canGoBack, !browser.canGoForward,
              !browser.configuration.websiteDataStore.isPersistent else { return }
        browser.removeFromSuperview()
        let entry = RetiredChartBrowser(browser, url: url)
        idle = entry
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(1500)) { [weak self, weak entry] in
            guard let self, let entry, self.idle === entry else { return }
            self.discard()
        }
    }
    func take(for url: URL) -> RetiredChartBrowser? {
        guard let entry = idle else { return nil }
        idle = nil
        guard entry.url == url, entry.browser != nil else { entry.cancel(); return nil }
        return entry
    }
}

#if os(macOS)
@MainActor
private final class ChartRendererStandby: NSObject, WKNavigationDelegate {
    static let isEnabled = ProcessInfo.processInfo.arguments.contains("--chart-renderer-standby")
    static let shared = ChartRendererStandby()
    private static let idleDelay: TimeInterval = 0.5
    private static let input: NSEvent.EventTypeMask = [
        .keyDown, .keyUp, .flagsChanged, .mouseMoved,
        .leftMouseDown, .rightMouseDown, .otherMouseDown,
        .leftMouseUp, .rightMouseUp, .otherMouseUp,
        .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
        .scrollWheel, .gesture, .magnify, .pressure,
    ]
    private var browser: WKWebView?
    private var pageURL: URL?
    private var ready = false
    private var scheduled = false
    private var lastInput = ProcessInfo.processInfo.systemUptime
    private var resumeAfterPressure: TimeInterval = 0
    private var inputMonitor: Any?
    private let memoryPressure = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)

    override init() {
        super.init()
        let notifications = NotificationCenter.default
        notifications.addObserver(self, selector: #selector(applicationBecameInactive),
                                  name: NSApplication.didHideNotification, object: nil)
        notifications.addObserver(self, selector: #selector(applicationBecameInactive),
                                  name: NSApplication.didResignActiveNotification, object: nil)
        inputMonitor = NSEvent.addLocalMonitorForEvents(matching: Self.input) { [weak self] event in
            self?.lastInput = ProcessInfo.processInfo.systemUptime
            return event
        }
        memoryPressure.setEventHandler { [weak self] in
            self?.resumeAfterPressure = ProcessInfo.processInfo.systemUptime + 30
            self?.discard()
        }
        memoryPressure.activate()
    }

    @objc private func applicationBecameInactive() {
        lastInput = ProcessInfo.processInfo.systemUptime
        discard()
    }

    // Only the bundled document is ever loaded here. A checked-out view has
    // exactly one chart owner and is never returned to standby.
    func schedule(afterPaintIn surface: ChartSurfaceView) {
        guard browser == nil, !scheduled else { return }
        scheduled = true
        let position = surface.convert(NSPoint.zero, to: nil)
        let pointer = NSEvent.mouseLocation
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.idleDelay) { [weak self, weak surface] in
            guard let self else { return }
            self.scheduled = false
            let now = ProcessInfo.processInfo.systemUptime
            guard self.browser == nil, now >= self.resumeAfterPressure, now - self.lastInput >= Self.idleDelay,
                  let surface, surface.window?.isKeyWindow == true, NSApplication.shared.isActive,
                  surface.convert(NSPoint.zero, to: nil) == position, NSEvent.mouseLocation == pointer,
                  let directory = Bundle.main.url(forResource: "runtime", withExtension: nil) else { return }
            let browser = ChartWebView.makeBrowser()
            let pageURL = directory.appendingPathComponent("index.html")
            self.browser = browser
            self.pageURL = pageURL
            browser.navigationDelegate = self
            browser.loadFileURL(pageURL, allowingReadAccessTo: directory)
            DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(8)) { [weak self, weak browser] in
                guard let self, let browser, self.browser === browser else { return }
                self.discard()
            }
        }
    }

    func take(directory: URL) -> (browser: WKWebView, documentReady: Bool)? {
        let expectedPage = directory.appendingPathComponent("index.html")
        guard let browser, pageURL == expectedPage, browser.url == nil || browser.url == expectedPage else {
            discard()
            return nil
        }
        let documentReady = ready
        detach()
        return (browser, documentReady)
    }

    private func detach() {
        browser?.navigationDelegate = nil
        browser = nil
        pageURL = nil
        ready = false
    }

    private func discard() {
        browser?.stopLoading()
        detach()
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(webView === browser && action.targetFrame?.isMainFrame == true
                        && action.request.url == pageURL ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView === browser, webView.url == pageURL { ready = true }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if webView === browser { discard() }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if webView === browser { discard() }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if webView === browser { discard() }
    }
}
#endif

private enum ChartWords {
    static let all: [String: String] = [
        "chart": L10n.text("common.chart.chart"), "data": L10n.text("common.chart.data"),
        "reset": L10n.text("common.chart.reset"), "expand": L10n.text("common.chart.expand"),
        "collapse": L10n.text("common.chart.collapse"), "copy": L10n.text("common.chart.copy"),
        "export": L10n.text("common.chart.export"), "choose": L10n.text("common.chart.choose"),
        "png": L10n.text("common.chart.png"), "svg": L10n.text("common.chart.svg"),
        "csv": L10n.text("common.chart.csv"), "json": L10n.text("common.chart.json"),
        "previous": L10n.text("common.chart.previous"), "next": L10n.text("common.chart.next"),
        "series": L10n.text("common.chart.series"), "category": L10n.text("common.chart.category"),
        "value": L10n.text("common.chart.value"), "missing": L10n.text("common.chart.missing"),
        "minimum": L10n.text("common.chart.minimum"), "q1": L10n.text("common.chart.q1"),
        "median": L10n.text("common.chart.median"), "q3": L10n.text("common.chart.q3"),
        "maximum": L10n.text("common.chart.maximum"), "size": L10n.text("common.chart.size"),
        "source": L10n.text("common.chart.source"), "page": L10n.text("common.chart.page"),
        "of": L10n.text("common.chart.of"), "copied": L10n.text("common.chart.copied"),
        "exported": L10n.text("common.chart.exported"), "unavailable": L10n.text("common.chart.unavailable"),
        "inspect": L10n.text("common.chart.inspect"), "loading": L10n.text("common.chart.loading")
    ]
}
