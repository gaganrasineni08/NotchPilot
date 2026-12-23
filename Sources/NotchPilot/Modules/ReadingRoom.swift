import SwiftUI
import AppKit
import AVFoundation

// The Text tab is a desk in an old library: a sheet of paper under a warm lamp, and beside it an orb that reads
// the page to you.

private let gold = Color(hex: "#FFD27A")

struct TextToolView: View {
    @ObservedObject var t = TextToolStore.shared
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var c = NotchController.shared
    private let ink = Color.white

    var body: some View {
        HStack(spacing: 22) {
            page.stagger(0)
            VStack(spacing: 10) {
                reader.stagger(1)
                rewriter.stagger(2)
            }
            .frame(width: c.narrow ? 354 : 500)
        }
    }

    // MARK: the page

    private var page: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $t.text)
                    .font(.system(size: 15.5, weight: .medium)).lineSpacing(4.5).foregroundStyle(ink)
                    .scrollContentBackground(.hidden).scrollIndicators(.never)
                    .padding(.horizontal, 17).padding(.top, 14)
                if t.text.isEmpty {
                    VStack(alignment: .leading, spacing: 11) {
                        Text("Paste or write anything…").font(.system(size: 17, weight: .medium)).italic().foregroundStyle(ink.opacity(0.42)).allowsHitTesting(false)
                        Button { t.paste() } label: {
                            Label("Paste", systemImage: "doc.on.clipboard.fill").font(.system(size: 12.5, weight: .bold)).foregroundStyle(.white)
                                .padding(.horizontal, 14).frame(height: 31).background(gold.opacity(0.3), in: Capsule()).overlay(Capsule().strokeBorder(gold.opacity(0.6), lineWidth: 0.8))
                        }
                        .buttonStyle(PressStyle())
                    }
                    .padding(.horizontal, 22).padding(.top, 14)
                }
            }
            HStack(spacing: 8) {
                Text(t.message.isEmpty || t.aiBusy ? (c.narrow ? "\(t.words) words" : "\(t.words) words · \(t.characters) characters · \(t.readingTime)") : t.message)
                    .font(.system(size: 11, weight: .semibold)).italic()
                    .foregroundStyle(t.message.isEmpty || t.aiBusy ? ink.opacity(0.6) : gold).lineLimit(1)
                Spacer(minLength: 4)
                tool("doc.on.clipboard", "Paste") { t.paste() }
                tool("doc.on.doc", "Copy") { t.copy() }
                tool("arrow.uturn.backward", "Undo") { t.undo() }.disabled(!t.canUndo).opacity(t.canUndo ? 1 : 0.3)
                tool("tray.and.arrow.down", "Save to the Tray as a text file") { t.saveToTray() }
                tool("trash", "Clear") { t.set("", note: "Cleared") }
            }
            .padding(.leading, 20).padding(.trailing, 12).frame(height: 33)
            .overlay(alignment: .top) { Rectangle().fill(ink.opacity(0.14)).frame(height: 0.8).padding(.horizontal, 18) }
        }
        .glassPanel(20)
    }

    private func tool(_ icon: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        IconButton(icon: icon, help: help, size: 11.5, color: ink.opacity(0.75), action: action)
    }

    // MARK: the orb

    private var reader: some View {
        HStack(spacing: 18) {
            Button { t.speaking ? t.togglePause() : t.speak() } label: {
                ZStack {
                    VoiceOrb(level: t.speaking && !t.paused ? 1 : 0, colors: [gold, Color(hex: "#FF9A3D"), Color(hex: "#FFF3D0")])
                    Image(systemName: !t.speaking ? "speaker.wave.2.fill" : t.paused ? "play.fill" : "pause.fill").font(.system(size: 25, weight: .black))
                        .foregroundStyle(Color(hex: "#5A2E08")).contentTransition(.symbolEffect(.replace))
                }
                .frame(width: 94, height: 94).contentShape(Circle())
            }
            .buttonStyle(PressStyle()).help(t.speaking ? "Pause" : "Read it to me")
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(t.speaking ? (t.currentWord.isEmpty ? "Reading…" : t.currentWord) : "Read it to me")
                        .font(.system(size: 24, weight: .bold)).italic(t.speaking).lineLimit(1).contentTransition(.opacity)
                        .foregroundStyle(t.speaking ? gold : .white)
                    Spacer(minLength: 0)
                    if t.speaking { IconButton(icon: "stop.fill", help: "Stop", size: 14) { t.stop() } }
                }
                if t.speaking { GlowBar(value: t.progress, colors: [gold, Color(hex: "#FF9A3D")]).frame(height: 20) }
                else { GlowSlider(value: $s.speechRate, range: 0.25...0.75, colors: [gold, Color(hex: "#FF9A3D")], low: "tortoise.fill", high: "hare.fill") }
                voices
            }
        }
        .frame(height: 94)
    }

    private var voices: some View {
        Menu {
            Button("System voice") { s.speechVoice = "" }
            Divider()
            ForEach(TextToolStore.voices.prefix(60), id: \.identifier) { v in
                Button("\(v.name) · \(v.language)\(v.quality == .premium ? " ★★" : v.quality == .enhanced ? " ★" : "")") { s.speechVoice = v.identifier }
            }
        } label: {
            Label(AVSpeechSynthesisVoice(identifier: s.speechVoice)?.name ?? "System voice", systemImage: "person.wave.2.fill").font(.system(size: 11.5, weight: .semibold))
        }
        .menuStyle(.borderlessButton).tint(.white.opacity(0.75)).fixedSize()
    }

    // MARK: editing

    private var rewriter: some View {
        // What has no button of its own is in the menu.
        let ai: [TextToolStore.AIAction] = [.summarize, .fix, .shorter] + (c.narrow ? [] : [.formal, .bullets])
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                if t.aiBusy { ProgressView().controlSize(.mini) } else { Image(systemName: t.aiAvailable ? "sparkles" : "textformat").font(.system(size: 11, weight: .bold)).foregroundStyle(gold) }
                Text(t.aiBusy ? t.message : t.aiAvailable ? "Rewrite, privately on this Mac" : "Quick edits").font(.system(size: 13, weight: .bold))
                Spacer(minLength: 0)
                Menu("More") {
                    if t.aiAvailable { ForEach(TextToolStore.AIAction.allCases.filter { !ai.contains($0) }) { a in Button(a.rawValue) { t.runAI(a) } }; Divider() }
                    ForEach(TextToolStore.Transform.allCases) { tr in Button(tr.rawValue) { t.apply(tr) } }
                }
                .menuStyle(.borderlessButton).tint(gold).fixedSize().font(.system(size: 11.5, weight: .semibold))
            }
            if t.aiAvailable {
                HStack(spacing: 6) { ForEach(ai) { a in slip(a.short, true) { t.runAI(a) }.disabled(t.aiBusy) } }
            }
            HStack(spacing: 6) { ForEach(c.narrow ? [TextToolStore.Transform.upper, .title, .trim] : [.upper, .title, .trim, .sortLines, .json]) { tr in slip(tr.rawValue, false) { t.apply(tr) } } }
            if !t.aiAvailable {
                HStack(spacing: 6) { ForEach(c.narrow ? [TextToolStore.Transform.lower, .sortLines, .json] : [.lower, .sentence, .oneLine, .stripMd]) { tr in slip(tr.rawValue, false) { t.apply(tr) } } }
            }
        }
        .padding(.horizontal, 13).padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassPanel(18)
    }

    private func slip(_ title: String, _ bright: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 11.5, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(.white)
                .padding(.horizontal, 7).frame(maxWidth: .infinity).frame(height: 27)
                .background((bright ? gold.opacity(0.34) : Color.white.opacity(0.1)),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder((bright ? gold : .white).opacity(bright ? 0.6 : 0.2), lineWidth: 0.8))
        }
        .buttonStyle(PressStyle())
    }
}

/// Thin glowing progress line.
struct GlowBar: View {
    var value: Double
    var colors: [Color]

    var body: some View {
        GeometryReader { g in
            Capsule().fill(Color.white.opacity(0.14))
                .overlay(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(g.size.width * min(max(value, 0), 1), 6))
                        .shadow(color: colors[0].opacity(0.7), radius: 4)
                }
                .frame(height: 6).frame(maxHeight: .infinity)
        }
        .frame(minHeight: 6)
        .animation(.easeOut(duration: 0.3), value: value)
    }
}

/// A glowing ball that breathes when idle and talks when something is being read.
struct VoiceOrb: NSViewRepresentable {
    var level: Double
    var colors: [Color]
    func makeNSView(context: Context) -> OrbNSView { OrbNSView(frame: .zero) }
    func updateNSView(_ v: OrbNSView, context: Context) { v.apply(level, colors) }
}

final class OrbNSView: LayerHost {
    private let halo = CAGradientLayer(), ball = CAGradientLayer(), swirl = CAGradientLayer(), shine = CAGradientLayer()
    private let rings = (0..<3).map { _ in CAShapeLayer() }
    private var level = -1.0, colors: [Color] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        for g in [halo, ball, shine] { g.type = .radial; g.startPoint = CGPoint(x: 0.5, y: 0.5); g.endPoint = CGPoint(x: 1, y: 1) }
        ball.startPoint = CGPoint(x: 0.38, y: 0.3)
        swirl.type = .conic
        swirl.startPoint = CGPoint(x: 0.5, y: 0.5)
        swirl.endPoint = CGPoint(x: 0.5, y: 0)
        swirl.opacity = 0.55
        shine.colors = [CGColor(gray: 1, alpha: 0.9), CGColor(gray: 1, alpha: 0)]
        for r in rings { r.fillColor = nil; r.lineWidth = 2; r.opacity = 0 }
        ([halo] as [CALayer] + rings + [ball, swirl, shine]).forEach { layer?.addSublayer($0) }
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ l: Double, _ c: [Color]) {
        if c != colors {
            colors = c
            halo.colors = [c[0].cg(0.8), c[1].cg(0.25), c[1].cg(0)]
            ball.colors = [c[2].cg, c[0].cg, c[1].cg]
            swirl.colors = [c[1].cg(0), c[2].cg(0.9), c[1].cg(0), c[0].cg(0.6), c[1].cg(0)]
            rings.forEach { $0.strokeColor = c[0].cg }
        }
        if l != level { level = l; restart() }
    }

    override func arrange() {
        let d = min(bounds.width, bounds.height), c = CGPoint(x: bounds.midX, y: bounds.midY)
        func put(_ l: CALayer, _ k: CGFloat) { l.bounds = CGRect(x: 0, y: 0, width: d * k, height: d * k); l.position = c; l.cornerRadius = d * k / 2 }
        put(halo, 1.7); put(ball, 0.8); put(swirl, 0.8)
        ball.masksToBounds = true
        swirl.masksToBounds = true
        shine.bounds = CGRect(x: 0, y: 0, width: d * 0.4, height: d * 0.22)
        shine.position = CGPoint(x: c.x - d * 0.1, y: c.y - d * 0.25)
        for r in rings { put(r, 0.8); r.path = CGPath(ellipseIn: r.bounds, transform: nil) }
        restart()
    }

    override func restart() {
        let talking = level > 0
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.byValue = 2 * Double.pi
        spin.duration = talking ? 2.4 : 9
        spin.repeatCount = .infinity
        spin.isRemovedOnCompletion = false
        swirl.add(spin, forKey: "spin")
        for l in [halo, ball] {
            let a = CAKeyframeAnimation(keyPath: "transform.scale")
            a.values = talking ? [1, 1.09, 0.97, 1.13, 1.02, 1.1, 1] : [0.97, 1.03, 0.97]
            a.duration = talking ? 1.15 : 4
            a.calculationMode = .cubic
            a.repeatCount = .infinity
            a.isRemovedOnCompletion = false
            l.add(a, forKey: "breathe")
        }
        for (i, r) in rings.enumerated() {
            r.removeAnimation(forKey: "wave")
            guard talking else { continue }
            let grow = CABasicAnimation(keyPath: "transform.scale"), fade = CAKeyframeAnimation(keyPath: "opacity"), g = CAAnimationGroup()
            grow.fromValue = 1; grow.toValue = 1.75
            fade.values = [0.8, 0]
            g.animations = [grow, fade]
            g.duration = 1.8
            g.timeOffset = 1.8 * Double(i) / 3
            g.repeatCount = .infinity
            g.isRemovedOnCompletion = false
            r.add(g, forKey: "wave")
        }
    }
}

/// Dark green room, shelves of books in the shadows, a brass lamp on the left.
