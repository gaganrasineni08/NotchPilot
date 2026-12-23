import SwiftUI
import AppKit

// The Timers tab holds three glass watches: one for focus, a kitchen-style countdown you wind with the mouse and a chronograph
// with real pushers. The hands move in the window server, so an open tab costs next to nothing.

struct TimersView: View {
    @ObservedObject var c = NotchController.shared

    var body: some View {
        HStack(spacing: 18) {
            FocusWatch().stagger(0)
            CountdownWatch().stagger(1)
            if c.bodySize.width > 860 { Chronograph().stagger(2) }
        }
    }
}

private let lume = Color(hex: "#F4F1E6")

// MARK: - Shared case and wedge

/// A glass ring with the minutes on it, and a darker glass face.
struct WatchCase: View, Equatable {
    var accent: Color
    var numbers: [String]
    var fifths = false

    var body: some View {
        Canvas { g, size in
            let R = min(size.width, size.height) / 2, c = CGPoint(x: size.width / 2, y: size.height / 2)
            func circle(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
            func at(_ k: Double, _ r: CGFloat) -> CGPoint {
                let a = (k * 360 - 90) * .pi / 180
                return CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r)
            }
            // Two discs of glass, each with light along its edge.
            func rim(_ r: CGFloat, _ w: CGFloat) {
                g.stroke(circle(r), with: .linearGradient(Gradient(colors: [.white.opacity(0.75), .white.opacity(0.12), .white.opacity(0.4)]), startPoint: CGPoint(x: c.x - r, y: c.y - r), endPoint: CGPoint(x: c.x + r, y: c.y + r)), lineWidth: w)
            }
            g.fill(circle(R - 1), with: .linearGradient(Gradient(colors: [.white.opacity(0.2), .white.opacity(0.06)]), startPoint: CGPoint(x: c.x, y: 0), endPoint: CGPoint(x: c.x, y: size.height)))
            rim(R - 1, 1.4)
            for i in 0..<60 {
                let k = Double(i) / 60
                if i % 5 != 0 {
                    var t = Path()
                    t.move(to: at(k, R - 9)); t.addLine(to: at(k, R - 13))
                    g.stroke(t, with: .color(lume.opacity(0.5)), lineWidth: 1)
                }
            }
            for (i, n) in numbers.enumerated() {
                let k = Double(i) / Double(numbers.count)
                if i == 0 {
                    var tri = Path()
                    let p = at(0, R - 6.5)
                    tri.move(to: CGPoint(x: p.x - 6, y: p.y)); tri.addLine(to: CGPoint(x: p.x + 6, y: p.y)); tri.addLine(to: CGPoint(x: p.x, y: p.y + 10)); tri.closeSubpath()
                    g.fill(tri, with: .color(accent))
                } else {
                    var turned = g
                    let p = at(k, R - 12)
                    turned.translateBy(x: p.x, y: p.y)
                    turned.rotate(by: .degrees(k * 360 + (k > 0.25 && k < 0.75 ? 180 : 0)))
                    turned.draw(Text(n).font(.system(size: 10, weight: .bold)).foregroundColor(lume), at: .zero)
                }
            }
            // Face
            let f = R - 20
            g.fill(circle(f), with: .color(.black.opacity(0.26)))
            rim(f, 1)
            g.fill(circle(f), with: .radialGradient(Gradient(colors: [accent.opacity(0.16), .clear]), center: c, startRadius: 0, endRadius: f))
            let steps = fifths ? 300 : 60
            for i in 0..<steps {
                let k = Double(i) / Double(steps), major = fifths ? i % 25 == 0 : i % 5 == 0, mid = fifths && i % 5 == 0
                var t = Path()
                t.move(to: at(k, f - 2)); t.addLine(to: at(k, f - (major ? 11 : (mid ? 7 : 4))))
                g.stroke(t, with: .color(lume.opacity(major ? 0.95 : 0.45)), lineWidth: major ? 2.2 : 0.8)
            }
        }
    }
}

/// Coloured disc that shows how much time is left and shrinks as it passes.
struct Wedge: NSViewRepresentable {
    /// Part of a full turn that is left, and how many seconds until it is gone.
    var left: Double
    var seconds: Double
    var running: Bool
    var colors: [Color]

    func makeNSView(context: Context) -> WedgeNSView { WedgeNSView(frame: .zero) }
    func updateNSView(_ v: WedgeNSView, context: Context) { v.apply(left, seconds, running, colors) }
}

final class WedgeNSView: LayerHost {
    private let paint = CAGradientLayer(), pie = CAShapeLayer(), hand = CALayer(), tip = CAGradientLayer()
    private var left = -1.0, seconds = 0.0, running = false, colors: [Color] = [], stamp = CACurrentMediaTime()

    override init(frame: NSRect) {
        super.init(frame: frame)
        paint.type = .radial
        paint.startPoint = CGPoint(x: 0.5, y: 0.5)
        paint.endPoint = CGPoint(x: 1, y: 1)
        pie.fillColor = nil
        pie.strokeColor = .white
        paint.mask = pie
        layer?.addSublayer(paint)
        tip.colors = [CGColor(gray: 1, alpha: 1), CGColor(gray: 0.72, alpha: 1)]
        tip.startPoint = CGPoint(x: 0, y: 0.5)
        tip.endPoint = CGPoint(x: 1, y: 0.5)
        tip.cornerRadius = 1.5
        hand.shadowOpacity = 0.7
        hand.shadowRadius = 3
        hand.shadowOffset = CGSize(width: 1, height: 2)
        hand.addSublayer(tip)
        layer?.addSublayer(hand)
    }

    required init?(coder: NSCoder) { fatalError() }

    private var now: Double { running && seconds > 0 ? max(left * (1 - (CACurrentMediaTime() - stamp) / seconds), 0) : left }

    func apply(_ l: Double, _ s: Double, _ on: Bool, _ c: [Color]) {
        if c != colors { colors = c; Self.animated(0.4) { paint.colors = c.map(\.cg) } }
        // While it runs it glides by itself; only a jump needs a new animation.
        guard on != running || left < 0 || abs(l - now) > 0.004 else { return }
        let from = left < 0 ? 0 : now
        left = l
        seconds = s
        running = on
        stamp = CACurrentMediaTime()
        move(from: from)
    }

    override func arrange() {
        let R = min(bounds.width, bounds.height) / 2, c = CGPoint(x: bounds.midX, y: bounds.midY)
        paint.frame = bounds
        pie.frame = bounds
        let p = CGMutablePath()
        p.addArc(center: c, radius: R / 2, startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: false)
        pie.path = p
        pie.lineWidth = R
        hand.bounds = CGRect(x: 0, y: 0, width: 2, height: 2)
        hand.position = c
        tip.frame = CGRect(x: -0.5, y: -R + 3, width: 3, height: R - 3)
        move(from: max(now, 0))
    }

    override func restart() { move(from: max(now, 0)) }

    private func move(from: Double) {
        guard left >= 0 else { return }
        let to = max(now, 0), key = "transform.rotation.z"
        for (l, k, scale) in [(pie as CALayer, "strokeEnd", 1.0), (hand, key, 2 * Double.pi)] {
            l.removeAnimation(forKey: "go")
            Self.still { l.setValue((running ? 0 : to) * scale, forKeyPath: k) }
            let a = CAKeyframeAnimation(keyPath: k), rest = running ? max(seconds * (left > 0 ? to / left : 0), 0.01) : 0, settle = abs(from - to) > 0.002 ? 0.45 : 0.01
            a.values = running ? [from * scale, to * scale, 0] : [from * scale, to * scale]
            a.keyTimes = running ? [0, NSNumber(value: settle / (settle + rest)), 1] : [0, 1]
            a.timingFunctions = running ? [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .linear)] : [CAMediaTimingFunction(name: .easeOut)]
            a.duration = settle + rest
            l.add(a, forKey: "go")
        }
    }
}

/// Lets you wind a dial: dragging round it sets the minutes, with a tick for each one.
struct Winder: ViewModifier {
    var enabled: Bool
    var full: Int
    var set: (Int) -> Void
    @Local private var last: Double? = nil
    @Local private var turned = 0.0

    func body(content: Content) -> some View {
        content.gesture(DragGesture(minimumDistance: 1).onChanged { v in
            guard enabled else { return }
            let r: CGFloat = 98, a = atan2(v.location.y - r, v.location.x - r) + .pi / 2
            let k = (Double(a) / (2 * .pi) + 1).truncatingRemainder(dividingBy: 1)
            if let l = last {
                // Going past the top keeps winding instead of jumping back to zero.
                var d = k - l
                if d > 0.5 { d -= 1 } else if d < -0.5 { d += 1 }
                turned = min(max(turned + d, 0), 1.5)
            } else { turned = k }
            last = k
            set(max(Int((turned * Double(full)).rounded()), 1))
        }
        .onEnded { _ in last = nil }, including: enabled ? .all : .subviews)
    }
}

private struct WatchPlate: View {
    var title: String
    var color: Color
    var body: some View { Text(title.uppercased()).font(.system(size: 11, weight: .heavy)).tracking(2.2).foregroundStyle(color) }
}

// MARK: - Focus

struct FocusWatch: View {
    @ObservedObject var p = PomodoroStore.shared
    @ObservedObject var s = AppSettings.shared

    private var focus: Bool { p.phase == .focus }
    private var color: Color { focus ? s.accent : Color(hex: "#3BE07E") }
    private var colors: [Color] { focus ? [Color(hex: "#FFD057"), s.accent, Color(hex: "#FF5A3C")] : [Color(hex: "#C6F47A"), Color(hex: "#3BE07E"), Color(hex: "#0FA968")] }
    /// A turn is an hour, or two for very long sessions.
    private var full: Int { p.minutes > 60 ? 120 : 60 }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                WatchCase(accent: color, numbers: (0..<12).map { "\($0 * full / 12)" }).equatable()
                Wedge(left: min(Double(p.remaining) / Double(full * 60), 1), seconds: Double(p.remaining), running: p.running, colors: colors).padding(33).opacity(0.94)
                face
            }
            .frame(width: 196, height: 196)
            .contentShape(Circle())
            .modifier(Winder(enabled: !p.running, full: full) { m in if m != p.minutes, m <= 90 { p.setMinutes(m); tick() } })
            .help(p.running ? "" : "Drag round the dial to set the minutes")
            VStack(alignment: .leading, spacing: 0) {
                WatchPlate(title: "Focus", color: color)
                Text(p.running ? "Done at \(Date().addingTimeInterval(Double(p.remaining)).formatted(date: .omitted, time: .shortened))" : "Drag the dial")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6)).lineLimit(1).padding(.top, 2)
                Spacer(minLength: 4)
                VStack(alignment: .leading, spacing: 5) {
                    phase("Focus", .focus); phase("Break", .shortBreak); phase("Long break", .longBreak)
                }
                Spacer(minLength: 4)
                HStack(spacing: 5) {
                    ForEach(0..<4, id: \.self) { i in
                        Circle().fill(i < p.completedFocus % 4 || (p.phase == .longBreak && p.completedFocus > 0) ? color : Color.white.opacity(0.16)).frame(width: 8, height: 8)
                    }
                    Text("\(p.completedFocus) today").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.6)).lineLimit(1).fixedSize()
                }
                Spacer(minLength: 4)
                HStack(spacing: 7) {
                    RoundButton(icon: p.running ? "pause.fill" : "play.fill", size: 40, tint: color, fg: .black) { p.toggle() }
                    RoundButton(icon: "arrow.counterclockwise", size: 29) { p.reset() }.help("Start over")
                    RoundButton(icon: "forward.end.fill", size: 29) { p.skip() }.help("Next phase")
                }
            }
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var face: some View {
        VStack(spacing: -1) {
            Text(p.remainingText).font(.system(size: 25, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText()).animation(.default, value: p.remaining)
            Text(p.phase.title.uppercased()).font(.system(size: 7.5, weight: .heavy)).tracking(1.2).foregroundStyle(.white.opacity(0.65))
        }
        .frame(width: 88, height: 88)
        .background(Circle().fill(.black.opacity(0.72)))
        .overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .shadow(color: .black.opacity(0.7), radius: 7, y: 3)
        .allowsHitTesting(false)
    }

    private func phase(_ title: String, _ ph: PomodoroStore.Phase) -> some View {
        Chip(title: title, on: p.phase == ph, color: p.phase == ph ? color : .white, height: 23) { withAnimation { p.set(ph) } }
    }

    private func tick() { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
}

// MARK: - Countdown

struct CountdownWatch: View {
    @ObservedObject var t = TimerStore.shared
    private let colors = [Color(hex: "#A5E8FF"), Color(hex: "#3FA9FF"), Color(hex: "#2B5BFF")]
    private var full: Int { t.timerMinutes > 60 ? 180 : 60 }

    var body: some View {
        let secs = t.timerRunning ? t.timerRemaining : Double(t.timerMinutes * 60)
        HStack(spacing: 14) {
            ZStack {
                WatchCase(accent: colors[1], numbers: (0..<12).map { "\($0 * full / 12)" }).equatable()
                Wedge(left: min(secs / Double(full * 60), 1), seconds: secs, running: t.timerRunning && !t.timerPaused, colors: colors).padding(33).opacity(0.94)
                Text(TimerStore.format(secs.rounded(.up), tenths: false)).font(.system(size: secs >= 3600 ? 19 : 25, weight: .bold, design: .rounded)).monospacedDigit()
                    .contentTransition(.numericText()).animation(.default, value: Int(secs.rounded(.up)))
                    .frame(width: 88, height: 88)
                    .background(Circle().fill(.black.opacity(0.72)))
                    .overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                    .shadow(color: .black.opacity(0.7), radius: 7, y: 3)
                    .allowsHitTesting(false)
            }
            .frame(width: 196, height: 196)
            .contentShape(Circle())
            .modifier(Winder(enabled: !t.timerRunning, full: full) { m in
                if m != t.timerMinutes, m <= 180 { t.timerMinutes = m; NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
            })
            .help(t.timerRunning ? "" : "Wind it up: drag round the dial")
            VStack(alignment: .leading, spacing: 0) {
                WatchPlate(title: "Timer", color: colors[0])
                Text(t.timerRunning ? (t.timerPaused ? "Paused" : "Rings at \(Date().addingTimeInterval(t.timerRemaining).formatted(date: .omitted, time: .shortened))") : "Wind it up")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6)).lineLimit(1).padding(.top, 2)
                Spacer(minLength: 4)
                VStack(spacing: 5) {
                    ForEach([[1, 3], [5, 10], [15, 30]], id: \.self) { pair in
                        HStack(spacing: 5) {
                            ForEach(pair, id: \.self) { m in
                                Button { t.startTimer(minutes: m) } label: {
                                    Text("\(m) min").font(.system(size: 11, weight: .bold)).frame(maxWidth: .infinity).frame(height: 25)
                                        .background(Color.white.opacity(0.1), in: Capsule()).overlay(Capsule().strokeBorder(.white.opacity(0.08)))
                                }
                                .buttonStyle(PressStyle())
                            }
                        }
                    }
                }
                Spacer(minLength: 4)
                HStack(spacing: 7) {
                    RoundButton(icon: t.timerRunning && !t.timerPaused ? "pause.fill" : "play.fill", size: 40, tint: colors[1], fg: .black) { t.timerRunning ? t.pauseResumeTimer() : t.startTimer() }
                    if t.timerRunning { RoundButton(icon: "xmark", size: 29) { t.cancelTimer() }.help("Cancel") }
                }
            }
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Chronograph

struct Chronograph: View {
    @ObservedObject var t = TimerStore.shared
    private let mint = Color(hex: "#6FF0CF"), red = Color(hex: "#FF4B3A")

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                // Pushers, like on the real thing: the top one starts and stops, the lower one marks a lap or resets.
                pusher(-38, t.stopwatchRunning ? "Stop" : "Start") { t.toggleStopwatch() }
                pusher(38, t.stopwatchRunning ? "Lap" : "Reset") { withAnimation { t.stopwatchRunning ? t.lap() : t.resetStopwatch() } }
                Group {
                    WatchCase(accent: red, numbers: (0..<12).map { "\($0 * 5)" }, fifths: true).equatable()
                    minutes.offset(y: 34)
                    Text("CHRONO").font(.system(size: 7, weight: .heavy)).tracking(1.8).foregroundStyle(lume.opacity(0.7)).offset(y: -34)
                    ChronoHand(elapsed: t.stopwatchElapsed, running: t.stopwatchRunning, turn: 60, color: red, tail: 0.24, width: 2.4).padding(24)
                    Circle().fill(RadialGradient(colors: [Color(white: 0.9), Color(white: 0.35)], center: .topLeading, startRadius: 0, endRadius: 12)).frame(width: 11, height: 11)
                }
                .allowsHitTesting(false) // its empty corners would cover the pushers
            }
            .frame(width: 196, height: 196)
            VStack(alignment: .leading, spacing: 0) {
                WatchPlate(title: "Stopwatch", color: mint)
                Every(0.1, on: t.stopwatchRunning) {
                    Text(TimerStore.format(t.stopwatchElapsed, tenths: true)).font(.system(size: 27, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(height: 34)
                if t.laps.isEmpty {
                    Text("Press the watch's own buttons, or these.").font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white.opacity(0.5)).fixedSize(horizontal: false, vertical: true).padding(.top, 3)
                    Spacer(minLength: 0)
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 4) {
                            ForEach(Array(t.laps.enumerated()), id: \.offset) { i, lap in
                                HStack {
                                    Text("\(t.laps.count - i)").foregroundStyle(mint)
                                    Spacer()
                                    Text(TimerStore.format(lap, tenths: true)).monospacedDigit()
                                }
                                .font(.system(size: 11, weight: .bold))
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                HStack(spacing: 7) {
                    RoundButton(icon: t.stopwatchRunning ? "pause.fill" : "play.fill", size: 40, tint: mint, fg: .black) { t.toggleStopwatch() }
                    RoundButton(icon: "flag.fill", size: 29) { withAnimation { t.lap() } }.help("Lap").disabled(!t.stopwatchRunning)
                    RoundButton(icon: "arrow.counterclockwise", size: 29) { withAnimation { t.resetStopwatch() } }.help("Reset")
                }
            }
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func pusher(_ angle: Double, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 3).fill(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.45), Color(white: 0.75)], startPoint: .top, endPoint: .bottom))
                .frame(width: 13, height: 24).shadow(color: .black.opacity(0.5), radius: 3, y: 2).padding(5).contentShape(Rectangle())
        }
        .buttonStyle(PusherStyle())
        .help(help)
        .offset(x: 101).rotationEffect(.degrees(angle))
    }

    private var minutes: some View {
        ZStack {
            Circle().fill(.black.opacity(0.3)).overlay(Circle().strokeBorder(.white.opacity(0.4), lineWidth: 0.8))
            Canvas { g, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2), R = size.width / 2
                for i in 0..<30 {
                    let a = Double(i) / 30 * 2 * .pi - .pi / 2, big = i % 5 == 0
                    var p = Path()
                    p.move(to: CGPoint(x: c.x + CGFloat(cos(a)) * (R - 2), y: c.y + CGFloat(sin(a)) * (R - 2)))
                    p.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * (R - (big ? 7 : 4)), y: c.y + CGFloat(sin(a)) * (R - (big ? 7 : 4))))
                    g.stroke(p, with: .color(lume.opacity(big ? 0.9 : 0.4)), lineWidth: big ? 1.4 : 0.7)
                }
                g.draw(Text("30").font(.system(size: 8, weight: .bold)).foregroundColor(lume), at: CGPoint(x: c.x, y: 13))
                g.draw(Text("15").font(.system(size: 8, weight: .bold)).foregroundColor(lume), at: CGPoint(x: c.x, y: size.height - 13))
            }
            ChronoHand(elapsed: t.stopwatchElapsed, running: t.stopwatchRunning, turn: 1800, color: lume, tail: 0.1, width: 2).padding(4)
        }
        .frame(width: 60, height: 60)
    }
}

struct PusherStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.offset(x: configuration.isPressed ? -5 : 0).animation(.spring(response: 0.18, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// A sweeping hand: one endless turn while it runs, a spring back to zero on reset.
struct ChronoHand: NSViewRepresentable {
    var elapsed: Double
    var running: Bool
    var turn: Double
    var color: Color
    var tail: CGFloat
    var width: CGFloat

    func makeNSView(context: Context) -> ChronoHandNSView { ChronoHandNSView(frame: .zero) }
    func updateNSView(_ v: ChronoHandNSView, context: Context) { v.apply(elapsed, running, turn, color, tail, width) }
}

final class ChronoHandNSView: LayerHost {
    private let hand = CAShapeLayer()
    private var elapsed = 0.0, running = false, turn = 60.0, tail: CGFloat = 0.2, width: CGFloat = 2, stamp = CACurrentMediaTime()

    override init(frame: NSRect) {
        super.init(frame: frame)
        hand.shadowOpacity = 0.6
        hand.shadowRadius = 2.5
        hand.shadowOffset = CGSize(width: 1.5, height: 2.5)
        layer?.addSublayer(hand)
    }

    required init?(coder: NSCoder) { fatalError() }

    private var now: Double { elapsed + (running ? CACurrentMediaTime() - stamp : 0) }

    func apply(_ e: Double, _ on: Bool, _ t: Double, _ c: Color, _ tl: CGFloat, _ w: CGFloat) {
        hand.fillColor = c.cg
        if t != turn || tl != tail || w != width { turn = t; tail = tl; width = w; needsLayout = true }
        guard on != running || abs(e - now) > 0.3 else { return }
        elapsed = e
        running = on
        stamp = CACurrentMediaTime()
        restart()
    }

    override func arrange() {
        let R = min(bounds.width, bounds.height) / 2
        hand.position = CGPoint(x: bounds.midX, y: bounds.midY)
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -width / 2, y: R * tail))
        p.addLine(to: CGPoint(x: width / 2, y: R * tail))
        p.addLine(to: CGPoint(x: 0.5, y: -R))
        p.addLine(to: CGPoint(x: -0.5, y: -R))
        p.closeSubpath()
        hand.path = p
        restart()
    }

    override func restart() {
        let key = "transform.rotation.z", was = hand.presentation()?.value(forKeyPath: key) as? Double
        let angle = now.truncatingRemainder(dividingBy: turn) / turn * 2 * .pi
        hand.removeAllAnimations()
        Self.still { hand.setValue(angle, forKeyPath: key) }
        if running {
            let a = CABasicAnimation(keyPath: key)
            a.fromValue = angle
            a.toValue = angle + 2 * .pi
            a.duration = turn
            a.repeatCount = .infinity
            a.isRemovedOnCompletion = false
            hand.add(a, forKey: "run")
        } else if let was, elapsed == 0, abs(was) > 0.01 {
            let back = CASpringAnimation(keyPath: key)
            back.fromValue = was
            back.toValue = 0
            back.stiffness = 170
            back.damping = 13
            back.duration = back.settlingDuration
            hand.add(back, forKey: "back")
        }
    }
}

/// Dark velvet with a lamp over every watch.
