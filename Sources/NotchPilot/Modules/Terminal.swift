import SwiftUI
import AppKit

// The Agents tab is mission control: a glass console that logs what your coding agents are up to.
// When one of them needs permission the glass turns amber and two big buttons light up.

enum CRT {
    static let green = Color(hex: "#63FFA6")
    static let amber = Color(hex: "#FFC04D")
    static func font(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight, design: .monospaced) }
}

private extension View {
    func phosphor(_ c: Color, dim: Double = 1) -> some View { foregroundStyle(c.opacity(dim)).shadow(color: c.opacity(0.7 * dim), radius: 5) }
}

struct AgentsView: View {
    @ObservedObject var a = AgentStore.shared
    @ObservedObject var s = AppSettings.shared
    @Local private var connected = false

    var body: some View {
        Group {
            if let r = a.pending.first {
                RequestConsole(r: r, more: a.pending.count - 1).id(r.id).transition(.scale(scale: 0.94).combined(with: .opacity))
            } else {
                HStack(spacing: 26) {
                    status.frame(width: 262).stagger(0)
                    log.stagger(1)
                }
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: a.pending.map(\.id))
        .onAppear { connected = Demo.on || a.claudeHooksInstalled }
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("MISSION CONTROL").font(CRT.font(10.5, .bold)).tracking(3).phosphor(CRT.green, dim: 0.6)
            Text("CLAUDE CODE").font(CRT.font(29, .black)).phosphor(CRT.green).padding(.top, 3)
            HStack(spacing: 8) {
                Circle().fill(connected ? CRT.green : CRT.amber).frame(width: 9, height: 9).shadow(color: connected ? CRT.green : CRT.amber, radius: 6)
                Text(connected ? "LINK UP" : "NOT CONNECTED").font(CRT.font(13, .bold)).phosphor(connected ? CRT.green : CRT.amber)
                Spacer()
                Text("PORT \(String(s.agentPort))").font(CRT.font(10.5)).phosphor(CRT.green, dim: 0.6)
            }
            .padding(.top, 4)
            PulseLine(color: connected ? CRT.green : CRT.amber, alive: connected).frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 6)
            Button { SettingsWindow.shared.show(tab: "agents") } label: {
                Text(connected ? "Settings" : "Connect").font(CRT.font(13, .black)).foregroundStyle(connected ? CRT.green : .black)
                    .frame(maxWidth: .infinity).frame(height: 32)
                    .background(connected ? Color.white.opacity(0.12) : CRT.amber, in: Capsule()).overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(PressStyle())
        }
    }

    private var log: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 7) {
                line("$ tail -f agents.log", 0.5)
                if a.events.isEmpty {
                    line("Listening. Nothing has happened yet.")
                    line(" ")
                    help("approve", "See the exact command and allow or deny it right here")
                    help("notify", "The notch lights up when an agent has finished")
                    help("codex", "Its finished turns are logged here as well")
                } else {
                    ForEach(a.events.reversed()) { row($0) }
                }
                HStack(spacing: 6) {
                    Text("$").font(CRT.font(13)).phosphor(CRT.green)
                    Every(0.55) {
                        Rectangle().fill(CRT.green).frame(width: 9, height: 16).shadow(color: CRT.green, radius: 5)
                            .opacity(Int(Date().timeIntervalSinceReferenceDate / 0.55) % 2 == 0 ? 1 : 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12).padding(.horizontal, 16)
        }
        .defaultScrollAnchor(a.events.count > 6 ? .bottom : .top)
        .glassPanel(20, glow: CRT.green)
    }

    private func line(_ t: String, _ dim: Double = 0.9) -> some View { Text(t).font(CRT.font(13)).phosphor(CRT.green, dim: dim) }

    private func help(_ name: String, _ text: String) -> some View {
        HStack(spacing: 0) {
            Text(name).font(CRT.font(13, .black)).phosphor(CRT.green).frame(width: 92, alignment: .leading)
            Text(text).font(CRT.font(13)).phosphor(CRT.green, dim: 0.75).lineLimit(1)
        }
    }

    private func row(_ e: AgentEvent) -> some View {
        let color = e.text.hasPrefix("Denied") ? Color(hex: "#FF7A6B") : (e.text.contains("attention") ? CRT.amber : CRT.green)
        return HStack(spacing: 0) {
            Text(e.date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits))).phosphor(CRT.green, dim: 0.5).frame(width: 82, alignment: .leading)
            Text(e.source == "Codex" ? "codex" : "claude").phosphor(e.source == "Codex" ? Color(hex: "#7FD4FF") : CRT.amber).frame(width: 66, alignment: .leading)
            if !NotchController.shared.narrow { Text(e.cwd.isEmpty ? "" : URL(fileURLWithPath: e.cwd).lastPathComponent).phosphor(CRT.green, dim: 0.65).lineLimit(1).frame(width: 118, alignment: .leading) }
            Text(e.text).phosphor(color).lineLimit(1)
        }
        .font(CRT.font(13)).help(e.text)
    }
}

/// An agent is waiting for an answer.
struct RequestConsole: View {
    var r: AgentRequest
    var more: Int
    @ObservedObject var a = AgentStore.shared

    var body: some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 10) {
                    Label("PERMISSION NEEDED", systemImage: "exclamationmark.triangle.fill").font(CRT.font(12, .black)).foregroundStyle(.black)
                        .padding(.horizontal, 9).frame(height: 23).background(CRT.amber, in: Capsule())
                    if !r.cwd.isEmpty { Text("in " + URL(fileURLWithPath: r.cwd).lastPathComponent).font(CRT.font(12.5)).phosphor(CRT.amber, dim: 0.7).lineLimit(1) }
                    if more > 0 { Text("+\(more) waiting").font(CRT.font(12.5)).phosphor(CRT.amber, dim: 0.7) }
                }
                Text("\(r.source) wants to use \(r.tool)").font(CRT.font(21, .black)).phosphor(CRT.amber).lineLimit(1).minimumScaleFactor(0.7)
                ScrollView {
                    Text(r.summary.isEmpty ? "No details given" : (r.tool == "Bash" ? "$ " : "") + r.summary).font(CRT.font(15)).phosphor(Color(hex: "#FFE3A8"))
                        .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                }
                .scrollIndicators(.automatic)
                .padding(.horizontal, 13).padding(.vertical, 10)
                .glassPanel(16, glow: CRT.amber)
                HStack(spacing: 8) {
                    small("Always allow \(r.tool)", "Never ask again for \(r.tool)") { a.decide(r, allow: true, always: true) }
                    small("Answer in the terminal", "Close this and answer there") { a.defer_(r) }
                }
            }
            HStack(spacing: 14) {
                PushLight(title: "ALLOW", icon: "checkmark", colors: [Color(hex: "#A8FFC0"), Color(hex: "#22D465"), Color(hex: "#0B7A35")]) { a.decide(r, allow: true) }
                PushLight(title: "DENY", icon: "xmark", colors: [Color(hex: "#FFB0A3"), Color(hex: "#F5382E"), Color(hex: "#8C1010")]) { a.decide(r, allow: false) }
            }
            .frame(width: 312)
        }
    }

    private func small(_ t: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(CRT.font(11.5, .bold)).foregroundStyle(CRT.amber).lineLimit(1).padding(.horizontal, 9).frame(height: 26)
                .background(CRT.amber.opacity(0.18), in: Capsule()).overlay(Capsule().strokeBorder(CRT.amber.opacity(0.5), lineWidth: 1))
        }
        .buttonStyle(PressStyle()).help(help)
    }
}

/// Big illuminated push button in a glass frame.
struct PushLight: View {
    var title: String
    var icon: String
    var colors: [Color]
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 44, weight: .black))
                Text(title).font(.system(size: 21, weight: .black)).tracking(1.5)
            }
            .foregroundStyle(.white).shadow(color: .black.opacity(0.45), radius: 3, y: 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(PushLightStyle(colors: colors))
        .keyboardShortcut(nil)
    }
}

private struct PushLightStyle: ButtonStyle {
    var colors: [Color]
    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed, cap = RoundedRectangle(cornerRadius: 15, style: .continuous), frame = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return configuration.label
            .background(cap.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)))
            .overlay(cap.fill(RadialGradient(colors: [.white.opacity(0.42), .clear], center: UnitPoint(x: 0.5, y: 0.1), startRadius: 0, endRadius: 110)).allowsHitTesting(false))
            .overlay(cap.strokeBorder(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 1.4))
            .compositingGroup()
            .shadow(color: colors[1].opacity(down ? 1 : 0.75), radius: down ? 28 : 16)
            .scaleEffect(down ? 0.95 : 1).offset(y: down ? 3 : 0)
            .padding(10)
            .background(frame.fill(.white.opacity(0.1)))
            .overlay(frame.strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: down)
    }
}

/// A heartbeat that runs across the screen while the connection is alive, a flat line when it isn't.
struct PulseLine: NSViewRepresentable {
    var color: Color
    var alive: Bool
    func makeNSView(context: Context) -> PulseNSView { PulseNSView(frame: .zero) }
    func updateNSView(_ v: PulseNSView, context: Context) { v.apply(color, alive) }
}

final class PulseNSView: LayerHost {
    private let line = CAShapeLayer(), ghost = CAShapeLayer(), beam = CAGradientLayer()
    private var alive: Bool?

    override init(frame: NSRect) {
        super.init(frame: frame)
        for l in [ghost, line] {
            l.fillColor = nil
            l.lineWidth = 2
            l.lineJoin = .round
            layer?.addSublayer(l)
        }
        ghost.opacity = 0.16
        line.shadowOpacity = 1
        line.shadowRadius = 5
        line.shadowOffset = .zero
        beam.colors = [CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)]
        beam.locations = [0, 0.35, 0.985, 1]
        beam.startPoint = CGPoint(x: 0, y: 0.5)
        beam.endPoint = CGPoint(x: 1, y: 0.5)
        line.mask = beam
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ c: Color, _ on: Bool) {
        [line, ghost].forEach { $0.strokeColor = c.cg }
        line.shadowColor = c.cg
        if on != alive { alive = on; needsLayout = true }
    }

    override func arrange() {
        let w = bounds.width, mid = bounds.midY, h = bounds.height * 0.46, p = CGMutablePath()
        guard w > 0 else { return }
        p.move(to: CGPoint(x: 0, y: mid))
        if alive == true {
            var x: CGFloat = 0
            while x < w {
                for (dx, dy) in [(28.0, 0.0), (33, -0.18), (38, 0), (44, 0), (48, 0.2), (54, -1), (60, 0.75), (65, 0), (74, 0), (81, -0.28), (88, 0)] { p.addLine(to: CGPoint(x: x + CGFloat(dx), y: mid + h * CGFloat(dy))) }
                x += 92
            }
        } else { p.addLine(to: CGPoint(x: w, y: mid)) }
        for l in [line, ghost] { l.frame = bounds; l.path = p }
        beam.bounds = CGRect(x: 0, y: 0, width: w * 1.5, height: bounds.height + 20)
        beam.position = CGPoint(x: 0, y: mid)
        restart()
    }

    override func restart() {
        let a = CABasicAnimation(keyPath: "position.x")
        a.fromValue = -bounds.width * 0.75
        a.toValue = bounds.width * 1.75
        a.duration = 3.4
        a.repeatCount = .infinity
        a.isRemovedOnCompletion = false
        beam.add(a, forKey: "sweep")
    }
}

struct AgentLight: View {
    @ObservedObject var a = AgentStore.shared

    var body: some View {
        let asking = !a.pending.isEmpty
        AuroraBackground(colors: (asking ? ["#FFB020", "#FF6A3A", "#FFD84D"] : ["#24D67A", "#1FB8A8", "#7BE04D"]).map { Color(hex: $0) }, intensity: asking ? 0.8 : 0.5)
    }
}
