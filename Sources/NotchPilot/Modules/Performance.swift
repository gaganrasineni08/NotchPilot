import SwiftUI
import AppKit

// The System tab is a performance wall: the processor as a graph that never stops flowing, a column of light for
// every core, big numbers for memory, graphics, power and storage, the network, and the apps that work hardest.

enum Power {
    static let volt = Color(hex: "#CCFF33")
    static let amber = Color(hex: "#FFB01F")
    static let red = Color(hex: "#FF3B4E")
    static let cyan = Color(hex: "#35D6FF")
    static let violet = Color(hex: "#A77BFF")

    /// Colour of a light at `k` (0...1): calm, working, at the limit.
    static func heat(_ k: Double) -> Color { k < 0.55 ? volt : (k < 0.8 ? amber : red) }

    /// Downloads range from a trickle to a flood, so every step up the graph is ten times faster: 1 KB/s at the bottom, 100 MB/s at the top.
    static func pace(_ v: Double) -> Double { v < 1000 ? 0 : min(log10(v / 1000) / 5, 1) }
}

extension Font {
    /// Heavy, slanted and wide, like the number on a jersey.
    static func sport(_ size: CGFloat, _ width: Font.Width = .expanded) -> Font { .system(size: size, weight: .black).width(width).italic() }
}

struct StatsView: View {
    @ObservedObject var st = StatsStore.shared
    @ObservedObject var b = BatteryStore.shared
    @ObservedObject var c = NotchController.shared

    private var ram: Double { st.memTotal > 0 ? st.memUsed / st.memTotal : 0 }
    private var disk: Double { st.diskTotal > 0 ? 1 - st.diskFree / st.diskTotal : 0 }

    var body: some View {
        HStack(spacing: 10) {
            processor.stagger(0)
            tiles.frame(width: 252).stagger(1)
            network.frame(width: 148).stagger(2)
            if c.bodySize.width > 900 { apps.frame(width: 262).stagger(3) }
        }
        .onAppear { st.refresh(); st.refreshCores(); st.refreshApps() }
    }

    // MARK: processor

    private var processor: some View {
        let hot = st.cpu > 0.8
        return HStack(alignment: .bottom, spacing: 14) {
            VStack(alignment: .leading, spacing: -2) {
                HStack(spacing: 7) {
                    label("CPU")
                    Label(heatName, systemImage: heatIcon).font(.system(size: 9.5, weight: .bold)).foregroundStyle(heatColor)
                        .padding(.horizontal, 7).frame(height: 17).background(heatColor.opacity(0.16), in: Capsule())
                }
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(Int((st.cpu * 100).rounded()))").font(.sport(62)).monospacedDigit()
                    Text("%").font(.sport(22)).foregroundStyle(.white.opacity(0.55))
                }
                .foregroundStyle(hot ? Power.red : .white)
                .shadow(color: (hot ? Power.red : Power.volt).opacity(0.45), radius: 14)
                .lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            VStack(alignment: .trailing, spacing: 7) {
                label("\(max(st.cores.count, 1)) CORES")
                CoreLights(cores: st.cores.isEmpty ? Array(repeating: 0, count: 8) : st.cores)
            }
            .frame(width: 118)
        }
        .padding(14)
        .background(alignment: .bottom) {
            LiveGraph(values: st.cpuHistory, colors: [Power.volt, Power.amber, Power.red]).frame(height: 112).padding(.trailing, 142)
        }
        .glassPanel(glow: hot ? Power.red : Power.volt)
        .help("Processor: \(Int((st.cpu * 100).rounded())) % of all \(max(st.cores.count, 1)) cores. The Mac is \(heatName.lowercased())")
    }

    private var heatName: String {
        switch st.heat {
        case .nominal: return "Cool"
        case .fair: return "Warm"
        case .serious: return "Hot"
        default: return "Too hot"
        }
    }
    private var heatIcon: String { st.heat == .nominal ? "thermometer.low" : (st.heat == .fair ? "thermometer.medium" : "thermometer.high") }
    private var heatColor: Color { st.heat == .nominal ? Power.cyan : (st.heat == .fair ? Power.amber : Power.red) }

    // MARK: four numbers

    private var tiles: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                tile("MEMORY", "memorychip.fill", ram, "\(bytes(st.memUsed)) used")
                tile("GRAPHICS", "cube.fill", st.gpu, st.gpu == nil ? "Not reported" : "Graphics chip")
            }
            HStack(spacing: 10) {
                if b.hasBattery {
                    let k = Double(b.percent) / 100
                    tile("BATTERY", b.isCharging ? "bolt.fill" : "battery.75percent", k, range, color: k <= 0.2 ? Power.red : Power.volt)
                } else {
                    tile("POWER", "powerplug.fill", nil, "From the wall")
                }
                tile("STORAGE", "internaldrive.fill", disk, "\(Int(st.diskFree / 1e9)) GB free")
            }
        }
    }

    private var range: String {
        if b.isCharging { return "Charging" }
        if let t = b.timeRemaining, !b.pluggedIn { return t >= 60 ? "\(t / 60) h \(t % 60) min left" : "\(t) min left" }
        return b.pluggedIn ? "Plugged in" : "On battery"
    }

    private func tile(_ name: String, _ icon: String, _ v: Double?, _ note: String, color: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 9.5, weight: .bold)).foregroundStyle(.white.opacity(0.6))
                label(name)
            }
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(v.map { "\(Int(($0 * 100).rounded()))" } ?? "–").font(.sport(26)).monospacedDigit()
                if v != nil { Text("%").font(.sport(11)).foregroundStyle(.white.opacity(0.55)) }
            }
            PowerBar(value: v ?? 0, color: color).frame(height: 7).padding(.vertical, 3)
            Text(note).font(.system(size: 9.5, weight: .semibold)).monospacedDigit().foregroundStyle(.white.opacity(0.62)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 11).padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .glassPanel()
    }

    // MARK: network

    private var network: some View {
        VStack(spacing: 10) {
            flow("DOWN", "arrow.down", st.netDown, st.netHistory.map { Power.pace($0.down) }, Power.cyan)
            flow("UP", "arrow.up", st.netUp, st.netHistory.map { Power.pace($0.up) }, Power.violet)
        }
        .help("Network: \(speed(st.netDown)) down, \(speed(st.netUp)) up")
    }

    private func flow(_ name: String, _ icon: String, _ v: Double, _ history: [Double], _ color: Color) -> some View {
        let parts = speed(v).split(separator: " ")
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 9.5, weight: .black)).foregroundStyle(color)
                label(name)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(parts.first ?? "0").font(.sport(23)).monospacedDigit()
                Text(parts.last ?? "").font(.sport(9.5)).foregroundStyle(.white.opacity(0.55))
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11).padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(alignment: .bottom) { LiveGraph(values: history, colors: [color, color]).frame(height: 44) }
        .glassPanel()
    }

    // MARK: apps

    private var apps: some View {
        let top = max(st.topApps.first?.cpu ?? 1, 10)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                label("TOP APPS")
                Spacer()
                Text("Up \(uptime)").font(.system(size: 9.5, weight: .bold)).monospacedDigit().foregroundStyle(.white.opacity(0.55)).help("Time since the last restart")
            }
            .padding(.bottom, 8)
            if st.topApps.isEmpty {
                Text("Measuring…").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.5)).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            VStack(spacing: 5) {
                ForEach(Array(st.topApps.prefix(5).enumerated()), id: \.element.id) { i, a in row(i, a, top) }
            }
            .animation(.spring(response: 0.5, dampingFraction: 0.8), value: st.topApps.map(\.name))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPanel()
    }

    private var uptime: String {
        let m = Int(st.uptime) / 60
        if m >= 1440 { return "\(m / 1440) d \(m / 60 % 24) h" }
        return m >= 60 ? "\(m / 60) h \(m % 60) min" : "\(m) min"
    }

    private func row(_ i: Int, _ a: AppLoad, _ top: Double) -> some View {
        let first = i == 0
        return HStack(spacing: 8) {
            if let icon = a.icon { Image(nsImage: icon).resizable().frame(width: 19, height: 19) }
            else { Image(systemName: "gearshape.fill").font(.system(size: 12)).foregroundStyle(.white.opacity(0.45)).frame(width: 19, height: 19) }
            Text(a.name).font(.system(size: 11.5, weight: .bold)).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 2)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text("\(Int(a.cpu.rounded()))").font(.sport(13)).monospacedDigit().foregroundStyle(first ? Power.volt : .white)
                Text("%").font(.sport(8)).foregroundStyle(.white.opacity(0.55))
            }
        }
        .padding(.leading, 6).padding(.trailing, 10)
        .frame(height: 26)
        .background { Lane(share: min(a.cpu / top, 1), color: first ? Power.volt : .white) }
        .background(Slant(lean: 5).fill(Color.white.opacity(0.045)))
        .help("\(a.name): \(bytes(a.memory)) of memory")
    }

    private func label(_ s: String) -> some View { Text(s).font(.sport(9.5)).foregroundStyle(.white.opacity(0.72)).lineLimit(1) }
}

// MARK: - Shapes

/// A box that leans forward.
struct Slant: Shape {
    var lean: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + lean, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - lean, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Lights

/// One column of lights per processor core.
struct CoreLights: View {
    var cores: [Double]

    var body: some View {
        Canvas { g, size in
            let n = max(cores.count, 1), rows = max(Int(size.height / 8), 4), lean: CGFloat = 2
            let gap: CGFloat = n > 12 ? 2 : 4, w = (size.width - gap * CGFloat(n - 1)) / CGFloat(n), h = size.height / CGFloat(rows)
            for (i, v) in cores.enumerated() {
                let lit = Int((v * Double(rows)).rounded(.up))
                for r in 0..<rows {
                    let k = Double(r) / Double(rows - 1), on = r < max(lit, 1)
                    let cell = CGRect(x: CGFloat(i) * (w + gap), y: size.height - CGFloat(r + 1) * h + 1.2, width: w, height: h - 2.4)
                    g.fill(Slant(lean: lean).path(in: cell), with: .color(on ? Power.heat(k) : Color.white.opacity(0.08)))
                }
            }
        }
        .shadow(color: Power.volt.opacity(0.35), radius: 6)
    }
}

/// Level made of leaning segments.
struct PowerBar: View {
    var value: Double
    /// One colour for the whole bar. Without it, the segments get hotter towards the end.
    var color: Color?

    var body: some View {
        Canvas { g, size in
            let count = max(Int(size.width / 7), 6), step = size.width / CGFloat(count), lean: CGFloat = 3
            for i in 0..<count {
                let k = Double(i) / Double(count), on = k < value
                let r = CGRect(x: CGFloat(i) * step, y: 0, width: step - 2 + lean, height: size.height)
                g.fill(Slant(lean: lean).path(in: r), with: .color(on ? (color ?? Power.heat(k)) : Color.white.opacity(0.11)))
            }
        }
    }
}

/// How hard an app works next to the busiest one. It slides to each new length in the window server.
struct Lane: NSViewRepresentable {
    var share: Double
    var color: Color

    func makeNSView(context: Context) -> LaneNSView { LaneNSView(frame: .zero) }
    func updateNSView(_ v: LaneNSView, context: Context) { v.apply(share, color) }
}

final class LaneNSView: LayerHost {
    private let paint = CAGradientLayer(), cut = CAShapeLayer()
    private var share = 0.0

    override init(frame: NSRect) {
        super.init(frame: frame)
        paint.startPoint = CGPoint(x: 0, y: 0.5)
        paint.endPoint = CGPoint(x: 1, y: 0.5)
        paint.mask = cut
        layer?.addSublayer(paint)
    }

    required init?(coder: NSCoder) { fatalError() }

    private var path: CGPath {
        Slant(lean: 5).path(in: CGRect(x: 0, y: 0, width: max(bounds.width * share, 26), height: bounds.height)).cgPath
    }

    override func arrange() {
        paint.frame = bounds
        cut.frame = bounds
        cut.path = path
    }

    func apply(_ s: Double, _ color: Color) {
        let old = cut.presentation()?.path ?? cut.path
        LayerHost.still { paint.colors = [color.cg(0.1), color.cg(0.3)] }
        guard s != share else { return }
        share = s
        guard bounds.width > 0 else { return }
        LayerHost.still { cut.path = path }
        let a = CASpringAnimation(keyPath: "path")
        a.fromValue = old
        a.stiffness = 110
        a.damping = 17
        a.duration = a.settlingDuration
        cut.add(a, forKey: "path")
    }
}

// MARK: - The flowing graph

/// The last measurements as a glowing line. Between two of them it glides on, all in the window server, so it costs the app one drawing a second.
struct LiveGraph: NSViewRepresentable {
    var values: [Double]
    /// From the bottom of the graph to the top.
    var colors: [Color]

    func makeNSView(context: Context) -> LiveGraphNSView { LiveGraphNSView(frame: .zero) }
    func updateNSView(_ v: LiveGraphNSView, context: Context) { v.apply(values, colors) }
}

final class LiveGraphNSView: LayerHost {
    private let moving = CALayer(), fade = CAGradientLayer()
    private let line = CAShapeLayer(), halo = CAShapeLayer(), linePaint = CAGradientLayer(), haloPaint = CAGradientLayer()
    private let area = CAShapeLayer(), areaPaint = CAGradientLayer()
    private var values: [Double] = [], colors: [Color] = []
    private var last = Date.distantPast
    private var drawn = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        for l in [line, halo] { l.fillColor = nil; l.strokeColor = .white; l.lineJoin = .round; l.lineCap = .round }
        line.lineWidth = 2.2
        halo.lineWidth = 8
        for p in [linePaint, haloPaint, areaPaint] { p.startPoint = CGPoint(x: 0.5, y: 1); p.endPoint = CGPoint(x: 0.5, y: 0); moving.addSublayer(p) }
        haloPaint.opacity = 0.22
        linePaint.mask = line
        haloPaint.mask = halo
        areaPaint.mask = area
        // The past fades away on the left.
        fade.startPoint = CGPoint(x: 0, y: 0.5)
        fade.endPoint = CGPoint(x: 1, y: 0.5)
        fade.colors = [CGColor(gray: 1, alpha: 0), CGColor(gray: 1, alpha: 1)]
        fade.locations = [0, 0.35]
        layer?.mask = fade
        layer?.addSublayer(moving)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Points shown at once.
    private static let count = 40
    private var step: CGFloat { bounds.width / CGFloat(Self.count - 2) }

    func apply(_ v: [Double], _ c: [Color]) {
        if c != colors {
            colors = c
            LayerHost.still {
                linePaint.colors = c.map(\.cg)
                haloPaint.colors = c.map(\.cg)
                areaPaint.colors = c.enumerated().map { $1.cg(0.02 + 0.42 * Double($0 + 1) / Double(c.count)) }
            }
        }
        guard v != values else { return }
        let grew = !values.isEmpty
        values = v
        LayerHost.still { trace() }
        guard grew, bounds.width > 0 else { return }
        let gap = Date().timeIntervalSince(last)
        last = Date()
        // Glide until the next measurement is due.
        let a = CABasicAnimation(keyPath: "transform.translation.x")
        a.fromValue = step
        a.toValue = 0
        a.duration = min(max(gap, 0.9), 2.1)
        a.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        moving.add(a, forKey: "glide")
    }

    override func arrange() {
        fade.frame = bounds
        moving.bounds = bounds
        moving.position = CGPoint(x: bounds.midX, y: bounds.midY)
        for l in [linePaint, haloPaint, areaPaint, line, halo, area] as [CALayer] { l.frame = bounds }
        layer?.masksToBounds = true
        trace()
    }

    override func restart() {
        guard !drawn else { return }
        drawn = true
        // Drawn from left to right when the tab opens.
        let a = CABasicAnimation(keyPath: "strokeEnd")
        a.fromValue = 0
        a.duration = 0.9
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        line.add(a, forKey: "draw")
        halo.add(a, forKey: "draw")
        let f = CABasicAnimation(keyPath: "opacity")
        f.fromValue = 0
        f.duration = 1.2
        areaPaint.add(f, forKey: "draw")
    }

    private func trace() {
        guard bounds.width > 0, bounds.height > 8 else { return }
        let shown = values.suffix(Self.count), floor = bounds.height, room = floor - 12
        let points = shown.enumerated().map { i, v in
            CGPoint(x: bounds.width - CGFloat(shown.count - 1 - i) * step, y: floor - 4 - CGFloat(min(max(v, 0), 1)) * room)
        }
        guard points.count > 1 else { line.path = nil; halo.path = nil; area.path = nil; return }
        let p = CGMutablePath()
        p.move(to: points[0])
        for (a, b) in zip(points, points.dropFirst()) {
            let mid = (a.x + b.x) / 2
            p.addCurve(to: b, control1: CGPoint(x: mid, y: a.y), control2: CGPoint(x: mid, y: b.y))
        }
        line.path = p
        halo.path = p
        let under = p.mutableCopy()!
        under.addLine(to: CGPoint(x: points.last!.x, y: floor + 2))
        under.addLine(to: CGPoint(x: points[0].x, y: floor + 2))
        under.closeSubpath()
        area.path = under
    }
}
