// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
import SwiftUI
import Metal

final class AsciiClock {
    private(set) var time: Double
    private var last: Date?

    init(_ time: Double = 0) { self.time = time }

    func advance(to date: Date, rate: Double) -> Double {
        if let last {
            time += min(max(date.timeIntervalSince(last), 0), 0.25) * rate
        }
        last = date
        return time
    }

    func rest() { last = nil }
}

struct AsciiBackdropView: View {
    let scene: AsciiScene
    let palette: AsciiPalette
    var working = false
    var paused = false
    var lane: CGFloat?
    var cellSize: CGFloat = 14
    var speed: Double = 1
    var veil: Double = 0.4
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @Environment(\.displayScale) private var displayScale
    @State private var clock: AsciiClock
    private static let metalAvailable = !ProcessInfo.processInfo.arguments.contains("--native-chat-rendering")
        && MTLCreateSystemDefaultDevice() != nil

    init(scene: AsciiScene, palette: AsciiPalette, working: Bool = false, paused: Bool = false, lane: CGFloat? = nil,
         cellSize: CGFloat = 14, speed: Double = 1, veil: Double = 0.4, start: Double = 12) {
        self.scene = scene
        self.palette = palette
        self.working = working
        self.paused = paused
        self.lane = lane
        self.cellSize = cellSize
        self.speed = speed
        self.veil = veil
        _clock = State(initialValue: AsciiClock(start))
    }

    var body: some View {
        let still = paused || reduceMotion || phase != .active
        let usesMetal = Self.metalAvailable && (scene.id == AsciiScenes.dotWaves.id || scene.id == AsciiScenes.dotCode.id)
        let atlas = usesMetal ? AsciiBackdropAtlas.image(cell: cellSize, scale: displayScale) : nil
        ZStack {
            AsciiColor.color(palette.bg)
            GeometryReader { geometry in
                RadialGradient(colors: [AsciiColor.color(palette.accent).opacity(palette.glowStrength), .clear],
                               center: UnitPoint(x: 0.5, y: 1.05), startRadius: 0,
                               endRadius: max(geometry.size.width, geometry.size.height) * 0.9)
            }
            TimelineView(.animation(minimumInterval: 1 / 15, paused: still)) { context in
                let t = still ? clock.time : clock.advance(to: context.date, rate: speed * (working ? 3 : 1))
                if let atlas {
                    GeometryReader { geometry in
                        Rectangle()
                            .fill(Color.white.opacity(0.001))
                            .colorEffect(dots(size: geometry.size, time: t, atlas: atlas))
                    }
                } else {
                    Canvas(rendersAsynchronously: true) { graphics, size in
                        var sink = AsciiGraphicsSink(context: graphics, cell: cellSize, light: palette.light)
                        AsciiRenderer.draw(scene, palette: palette, into: &sink, size: size, time: t, cell: cellSize,
                                           veil: veil, lane: lane)
                    }
                }
            }
        }
        .onChange(of: still) { _, now in if now { clock.rest() } }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func dots(size: CGSize, time: Double, atlas: Image) -> Shader {
        let colors = palette.ramp.map { Shader.Argument.color(AsciiColor.color($0)) }
        let lane = lane.map { min($0, size.width) + cellSize * 4 } ?? 0
        return ShaderLibrary.asciiBackdropDots(
            .float2(size), .float(cellSize), .float(time), .float(scene.id == AsciiScenes.dotCode.id ? 1 : 0),
            .float(palette.light ? 1 : 0), .float(lane), .float(veil), .color(AsciiColor.color(palette.bg)),
            colors[0], colors[1], colors[2], colors[3], colors[4],
            .color(AsciiColor.color(palette.codeLow)), .color(AsciiColor.color(palette.codeHigh)),
            .color(AsciiColor.color(palette.codeInk)), .image(atlas)
        )
    }
}

@MainActor
private final class AsciiBackdropAtlas {
    private static let cache: NSCache<NSString, AsciiBackdropAtlas> = {
        let cache = NSCache<NSString, AsciiBackdropAtlas>()
        cache.countLimit = 8
        return cache
    }()
    let image: Image
    private init(_ image: Image) { self.image = image }

    static func image(cell: CGFloat, scale: CGFloat) -> Image? {
        guard cell.isFinite, scale.isFinite, (1...48).contains(cell), (1...4).contains(scale) else { return nil }
        let key = "\(cell)@\(scale)" as NSString
        if let cached = cache.object(forKey: key) { return cached.image }
        let glyphs = HStack(spacing: 0) {
            ForEach(AsciiScenes.codeGlyphs, id: \.self) { glyph in
                Text(String(glyph))
                    .font(Theme.mono((cell * 0.66).rounded(), weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: cell, height: cell)
            }
        }
        let renderer = ImageRenderer(content: glyphs)
        renderer.scale = scale
        guard let pixels = renderer.cgImage else { return nil }
        let image = Image(decorative: pixels, scale: scale)
        cache.setObject(AsciiBackdropAtlas(image), forKey: key)
        return image
    }
}

protocol AsciiSink {
    mutating func glow(center: CGPoint, radius: CGFloat, color: UInt32, alpha: Double)
    mutating func cell(x: CGFloat, y: CGFloat, value: AsciiCell)
    mutating func veil(left: CGFloat, right: CGFloat, height: CGFloat, color: UInt32, edge: CGFloat, alpha: Double)
}

struct AsciiGraphicsSink: AsciiSink {
    var context: GraphicsContext
    let cell: CGFloat
    let light: Bool
    private let disc: Path
    private let font: Font
    private var glyphs: [GlyphKey: GraphicsContext.ResolvedText] = [:]
    private var colors: [UInt32: Color] = [:]

    private struct GlyphKey: Hashable {
        let ch: Character
        let fg: UInt32
    }

    init(context: GraphicsContext, cell: CGFloat, light: Bool) {
        self.context = context
        self.cell = cell
        self.light = light
        let inset = cell * 0.12
        disc = Path(ellipseIn: CGRect(x: inset, y: inset, width: cell - inset * 2, height: cell - inset * 2))
        font = Theme.mono((cell * 0.66).rounded(), weight: .semibold)
    }

    private mutating func color(_ value: UInt32) -> Color {
        if let cached = colors[value] { return cached }
        let made = AsciiColor.color(value)
        colors[value] = made
        return made
    }

    mutating func glow(center: CGPoint, radius: CGFloat, color value: UInt32, alpha: Double) {
        let base = color(value)
        var layer = context
        layer.opacity = min(1, alpha)
        layer.blendMode = light ? .normal : .screen
        layer.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                   with: .radialGradient(Gradient(colors: [base, base.opacity(0)]), center: center,
                                         startRadius: 0, endRadius: radius))
    }

    mutating func cell(x: CGFloat, y: CGFloat, value: AsciiCell) {
        context.opacity = value.a
        if let dot = value.dot {
            if value.size >= 1 {
                context.fill(disc.offsetBy(dx: x, dy: y), with: .color(color(dot)))
            } else {
                let d = (cell * 0.76) * value.size
                context.fill(Path(ellipseIn: CGRect(x: x + (cell - d) / 2, y: y + (cell - d) / 2, width: d, height: d)),
                             with: .color(color(dot)))
            }
        }
        guard value.ch != " " else { return }
        let key = GlyphKey(ch: value.ch, fg: value.fg)
        let text: GraphicsContext.ResolvedText
        if let cached = glyphs[key] {
            text = cached
        } else {
            text = context.resolve(Text(String(value.ch)).font(font).foregroundColor(color(value.fg)))
            glyphs[key] = text
        }
        context.draw(text, at: CGPoint(x: x + cell / 2, y: y + cell / 2), anchor: .center)
    }

    mutating func veil(left: CGFloat, right: CGFloat, height: CGFloat, color value: UInt32, edge: CGFloat, alpha: Double) {
        let base = color(value)
        context.opacity = alpha
        context.fill(Path(CGRect(x: left, y: 0, width: right - left, height: height)),
                     with: .linearGradient(Gradient(stops: [
                        .init(color: base.opacity(0), location: 0), .init(color: base, location: edge),
                        .init(color: base, location: 1 - edge), .init(color: base.opacity(0), location: 1),
                     ]), startPoint: CGPoint(x: left, y: 0), endPoint: CGPoint(x: right, y: 0)))
    }
}

enum AsciiRenderer {
    static func draw<Sink: AsciiSink>(_ scene: AsciiScene, palette: AsciiPalette, into sink: inout Sink, size: CGSize,
                                      time: Double, cell: CGFloat, veil: Double, lane: CGFloat?) {
        let w = size.width, h = size.height
        guard w.isFinite, h.isFinite, cell.isFinite, cell >= 1, time.isFinite, w > 0, h > 0,
              w / cell < 2000, h / cell < 2000 else { return }
        let cols = Int((w / cell).rounded(.up)), rows = Int((h / cell).rounded(.up))
        guard cols > 0, rows > 0 else { return }

        func put(_ px: CGFloat, _ py: CGFloat, _ c: AsciiCell) {
            guard c.a >= 0.02 else { return }
            var value = c
            value.a = min(1, c.a)
            sink.cell(x: px, y: py, value: value)
        }

        if let cellAt = scene.cell {
            for y in 0..<rows {
                for x in 0..<cols {
                    if let c = cellAt(x, y, cols, rows, time, palette) { put(CGFloat(x) * cell, CGFloat(y) * cell, c) }
                }
            }
        }

        for s in scene.sprites?(cols, rows, time, palette) ?? [] {
            let gx0 = s.x.rounded(), gy0 = s.y.rounded()
            if gx0 > Double(cols + 2) || gy0 > Double(rows + 2)
                || gx0 + Double(s.art.width) < -2 || gy0 + Double(s.art.height) < -2 { continue }
            if let g = s.glow {
                sink.glow(center: CGPoint(x: (gx0 + Double(s.art.width) / 2) * Double(cell),
                                          y: (gy0 + Double(s.art.height) / 2) * Double(cell)),
                          radius: g.r * cell, color: g.color, alpha: g.a)
            }
            for (gy, row) in s.art.rows.enumerated() {
                for (gx, key) in row.enumerated() {
                    guard let value = s.pal[key] else { continue }
                    put(CGFloat(gx0 + Double(gx)) * cell, CGFloat(gy0 + Double(gy)) * cell,
                        s.a == 1 ? value : value.faded(s.a))
                }
            }
        }

        if let lane, veil > 0 {
            let width = min(lane, w)
            let l = (w - width) / 2 - cell * 2, r = (w + width) / 2 + cell * 2
            sink.veil(left: l, right: r, height: h, color: palette.bg, edge: min(0.45, cell / (r - l)), alpha: veil)
        }
    }
}
