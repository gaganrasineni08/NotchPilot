import SwiftUI
import AppKit
import CoreImage

// The island is one sheet of Liquid Glass. This file paints the light inside it: every tab has its own colours,
// always thin enough for the wallpaper to shine through.

struct Backdrop: View {
    var palette: [Color]
    @ObservedObject var c = NotchController.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        ZStack {
            if c.dropMode {
                light(palette, 1)
            } else {
                Group {
                    switch c.selected {
                    case .home: light(palette, 0.6)
                    case .music: ListeningRoom(palette: palette)
                    case .weather: SkyScene()
                    case .camera: CameraScene()
                    case .stats: PowerScene()
                    case .agents: AgentLight()
                    default: light(Self.colours(c.selected), 0.6)
                    }
                }
                .id(c.selected)
                .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
    }

    static func colours(_ m: Module) -> [Color] {
        let hex: [String]
        switch m {
        case .calendar: hex = ["#FF8A5C", "#FFC24D", "#FF5E7A"]
        case .tray: hex = ["#1FD6B4", "#2FA8FF", "#27E0D0"]
        case .converter: hex = ["#FF8A1F", "#FF5E7A", "#A35CFF"]
        case .text: hex = ["#FFB84D", "#FF8A5C", "#E86BFF"]
        case .clipboard: hex = ["#4C6BFF", "#7B5CFF", "#2BB8FF"]
        case .pomodoro: hex = ["#FF9F3D", "#3FA9FF", "#4DEBC6"]
        case .todos: hex = ["#6BE08A", "#FFD24D", "#FF7AB8"]
        default: hex = ["#FF4DA0", "#7B5CFF", "#2BD4FF"]
        }
        return hex.map { Color(hex: $0) }
    }

    @ViewBuilder private func light(_ colours: [Color], _ strength: Double) -> some View {
        if s.ambientGlow { AuroraBackground(colors: colours, intensity: strength) }
    }
}

// MARK: - Textures, drawn once

enum Texture {
    static func bitmap(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) -> NSImage {
        let ctx = CGContext(data: nil, width: w * 2, height: h * 2, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: 2, y: 2)
        draw(ctx)
        return NSImage(cgImage: ctx.makeImage()!, size: NSSize(width: w, height: h))
    }

    /// Fine grain, laid over smooth colours so they look like a material instead of a gradient.
    static let grain: NSImage = bitmap(96, 96) { ctx in
        var seed: UInt64 = 0x9E3779B97F4A7C15
        for y in 0..<192 {
            for x in 0..<192 {
                seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
                let v = CGFloat(seed % 1000) / 1000
                ctx.setFillColor(CGColor(gray: v > 0.5 ? 1 : 0, alpha: abs(v - 0.5) * 0.16))
                ctx.fill(CGRect(x: CGFloat(x) / 2, y: CGFloat(y) / 2, width: 0.5, height: 0.5))
            }
        }
    }
}

struct Grain: View {
    var opacity = 1.0
    var body: some View { Image(nsImage: Texture.grain).resizable(resizingMode: .tile).opacity(opacity).blendMode(.overlay) }
}

// MARK: - System: a glow that follows the load

struct PowerScene: View {
    @ObservedObject var st = StatsStore.shared
    var body: some View { Embers(load: st.cpu) }
}

/// The glow from below: brighter the harder the Mac works, and red at the limit.
struct Embers: NSViewRepresentable {
    var load: Double
    func makeNSView(context: Context) -> EmbersNSView { EmbersNSView(frame: .zero) }
    func updateNSView(_ v: EmbersNSView, context: Context) { v.apply(load) }
}

final class EmbersNSView: LayerHost {
    private let glow = CAGradientLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        glow.type = .radial
        glow.colors = [Power.volt.cg(0.5), Power.volt.cg(0)]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.opacity = 0.4
        layer?.addSublayer(glow)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func arrange() {
        glow.bounds = CGRect(x: 0, y: 0, width: 840, height: 840)
        glow.endPoint = CGPoint(x: 1, y: 1)
        glow.position = CGPoint(x: bounds.midX, y: bounds.height * 1.1)
        layer?.masksToBounds = true
    }

    func apply(_ load: Double) {
        let c = load > 0.8 ? Power.red : Power.volt
        CATransaction.begin()
        CATransaction.setAnimationDuration(1)
        glow.colors = [c.cg(0.5), c.cg(0)]
        glow.opacity = Float(0.35 + 0.65 * load)
        CATransaction.commit()
    }
}

// MARK: - Music: the cover itself, out of focus and slowly drifting

struct ListeningRoom: View {
    var palette: [Color]
    @ObservedObject var m = MusicStore.shared

    var body: some View {
        ZStack {
            if let img = m.haze ?? Haze.lamplight { DriftingImage(image: img).opacity(0.42).transition(.opacity) }
            LinearGradient(colors: [.black.opacity(0.22), .black.opacity(0.06), .black.opacity(0.24)], startPoint: .top, endPoint: .bottom)
            Spectrum(playing: m.isPlaying && m.track != nil, colors: palette).frame(maxHeight: .infinity, alignment: .bottom).padding(.top, 96)
            Grain(opacity: 0.5)
        }
        .animation(.easeInOut(duration: 1.2), value: m.haze)
    }
}

enum Haze {
    private static let ci = CIContext()

    /// The room before anything plays: a warm lamp, a red wall and a violet corner.
    static let lamplight: CGImage? = {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: 96, height: 96, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.setFillColor(Color(hex: "#6B1D3F").cg); ctx.fill(CGRect(x: 0, y: 0, width: 96, height: 96))
        for (x, y, r, hex) in [(14.0, 74.0, 60.0, "#FF9A3D"), (82.0, 20.0, 56.0, "#6A3BFF"), (62.0, 84.0, 44.0, "#E8315F"), (30.0, 14.0, 40.0, "#B02A6B")] {
            let c = Color(hex: hex), at = CGPoint(x: x, y: y)
            ctx.drawRadialGradient(CGGradient(colorsSpace: space, colors: [c.cg(0.95), c.cg(0)] as CFArray, locations: [0, 1])!, startCenter: at, startRadius: 0, endCenter: at, endRadius: r, options: [])
        }
        return ctx.makeImage()
    }()

    /// The picture reduced to its light: small, strongly blurred and a little more colourful.
    static func make(_ image: NSImage) -> CGImage? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let side = 120.0, scale = side / Double(max(cg.width, cg.height, 1))
        let small = CIImage(cgImage: cg).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let out = small.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 9])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.35, kCIInputBrightnessKey: 0.02])
            .cropped(to: small.extent)
        return ci.createCGImage(out, from: small.extent)
    }
}

/// A picture that wanders and turns so slowly you only notice it after a while.
struct DriftingImage: NSViewRepresentable {
    var image: CGImage

    func makeNSView(context: Context) -> DriftNSView { DriftNSView(frame: .zero) }
    func updateNSView(_ v: DriftNSView, context: Context) { v.show(image) }
}

final class DriftNSView: LayerHost {
    private let layers = [CALayer(), CALayer()]
    private var front = 0

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer?.masksToBounds = true
        for l in layers { l.contentsGravity = .resizeAspectFill; l.opacity = 0; layer?.addSublayer(l) }
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ image: CGImage) {
        guard layers[front].contents as! CGImage? !== image else { return }
        let first = layers[front].contents == nil
        front = 1 - front
        Self.still { layers[front].contents = image }
        Self.animated(first ? 0 : 1.4) {
            layers[front].opacity = 1
            layers[1 - front].opacity = 0
        }
    }

    override func arrange() {
        let side = max(bounds.width, bounds.height) * 1.25
        for l in layers {
            l.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            l.position = CGPoint(x: bounds.midX, y: bounds.midY)
        }
        restart()
    }

    override func restart() {
        for l in layers {
            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            turn.fromValue = 0
            turn.toValue = 2 * Double.pi
            turn.duration = 90
            let move = CAKeyframeAnimation(keyPath: "position")
            let c = CGPoint(x: bounds.midX, y: bounds.midY)
            move.values = [c, CGPoint(x: c.x + 90, y: c.y - 60), CGPoint(x: c.x - 70, y: c.y + 50), c]
            move.calculationMode = .cubic
            move.duration = 47
            for (k, a) in [("turn", turn as CAAnimation), ("move", move)] {
                a.repeatCount = .infinity
                a.isRemovedOnCompletion = false
                l.add(a, forKey: k)
            }
        }
    }
}

/// Bars of light that rise along the bottom edge while music plays.
struct Spectrum: NSViewRepresentable {
    var playing: Bool
    var colors: [Color]
    var strength = 0.55

    func makeNSView(context: Context) -> SpectrumNSView { SpectrumNSView(frame: .zero) }
    func updateNSView(_ v: SpectrumNSView, context: Context) { v.apply(playing, colors, strength) }
}

final class SpectrumNSView: LayerHost {
    private let paint = CAGradientLayer(), fade = CAGradientLayer(), holder = CALayer()
    private var bars: [CALayer] = []
    private var playing = false, colors: [Color] = [], strength = 0.0

    override init(frame: NSRect) {
        super.init(frame: frame)
        paint.startPoint = CGPoint(x: 0, y: 0.5)
        paint.endPoint = CGPoint(x: 1, y: 0.5)
        fade.colors = [CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 1)]
        paint.mask = holder
        layer?.addSublayer(paint)
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ on: Bool, _ c: [Color], _ k: Double) {
        if c != colors || k != strength, !c.isEmpty {
            colors = c
            strength = k
            Self.animated(0.8) { paint.colors = (c + [c[0]]).map(\.cg); paint.opacity = Float(k) }
        }
        if on != playing { playing = on; restart() }
    }

    override func arrange() {
        paint.frame = bounds
        holder.frame = bounds
        let step: CGFloat = 12, n = Int(bounds.width / step)
        if bars.count != n {
            bars.forEach { $0.removeFromSuperlayer() }
            bars = (0..<n).map { _ in
                let b = CALayer()
                b.backgroundColor = CGColor(gray: 0, alpha: 1)
                b.cornerRadius = 3
                b.anchorPoint = CGPoint(x: 0.5, y: 1)
                holder.addSublayer(b)
                return b
            }
        }
        for (i, b) in bars.enumerated() {
            b.bounds = CGRect(x: 0, y: 0, width: 8, height: 3)
            b.position = CGPoint(x: CGFloat(i) * step + step / 2 + (bounds.width - CGFloat(n) * step) / 2, y: bounds.height + 2)
        }
        restart()
    }

    override func restart() {
        let h = bounds.height, n = Double(max(bars.count, 1))
        for (i, b) in bars.enumerated() {
            let was = b.presentation()?.bounds.height ?? 3
            b.removeAnimation(forKey: "dance")
            guard playing else {
                let fall = CABasicAnimation(keyPath: "bounds.size.height")
                fall.fromValue = was
                fall.duration = 0.5
                b.add(fall, forKey: "dance")
                continue
            }
            var x = UInt64(i + 1) &* 0x9E3779B97F4A7C15 | 1
            // Low notes on the left reach higher than the treble on the right.
            let k = Double(i) / n, reach = 0.95 - 0.5 * k + 0.12 * sin(k * 21)
            var v: [Double] = []
            for _ in 0..<9 {
                x ^= x << 13; x ^= x >> 7; x ^= x << 17
                v.append(max(Double(h) * reach * (0.12 + 0.85 * pow(Double(x % 1000) / 1000, 1.7)), 3))
            }
            let a = CAKeyframeAnimation(keyPath: "bounds.size.height")
            a.values = v + [v[0]]
            a.calculationMode = .cubic
            a.duration = 3.1 + Double(i % 7) * 0.21
            a.repeatCount = .infinity
            a.isRemovedOnCompletion = false
            b.add(a, forKey: "dance")
        }
    }
}
