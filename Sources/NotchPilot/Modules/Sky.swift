import SwiftUI
import AppKit

// The Weather tab is a window: the sky outside, with its sun, clouds, rain, snow or stars, over a row of hills.

struct WeatherView: View {
    @ObservedObject var w = WeatherStore.shared
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var c = NotchController.shared
    @Local private var city = ""

    var body: some View {
        if s.weatherCity.isEmpty { setup } else {
            HStack(alignment: .top, spacing: 16) {
                now.frame(width: 216).stagger(0)
                VStack(spacing: 6) {
                    HourCurve(hours: w.hours)
                    facts
                }
                .stagger(1)
                if c.bodySize.width > 820 { week.frame(width: 262).stagger(2) }
            }
        }
    }

    private var now: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "location.fill").font(.system(size: 9.5, weight: .bold))
                Text(w.place.isEmpty ? s.weatherCity : w.place).font(.system(size: 15, weight: .bold)).lineLimit(1)
                IconButton(icon: "arrow.clockwise", help: "Refresh", size: 9.5) { w.refresh() }.opacity(0.8)
            }
            .frame(height: 22)
            Text(deg(w.temp)).font(.system(size: 104, weight: .bold, design: .rounded)).tracking(-4).contentTransition(.numericText())
                .foregroundStyle(LinearGradient(colors: [.white, .white.opacity(0.72)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.22), radius: 12, y: 6)
                .lineLimit(1).minimumScaleFactor(0.7).frame(height: 104)
            Spacer(minLength: 0)
            Text(w.status.isEmpty ? WeatherStore.describe(w.code) : w.status).font(.system(size: 20, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.7)
            Text("High \(deg(w.high))  ·  Low \(deg(w.low))").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.88))
        }
        .shadow(color: .black.opacity(0.3), radius: 5, y: 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var facts: some View {
        HStack(spacing: 0) {
            fact("thermometer.medium", deg(w.feels), "Feels like")
            fact("humidity.fill", "\(Int(w.humidity))%", "Humidity")
            fact("wind", "\(Int(w.wind)) km/h", "Wind")
            fact(w.isDay ? "sunset.fill" : "sunrise.fill", w.isDay ? w.sunset : w.sunrise, w.isDay ? "Sunset" : "Sunrise")
        }
        .frame(height: 38)
    }

    private func fact(_ icon: String, _ value: String, _ name: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon).symbolRenderingMode(.hierarchical).font(.system(size: 17, weight: .semibold)).frame(width: 20)
            VStack(alignment: .leading, spacing: -1) {
                Text(value).font(.system(size: 13, weight: .heavy)).lineLimit(1).fixedSize()
                Text(name).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 4, y: 1)
        .frame(maxWidth: .infinity)
    }

    private var week: some View {
        let lows = w.days.map(\.low), highs = w.days.map(\.high)
        let floor = lows.min() ?? 0, top = max(highs.max() ?? 1, floor + 1)
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(spacing: 0) {
            ForEach(w.days) { d in
                HStack(spacing: 8) {
                    Text(d.label).font(.system(size: 12, weight: .bold)).frame(width: 42, alignment: .leading)
                    Image(systemName: WeatherStore.symbol(d.code)).symbolRenderingMode(.multicolor).font(.system(size: 14)).frame(width: 22)
                    Text(deg(d.low)).foregroundStyle(.white.opacity(0.7)).frame(width: 26, alignment: .trailing)
                    RangeBar(low: d.low, high: d.high, floor: floor, top: top)
                    Text(deg(d.high)).frame(width: 26, alignment: .leading)
                }
                .font(.system(size: 12, weight: .bold)).monospacedDigit()
                .frame(maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(shape.fill(Color.black.opacity(0.2)))
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("What's it like outside?").font(.system(size: 27, weight: .heavy))
            Text(w.status.isEmpty || w.status == "Set your city" ? "Type a city, or let NotchPilot use your rough location once." : w.status)
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
            HStack(spacing: 8) {
                TextField("City, e.g. Hyderabad", text: $city).textFieldStyle(.plain).fieldCapsule(32).frame(width: 220).onSubmit { w.setCity(city) }
                PillButton(title: "Show", color: .white) { w.setCity(city) }
                PillButton(title: w.locating ? "Finding you…" : "Use my location", icon: "location.fill", color: .white) { w.useMyLocation() }
            }
            .padding(.top, 9)
        }
        .shadow(color: .black.opacity(0.35), radius: 5)
        // The sun in the sky behind is the picture that goes with this, so leave it its place.
        .padding(.leading, c.bodySize.width * 0.27)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .stagger(0)
    }
}

/// Where a day's temperatures sit within the whole week.
struct RangeBar: View {
    var low: Double, high: Double, floor: Double, top: Double
    private let width: CGFloat = 86

    var body: some View {
        let span = top - floor
        let from = CGFloat((low - floor) / span)
        let part = max(CGFloat((high - low) / span), 0.06)
        // The gradient is stretched over the whole week, so a colour means the same temperature on every row.
        let colors = LinearGradient(colors: [Color(hex: "#7FD8FF"), Color(hex: "#9CF0B4"), Color(hex: "#FFE07A"), Color(hex: "#FF9A4D")],
                                    startPoint: UnitPoint(x: -from / part, y: 0.5), endPoint: UnitPoint(x: (1 - from) / part, y: 0.5))
        Capsule().fill(Color.black.opacity(0.28))
            .overlay(alignment: .leading) { Capsule().fill(colors).frame(width: width * part).offset(x: width * from) }
            .frame(width: width, height: 6)
    }
}

/// The next hours as a glowing temperature line across the sky.
struct HourCurve: View {
    var hours: [WeatherHour]

    var body: some View {
        GeometryReader { g in
            let n = max(hours.count, 1)
            let col = g.size.width / CGFloat(n)
            let temps = hours.map(\.temp)
            let lo = temps.min() ?? 0, hi = max(temps.max() ?? 1, lo + 1)
            let top: CGFloat = 66, bottom = g.size.height - 14
            let pts = hours.indices.map { i in
                CGPoint(x: col * (CGFloat(i) + 0.5), y: bottom - (bottom - top) * CGFloat((temps[i] - lo) / (hi - lo)))
            }
            ZStack(alignment: .topLeading) {
                if pts.count > 1 {
                    let line = smoothPath(pts)
                    line.stroke(LinearGradient(colors: [.white, Color(hex: "#FFE9A8"), .white.opacity(0.7)], startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
                }
                ForEach(Array(hours.enumerated()), id: \.element.id) { i, h in
                    VStack(spacing: 5) {
                        Text(h.label).font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(i == 0 ? 1 : 0.82)).fixedSize()
                        Image(systemName: WeatherStore.symbol(h.code, day: h.isDay)).symbolRenderingMode(.multicolor).font(.system(size: 18)).frame(height: 20)
                    }
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .position(x: pts[i].x, y: 20)
                    Text(deg(h.temp)).font(.system(size: 13, weight: .heavy)).monospacedDigit().shadow(color: .black.opacity(0.45), radius: 3, y: 1)
                        .position(x: pts[i].x + 2, y: pts[i].y - 13)
                    Circle().fill(.white).frame(width: i == 0 ? 9 : 5, height: i == 0 ? 9 : 5).shadow(color: .black.opacity(0.4), radius: 2).position(pts[i])
                }
            }
        }
    }
}

// MARK: - The sky itself

enum SkyMood: Equatable {
    case clear, golden, night, cloudy, rain, snow, storm, dark

    static func of(_ code: Int, day: Bool, sun: Double?) -> SkyMood {
        switch code {
        case 0...2:
            guard day else { return .night }
            return (sun ?? 0.5) < 0.1 || (sun ?? 0.5) > 0.9 ? .golden : .clear
        case 71...77, 85, 86: return .snow
        case 95...99: return .storm
        case 51...67, 80...82: return day ? .rain : .dark
        default: return day ? .cloudy : .dark
        }
    }

    /// Sky from top to horizon.
    var sky: [String] {
        switch self {
        case .clear: return ["#0A55CC", "#2B88FA", "#6FBDFF", "#CDE7FF"]
        case .golden: return ["#2A2C72", "#8C4C9E", "#FF7A5C", "#FFC76B"]
        case .night: return ["#040822", "#0D1846", "#26327A", "#5A4A98"]
        case .cloudy: return ["#3A5371", "#5F7A97", "#8BA2B7", "#B7C6D2"]
        case .rain: return ["#1B2A3F", "#34495F", "#566E86", "#8399AB"]
        case .snow: return ["#34557F", "#5680A8", "#86A9C6", "#B9CFE0"]
        case .storm: return ["#100E26", "#29244C", "#483D76", "#74679B"]
        case .dark: return ["#090E1C", "#172034", "#28354E", "#434F68"]
        }
    }

    /// Hills from the far ridge to the near one.
    var hills: [String] {
        switch self {
        case .clear: return ["#4FA3C7", "#2C8A8C", "#176066"]
        case .golden: return ["#B0527A", "#6E3270", "#351A4C"]
        case .night: return ["#232C66", "#151C49", "#090E2A"]
        case .cloudy: return ["#7E97A6", "#587383", "#374F5D"]
        case .rain: return ["#4A6274", "#314756", "#1C2C38"]
        case .snow: return ["#93B0C8", "#668BA8", "#3D6180"]
        case .storm: return ["#3D3563", "#262044", "#130F28"]
        case .dark: return ["#2A364C", "#1A2436", "#0C121E"]
        }
    }
}

struct SkyScene: View {
    @ObservedObject var w = WeatherStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        ZStack {
            SkyView(mood: s.weatherCity.isEmpty ? .clear : SkyMood.of(w.code, day: w.isDay, sun: w.sun), clouds: w.code, sun: w.sun ?? 0.5).opacity(0.7)
        }
    }
}

struct SkyView: NSViewRepresentable {
    var mood: SkyMood
    var clouds: Int
    var sun: Double

    func makeNSView(context: Context) -> SkyNSView { SkyNSView(frame: .zero) }
    func updateNSView(_ v: SkyNSView, context: Context) { v.apply(mood, clouds, sun) }
}

final class SkyNSView: LayerHost {
    private let sky = CAGradientLayer(), glow = CAGradientLayer(), disc = CAGradientLayer(), stars = CALayer(), cloudBox = CALayer(), flash = CALayer(), drops = CAEmitterLayer()
    private let ridges = (0..<3).map { _ in CAShapeLayer() }
    private var mood = SkyMood.clear, code = -1, sun = 0.5, ready = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer?.masksToBounds = true
        sky.locations = [0, 0.38, 0.72, 1]
        for g in [glow, disc] { g.type = .radial; g.startPoint = CGPoint(x: 0.5, y: 0.5); g.endPoint = CGPoint(x: 1, y: 1) }
        flash.backgroundColor = CGColor(gray: 1, alpha: 1)
        flash.opacity = 0
        ([sky, stars, glow, disc, cloudBox] as [CALayer] + ridges + [drops, flash]).forEach { layer?.addSublayer($0) }
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ m: SkyMood, _ c: Int, _ s: Double) {
        guard m != mood || c != code || abs(s - sun) > 0.01 else { return }
        mood = m
        code = c
        sun = s
        ready = true
        needsLayout = true
    }

    private static func rgb(_ hex: String) -> CGColor { Color(hex: hex).cg }

    override func arrange() {
        guard ready, bounds.width > 0 else { return }
        let w = bounds.width, h = bounds.height
        sky.frame = bounds
        sky.colors = mood.sky.map(Self.rgb)
        flash.frame = bounds
        stars.frame = bounds
        cloudBox.frame = bounds

        // Sun or moon
        let night = mood == .night, showDisc = [.clear, .golden, .night].contains(mood)
        let k = night ? 0.66 : min(max(sun, 0), 1)
        let small = w < 400
        let at = CGPoint(x: small ? w * (0.62 + 0.2 * k) : w * (0.185 + 0.04 * k), y: night ? h * 0.27 : h * (0.7 - (small ? 0.34 : 0.42) * sin(.pi * k)))
        let d: CGFloat = (night ? 44 : 58) * (small ? 0.7 : 1)
        disc.bounds = CGRect(x: 0, y: 0, width: d, height: d)
        disc.cornerRadius = d / 2
        disc.masksToBounds = true
        disc.position = at
        disc.colors = (night ? ["#FFFFFF", "#E8ECFF", "#B9C2EA"] : (mood == .golden ? ["#FFF6D8", "#FFD37A", "#FFAE52"] : ["#FFFFFF", "#FFF3BF", "#FFE07A"])).map(Self.rgb)
        let halo: CGFloat = (night ? 260 : 560) * (small ? 0.45 : 1)
        glow.bounds = CGRect(x: 0, y: 0, width: halo, height: halo)
        glow.position = at
        let tint = night ? Color(hex: "#AEB9FF") : (mood == .golden ? Color(hex: "#FFB45C") : Color(hex: "#FFF0B5"))
        glow.colors = [tint.cg(night ? 0.5 : 0.85), tint.cg(night ? 0.16 : 0.34), tint.cg(0.07), tint.cg(0)]
        glow.locations = [0, 0.22, 0.5, 1]
        disc.isHidden = !showDisc
        glow.isHidden = !showDisc

        // Hills: slow waves on waves, always the same landscape.
        for (i, r) in ridges.enumerated() {
            let p = CGMutablePath(), base = h * (0.77 + 0.075 * CGFloat(i)), f = Double(i)
            p.move(to: CGPoint(x: 0, y: h + 4))
            for x in stride(from: CGFloat(0), through: w + 6, by: 6) {
                let u = Double(x) / 1040
                let up = sin(u * (7 + f * 2.3) + f * 2.1) * (13 - f * 2.5) + sin(u * (17 + f * 5) + f) * (4.5 - f)
                p.addLine(to: CGPoint(x: x, y: base - CGFloat(up)))
            }
            p.addLine(to: CGPoint(x: w + 6, y: h + 4))
            p.closeSubpath()
            r.path = p
            r.fillColor = Self.rgb(mood.hills[i])
            r.opacity = [0.75, 0.85, 0.95][i]
        }
        fillStars()
        fillClouds()
        fillDrops()
        restart()
    }

    private func fillStars() {
        stars.sublayers?.forEach { $0.removeFromSuperlayer() }
        guard mood == .night else { return }
        var x: UInt64 = 0xA0761D6478BD642F
        func rnd() -> Double { x ^= x << 13; x ^= x >> 7; x ^= x << 17; return Double(x % 10_000) / 10_000 }
        for _ in 0..<80 {
            let s = CALayer(), d = 0.8 + 1.8 * pow(rnd(), 2.4)
            s.bounds = CGRect(x: 0, y: 0, width: d, height: d)
            s.cornerRadius = d / 2
            s.backgroundColor = CGColor(gray: 1, alpha: 1)
            s.position = CGPoint(x: Double(bounds.width) * rnd(), y: Double(bounds.height) * 0.78 * rnd())
            s.opacity = Float(0.35 + 0.6 * rnd())
            let t = CABasicAnimation(keyPath: "opacity")
            t.toValue = 0.12
            t.duration = 1.4 + 3 * rnd()
            t.timeOffset = 3 * rnd()
            t.autoreverses = true
            t.repeatCount = .infinity
            t.isRemovedOnCompletion = false
            s.add(t, forKey: "twinkle")
            stars.addSublayer(s)
        }
    }

    /// One soft cloud, made of puffs of light.
    private static let puff: CGImage = {
        let img = Texture.bitmap(240, 110) { ctx in
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            let puffs: [(CGFloat, CGFloat, CGFloat)] = [(48, 40, 30), (84, 58, 38), (120, 66, 42), (156, 56, 36), (192, 40, 28), (72, 34, 30), (108, 38, 36), (144, 36, 34), (172, 32, 28), (128, 52, 40)]
            for (x, y, r) in puffs {
                let g = CGGradient(colorsSpace: space, colors: [CGColor(gray: 1, alpha: 0.75), CGColor(gray: 1, alpha: 0.4), CGColor(gray: 1, alpha: 0)] as CFArray, locations: [0, 0.5, 1])!
                ctx.drawRadialGradient(g, startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: r, options: [])
            }
        }
        return img.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    }()

    private func fillClouds() {
        cloudBox.sublayers?.forEach { $0.removeFromSuperlayer() }
        let heavy = [.cloudy, .rain, .snow, .storm, .dark].contains(mood)
        let small = bounds.width < 400, count = heavy ? (small ? 5 : 11) : (code == 0 ? 0 : (code == 1 ? (small ? 2 : 3) : (small ? 3 : 6)))
        let tint: CGFloat = [.storm, .dark, .night].contains(mood) ? 0.45 : ([.rain, .snow].contains(mood) ? 0.55 : (mood == .cloudy ? 0.75 : 1))
        var x: UInt64 = 0xE7037ED1A0B428DB
        func rnd() -> Double { x ^= x << 13; x ^= x >> 7; x ^= x << 17; return Double(x % 10_000) / 10_000 }
        for i in 0..<count {
            let c = CALayer(), scale = (heavy ? 1.1 + 1.3 * rnd() : 0.6 + 0.8 * rnd()) * (small ? 0.6 : 1), size = CGSize(width: 240 * scale, height: 110 * scale)
            c.contents = Self.puff
            c.bounds = CGRect(origin: .zero, size: size)
            c.position = CGPoint(x: 0, y: Double(bounds.height) * (heavy ? 0.02 + 0.36 * rnd() : 0.12 + 0.4 * rnd()))
            c.opacity = Float((heavy ? 0.5 : 0.78) * tint)
            let way = CABasicAnimation(keyPath: "position.x"), time = ((heavy ? 95.0 : 130) + 70 * rnd()) * (small ? 0.35 : 1)
            way.fromValue = -size.width / 2
            way.toValue = bounds.width + size.width / 2
            way.duration = time
            way.timeOffset = time * (Double(i) + rnd() * 0.6) / Double(count)
            way.repeatCount = .infinity
            way.isRemovedOnCompletion = false
            c.add(way, forKey: "drift")
            cloudBox.addSublayer(c)
        }
    }

    /// One falling drop: a thin line leaning with the wind, bright at the front and fading out behind.
    private static let streak: CGImage = Texture.bitmap(8, 34) { ctx in
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [CGColor(gray: 1, alpha: 0.95), CGColor(gray: 1, alpha: 0.35), CGColor(gray: 1, alpha: 0)] as CFArray, locations: [0, 0.4, 1])!
        ctx.addPath(CGPath(rect: CGRect(x: -0.6, y: 0, width: 1.2, height: 34), transform: [CGAffineTransform(a: 1, b: 0, c: 0.1, d: 1, tx: 2.3, ty: 0)]))
        ctx.clip()
        ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: 34), options: [])
    }.cgImage(forProposedRect: nil, context: nil, hints: nil)!

    private static let flake: CGImage = Texture.bitmap(10, 10) { ctx in
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [CGColor(gray: 1, alpha: 1), CGColor(gray: 1, alpha: 0.8), CGColor(gray: 1, alpha: 0)] as CFArray, locations: [0, 0.4, 1])!
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: 5, y: 5), startRadius: 0, endCenter: CGPoint(x: 5, y: 5), endRadius: 5, options: [])
    }.cgImage(forProposedRect: nil, context: nil, hints: nil)!

    private func fillDrops() {
        let wet = [.rain, .storm].contains(mood) || (mood == .dark && code >= 51), white = mood == .snow
        guard wet || white else { drops.emitterCells = nil; return }
        drops.frame = bounds
        drops.emitterShape = .line
        drops.emitterPosition = CGPoint(x: bounds.midX, y: -14)
        drops.emitterSize = CGSize(width: bounds.width + 120, height: 1)
        let c = CAEmitterCell()
        c.contents = white ? Self.flake : Self.streak
        c.contentsScale = 2
        c.birthRate = Float(bounds.width / 1080) * (white ? 26 : (code < 60 ? 130 : 300))
        c.lifetime = white ? 11 : 0.75
        c.velocity = white ? 34 : 560
        c.velocityRange = white ? 18 : 170
        // Angles count from the line's own upward direction, so half a turn is straight down.
        c.emissionLongitude = .pi + (white ? 0 : 0.1)
        c.emissionRange = white ? 0.7 : 0
        c.scale = white ? 0.72 : 0.85
        c.scaleRange = white ? 0.5 : 0.35
        c.alphaRange = 0.4
        c.color = CGColor(gray: 1, alpha: white ? 0.95 : 0.6)
        if white { c.xAcceleration = 3 }
        drops.emitterCells = [c]
        drops.beginTime = CACurrentMediaTime() - (white ? 10 : 1)
    }

    override func restart() {
        guard ready else { return }
        let breathe = CABasicAnimation(keyPath: "transform.scale")
        breathe.fromValue = 0.94
        breathe.toValue = 1.08
        breathe.duration = 5
        breathe.autoreverses = true
        breathe.repeatCount = .infinity
        breathe.isRemovedOnCompletion = false
        breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        glow.add(breathe, forKey: "breathe")
        flash.removeAnimation(forKey: "bolt")
        guard mood == .storm else { return }
        let bolt = CAKeyframeAnimation(keyPath: "opacity")
        bolt.values = [0, 0, 0.75, 0.05, 0.5, 0, 0]
        bolt.keyTimes = [0, 0.55, 0.56, 0.575, 0.585, 0.63, 1]
        bolt.duration = 7
        bolt.repeatCount = .infinity
        bolt.isRemovedOnCompletion = false
        flash.add(bolt, forKey: "bolt")
    }
}
