// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
// Native WK fixture; run through check-chart-appearance.py in a macOS GUI session.
import AppKit
import SwiftUI
import WebKit

private struct ChartAppearanceFixture: View {
    let source: String
    let dark: Bool
    var reading = 0
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ChatChartView(source: source).id(reading).padding(12)
                Color.clear.frame(height: 700)
            }
        }
            .environment(\.colorScheme, dark ? .dark : .light)
            .frame(width: 650, height: 500)
    }
}

@main struct ChartAppearanceQA {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let examples = try JSONSerialization.jsonObject(with: Data(contentsOf: Bundle.main.url(forResource: "examples", withExtension: "json")!)) as! [[String: Any]]
        let source = String(data: try JSONSerialization.data(withJSONObject: examples[0]), encoding: .utf8)!
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 650, height: 500),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        let host = NSHostingView(rootView: ChartAppearanceFixture(source: source, dark: true))
        window.contentView = host
        window.appearance = NSAppearance(named: .aqua)
        window.orderFront(nil)
        func settle() {
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.03))
        }
        func browser(_ view: NSView) -> WKWebView? {
            if let browser = view as? WKWebView { return browser }
            return view.subviews.lazy.compactMap(browser).first
        }
        func wait(_ message: String, _ condition: () -> Bool) {
            let deadline = Date().addingTimeInterval(20)
            while !condition(), Date() < deadline { settle() }
            precondition(condition(), message)
        }
        func evaluate(_ web: WKWebView, _ script: String) -> Any? {
            var finished = false
            var value: Any?
            web.evaluateJavaScript(script) { result, _ in value = result; finished = true }
            wait("JavaScript evaluation did not finish") { finished }
            return value
        }
        func nativePanel(_ web: WKWebView, dark: Bool) {
            let color = web.underPageBackgroundColor.usingColorSpace(.sRGB)!
            let bytes = [color.redComponent, color.greenComponent, color.blueComponent].map { Int(($0 * 255).rounded()) }
            precondition(bytes == (dark ? [16, 14, 26] : [255, 255, 255]), "The initial WK surface must use the app's resolved Theme.panel")
        }
        func beforeRender(_ web: WKWebView, dark: Bool, cached: Bool? = nil) {
            wait("The fixture did not capture the deferred native render") {
                evaluate(web, "!!window.__chartAppearanceFixture?.pending") as? Bool == true
            }
            nativePanel(web, dark: dark)
            let cover = web.superview!.subviews.compactMap { $0 as? NSImageView }.first!
            precondition(!cover.isHidden && cover.isOpaque, "A newly mounted browser must remain behind an opaque native cover until its real first paint")
            if let cached { precondition((cover.image != nil) == cached, "Preview cache must match the exact source and theme") }
            let scheme = dark ? "dark" : "light"
            let background = dark ? "rgb(16, 14, 26)" : "rgb(255, 255, 255)"
            let result = evaluate(web, """
                JSON.stringify({
                    theme: document.documentElement.dataset.theme,
                    scheme: getComputedStyle(document.documentElement).colorScheme,
                    paper: getComputedStyle(document.getElementById('root')).backgroundColor,
                    canvas: getComputedStyle(document.documentElement).backgroundColor,
                    valid: window.TokenstatChart.inspect().valid,
                    csp: document.querySelector('meta[http-equiv="Content-Security-Policy"]').content
                })
                """) as! String
            let snapshot = try! JSONSerialization.jsonObject(with: Data(result.utf8)) as! [String: Any]
            precondition(snapshot["theme"] as? String == scheme && snapshot["scheme"] as? String == scheme)
            precondition(snapshot["paper"] as? String == background && snapshot["canvas"] as? String == background,
                         "The page must use the app's appearance before the runtime paints a chart")
            precondition(snapshot["valid"] as? Bool == false, "The test must inspect pre-render appearance, not the runtime's later theme update")
            let csp = snapshot["csp"] as! String
            precondition(csp.contains("script-src 'self';") && csp.contains("connect-src 'none';") && !csp.contains("unsafe-eval"))
        }
        func render(_ web: WKWebView) {
            _ = evaluate(web, "window.__chartAppearanceFixture.release()")
            wait("The real bundled chart must still render normally") {
                evaluate(web, "!!window.TokenstatChart.inspect().valid && document.querySelectorAll('#plot svg path').length > 0") as? Bool == true
            }
            wait("A fully painted chart must become interactive") {
                web.superview?.subviews.compactMap { $0 as? NSImageView }.first?.isHidden == true
            }
        }

        wait("A visible chart did not mount its browser") { browser(host) != nil }
        let initial = browser(host)!
        beforeRender(initial, dark: true, cached: false)
        // Change the app appearance while its initial runtime render is still
        // deferred. The OS/window appearance deliberately remains opposite.
        window.appearance = NSAppearance(named: .darkAqua)
        host.rootView = ChartAppearanceFixture(source: source, dark: false)
        wait("A visible theme change did not update the native render") {
            evaluate(initial, "window.__chartAppearanceFixture?.pending?.[1]?.dark === false") as? Bool == true
        }
        beforeRender(initial, dark: false, cached: false)
        render(initial)
        for dark in [false, true] {
            host.alphaValue = 0
            wait("An invisible chart kept its old browser") { browser(host) == nil }
            window.appearance = NSAppearance(named: dark ? .aqua : .darkAqua)
            host.rootView = ChartAppearanceFixture(source: source, dark: dark)
            settle()
            host.alphaValue = 1
            wait("A visible chart did not recreate its browser") { browser(host) != nil }
            let recreated = browser(host)!
            precondition(recreated !== initial)
            beforeRender(recreated, dark: dark, cached: !dark)
            render(recreated)
        }
        func nativeScroll(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap(nativeScroll).first
        }
        func viewport(_ view: NSView) -> ChartViewportView? {
            if let viewport = view as? ChartViewportView { return viewport }
            return view.subviews.lazy.compactMap(viewport).first
        }
        let previousViewport = viewport(host)!
        let measuredHeight = previousViewport.bounds.height
        precondition(measuredHeight != 430, "The fixture must distinguish the real chart height from its opening estimate")
        host.rootView = ChartAppearanceFixture(source: source, dark: true, reading: 1)
        host.layoutSubtreeIfNeeded()
        let reopened = viewport(host)!
        precondition(reopened !== previousViewport && reopened.bounds.height == measuredHeight,
                     "A fresh transcript row must reserve its cached chart height on the first layout")
        wait("The fresh transcript row did not attach a browser") { browser(reopened) != nil }
        let reopenedBrowser = browser(reopened)!
        beforeRender(reopenedBrowser, dark: true, cached: true)
        render(reopenedBrowser)
        _ = evaluate(reopenedBrowser, "document.getElementById('table-toggle').click()")
        wait("Opening Data must still expand the chart") { reopened.bounds.height > measuredHeight }
        _ = evaluate(reopenedBrowser, "document.getElementById('table-toggle').click()")
        wait("Closing Data must restore the live chart height") { reopened.bounds.height == measuredHeight }
        let scroll = nativeScroll(host)!
        for _ in 0..<3 {
            let previous = browser(host)!
            let retainedHeight = previous.bounds.height
            let bottom = max(0, scroll.documentView!.bounds.height - scroll.contentView.bounds.height)
            scroll.contentView.scroll(to: NSPoint(x: 0, y: bottom))
            scroll.reflectScrolledClipView(scroll.contentView)
            wait("Scrolling offscreen must release the expensive browser") { browser(host) == nil }
            scroll.contentView.scroll(to: .zero)
            scroll.reflectScrolledClipView(scroll.contentView)
            wait("Revisiting a chart must mount a fresh guarded browser") { browser(host) != nil }
            let revisited = browser(host)!
            precondition(revisited !== previous)
            beforeRender(revisited, dark: true, cached: true)
            precondition(revisited.bounds.height == retainedHeight, "The loading document cannot replace the chart's retained measured height")
            let preview = revisited.superview!.subviews.compactMap { $0 as? NSImageView }.first!
            precondition(!preview.isHidden && preview.image != nil,
                         "A revisited chart must keep its cached rendered preview while its new WK document is deferred")
            let retained = NSBitmapImageRep(data: preview.image!.tiffRepresentation!)!
            var marks = 0
            for y in stride(from: 0, to: retained.pixelsHigh, by: 4) {
                for x in stride(from: 0, to: retained.pixelsWide, by: 4) {
                    let color = retained.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!
                    if color.redComponent > 0.35 && color.blueComponent > 0.6 && color.greenComponent < 0.65 && color.blueComponent - color.greenComponent > 0.2 { marks += 1 }
                }
            }
            precondition(marks > 100, "A retained chart preview must include its plotted data, not just a blank grid")
            let bitmap = revisited.superview!.bitmapImageRepForCachingDisplay(in: revisited.superview!.bounds)!
            revisited.superview!.cacheDisplay(in: revisited.superview!.bounds, to: bitmap)
            let color = bitmap.colorAt(x: 2, y: 2)!.usingColorSpace(.sRGB)!
            precondition(max(color.redComponent, color.greenComponent, color.blueComponent) < 0.3,
                         "The actual native revisit cover cannot expose a white first frame")
            render(revisited)
        }
        let old = browser(host)!
        let staleToken = evaluate(old, "window.__chartAppearanceFixture.pending[1].paintToken") as! String
        window.orderOut(nil)
        wait("A hidden window kept its chart browser") { browser(host) == nil }
        let changed = String(data: try JSONSerialization.data(withJSONObject: examples[1]), encoding: .utf8)!
        host.rootView = ChartAppearanceFixture(source: changed, dark: true)
        window.orderFront(nil)
        wait("A changed chart did not mount") { browser(host) != nil }
        let changedBrowser = browser(host)!
        beforeRender(changedBrowser, dark: true, cached: false)
        let quotedToken = String(data: try JSONSerialization.data(withJSONObject: [staleToken]), encoding: .utf8)!
        _ = evaluate(changedBrowser, "webkit.messageHandlers.chart.postMessage({type:'ready',paintToken:\(quotedToken)[0]})")
        settle()
        precondition(changedBrowser.superview!.subviews.compactMap { $0 as? NSImageView }.first!.isHidden == false,
                     "A stale source/theme ready message cannot reveal the new unpainted browser")
        render(changedBrowser)
        window.orderOut(nil)
        wait("A hidden window kept its chart browser") { browser(host) == nil }
        let donut = String(data: try JSONSerialization.data(withJSONObject: examples.first { $0["type"] as? String == "donut" }!), encoding: .utf8)!
        host.rootView = ChartAppearanceFixture(source: donut, dark: true)
        window.orderFront(nil)
        wait("The donut did not mount") { browser(host) != nil }
        beforeRender(browser(host)!, dark: true, cached: false)
        render(browser(host)!)
        window.orderOut(nil)
        wait("The donut browser did not retire") { browser(host) == nil }
        window.orderFront(nil)
        wait("The donut did not remount") { browser(host) != nil }
        let revisitedDonut = browser(host)!
        beforeRender(revisitedDonut, dark: true, cached: true)
        let donutPreview = revisitedDonut.superview!.subviews.compactMap { $0 as? NSImageView }.first!
        let donutPixels = NSBitmapImageRep(data: donutPreview.image!.tiffRepresentation!)!
        var slices = 0
        for y in stride(from: donutPixels.pixelsHigh / 4, to: donutPixels.pixelsHigh * 3 / 4, by: 4) {
            for x in stride(from: donutPixels.pixelsWide / 5, to: donutPixels.pixelsWide * 4 / 5, by: 4) {
                let color = donutPixels.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!
                if color.redComponent > 0.35 && color.blueComponent > 0.6 && color.blueComponent - color.greenComponent > 0.2 { slices += 1 }
            }
        }
        precondition(slices > 1000, "A donut preview must contain its real slices, not only the legend captured before its entry animation")
        render(revisitedDonut)
        // This accessory fixture stays behind other applications. Exercise the active
        // lifecycle explicitly while the same real WebKit window remains visible.
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
        _ = evaluate(revisitedDonut, """
            window.name = "previous chart";
            window.chartOwnerProbe = "previous chart";
            sessionStorage.setItem("owner", "previous chart");
            localStorage.setItem("owner", "previous chart");
            document.getElementById("table-toggle").click();
            """)
        window.orderOut(nil)
        wait("The retired chart kept its browser attached") { browser(host) == nil }
        host.rootView = ChartAppearanceFixture(source: source, dark: false, reading: 20)
        window.orderBack(nil)
        wait("The replacement chart did not mount") { browser(host) != nil }
        let replacement = browser(host)!
        precondition(replacement === revisitedDonut, "The recent clean runtime should serve this remount")
        beforeRender(replacement, dark: false)
        let pristine = evaluate(replacement, """
            !window.name && !window.chartOwnerProbe && !sessionStorage.getItem("owner") &&
            !localStorage.getItem("owner") && document.getElementById("data-panel").hidden
            """) as? Bool
        precondition(pristine == true && !replacement.canGoBack && !replacement.canGoForward,
                     "Previous chart state or browsing history reached a new owner")
        render(replacement)
        // Hold this fixture's retiring WebContent process so its deadline expires.
        // The app process can still deactivate, release the row, or choose a new row.
        _ = evaluate(replacement, """
            window.TokenstatChart = { ...window.TokenstatChart, dispose() {
                const end = performance.now() + 650;
                while (performance.now() < end) {}
            } };
            """)
        window.orderOut(nil)
        wait("The replacement kept its browser attached") { browser(host) == nil }
        host.rootView = ChartAppearanceFixture(source: source + " ", dark: false, reading: 21)
        window.orderBack(nil)
        wait("The fresh chart viewport was missing") { viewport(host)?.content != nil }
        NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: NSApp)
        RunLoop.current.run(until: Date().addingTimeInterval(0.40))
        precondition(browser(host) == nil, "An inactive row must not allocate a new browser after a cleanup timeout")
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
        wait("The replacement did not recover when the app became active") { browser(host) != nil }
        let recovered = browser(host)!
        precondition(recovered !== replacement, "A timed-out runtime must be discarded")
        beforeRender(recovered, dark: false)
        render(recovered)
        window.orderOut(nil)
        wait("A hidden donut kept its chart browser") { browser(host) == nil }
        window.close()
        print("Chart appearance: explicit dark/light before first paint; 3 real scroll retire/remount cycles retain opaque rendered previews until first paint; native cover pixels stay dark; CSP and interactive WK rendering preserved")
    }
}

// The fixture mirrors the native panel token without loading the full app.
enum Theme {
    static var callout: Font { .system(size: 12) }
    static var panel: Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(srgbRed: 16 / 255, green: 14 / 255, blue: 26 / 255, alpha: 1) : .white
        })
    }
}
