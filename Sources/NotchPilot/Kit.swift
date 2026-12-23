import SwiftUI
import AppKit
import QuickLookThumbnailing

// Small pieces shared by every tab, so they all speak the same visual language as Home.

extension View {
    /// Dark glass capsule behind text fields.
    func fieldCapsule(_ height: CGFloat = 36) -> some View {
        padding(.horizontal, 12)
            .frame(height: height)
            .background(Color.black.opacity(0.32), in: Capsule())
            .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.05), .white.opacity(0.2)],
                                                           startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }

    /// Scrolling content melts away at the edges instead of being cut off.
    func fadeEdges(_ axis: Axis = .vertical, _ size: CGFloat = 12) -> some View {
        mask {
            GeometryReader { g in
                let k = min(size / max(axis == .vertical ? g.size.height : g.size.width, 1), 0.5)
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: k),
                                       .init(color: .black, location: 1 - k), .init(color: .clear, location: 1)],
                               startPoint: axis == .vertical ? .top : .leading, endPoint: axis == .vertical ? .bottom : .trailing)
            }
        }
    }
}

// MARK: - Controls

struct Chip: View {
    var title: String
    var icon: String? = nil
    var on = false
    var color: Color = .white
    var height: CGFloat = 27
    var action: () -> Void
    @Local private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon).font(.system(size: 10.5, weight: .bold)).foregroundStyle(color) }
                Text(title).font(.system(size: 11.5, weight: .semibold)).lineLimit(1).fixedSize()
            }
            .padding(.horizontal, 10)
            .frame(height: height)
            .background(on ? color.opacity(0.24) : Color.white.opacity(hover ? 0.17 : 0.09), in: Capsule())
            .overlay(Capsule().strokeBorder(on ? color.opacity(0.5) : Color.white.opacity(0.08), lineWidth: 1))
            .foregroundStyle(on ? color : .white.opacity(0.9))
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.15), value: hover)
    }
}

/// Glowing slider that thickens while you hold it.
struct GlowSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var colors: [Color] = [.white.opacity(0.6), .white]
    var low: String? = nil
    var high: String? = nil
    @Local private var active = false

    var body: some View {
        HStack(spacing: 8) {
            if let low { cap(low) }
            GeometryReader { g in
                let span = range.upperBound - range.lowerBound
                let k = CGFloat((min(max(value, range.lowerBound), range.upperBound) - range.lowerBound) / span)
                let knob: CGFloat = active ? 17 : 14, thick: CGFloat = active ? 9 : 6
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.14)).frame(height: thick)
                    Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .frame(width: max((g.size.width - knob) * k + knob / 2, thick), height: thick)
                        .shadow(color: (colors.last ?? .white).opacity(0.6), radius: 4)
                    Circle().fill(.white).frame(width: knob, height: knob)
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                        .offset(x: (g.size.width - knob) * k)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        active = true
                        let f = min(max(Double((v.location.x - knob / 2) / max(g.size.width - knob, 1)), 0), 1)
                        value = range.lowerBound + f * span
                    }
                    .onEnded { _ in active = false })
            }
            .frame(height: 20)
            if let high { cap(high) }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: active)
    }

    private func cap(_ icon: String) -> some View {
        Image(systemName: icon).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
    }
}

/// Empty state that still looks like something: a fan of tiles that spreads open, a title and a line of help.
struct FanEmpty<Actions: View>: View {
    var tiles: [(icon: String, colors: [Color])]
    var title: String
    var text: String
    var actions: Actions
    @Local private var open = false

    init(tiles: [(icon: String, colors: [Color])], title: String, text: String, @ViewBuilder actions: () -> Actions) {
        self.tiles = tiles
        self.title = title
        self.text = text
        self.actions = actions()
    }

    var body: some View {
        HStack(spacing: 24) {
            ZStack {
                ForEach(tiles.indices, id: \.self) { i in
                    let k = CGFloat(i) - CGFloat(tiles.count - 1) / 2
                    AppIconTile(icon: tiles[i].icon, colors: tiles[i].colors, size: 52)
                        .rotationEffect(.degrees(open ? Double(k) * 12 : 0), anchor: .bottom)
                        .offset(x: open ? k * 36 : 0, y: open ? abs(k) * 6 : 10)
                        .scaleEffect(open ? 1 : 0.7)
                        .zIndex(-Double(abs(k)))
                        .animation(.spring(response: 0.55, dampingFraction: 0.58).delay(0.14 + Double(abs(k)) * 0.05), value: open)
                }
            }
            .frame(width: 60 + 38 * CGFloat(tiles.count - 1))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 16, weight: .bold))
                Text(text).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
                actions.padding(.top, 7)
            }
            .frame(maxWidth: 340, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { open = true }
    }
}

extension FanEmpty where Actions == EmptyView {
    init(tiles: [(icon: String, colors: [Color])], title: String, text: String) {
        self.init(tiles: tiles, title: title, text: text) { EmptyView() }
    }
}

// MARK: - File previews

final class ThumbBox: ObservableObject {
    @Published var image: NSImage?
    private static let cache = NSCache<NSString, NSImage>()

    func load(_ url: URL, _ side: CGFloat) {
        let key = "\(url.path)|\(Int(side))" as NSString
        if let hit = Self.cache.object(forKey: key) { image = hit; return }
        let r = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side), scale: 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: r) { rep, _ in
            guard let img = rep?.nsImage else { return }
            Self.cache.setObject(img, forKey: key)
            DispatchQueue.main.async { self.image = img }
        }
    }
}

/// What the file looks like inside, or its Finder icon when there is no preview.
struct FileThumb: View {
    var url: URL
    var side: CGFloat
    @StateObject private var box = ThumbBox()

    var body: some View {
        Group {
            if let img = box.image {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().aspectRatio(contentMode: .fit)
            }
        }
        .frame(width: side, height: side)
        .onAppear { box.load(url, side) }
    }
}

// MARK: - Charts

/// Points joined by a soft curve.
func smoothPath(_ pts: [CGPoint]) -> Path {
    var p = Path()
    guard let first = pts.first else { return p }
    p.move(to: first)
    guard pts.count > 2 else { pts.dropFirst().forEach { p.addLine(to: $0) }; return p }
    for i in 1..<pts.count {
        let a = pts[i - 1], b = pts[i]
        let mid = (a.x + b.x) / 2
        p.addCurve(to: b, control1: CGPoint(x: mid, y: a.y), control2: CGPoint(x: mid, y: b.y))
    }
    return p
}

/// Glowing line with a gradient under it. Values are 0...1, oldest first.
struct AreaChart: View {
    var values: [Double]
    var colors: [Color]
    var slots = 30

    var body: some View {
        GeometryReader { g in
            let shown = Array(values.suffix(slots))
            let step = g.size.width / CGFloat(max(slots - 1, 1))
            let start = g.size.width - CGFloat(max(shown.count - 1, 0)) * step
            let pts = shown.enumerated().map { i, v in
                CGPoint(x: start + CGFloat(i) * step, y: 3 + (g.size.height - 5) * (1 - CGFloat(min(max(v, 0), 1))))
            }
            let line = smoothPath(pts)
            ZStack {
                if pts.count > 1 {
                    Path { p in
                        p.addPath(line)
                        p.addLine(to: CGPoint(x: pts.last!.x, y: g.size.height))
                        p.addLine(to: CGPoint(x: pts[0].x, y: g.size.height))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [colors[0].opacity(0.42), colors[0].opacity(0)], startPoint: .top, endPoint: .bottom))
                    line.stroke(LinearGradient(colors: [colors[0].opacity(0.4), colors.last ?? colors[0]], startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .shadow(color: (colors.last ?? colors[0]).opacity(0.7), radius: 4)
                    Circle().fill(.white).frame(width: 5, height: 5).shadow(color: colors.last ?? .white, radius: 4).position(pts.last!)
                }
            }
        }
    }
}

// MARK: - Looping effects (Core Animation, so they cost the app nothing)

/// Song progress that glides on its own: one animation to the end of the track instead of a redraw per frame.
struct GlideBar: NSViewRepresentable {
    var position: Double
    var duration: Double
    var playing: Bool
    var colors: [Color]

    func makeNSView(context: Context) -> GlideNSView { GlideNSView(frame: .zero) }
    func updateNSView(_ v: GlideNSView, context: Context) { v.apply(position, duration, playing, colors) }
}

final class GlideNSView: LayerHost {
    private let track = CALayer(), fill = CAGradientLayer()
    private var position = 0.0, duration = 0.0, stamp = CACurrentMediaTime()
    private var playing = false
    private var colors: [Color] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        track.backgroundColor = NSColor.white.withAlphaComponent(0.16).cgColor
        fill.startPoint = CGPoint(x: 0, y: 0.5)
        fill.endPoint = CGPoint(x: 1, y: 0.5)
        fill.anchorPoint = CGPoint(x: 0, y: 0.5)
        fill.shadowOpacity = 0.9
        fill.shadowRadius = 4
        fill.shadowOffset = .zero
        layer?.addSublayer(track)
        layer?.addSublayer(fill)
    }

    required init?(coder: NSCoder) { fatalError() }

    private var here: Double { min(position + (playing ? CACurrentMediaTime() - stamp : 0), duration) }

    func apply(_ p: Double, _ d: Double, _ on: Bool, _ c: [Color]) {
        if c != colors, !c.isEmpty {
            colors = c
            Self.animated(0.6) {
                fill.colors = [c[0], c[1 % c.count], .white].map(\.cg)
                fill.shadowColor = c[0].cg
            }
        }
        // The player reports its position every second; only step in when it really jumped.
        guard d != duration || on != playing || abs(p - here) > 0.8 else { return }
        position = p
        duration = d
        playing = on
        stamp = CACurrentMediaTime()
        restart()
    }

    override func arrange() {
        let r = bounds.height / 2
        track.frame = bounds
        track.cornerRadius = r
        fill.cornerRadius = r
        fill.position = CGPoint(x: 0, y: bounds.midY)
        restart()
    }

    override func restart() {
        fill.removeAnimation(forKey: "glide")
        guard duration > 0, bounds.width > 0 else { return }
        let least = bounds.height
        let now = max(bounds.width * here / duration, least)
        Self.still { fill.bounds = CGRect(x: 0, y: 0, width: now, height: bounds.height) }
        let left = duration - here
        guard playing, left > 0.2 else { return }
        let a = CABasicAnimation(keyPath: "bounds.size.width")
        a.fromValue = now
        a.toValue = bounds.width
        a.duration = left
        a.fillMode = .forwards
        a.isRemovedOnCompletion = false
        fill.add(a, forKey: "glide")
    }
}

/// Rings that travel outwards, like a radar. Faster while something hovers over them.
struct RadarPulse: NSViewRepresentable {
    var color: Color
    var fast = false

    func makeNSView(context: Context) -> RadarNSView { RadarNSView(frame: .zero) }
    func updateNSView(_ v: RadarNSView, context: Context) { v.apply(color, fast) }
}

final class RadarNSView: LayerHost {
    private let rings = (0..<3).map { _ in CAShapeLayer() }
    private var color: Color = .clear
    private var fast = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        for r in rings { r.fillColor = nil; r.lineWidth = 2; r.opacity = 0; layer?.addSublayer(r) }
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ c: Color, _ f: Bool) {
        if c != color { color = c; rings.forEach { $0.strokeColor = c.cg } }
        if f != fast { fast = f; restart() }
    }

    override func arrange() {
        let d = min(bounds.width, bounds.height)
        for r in rings {
            r.bounds = CGRect(x: 0, y: 0, width: d, height: d)
            r.position = CGPoint(x: bounds.midX, y: bounds.midY)
            r.path = CGPath(ellipseIn: r.bounds.insetBy(dx: 1, dy: 1), transform: nil)
        }
        restart()
    }

    override func restart() {
        let time = fast ? 1.1 : 3.0
        for (i, r) in rings.enumerated() {
            let grow = CABasicAnimation(keyPath: "transform.scale")
            grow.fromValue = 0.3
            grow.toValue = 1.15
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 0.75, 0]
            fade.keyTimes = [0, 0.25, 1]
            let g = CAAnimationGroup()
            g.animations = [grow, fade]
            g.duration = time
            g.timeOffset = time * Double(i) / Double(rings.count)
            g.repeatCount = .infinity
            g.isRemovedOnCompletion = false
            g.timingFunction = CAMediaTimingFunction(name: .easeOut)
            r.add(g, forKey: "radar")
        }
    }
}

// MARK: - Clockwork

/// Draws its content again at an interval, and only while `on`. `TimelineView` does the same, but at intervals this short
/// it keeps the whole island redrawing at the display's full rate.
struct Every<Content: View>: View {
    var seconds: Double
    var on: Bool
    var content: () -> Content
    @StateObject private var beat = Beat()

    init(_ seconds: Double, on: Bool = true, @ViewBuilder content: @escaping () -> Content) {
        self.seconds = seconds
        self.on = on
        self.content = content
    }

    var body: some View {
        let _ = beat.count
        content()
            .onAppear { beat.run(every: on ? seconds : nil) }
            .onDisappear { beat.run(every: nil) }
            .onChange(of: on) { _, v in beat.run(every: v ? seconds : nil) }
    }
}

final class Beat: ObservableObject {
    @Published private(set) var count = 0
    private var timer: Timer?

    func run(every seconds: Double?) {
        timer?.invalidate()
        timer = nil
        guard let seconds else { return }
        count += 1
        let t = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in self?.count += 1 }
        t.tolerance = seconds * 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    deinit { timer?.invalidate() }
}
