import SwiftUI
import AppKit

// The Convert tab is a little laboratory: your file goes in on the left, runs through a glass pipe and comes out as
// whatever canister you pick. The canister fills up as the conversion gets on.

struct ConverterView: View {
    @ObservedObject var c = ConverterStore.shared
    @ObservedObject var notch = NotchController.shared
    @Local private var targeted = false

    private let orange = Module.converter.tint

    var body: some View {
        HStack(spacing: 0) {
            hopper.frame(width: notch.narrow ? 172 : 214).stagger(0)
            Flow(colors: orange, fast: c.busy || targeted).frame(width: notch.narrow ? 26 : 46, height: 34).zIndex(-1)
            rack.stagger(1)
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.8), value: c.input)
        .animation(.spring(response: 0.42, dampingFraction: 0.8), value: c.lastOutput)
        .animation(.spring(response: 0.42, dampingFraction: 0.8), value: c.failed)
    }

    // MARK: where files go in

    private var hopper: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(spacing: 7) {
            if let u = c.input {
                FileThumb(url: u, side: 88).id(u).transition(.scale(scale: 0.3).combined(with: .opacity))
                Text(u.lastPathComponent).font(.system(size: 12, weight: .bold)).lineLimit(1).truncationMode(.middle)
                Text(fileSize(u)).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white.opacity(0.55))
                Chip(title: "Another file", icon: "arrow.triangle.2.circlepath", height: 26) { choose() }
            } else {
                Image(systemName: "arrow.down.to.line").font(.system(size: 32, weight: .heavy)).foregroundStyle(orange[0])
                    .shadow(color: orange[1], radius: 10).symbolEffect(.bounce, value: targeted)
                Text(targeted ? "Let go!" : "Drop a file in").font(.system(size: 18, weight: .heavy)).padding(.top, 4)
                Text("or").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                PillButton(title: "Choose one", icon: "folder.fill", color: orange[0]) { choose() }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPanel(20, tint: targeted ? orange[1] : nil)
        .overlay { MarchingBorder(radius: 14, active: targeted).padding(6).allowsHitTesting(false) }
        .shadow(color: orange[1].opacity(targeted ? 0.9 : 0), radius: 22)
        .contentShape(shape)
        .onDrop(of: [.fileURL, .image], isTargeted: $targeted) { providers in
            loadDroppedFiles(providers) { if let u = $0.first { c.load(u) } }
            return true
        }
    }

    private func choose() { if let u = chooseFiles("Convert", many: false).first { c.load(u) } }

    // MARK: what comes out

    @ViewBuilder private var rack: some View {
        if c.input == nil { kinds }
        else if c.targets.isEmpty {
            FanEmpty(tiles: [("questionmark", Module.camera.tint)], title: "Can't convert this one yet", text: "Pictures, videos, sound, PDFs and text files work.")
        } else {
            HStack(spacing: notch.narrow ? 7 : 12) {
                ForEach(c.targets, id: \.self) { t in canister(t) }
                if let out = c.lastOutput { result(out).frame(width: notch.narrow ? 150 : 186).transition(.scale(scale: 0.6).combined(with: .opacity)) }
                else if c.failed {
                    VStack(spacing: 7) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 30)).foregroundStyle(Color(hex: "#FFB65C")).shadow(color: Color(hex: "#FF6A00"), radius: 10)
                        Text("That didn't work").font(.system(size: 15, weight: .heavy))
                        Text(c.message).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center).lineLimit(5)
                    }
                    .frame(width: notch.narrow ? 140 : 176).transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
        }
    }

    private func canister(_ t: ConvertTarget) -> some View {
        let working = c.busy && c.current == t, finished = c.lastOutput != nil && c.current == t
        return Canister(level: working ? 0.12 + 0.84 * max(c.progress, 0.02) : (finished ? 0.96 : 0.36), colors: t.colors, busy: working, onTap: { c.convert(t) }) {
            VStack(alignment: .leading, spacing: 1) {
                Image(systemName: finished ? "checkmark.circle.fill" : t.icon).font(.system(size: 21, weight: .bold)).contentTransition(.symbolEffect(.replace))
                Spacer(minLength: 0)
                Text(t.rawValue).font(.system(size: t.rawValue.count > 5 ? 17 : (notch.narrow ? 19 : 27), weight: .black)).lineLimit(1).minimumScaleFactor(0.5)
                if !notch.narrow || working || finished {
                    Text(working ? "\(Int(c.progress * 100))%" : (finished ? "Done" : t.hint)).font(.system(size: 10.5, weight: .semibold)).opacity(0.85).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .opacity(c.busy && !working ? 0.4 : 1)
        .allowsHitTesting(!c.busy)
        .help("Convert to \(t.rawValue)")
    }

    /// Shown before a file is picked: what can become what.
    private var kinds: some View {
        let all: [(name: String, icon: String, colors: [Color], to: [ConvertTarget])] = [
            ("Pictures", "photo.fill", Module.weather.tint, [.png, .jpg, .heic, .tiff, .pdf]), ("Videos", "film.fill", Module.clipboard.tint, [.mp4, .mov, .gif, .m4a]),
            ("PDFs", "doc.richtext.fill", Module.calendar.tint, [.txt, .jpg, .pngPages]), ("Documents", "doc.plaintext.fill", Module.todos.tint, [.pdf, .txt]),
            ("Sound", "waveform", Module.agents.tint, [.m4a]),
        ]
        return HStack(spacing: notch.narrow ? 7 : 12) {
            ForEach(all.indices, id: \.self) { i in
                let k = all[i]
                Canister(level: 0.3 + 0.07 * CGFloat((i * 2) % 5), colors: k.colors, busy: false, onTap: { choose() }) {
                    VStack(alignment: .leading, spacing: 2) {
                        Image(systemName: k.icon).font(.system(size: 21, weight: .bold))
                        Text(k.name).font(.system(size: 16, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 5)
                        Spacer(minLength: 0)
                        Text("become").font(.system(size: 10, weight: .semibold)).opacity(0.75)
                        Text(k.to.map(\.rawValue).joined(separator: "  ")).font(.system(size: notch.narrow ? 11 : 12, weight: .heavy)).lineLimit(4).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func result(_ out: URL) -> some View {
        VStack(spacing: 6) {
            FileThumb(url: out, side: 78).id(out)
            Label("Saved", systemImage: "checkmark.circle.fill").font(.system(size: 15, weight: .heavy)).foregroundStyle(Color(hex: "#6FF7A0"))
            Text(out.lastPathComponent).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white.opacity(0.7)).lineLimit(1).truncationMode(.middle)
            HStack(spacing: 6) {
                Chip(title: "Show", icon: "folder.fill", height: 27) { showInFinder(out) }
                Chip(title: "Send", icon: "dot.radiowaves.left.and.right", height: 27) { airDrop([out]) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onDrag { NSItemProvider(contentsOf: out) ?? NSItemProvider() }
        .help("Saved next to the original and added to the Tray. Drag it anywhere")
    }
}

/// Glass cylinder with frosted caps and glowing liquid inside.
struct Canister<Content: View>: View {
    var level: CGFloat
    var colors: [Color]
    var busy: Bool
    var onTap: () -> Void
    @ViewBuilder var content: Content
    @Local private var hover = false

    var body: some View {
        let glass = RoundedRectangle(cornerRadius: 15, style: .continuous)
        Button(action: onTap) {
            VStack(spacing: -3) {
                cap.zIndex(1)
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.14)
                    Liquid(level: min(level + (hover ? 0.16 : 0), 1), colors: colors, fast: busy)
                    LinearGradient(stops: [.init(color: .white.opacity(0.16), location: 0), .init(color: .clear, location: 0.13), .init(color: .clear, location: 0.86), .init(color: .white.opacity(0.14), location: 1)], startPoint: .leading, endPoint: .trailing)
                    Capsule().fill(.white.opacity(0.4)).frame(width: 4).padding(.vertical, 14).offset(x: 8).blur(radius: 1)
                    content.shadow(color: .black.opacity(0.55), radius: 3, y: 1).padding(.leading, 19).padding(.trailing, 8).padding(.vertical, 13)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
                .clipShape(glass)
                .overlay(glass.strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.1), .white.opacity(0.35)], startPoint: .leading, endPoint: .trailing), lineWidth: 1.2))
                cap.zIndex(1)
            }
            .shadow(color: colors[0].opacity(hover || busy ? 0.75 : 0.32), radius: hover || busy ? 20 : 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.2), value: hover)
    }

    private var cap: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(LinearGradient(stops: [.init(color: .white.opacity(0.3), location: 0), .init(color: .white.opacity(0.8), location: 0.18), .init(color: .white.opacity(0.35), location: 0.5),
                                         .init(color: .white.opacity(0.6), location: 0.75), .init(color: .white.opacity(0.25), location: 1)], startPoint: .leading, endPoint: .trailing))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.white.opacity(0.5), lineWidth: 0.6))
            .frame(height: 13).padding(.horizontal, 5)
    }
}

/// A liquid whose surface keeps rolling and whose level glides to where it should be.
struct Liquid: NSViewRepresentable {
    var level: CGFloat
    var colors: [Color]
    var fast: Bool

    func makeNSView(context: Context) -> LiquidNSView { LiquidNSView(frame: .zero) }
    func updateNSView(_ v: LiquidNSView, context: Context) { v.apply(level, colors, fast) }
}

final class LiquidNSView: LayerHost {
    private let body = CALayer(), back = CAShapeLayer(), front = CAShapeLayer(), fill = CAGradientLayer(), bubbles = CAEmitterLayer()
    private var level: CGFloat = -1, colors: [Color] = [], fast = false
    private static let wave: CGFloat = 90

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer?.masksToBounds = true
        layer?.addSublayer(body)
        fill.mask = front
        [back, fill, bubbles].forEach { body.addSublayer($0) }
        bubbles.emitterShape = .line
    }

    required init?(coder: NSCoder) { fatalError() }

    private static let bubble: CGImage = Texture.bitmap(8, 8) { ctx in
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.9)); ctx.setLineWidth(1)
        ctx.strokeEllipse(in: CGRect(x: 1, y: 1, width: 6, height: 6))
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.25)); ctx.fillEllipse(in: CGRect(x: 1, y: 1, width: 6, height: 6))
    }.cgImage(forProposedRect: nil, context: nil, hints: nil)!

    func apply(_ l: CGFloat, _ c: [Color], _ f: Bool) {
        if c != colors {
            colors = c
            fill.colors = [c[0].cg, c[1 % c.count].cg]
            back.fillColor = c[0].cg(0.45)
        }
        if f != fast { fast = f; fillBubbles(); restart() }
        guard l != level else { return }
        let first = level < 0
        level = l
        if first { needsLayout = true } else { Self.animated(0.55) { rise() } }
    }

    private func rise() { body.position = CGPoint(x: 0, y: bounds.height * (1 - level)) }

    override func arrange() {
        guard bounds.width > 0 else { return }
        let w = bounds.width, h = bounds.height
        body.anchorPoint = .zero
        body.bounds = CGRect(x: 0, y: 0, width: w, height: h + 10)
        rise()
        func surface(_ lift: CGFloat, _ shift: CGFloat) -> CGPath {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 0, y: h + 20))
            for x in stride(from: CGFloat(0), through: w + Self.wave * 2, by: 3) { p.addLine(to: CGPoint(x: x, y: sin((x + shift) / Self.wave * 2 * .pi) * lift)) }
            p.addLine(to: CGPoint(x: w + Self.wave * 2, y: h + 20))
            p.closeSubpath()
            return p
        }
        back.path = surface(4, 34)
        front.path = surface(3, 0)
        for l in [back, front] { l.anchorPoint = .zero; l.bounds = CGRect(x: 0, y: 0, width: w, height: h) }
        fill.frame = CGRect(x: 0, y: -6, width: w, height: h + 26)
        front.position = CGPoint(x: 0, y: 6)
        bubbles.emitterPosition = CGPoint(x: w / 2, y: h)
        bubbles.emitterSize = CGSize(width: w * 0.8, height: 1)
        fillBubbles()
        restart()
    }

    private func fillBubbles() {
        let c = CAEmitterCell()
        c.contents = Self.bubble
        c.birthRate = fast ? 26 : 1.6
        c.lifetime = fast ? 2 : 4
        c.velocity = fast ? 70 : 20
        c.velocityRange = 9
        c.emissionLongitude = 0   // straight up, away from the line they start on
        c.scale = 0.42
        c.scaleRange = 0.3
        c.alphaSpeed = -0.24
        c.xAcceleration = 0
        bubbles.emitterCells = [c]
    }

    override func restart() {
        for (l, time, dir) in [(front, 5.0, -1.0), (back, 7.5, 1.0)] {
            let a = CABasicAnimation(keyPath: "position.x")
            a.fromValue = dir < 0 ? 0 : -Self.wave
            a.toValue = dir < 0 ? -Self.wave : 0
            a.duration = fast ? time / 3.5 : time
            a.repeatCount = .infinity
            a.isRemovedOnCompletion = false
            l.add(a, forKey: "roll")
        }
    }
}

/// Glass pipe with something glowing running through it.
struct Flow: NSViewRepresentable {
    var colors: [Color]
    var fast: Bool
    func makeNSView(context: Context) -> FlowNSView { FlowNSView(frame: .zero) }
    func updateNSView(_ v: FlowNSView, context: Context) { v.apply(colors, fast) }
}

final class FlowNSView: LayerHost {
    private let tube = CAGradientLayer(), stream = CAShapeLayer(), shine = CALayer()
    private var fast = false, colors: [Color] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer?.masksToBounds = true
        tube.colors = [CGColor(gray: 0.75, alpha: 0.75), CGColor(gray: 0.1, alpha: 0.9), CGColor(gray: 0.05, alpha: 0.9), CGColor(gray: 0.5, alpha: 0.75)]
        tube.locations = [0, 0.18, 0.8, 1]
        stream.lineDashPattern = [5, 11]
        stream.lineCap = .round
        stream.shadowOpacity = 1
        stream.shadowRadius = 6
        stream.shadowOffset = .zero
        shine.backgroundColor = CGColor(gray: 1, alpha: 0.4)
        [tube, stream, shine].forEach { layer?.addSublayer($0) }
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ c: [Color], _ f: Bool) {
        if c != colors { colors = c; stream.strokeColor = c[0].cg; stream.shadowColor = c[1 % c.count].cg }
        if f != fast { fast = f; restart() }
    }

    override func arrange() {
        tube.frame = bounds
        stream.frame = bounds
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -16, y: bounds.midY)); p.addLine(to: CGPoint(x: bounds.width + 16, y: bounds.midY))
        stream.path = p
        stream.lineWidth = bounds.height * 0.3
        shine.frame = CGRect(x: 0, y: bounds.height * 0.2, width: bounds.width, height: 1.5)
        restart()
    }

    override func restart() {
        let a = CABasicAnimation(keyPath: "lineDashPhase")
        a.fromValue = 16
        a.toValue = 0
        a.duration = fast ? 0.22 : 1.1
        a.repeatCount = .infinity
        a.isRemovedOnCompletion = false
        stream.add(a, forKey: "flow")
    }
}

/// Gunmetal wall, rivets and the warm light of the canisters.
