import SwiftUI
import AppKit

// MARK: - Colours from album art

enum Palette {
    /// The few most vivid colours of an image, brightened so they glow nicely on black.
    static func extract(_ image: NSImage, count: Int = 3) -> [Color] {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [] }
        let side = 24
        var px = [UInt8](repeating: 0, count: side * side * 4)
        let drawn: Bool = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return [] }

        // Weighted hue buckets: vivid, bright pixels count most.
        var r = [Double](repeating: 0, count: 12), g = r, b = r, w = r
        for i in stride(from: 0, to: px.count, by: 4) {
            let pr = Double(px[i]) / 255, pg = Double(px[i + 1]) / 255, pb = Double(px[i + 2]) / 255
            let mx = max(pr, pg, pb), mn = min(pr, pg, pb)
            let d = mx - mn
            let sat = mx == 0 ? 0 : d / mx
            guard sat > 0.2, mx > 0.18 else { continue }
            var hue: Double
            if mx == pr { hue = ((pg - pb) / d).truncatingRemainder(dividingBy: 6) }
            else if mx == pg { hue = (pb - pr) / d + 2 }
            else { hue = (pr - pg) / d + 4 }
            hue /= 6
            if hue < 0 { hue += 1 }
            let k = min(Int(hue * 12), 11)
            let weight = sat * mx
            r[k] += pr * weight; g[k] += pg * weight; b[k] += pb * weight; w[k] += weight
        }
        let ranked = (0..<12).filter { w[$0] > 0.4 }.sorted { w[$0] > w[$1] }.prefix(count)
        return ranked.map { k in
            let c = NSColor(srgbRed: r[k] / w[k], green: g[k] / w[k], blue: b[k] / w[k], alpha: 1)
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
            c.getHue(&h, saturation: &s, brightness: &v, alpha: &a)
            return Color(hue: Double(h), saturation: Double(max(s, 0.5)), brightness: Double(max(v, 0.85)))
        }
    }
}

extension AppSettings {
    /// Ambient colours when there is nothing richer (like album art) to borrow from.
    var ambientPalette: [Color] { [accent, Color(hex: "#FF3D9A"), Color(hex: "#6B5BFF")] }
}

// MARK: - Core Animation plumbing

/// A view that only hosts layers. Its animations run in the window server, so they cost the app no CPU time
/// even when they never stop.
class LayerHost: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        let root = CALayer()
        root.isGeometryFlipped = true
        root.masksToBounds = false
        layer = root
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    /// Purely decorative: clicks, hovers and drops go straight through.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        Self.still { arrange() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { needsLayout = true; restart() }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let scale = window?.backingScaleFactor ?? 2
        func set(_ l: CALayer) { l.contentsScale = scale; l.sublayers?.forEach(set); if let m = l.mask { set(m) } }
        if let layer { set(layer) }
    }

    /// Position the layers for the current bounds.
    func arrange() {}
    /// (Re)start endless animations; the system drops them when a view leaves the window.
    func restart() {}

    static func still(_ work: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        work()
        CATransaction.commit()
    }

    static func animated(_ seconds: Double, _ work: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(false)
        CATransaction.setAnimationDuration(seconds)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        work()
        CATransaction.commit()
    }
}

extension Color {
    var cg: CGColor { (NSColor(self).usingColorSpace(.sRGB) ?? .white).cgColor }
    func cg(_ alpha: Double) -> CGColor { (NSColor(self).usingColorSpace(.sRGB) ?? .white).withAlphaComponent(alpha).cgColor }
}

// MARK: - Ambient aurora

/// Slowly drifting coloured light that rises from the bottom of the island.
struct AuroraBackground: NSViewRepresentable {
    var colors: [Color]
    var intensity: Double = 1

    func makeNSView(context: Context) -> AuroraNSView { AuroraNSView(frame: .zero) }
    func updateNSView(_ v: AuroraNSView, context: Context) { v.apply(colors, intensity) }
}

final class AuroraNSView: LayerHost {
    private struct Blob { var x, y, w, h, dx, dy: CGFloat; var seconds: Double; var color: Int; var strength: Double }

    /// Places and sizes are fractions of the island.
    private static let plan: [Blob] = [
        Blob(x: 0.08, y: 1.05, w: 0.74, h: 2.1, dx: 0.12, dy: -0.10, seconds: 9, color: 0, strength: 0.62),
        Blob(x: 0.50, y: 1.14, w: 0.80, h: 1.9, dx: -0.16, dy: -0.10, seconds: 11, color: 1, strength: 0.56),
        Blob(x: 0.94, y: 1.05, w: 0.74, h: 2.1, dx: -0.12, dy: -0.12, seconds: 8, color: 2, strength: 0.62),
        Blob(x: 0.28, y: 0.72, w: 0.46, h: 1.3, dx: 0.20, dy: 0.16, seconds: 14, color: 2, strength: 0.24),
        Blob(x: 0.74, y: 0.70, w: 0.46, h: 1.3, dx: -0.22, dy: 0.14, seconds: 13, color: 0, strength: 0.24),
    ]

    private let blobs: [CAGradientLayer] = plan.map { _ in
        let g = CAGradientLayer()
        g.type = .radial
        g.startPoint = CGPoint(x: 0.5, y: 0.5)
        g.endPoint = CGPoint(x: 1, y: 1)
        g.locations = [0, 0.4, 0.72, 1]
        return g
    }
    private var colors: [Color] = []
    private var intensity = 0.0

    override init(frame: NSRect) {
        super.init(frame: frame)
        blobs.forEach { layer?.addSublayer($0) }
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ c: [Color], _ k: Double) {
        guard c != colors || k != intensity, !c.isEmpty else { return }
        let first = colors.isEmpty
        colors = c
        intensity = k
        Self.animated(first ? 0 : 1.2) {
            for (g, b) in zip(blobs, Self.plan) {
                let col = c[b.color % c.count], a = min(b.strength * k, 0.95)
                g.colors = [col.cg(a), col.cg(a * 0.62), col.cg(a * 0.16), col.cg(0)]
            }
        }
    }

    override func arrange() {
        let w = bounds.width, h = bounds.height
        guard w > 0, h > 0 else { return }
        for (g, b) in zip(blobs, Self.plan) {
            g.bounds = CGRect(x: 0, y: 0, width: w * b.w, height: h * b.h)
            g.position = CGPoint(x: w * b.x, y: h * b.y)
        }
        restart()
    }

    override func restart() {
        let w = bounds.width, h = bounds.height
        guard w > 0, h > 0 else { return }
        for (g, b) in zip(blobs, Self.plan) {
            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = CGPoint(x: w * (b.x - b.dx / 2), y: h * (b.y - b.dy / 2))
            move.toValue = CGPoint(x: w * (b.x + b.dx / 2), y: h * (b.y + b.dy / 2))
            let swell = CABasicAnimation(keyPath: "transform.scale")
            swell.fromValue = 0.9
            swell.toValue = 1.16
            for (key, a, t) in [("move", move, b.seconds), ("swell", swell, b.seconds * 0.7)] {
                a.duration = t
                a.autoreverses = true
                a.repeatCount = .infinity
                a.isRemovedOnCompletion = false
                a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                g.add(a, forKey: key)
            }
        }
    }
}

// MARK: - Edge light

/// A band of coloured light that runs around a shape's edge (opening sweep, drops, agent requests).
struct BorderGlow<S: Shape>: View {
    var shape: S
    var colors: [Color]
    var width: CGFloat = 2
    var speed: Double = 110

    var body: some View {
        SpinningConic(colors: colors, speed: speed)
            .padding(-24)
            .mask {
                // Stacked strokes fall off like a blur, without the cost of one.
                ZStack {
                    ForEach(Array([(11.0, 0.05), (8.0, 0.08), (5.5, 0.13), (3.4, 0.24), (1.0, 1.0)].enumerated()), id: \.offset) { _, v in
                        shape.stroke(Color.white.opacity(v.1), style: StrokeStyle(lineWidth: width * v.0, lineJoin: .round))
                    }
                }
            }
            .allowsHitTesting(false)
    }
}

/// A slowly turning colour wheel.
struct SpinningConic: NSViewRepresentable {
    var colors: [Color]
    var speed: Double

    func makeNSView(context: Context) -> ConicNSView { ConicNSView(frame: .zero) }
    func updateNSView(_ v: ConicNSView, context: Context) { v.apply(colors, speed) }
}

final class ConicNSView: LayerHost {
    private let wheel = CAGradientLayer()
    private var colors: [Color] = []
    private var speed = 0.0

    override init(frame: NSRect) {
        super.init(frame: frame)
        wheel.type = .conic
        wheel.startPoint = CGPoint(x: 0.5, y: 0.5)
        wheel.endPoint = CGPoint(x: 0.5, y: 0)
        layer?.addSublayer(wheel)
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ c: [Color], _ v: Double) {
        if c != colors {
            colors = c
            Self.animated(0.5) { wheel.colors = (c + [c.first ?? .white]).map(\.cg) }
        }
        if v != speed { speed = v; restart() }
    }

    override func arrange() {
        let d = hypot(bounds.width, bounds.height)
        wheel.bounds = CGRect(x: 0, y: 0, width: d, height: d)
        wheel.position = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    override func restart() {
        guard speed > 0 else { return }
        let now = (wheel.presentation()?.value(forKeyPath: "transform.rotation.z") as? Double) ?? 0
        let a = CABasicAnimation(keyPath: "transform.rotation.z")
        a.fromValue = now
        a.toValue = now + 2 * Double.pi
        a.duration = 360 / speed
        a.repeatCount = .infinity
        a.isRemovedOnCompletion = false
        wheel.add(a, forKey: "spin")
    }
}

// MARK: - Cards

/// Frosted card with a glassy rim, an optional colour wash and a spotlight that follows the pointer.
struct GlowCard<Content: View>: View {
    var tint: Color? = nil
    /// Full-strength gradient behind the content (weather skies).
    var fill: [Color] = []
    var padding: CGFloat = 14
    var radius: CGFloat = 22
    var onTap: (() -> Void)? = nil
    @ViewBuilder var content: Content
    @Local private var hover: CGPoint? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background { background(shape) }
            .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(hover == nil ? 0.16 : 0.3), Color.white.opacity(0.03)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .clipShape(shape)
            .contentShape(shape)
            .scaleEffect(hover == nil ? 1 : 1.012)
            .animation(.spring(response: 0.32, dampingFraction: 0.7), value: hover == nil)
            .onContinuousHover { phase in
                switch phase {
                case .active(let p): hover = p
                case .ended: hover = nil
                }
            }
            .tappable(onTap)
    }

    private func background(_ shape: RoundedRectangle) -> some View {
        GeometryReader { g in
            ZStack {
                shape.fill(LinearGradient(colors: [Color.white.opacity(0.09), Color.white.opacity(0.035)],
                                          startPoint: .top, endPoint: .bottom))
                if !fill.isEmpty {
                    shape.fill(LinearGradient(colors: fill, startPoint: .topLeading, endPoint: .bottomTrailing)).opacity(0.82)
                }
                if let tint {
                    shape.fill(LinearGradient(colors: [tint.opacity(0.34), tint.opacity(0.06)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                }
                if let p = hover {
                    let center = UnitPoint(x: p.x / max(g.size.width, 1), y: p.y / max(g.size.height, 1))
                    shape.fill(RadialGradient(colors: [Color.white.opacity(0.15), Color.white.opacity(0)],
                                              center: center, startRadius: 0, endRadius: 150))
                }
            }
        }
    }
}

extension View {
    @ViewBuilder func tappable(_ action: (() -> Void)?) -> some View {
        if let action { self.onTapGesture(perform: action) } else { self }
    }
}

// MARK: - App-icon tiles

/// A small glossy app icon: gradient squircle with a white glyph.
struct AppIconTile: View {
    var icon: String
    var colors: [Color]
    var size: CGFloat = 26

    init(_ module: Module, size: CGFloat = 26) {
        icon = module.icon
        colors = module.tint
        self.size = size
    }

    init(icon: String, colors: [Color], size: CGFloat = 26) {
        self.icon = icon
        self.colors = colors
        self.size = size
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            shape.fill(LinearGradient(colors: [Color.white.opacity(0.3), Color.white.opacity(0)], startPoint: .top, endPoint: .center))
            shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.5), Color.white.opacity(0.06)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
            Image(systemName: icon).font(.system(size: size * 0.46, weight: .bold)).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.3), radius: 1, y: 0.6)
        }
        .frame(width: size, height: size)
        .shadow(color: (colors.last ?? .black).opacity(0.45), radius: size * 0.18, y: size * 0.08)
    }
}

// MARK: - Rings

/// A ring with a gradient that runs along it. Changes glide in the window server.
struct ProgressRing: NSViewRepresentable {
    var progress: Double
    var colors: [Color]
    var lineWidth: CGFloat = 8
    var track: Color = Color.white.opacity(0.1)

    func makeNSView(context: Context) -> RingNSView { RingNSView(frame: .zero) }
    func updateNSView(_ v: RingNSView, context: Context) { v.apply(min(max(progress, 0), 1), colors, lineWidth, track) }
}

final class RingNSView: LayerHost {
    private let track = CAShapeLayer(), arc = CAShapeLayer(), cap = CAShapeLayer()
    private let halos = [CAShapeLayer(), CAShapeLayer()]
    private let paint = CAGradientLayer()
    private var progress = -1.0
    private var colors: [Color] = []
    private var width: CGFloat = 0
    private var trackColor: Color = .clear

    override init(frame: NSRect) {
        super.init(frame: frame)
        for l in halos + [track, arc] { l.fillColor = nil }
        halos.forEach { $0.lineCap = .round; layer?.addSublayer($0) }
        layer?.addSublayer(track)
        paint.type = .conic
        paint.startPoint = CGPoint(x: 0.5, y: 0.5)
        paint.endPoint = CGPoint(x: 0.5, y: 0)
        arc.lineCap = .round
        arc.strokeColor = .white
        paint.mask = arc
        layer?.addSublayer(paint)
        layer?.addSublayer(cap)
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ p: Double, _ c: [Color], _ w: CGFloat, _ t: Color) {
        let first = progress < 0
        if w != width || t != trackColor {
            width = w
            trackColor = t
            Self.still { track.strokeColor = t.cg; arrange() }
        }
        guard p != progress || c != colors, !c.isEmpty else { return }
        progress = p
        colors = c
        Self.animated(first ? 0 : 0.7) {
            // The gradient ends where the ring does, then holds its last colour.
            let q = max(p, 0.001)
            paint.colors = c.map(\.cg) + [c.last!.cg]
            paint.locations = (c.indices.map { NSNumber(value: c.count > 1 ? Double($0) / Double(c.count - 1) * q : 0) }) + [1]
            arc.strokeEnd = q
            cap.fillColor = c[0].cg
            cap.opacity = p > 0.002 && p < 0.97 ? 1 : 0
            for (h, a) in zip(halos, [0.13, 0.2]) { h.strokeColor = c.last!.cg(a); h.strokeEnd = q }
            arc.opacity = p > 0.002 ? 1 : 0
            halos.forEach { $0.opacity = p > 0.002 ? 1 : 0 }
        }
    }

    override func arrange() {
        let side = min(bounds.width, bounds.height)
        guard side > width, width > 0 else { return }
        let center = CGPoint(x: bounds.midX, y: bounds.midY), r = (side - width) / 2
        let circle = CGMutablePath()
        circle.addArc(center: center, radius: r, startAngle: -.pi / 2, endAngle: 3 * .pi / 2, clockwise: false)
        for l in halos + [track, arc] { l.frame = bounds; l.path = circle; l.lineWidth = width }
        halos[0].lineWidth = width * 2.1
        halos[1].lineWidth = width * 1.5
        paint.frame = bounds
        cap.frame = bounds
        cap.path = CGPath(ellipseIn: CGRect(x: center.x - width / 2, y: center.y - r - width / 2, width: width, height: width), transform: nil)
    }
}

/// Concentric rings, one per value (CPU, memory, battery…).
struct ActivityRings: View {
    var values: [Double]
    var gradients: [[Color]]
    var size: CGFloat
    var lineWidth: CGFloat = 9
    var gap: CGFloat = 2.5

    var body: some View {
        ZStack {
            ForEach(values.indices, id: \.self) { i in
                let d = size - CGFloat(i) * 2 * (lineWidth + gap)
                let colors = gradients[i % gradients.count]
                ProgressRing(progress: values[i], colors: colors, lineWidth: lineWidth,
                             track: (colors.last ?? .white).opacity(0.16))
                    .frame(width: d, height: d)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Vinyl

/// A record that spins while music plays; it slides out from behind the album art.
struct VinylView: View {
    var size: CGFloat
    var spinning: Bool
    var label: [Color]
    var speed: Double = 50

    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Color(white: 0.2), Color(white: 0.07), Color(white: 0.02)],
                                         center: .center, startRadius: size * 0.1, endRadius: size * 0.5))
            ForEach(0..<7, id: \.self) { i in
                let d = size * (0.42 + CGFloat(i) * 0.08)
                Circle().stroke(Color.white.opacity(0.06), lineWidth: 0.6).frame(width: d, height: d)
            }
            // Light catching the grooves: two soft wedges that stay still while the record turns.
            Circle().fill(AngularGradient(colors: [.clear, .white.opacity(0.16), .clear, .clear, .white.opacity(0.11), .clear, .clear],
                                          center: .center))
            SpinningLabel(colors: label, spinning: spinning, speed: speed).frame(width: size * 0.38, height: size * 0.38)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.5), radius: 6, y: 3)
    }
}

/// The record's centre label, the only part that has to move.
struct SpinningLabel: NSViewRepresentable {
    var colors: [Color]
    var spinning: Bool
    var speed: Double

    func makeNSView(context: Context) -> LabelNSView { LabelNSView(frame: .zero) }
    func updateNSView(_ v: LabelNSView, context: Context) { v.apply(colors, spinning, speed) }
}

final class LabelNSView: LayerHost {
    private let disc = CALayer(), paint = CAGradientLayer(), hole = CALayer()
    private let marks = [CALayer(), CALayer()]
    private var colors: [Color] = []
    private var spinning = false
    private var speed = 0.0

    override init(frame: NSRect) {
        super.init(frame: frame)
        disc.masksToBounds = true
        paint.startPoint = .zero
        paint.endPoint = CGPoint(x: 1, y: 1)
        disc.addSublayer(paint)
        for m in marks { m.backgroundColor = NSColor.white.withAlphaComponent(0.6).cgColor; disc.addSublayer(m) }
        hole.backgroundColor = .black
        layer?.addSublayer(disc)
        layer?.addSublayer(hole)
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ c: [Color], _ on: Bool, _ v: Double) {
        if c != colors, !c.isEmpty {
            colors = c
            Self.animated(0.6) { paint.colors = (c.count > 1 ? c : c + c).map(\.cg) }
        }
        guard on != spinning || v != speed else { return }
        spinning = on
        speed = v
        restart()
    }

    override func arrange() {
        let d = min(bounds.width, bounds.height)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        disc.bounds = CGRect(x: 0, y: 0, width: d, height: d)
        disc.position = center
        disc.cornerRadius = d / 2
        paint.frame = disc.bounds
        for (i, m) in marks.enumerated() {
            m.bounds = CGRect(x: 0, y: 0, width: d * 0.09, height: d * 0.24)
            m.cornerRadius = d * 0.045
            m.position = CGPoint(x: d / 2, y: i == 0 ? d * 0.2 : d * 0.8)
            m.opacity = i == 0 ? 1 : 0.35
        }
        hole.bounds = CGRect(x: 0, y: 0, width: d * 0.13, height: d * 0.13)
        hole.cornerRadius = d * 0.065
        hole.position = center
    }

    override func restart() {
        let key = "transform.rotation.z"
        let now = (disc.presentation()?.value(forKeyPath: key) as? Double) ?? 0
        disc.removeAnimation(forKey: "spin")
        // Stops where it is instead of snapping back.
        Self.still { disc.setValue(now, forKeyPath: key) }
        guard spinning, speed > 0 else { return }
        let a = CABasicAnimation(keyPath: key)
        a.fromValue = now
        a.toValue = now + 2 * Double.pi
        a.duration = 360 / speed
        a.repeatCount = .infinity
        a.isRemovedOnCompletion = false
        disc.add(a, forKey: "spin")
    }
}

// MARK: - Music bars

/// Little equaliser. Uses the album art's colours when it has them.
struct MusicBars: NSViewRepresentable {
    var playing: Bool
    var colors: [Color]
    var count = 5
    var height: CGFloat = 15

    init(playing: Bool, color: Color) { self.playing = playing; colors = [color] }
    init(playing: Bool, colors: [Color], count: Int = 5, height: CGFloat = 15) {
        self.playing = playing; self.colors = colors; self.count = count; self.height = height
    }

    func makeNSView(context: Context) -> BarsNSView { BarsNSView(count: count) }
    func updateNSView(_ v: BarsNSView, context: Context) { v.apply(playing, colors) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: BarsNSView, context: Context) -> CGSize? {
        CGSize(width: CGFloat(count) * 4.8 - 2, height: height)
    }
}

final class BarsNSView: LayerHost {
    private let bars: [CALayer]
    private var playing = false
    private var colors: [Color] = []

    init(count: Int) {
        bars = (0..<count).map { _ in CALayer() }
        super.init(frame: .zero)
        bars.forEach { $0.cornerRadius = 1.4; layer?.addSublayer($0) }
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ on: Bool, _ c: [Color]) {
        if c != colors, !c.isEmpty {
            colors = c
            Self.animated(0.6) { for (i, b) in bars.enumerated() { b.backgroundColor = c[i % c.count].cg } }
        }
        if on != playing { playing = on; restart() }
    }

    override func arrange() {
        for (i, b) in bars.enumerated() {
            b.bounds = CGRect(x: 0, y: 0, width: 2.8, height: 3)
            b.position = CGPoint(x: CGFloat(i) * 4.8 + 1.4, y: bounds.midY)
        }
        restart()
    }

    override func restart() {
        let full = max(bounds.height, 4)
        for (i, b) in bars.enumerated() {
            b.removeAnimation(forKey: "dance")
            guard playing else { continue }
            // Each bar loops through its own pattern at its own pace, so they never fall into step.
            let steps = [0.35, 0.95, 0.5, 0.8, 0.25, 1.0, 0.45, 0.7]
            let a = CAKeyframeAnimation(keyPath: "bounds.size.height")
            a.values = (0..<steps.count).map { max(3, full * steps[($0 + i * 3) % steps.count]) }
            a.calculationMode = .cubic
            a.duration = 1.9 + Double(i) * 0.23
            a.autoreverses = true
            a.repeatCount = .infinity
            a.isRemovedOnCompletion = false
            b.add(a, forKey: "dance")
        }
    }
}

// MARK: - Dashed border

/// Dashed edge that starts marching when something hovers over the card.
struct MarchingBorder: NSViewRepresentable {
    var radius: CGFloat
    var active: Bool

    func makeNSView(context: Context) -> DashNSView { DashNSView(frame: .zero) }
    func updateNSView(_ v: DashNSView, context: Context) { v.apply(radius, active) }
}

final class DashNSView: LayerHost {
    private let line = CAShapeLayer()
    private var radius: CGFloat = 0
    private var active = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        line.fillColor = nil
        line.lineDashPattern = [7, 7]
        line.lineCap = .round
        line.lineWidth = 1.4
        line.strokeColor = NSColor.white.withAlphaComponent(0.3).cgColor
        layer?.addSublayer(line)
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ r: CGFloat, _ on: Bool) {
        if r != radius { radius = r; needsLayout = true }
        guard on != active else { return }
        active = on
        Self.animated(0.2) {
            line.lineWidth = on ? 2 : 1.4
            line.strokeColor = NSColor.white.withAlphaComponent(on ? 1 : 0.3).cgColor
        }
        restart()
    }

    override func arrange() {
        line.frame = bounds
        line.path = RoundedRectangle(cornerRadius: radius - 1, style: .continuous).path(in: bounds.insetBy(dx: 1, dy: 1)).cgPath
    }

    override func restart() {
        line.removeAnimation(forKey: "march")
        guard active else { return }
        let a = CABasicAnimation(keyPath: "lineDashPhase")
        a.fromValue = 0
        a.toValue = -14
        a.duration = 0.5
        a.repeatCount = .infinity
        a.isRemovedOnCompletion = false
        line.add(a, forKey: "march")
    }
}

// MARK: - Transitions

struct SlideBlur: ViewModifier {
    var x: CGFloat
    var blur: CGFloat
    var opacity: Double

    func body(content: Content) -> some View {
        content.offset(x: x).blur(radius: blur).opacity(opacity)
    }
}

extension AnyTransition {
    /// New tab slides in from the side it came from, sharpening as it lands.
    static func slideBlur(_ edge: Edge) -> AnyTransition {
        let dx: CGFloat = edge == .trailing ? 36 : -36
        return .asymmetric(
            insertion: .modifier(active: SlideBlur(x: dx, blur: 10, opacity: 0), identity: SlideBlur(x: 0, blur: 0, opacity: 1)),
            removal: .modifier(active: SlideBlur(x: -dx * 0.5, blur: 8, opacity: 0), identity: SlideBlur(x: 0, blur: 0, opacity: 1)))
    }
}
