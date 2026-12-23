import SwiftUI
import AppKit

// The Music tab is a listening corner: a record player made of glass whose arm follows the song, the sleeve leaning behind it,
// lyrics on the wall, two VU meters and a crate with the records you played last.

enum MusicWall: String, CaseIterable, Identifiable {
    case lyrics, meters, crate
    var id: String { rawValue }
    var icon: String { self == .lyrics ? "quote.bubble.fill" : (self == .meters ? "gauge.with.needle.fill" : "square.stack.fill") }
    var help: String { self == .lyrics ? "Lyrics" : (self == .meters ? "VU meters" : "Recently played") }
}

struct MusicView: View {
    @ObservedObject var m = MusicStore.shared
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var c = NotchController.shared
    @Local private var hoverSleeve = false

    private var colors: [Color] { m.palette.isEmpty ? [Color(hex: "#FF9D5C"), Color(hex: "#FF4F7B"), Color(hex: "#7B5CFF")] : m.palette }

    var body: some View {
        HStack(spacing: 0) {
            deck.zIndex(2).stagger(0)
            if let t = m.track {
                sleeve(t).zIndex(1).stagger(1)
                info(t).padding(.leading, 20).stagger(2)
                if c.bodySize.width > 860 { wall.frame(maxWidth: 350).padding(.leading, 22).stagger(3) }
            } else {
                idle.padding(.leading, 34).stagger(1)
            }
        }
    }

    // MARK: record player

    private var deck: some View {
        Turntable(art: m.artwork, playing: m.isPlaying && m.track != nil, position: m.position, duration: m.track?.duration ?? 0, colors: colors)
            .onTapGesture { if m.track != nil { m.playPause() } }
            .overlay(alignment: .bottomTrailing) { VolumeKnob(colors: colors).padding(.trailing, 13).padding(.bottom, 9) }
            .help(m.track == nil ? "Nothing playing" : (m.isPlaying ? "Click the record to pause" : "Click the record to play"))
    }

    /// The sleeve peeks out from behind the player and slides further out when you point at it.
    private func sleeve(_ t: TrackInfo) -> some View {
        ArtworkView(image: m.artwork, size: 158, radius: 5)
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 0.8))
            .overlay(LinearGradient(colors: [.white.opacity(0.22), .clear, .black.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous)))
            .shadow(color: .black.opacity(0.6), radius: 14, x: 5, y: 8)
            .rotationEffect(.degrees(hoverSleeve ? 3 : 6))
            .offset(x: hoverSleeve ? 14 : 0)
            .padding(.leading, -52)
            .animation(.spring(response: 0.45, dampingFraction: 0.65), value: hoverSleeve)
            .onHover { hoverSleeve = $0 }
            .onTapGesture { m.openPlayer() }
            .help("Open \(t.player)")
    }

    // MARK: song and controls

    private func info(_ t: TrackInfo) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                MusicBars(playing: m.isPlaying, colors: colors, count: 4, height: 10)
                Text(m.isPlaying ? "NOW SPINNING" : "PAUSED").font(.system(size: 9.5, weight: .heavy)).tracking(1.6).foregroundStyle(.white.opacity(0.7))
                Spacer(minLength: 0)
                if let liked = m.liked {
                    Button { m.toggleLike() } label: {
                        Image(systemName: liked ? "heart.fill" : "heart").font(.system(size: 15, weight: .bold))
                            .foregroundStyle(liked ? Color(hex: "#FF3B6B") : .white.opacity(0.7))
                            .shadow(color: liked ? Color(hex: "#FF3B6B") : .clear, radius: 7)
                            .contentTransition(.symbolEffect(.replace)).frame(width: 24, height: 22).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle()).help(liked ? "In your favourites" : "Add to favourites")
                }
            }
            Marquee(text: t.title, size: 25, weight: .heavy).frame(height: 31).padding(.top, 5)
            Text(t.album.isEmpty ? t.artist : "\(t.artist)  ·  \(t.album)").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.72)).lineLimit(1)
            Spacer(minLength: 4)
            WaveScrubber(track: t, playing: m.isPlaying, position: m.position, colors: colors).frame(height: 40)
            Every(1, on: m.isPlaying) {
                let now = min(m.livePosition, t.duration)
                HStack {
                    Text(timeString(now))
                    Spacer()
                    Text("-" + timeString(max(t.duration - now, 0)))
                }
                .font(.system(size: 10.5, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(.white.opacity(0.6))
            }
            .padding(.top, 3)
            HStack(spacing: 0) {
                mode("shuffle", m.shuffling, "Shuffle") { m.toggleShuffle() }
                Spacer(minLength: 0)
                RoundButton(icon: "backward.fill", size: 36, tint: .clear) { m.previous() }
                Spacer(minLength: 0)
                Button { m.playPause() } label: {
                    Image(systemName: m.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 20, weight: .black)).foregroundStyle(.black)
                        .contentTransition(.symbolEffect(.replace)).frame(width: 48, height: 48)
                        .background(Circle().fill(LinearGradient(colors: [.white, Color(white: 0.82)], startPoint: .top, endPoint: .bottom)))
                        .shadow(color: colors[0].opacity(0.9), radius: 14)
                }
                .buttonStyle(PressStyle())
                Spacer(minLength: 0)
                RoundButton(icon: "forward.fill", size: 36, tint: .clear) { m.next() }
                Spacer(minLength: 0)
                mode(m.repeating == .one ? "repeat.1" : "repeat", m.repeating != .off, "Repeat") { m.cycleRepeat() }
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 2)
    }

    private func mode(_ icon: String, _ on: Bool, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(on ? colors[0] : .white.opacity(0.55))
                .shadow(color: on ? colors[0] : .clear, radius: 6)
                .overlay(alignment: .bottom) { Circle().fill(on ? colors[0] : .clear).frame(width: 3.5, height: 3.5).offset(y: 7) }
                .frame(width: 30, height: 30).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).help(help)
    }

    // MARK: the wall: lyrics, meters or crate

    /// Without words the meters take over, unless you chose something yourself.
    private var showing: MusicWall { s.musicWall == .lyrics && (m.lyrics.isEmpty || !s.showLyrics) ? .meters : s.musicWall }

    private var wall: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                switch showing {
                case .lyrics: LyricsWall(colors: colors)
                case .meters: meters
                case .crate: CrateView(items: m.crate)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
            HStack(spacing: 2) {
                ForEach(MusicWall.allCases) { w in
                    Button { withAnimation(.easeInOut(duration: 0.25)) { s.musicWall = w } } label: {
                        Image(systemName: w.icon).font(.system(size: 10, weight: .bold)).foregroundStyle(showing == w ? .white : .white.opacity(0.45))
                            .frame(width: 25, height: 20).background(showing == w ? Color.white.opacity(0.2) : .clear, in: Capsule()).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle()).help(w.help)
                }
            }
            .padding(2).background(Color.black.opacity(0.3), in: Capsule())
        }
    }

    private var meters: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                VUMeter(channel: "LEFT", playing: m.isPlaying, seed: 1)
                VUMeter(channel: "RIGHT", playing: m.isPlaying, seed: 4)
            }
            .frame(height: 122)
            .padding(.top, 28)
            Text(!s.showLyrics || !m.lyrics.isEmpty || m.lyricsStatus.isEmpty ? " " : m.lyricsStatus)
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
        }
    }

    // MARK: nothing playing

    @ViewBuilder private var idle: some View {
        if m.needsPermission {
            VStack(alignment: .leading, spacing: 5) {
                Text("Let NotchPilot see your music").font(.system(size: 22, weight: .heavy))
                Text("Switch on Music and Spotify for NotchPilot under Privacy & Security → Automation.")
                    .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.65))
                PillButton(title: "Open System Settings", icon: "gearshape.fill", color: s.accent) {
                    openOutside(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
                }
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            // Side by side when there is room for the crate, otherwise the words sit in one line on top of it.
            let wide = c.bodySize.width > 900 || m.crate.isEmpty
            let row = wide ? AnyLayout(HStackLayout(alignment: .center, spacing: 30)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            let words = wide ? AnyLayout(VStackLayout(alignment: .leading, spacing: 7)) : AnyLayout(HStackLayout(spacing: 12))
            row {
                words {
                    Text("Put a record on").font(.system(size: wide ? 32 : 20, weight: .heavy)).fixedSize()
                    if wide {
                        Text("Press play. The arm swings over, the cover lights up the room and the lyrics appear on the wall.")
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.72)).fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 8) {
                        ForEach(MusicStore.installed, id: \.bundle) { p in
                            PillButton(title: p.name, icon: "play.fill", color: p.name == "Spotify" ? .green : Color(hex: "#FF6F91")) { MusicStore.launch(p.bundle) }
                        }
                    }
                    .padding(.top, wide ? 7 : 0)
                }
                .frame(width: wide ? (m.crate.isEmpty ? 400 : 248) : nil, alignment: .leading)
                if !m.crate.isEmpty { CrateView(items: m.crate, headroom: wide ? 30 : 16) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Record player

/// Glass deck, platter, spinning record and tonearm. 300 × 204 points.
struct Turntable: View {
    var art: NSImage?
    var playing: Bool
    var position: Double
    var duration: Double
    var colors: [Color]

    static let size = CGSize(width: 300, height: 204)

    var body: some View {
        ZStack(alignment: .topLeading) {
            plinth
            platter.offset(x: 9, y: 9)
            RecordDisc(art: art, colors: colors, spinning: playing).frame(width: 174, height: 174).offset(x: 15, y: 15)
            // Light on the grooves stays where the lamp is while the record turns under it.
            Circle().fill(AngularGradient(stops: [.init(color: .clear, location: 0), .init(color: .white.opacity(0.2), location: 0.07), .init(color: .clear, location: 0.15),
                                                  .init(color: .clear, location: 0.5), .init(color: .white.opacity(0.16), location: 0.57), .init(color: .clear, location: 0.65)],
                                          center: .center, angle: .degrees(-65)))
                .mask(Circle().strokeBorder(lineWidth: 39)).frame(width: 174, height: 174).offset(x: 15, y: 15).allowsHitTesting(false)
            Tonearm(playing: playing, position: position, duration: duration).frame(width: Self.size.width, height: Self.size.height).allowsHitTesting(false)
            // Power light and speed
            HStack(spacing: 5) {
                Circle().fill(playing ? Color(hex: "#FF4B3A") : Color(white: 0.25)).frame(width: 5, height: 5).shadow(color: playing ? Color(hex: "#FF4B3A") : .clear, radius: 5)
                Text("33⅓").font(.system(size: 9, weight: .heavy, design: .serif)).foregroundStyle(Color(hex: "#F2D7B0").opacity(0.75))
            }
            .offset(x: 251, y: 14)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var plinth: some View {
        LinearGradient(colors: [.white.opacity(0.18), .white.opacity(0.03), .white.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing).glassPanel(18)
    }

    private var platter: some View {
        ZStack {
            Circle().fill(AngularGradient(colors: [0.85, 0.35, 0.7, 0.3, 0.8, 0.4, 0.9, 0.35, 0.85].map { Color(white: $0) }, center: .center))
            // The dots on the rim of a real platter, for checking its speed.
            Circle().strokeBorder(Color.black.opacity(0.65), style: StrokeStyle(lineWidth: 2.4, dash: [2.2, 3.4])).padding(1.6)
        }
        .frame(width: 186, height: 186)
        .shadow(color: .black.opacity(0.6), radius: 7, y: 3)
        .background(Circle().fill(colors[0]).blur(radius: 22).opacity(playing ? 0.7 : 0).animation(.easeInOut(duration: 0.8), value: playing))
    }
}

/// The record: grooves, the cover as its label, and a smooth spin up and down.
struct RecordDisc: NSViewRepresentable {
    var art: NSImage?
    var colors: [Color]
    var spinning: Bool
    /// Seconds per turn.
    var turn = 3.4
    var labelSize: CGFloat = 0.55

    func makeNSView(context: Context) -> RecordNSView { RecordNSView(frame: .zero) }
    func updateNSView(_ v: RecordNSView, context: Context) { v.apply(art, colors, spinning, turn, labelSize) }
}

final class RecordNSView: LayerHost {
    private let disc = CALayer(), base = CAGradientLayer(), grooves = CAShapeLayer(), label = CAGradientLayer(), picture = CALayer(), ring = CALayer(), hole = CALayer()
    private var art: NSImage?, colors: [Color] = [], spinning = false, turn = 3.4, labelSize: CGFloat = 0.55
    private var started = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        base.type = .radial
        base.startPoint = CGPoint(x: 0.5, y: 0.5)
        base.endPoint = CGPoint(x: 1, y: 1)
        base.colors = [0.16, 0.05, 0.1, 0.03, 0.08].map { CGColor(gray: $0, alpha: 1) }
        base.locations = [0, 0.5, 0.72, 0.86, 1]
        base.masksToBounds = true
        grooves.fillColor = nil
        grooves.strokeColor = CGColor(gray: 1, alpha: 0.085)
        grooves.lineWidth = 0.5
        label.startPoint = .zero
        label.endPoint = CGPoint(x: 1, y: 1)
        label.masksToBounds = true
        picture.contentsGravity = .resizeAspectFill
        label.addSublayer(picture)
        ring.borderColor = CGColor(gray: 0, alpha: 0.55)
        ring.borderWidth = 1.5
        hole.backgroundColor = CGColor(gray: 0.82, alpha: 1)
        hole.borderColor = CGColor(gray: 0, alpha: 0.8)
        hole.borderWidth = 1.2
        [base, grooves, label, ring, hole].forEach { disc.addSublayer($0) }
        layer?.addSublayer(disc)
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ a: NSImage?, _ c: [Color], _ on: Bool, _ t: Double, _ l: CGFloat) {
        if a !== art || (a == nil && picture.contents != nil) {
            art = a
            let cg = a?.cgImage(forProposedRect: nil, context: nil, hints: nil)
            Self.animated(0.6) { picture.contents = cg }
        }
        if c != colors, !c.isEmpty { colors = c; label.colors = (c.count > 1 ? c : c + c).map(\.cg) }
        if l != labelSize { labelSize = l; needsLayout = true }
        guard on != spinning || t != turn else { return }
        spinning = on
        turn = t
        if started { spin() }
    }

    override func arrange() {
        let d = min(bounds.width, bounds.height), c = CGPoint(x: d / 2, y: d / 2)
        disc.bounds = CGRect(x: 0, y: 0, width: d, height: d)
        disc.position = CGPoint(x: bounds.midX, y: bounds.midY)
        base.frame = disc.bounds
        base.cornerRadius = d / 2
        let p = CGMutablePath(), inner = d * labelSize / 2
        for r in stride(from: inner + 4, to: d / 2 - 2, by: max(d * 0.013, 1.6)) { p.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
        grooves.path = p
        for l in [label, ring] {
            l.bounds = CGRect(x: 0, y: 0, width: inner * 2, height: inner * 2)
            l.position = c
            l.cornerRadius = inner
        }
        picture.frame = label.bounds
        let h = max(d * 0.045, 4)
        hole.bounds = CGRect(x: 0, y: 0, width: h, height: h)
        hole.cornerRadius = h / 2
        hole.position = c
    }

    override func restart() { started = true; spin() }

    private func spin() {
        let key = "transform.rotation.z"
        let now = (disc.presentation()?.value(forKeyPath: key) as? Double) ?? 0
        let was = disc.animation(forKey: "spin") != nil
        disc.removeAllAnimations()
        guard window != nil, spinning || was else { return Self.still { disc.setValue(now, forKeyPath: key) } }
        // Coming up to speed (or running out) covers a bit of a turn; easing curves start or end 1.72 times faster than they average.
        let speed = 2 * Double.pi / turn, ramp = 1.3, arc = speed * ramp / 1.72
        Self.still { disc.setValue(now + arc, forKeyPath: key) }
        let a = CABasicAnimation(keyPath: key)
        a.fromValue = now
        a.toValue = now + arc
        a.duration = ramp
        a.timingFunction = CAMediaTimingFunction(name: spinning ? .easeIn : .easeOut)
        disc.add(a, forKey: "ramp")
        guard spinning else { return }
        let b = CABasicAnimation(keyPath: key)
        b.fromValue = now + arc
        b.toValue = now + arc + 2 * .pi
        b.duration = turn
        b.beginTime = CACurrentMediaTime() + ramp
        b.repeatCount = .infinity
        b.isRemovedOnCompletion = false
        disc.add(b, forKey: "spin")
    }
}

/// Swings over when the music starts, creeps towards the middle with the song and goes home when it stops.
struct Tonearm: NSViewRepresentable {
    var playing: Bool
    var position: Double
    var duration: Double

    func makeNSView(context: Context) -> TonearmNSView { TonearmNSView(frame: .zero) }
    func updateNSView(_ v: TonearmNSView, context: Context) { v.apply(playing, position, duration) }
}

final class TonearmNSView: LayerHost {
    private let arm = CALayer(), tube = CAShapeLayer(), shine = CAShapeLayer(), head = CAShapeLayer(), weight = CAGradientLayer(), plate = CAGradientLayer(), bolt = CAGradientLayer()
    private var playing = false, position = 0.0, duration = 0.0, stamp = CACurrentMediaTime(), started = false
    /// Where the arm is hinged, and the angles at which the needle meets the first and the last groove.
    private static let pivot = CGPoint(x: 236, y: 46)
    private static let outer = 31.0 * Double.pi / 180, inner = 43.0 * Double.pi / 180

    override init(frame: NSRect) {
        super.init(frame: frame)
        plate.type = .conic
        plate.startPoint = CGPoint(x: 0.5, y: 0.5)
        plate.endPoint = CGPoint(x: 0.5, y: 0)
        plate.colors = [0.9, 0.4, 0.75, 0.35, 0.85, 0.45, 0.9].map { CGColor(gray: $0, alpha: 1) }
        plate.bounds = CGRect(x: 0, y: 0, width: 46, height: 46)
        plate.cornerRadius = 23
        plate.borderWidth = 1
        plate.borderColor = CGColor(gray: 0, alpha: 0.5)
        plate.shadowOpacity = 0.6
        plate.shadowRadius = 5
        plate.shadowOffset = CGSize(width: 1, height: 3)
        layer?.addSublayer(plate)

        // The arm hangs straight down from its hinge; turning it clockwise moves the needle over the record.
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: -20))
        path.addLine(to: CGPoint(x: 0, y: 84))
        path.addCurve(to: CGPoint(x: -9, y: 128), control1: CGPoint(x: 0, y: 104), control2: CGPoint(x: -1, y: 112))
        for (l, w, g) in [(tube, 5.0, 0.78), (shine, 1.5, 1.0)] {
            l.path = path
            l.fillColor = nil
            l.lineCap = .round
            l.lineWidth = w
            l.strokeColor = CGColor(gray: g, alpha: 1)
        }
        shine.position = CGPoint(x: -0.9, y: 0)
        head.path = CGPath(roundedRect: CGRect(x: -5.5, y: 0, width: 11, height: 25), cornerWidth: 2.5, cornerHeight: 2.5, transform: nil)
        head.fillColor = CGColor(gray: 0.1, alpha: 1)
        head.strokeColor = CGColor(gray: 0.7, alpha: 0.8)
        head.lineWidth = 0.8
        head.position = CGPoint(x: -9, y: 124)
        head.setValue(26 * Double.pi / 180, forKeyPath: "transform.rotation.z")
        weight.colors = [0.12, 0.55, 0.2, 0.08].map { CGColor(gray: $0, alpha: 1) }
        weight.startPoint = CGPoint(x: 0, y: 0.5)
        weight.endPoint = CGPoint(x: 1, y: 0.5)
        weight.bounds = CGRect(x: 0, y: 0, width: 17, height: 19)
        weight.cornerRadius = 3.5
        weight.position = CGPoint(x: 0, y: -25)
        bolt.type = .radial
        bolt.startPoint = CGPoint(x: 0.35, y: 0.3)
        bolt.endPoint = CGPoint(x: 1, y: 1)
        bolt.colors = [0.95, 0.5, 0.2].map { CGColor(gray: $0, alpha: 1) }
        bolt.bounds = CGRect(x: 0, y: 0, width: 20, height: 20)
        bolt.cornerRadius = 10
        [tube, shine, head, weight, bolt].forEach { arm.addSublayer($0) }
        arm.shadowOpacity = 0.55
        arm.shadowRadius = 4
        arm.shadowOffset = CGSize(width: 4, height: 6)
        layer?.addSublayer(arm)
    }

    required init?(coder: NSCoder) { fatalError() }

    private var here: Double { min(position + (playing ? CACurrentMediaTime() - stamp : 0), duration) }

    func apply(_ on: Bool, _ p: Double, _ d: Double) {
        guard d != duration || on != playing || abs(p - here) > 1.5 else { return }
        playing = on
        position = p
        duration = d
        stamp = CACurrentMediaTime()
        if started { swing() }
    }

    override func arrange() {
        plate.position = Self.pivot
        arm.position = Self.pivot
    }

    override func restart() { started = true; swing() }

    private func swing() {
        let key = "transform.rotation.z"
        let now = (arm.presentation()?.value(forKeyPath: key) as? Double) ?? 0
        arm.removeAnimation(forKey: "swing")
        guard playing, duration > 0 else {
            Self.still { arm.setValue(0.02, forKeyPath: key); arm.shadowRadius = 4 }
            let home = CABasicAnimation(keyPath: key)
            home.fromValue = now
            home.duration = 0.9
            home.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            arm.add(home, forKey: "swing")
            return
        }
        let groove = Self.outer + (Self.inner - Self.outer) * here / duration, left = max(duration - here, 0.1), over = abs(now - groove) > 0.1 ? 1.0 : 0.3
        Self.still { arm.setValue(Self.inner, forKeyPath: key) }
        let a = CAKeyframeAnimation(keyPath: key)
        a.values = [now, groove, Self.inner]
        a.keyTimes = [0, NSNumber(value: over / (over + left)), 1]
        a.duration = over + left
        a.timingFunctions = [CAMediaTimingFunction(name: .easeInEaseOut), CAMediaTimingFunction(name: .linear)]
        a.fillMode = .forwards
        a.isRemovedOnCompletion = false
        arm.add(a, forKey: "swing")
    }
}

/// Turn it by dragging up and down or by scrolling.
struct VolumeKnob: View {
    var colors: [Color]
    @ObservedObject var snd = SoundStore.shared
    @Local private var from: Double? = nil

    var body: some View {
        let v = snd.muted ? 0 : snd.volume
        ZStack {
            ForEach(0..<21, id: \.self) { i in
                let k = Double(i) / 20
                Capsule().fill(k <= v + 0.001 && v > 0 ? colors[0] : Color.black.opacity(0.45)).frame(width: 1.8, height: 4.5)
                    .shadow(color: k <= v && v > 0 ? colors[0] : .clear, radius: 2)
                    .offset(y: -25).rotationEffect(.degrees(-135 + 270 * k))
            }
            Circle().fill(AngularGradient(colors: [0.8, 0.35, 0.65, 0.3, 0.75, 0.35, 0.8].map { Color(white: $0) }, center: .center)).frame(width: 40, height: 40)
                .shadow(color: .black.opacity(0.6), radius: 4, y: 3)
            Circle().fill(RadialGradient(colors: [Color(white: 0.32), Color(white: 0.12)], center: .top, startRadius: 0, endRadius: 34)).frame(width: 33, height: 33)
            Capsule().fill(.white).frame(width: 2.6, height: 9).offset(y: -10.5).rotationEffect(.degrees(-135 + 270 * v))
        }
        .frame(width: 58, height: 58)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 1)
            .onChanged { g in
                if from == nil { from = v }
                snd.setVolume(min(max(from! + Double(g.translation.width - g.translation.height) / 130, 0), 1))
            }
            .onEnded { _ in from = nil })
        .onTapGesture { snd.toggleMute() }
        .help("Volume \(Int(v * 100)) %. Drag up or down, click to mute")
        .accessibilityLabel("Volume").accessibilityValue("\(Int(v * 100)) percent")
    }
}

// MARK: - Waveform

/// Song progress drawn as a waveform. Click or drag anywhere to jump there.
struct WaveScrubber: View {
    var track: TrackInfo
    var playing: Bool
    var position: Double
    var colors: [Color]
    @Local private var hover: CGFloat? = nil

    var body: some View {
        GeometryReader { g in
            Wave(seed: track.title + track.artist, position: position, duration: track.duration, playing: playing, colors: colors)
                .overlay(alignment: .leading) {
                    if let x = hover, track.duration > 0 {
                        ZStack(alignment: .top) {
                            Capsule().fill(.white).frame(width: 2)
                            Text(timeString(track.duration * Double(x / g.size.width))).font(.system(size: 9.5, weight: .bold, design: .rounded)).monospacedDigit()
                                .padding(.horizontal, 6).frame(height: 16).background(.black.opacity(0.8), in: Capsule()).fixedSize().offset(y: -13)
                        }
                        .frame(width: 2).offset(x: x)
                        .allowsHitTesting(false)
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover { p in if case .active(let q) = p { hover = min(max(q.x, 0), g.size.width) } else { hover = nil } }
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { hover = min(max($0.location.x, 0), g.size.width) }
                    .onEnded { MusicStore.shared.seek(to: track.duration * Double(min(max($0.location.x / g.size.width, 0), 1))) })
        }
    }
}

struct Wave: NSViewRepresentable {
    var seed: String
    var position: Double
    var duration: Double
    var playing: Bool
    var colors: [Color]

    func makeNSView(context: Context) -> WaveNSView { WaveNSView(frame: .zero) }
    func updateNSView(_ v: WaveNSView, context: Context) { v.apply(seed, position, duration, playing, colors) }
}

final class WaveNSView: LayerHost {
    private let rest = CAShapeLayer(), played = CALayer(), paint = CAGradientLayer(), bars = CAShapeLayer()
    private var seed = "", position = 0.0, duration = 0.0, playing = false, stamp = CACurrentMediaTime(), colors: [Color] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        rest.fillColor = CGColor(gray: 1, alpha: 0.26)
        layer?.addSublayer(rest)
        played.masksToBounds = true
        played.anchorPoint = .zero
        paint.startPoint = CGPoint(x: 0, y: 0.5)
        paint.endPoint = CGPoint(x: 1, y: 0.5)
        paint.mask = bars
        played.addSublayer(paint)
        layer?.addSublayer(played)
    }

    required init?(coder: NSCoder) { fatalError() }

    private var here: Double { min(position + (playing ? CACurrentMediaTime() - stamp : 0), duration) }

    func apply(_ s: String, _ p: Double, _ d: Double, _ on: Bool, _ c: [Color]) {
        if c != colors, !c.isEmpty { colors = c; Self.animated(0.6) { paint.colors = ([.white] + c).map(\.cg) } }
        if s != seed { seed = s; Self.still { shape() } }
        guard d != duration || on != playing || abs(p - here) > 0.8 else { return }
        position = p; duration = d; playing = on; stamp = CACurrentMediaTime()
        restart()
    }

    /// Every song gets its own outline, always the same one: louder in the middle, with verses and choruses.
    private func shape() {
        let n = max(Int(bounds.width / 4), 1), h = bounds.height, p = CGMutablePath()
        var x: UInt64 = seed.unicodeScalars.reduce(1469598103934665603) { ($0 ^ UInt64($1.value)) &* 1099511628211 } | 1
        let a = Double(x % 7) + 3, b = Double(x % 13) + 9
        for i in 0..<n {
            x ^= x << 13; x ^= x >> 7; x ^= x << 17
            let k = Double(i) / Double(n), r = Double(x % 1000) / 1000
            let form = 0.42 + 0.24 * sin(k * a * 2) + 0.16 * sin(k * b * 3 + 1), ends = min(k * 14, (1 - k) * 10, 1)
            let v = max(min(form * (0.55 + 0.75 * r), 1) * ends, 0.07), bar = h * v
            p.addRoundedRect(in: CGRect(x: CGFloat(i) * 4, y: (h - bar) / 2, width: 2.5, height: bar), cornerWidth: 1.25, cornerHeight: min(1.25, bar / 2))
        }
        rest.path = p
        bars.path = p
    }

    override func arrange() {
        rest.frame = bounds
        paint.frame = bounds
        bars.frame = bounds
        shape()
        restart()
    }

    override func restart() {
        played.removeAnimation(forKey: "glide")
        guard duration > 0, bounds.width > 0 else { return }
        let now = bounds.width * here / duration, left = duration - here
        Self.still { played.bounds = CGRect(x: 0, y: 0, width: now, height: bounds.height) }
        guard playing, left > 0.2 else { return }
        let a = CABasicAnimation(keyPath: "bounds.size.width")
        a.fromValue = now
        a.toValue = bounds.width
        a.duration = left
        a.fillMode = .forwards
        a.isRemovedOnCompletion = false
        played.add(a, forKey: "glide")
    }
}

// MARK: - Marquee

/// One line of text that scrolls round when it is too long for its place.
struct Marquee: NSViewRepresentable {
    var text: String
    var size: CGFloat
    var weight: NSFont.Weight = .bold

    func makeNSView(context: Context) -> MarqueeNSView { MarqueeNSView(frame: .zero) }
    func updateNSView(_ v: MarqueeNSView, context: Context) { v.apply(text, NSFont.systemFont(ofSize: size, weight: weight)) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: MarqueeNSView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 200, height: proposal.height ?? size * 1.25)
    }
}

final class MarqueeNSView: LayerHost {
    private let belt = CALayer(), copies = [CATextLayer(), CATextLayer()], fade = CAGradientLayer()
    private var text = "", font = NSFont.systemFont(ofSize: 20)

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer?.masksToBounds = true
        for t in copies { t.foregroundColor = .white; t.anchorPoint = .zero; t.contentsScale = 2; belt.addSublayer(t) }
        belt.anchorPoint = .zero
        layer?.addSublayer(belt)
        fade.startPoint = CGPoint(x: 0, y: 0.5)
        fade.endPoint = CGPoint(x: 1, y: 0.5)
        fade.colors = [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)]
        fade.locations = [0, 0.92, 1]
    }

    required init?(coder: NSCoder) { fatalError() }
    override var allowsVibrancy: Bool { false }

    func apply(_ t: String, _ f: NSFont) {
        guard t != text || f != font else { return }
        text = t
        font = f
        needsLayout = true
    }

    override func arrange() {
        let line = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.white])
        let w = ceil(line.size().width) + 2, h = ceil(line.size().height), long = w > bounds.width + 1, gap: CGFloat = 48
        for (i, l) in copies.enumerated() {
            l.string = line
            l.bounds = CGRect(x: 0, y: 0, width: w, height: h)
            l.position = CGPoint(x: CGFloat(i) * (w + gap), y: (bounds.height - h) / 2)
            l.isHidden = i == 1 && !long
        }
        fade.frame = bounds
        layer?.mask = long ? fade : nil
        belt.position = .zero
        belt.removeAnimation(forKey: "roll")
        guard long, window != nil else { return }
        let roll = CAKeyframeAnimation(keyPath: "position.x"), way = Double(w + gap), run = way / 38, wait = 2.4
        roll.values = [0, 0, -way]
        roll.keyTimes = [0, NSNumber(value: wait / (wait + run)), 1]
        roll.duration = wait + run
        roll.repeatCount = .infinity
        roll.isRemovedOnCompletion = false
        belt.add(roll, forKey: "roll")
    }

    override func restart() { needsLayout = true }
}

// MARK: - Lyrics on the wall

struct LyricsWall: View {
    var colors: [Color]
    @ObservedObject var m = MusicStore.shared

    var body: some View {
        if m.lyricsSynced {
            Every(0.2, on: m.isPlaying) {
                KaraokeLines(lines: m.lyrics, index: m.currentLyricIndex(at: m.livePosition) ?? -1, colors: colors).equatable()
            }
        } else {
            // No timing for this song, so it reads like a page instead of following along.
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 7) { ForEach(m.lyrics) { Text($0.text) } }
                    .font(.system(size: 17, weight: .bold)).foregroundStyle(.white.opacity(0.88))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 30)
            }
            .fadeEdges(.vertical, 30)
        }
    }
}

/// Big lyrics: the line being sung is sharp and bright, the others drift out of focus. Click a line to jump to it.
struct KaraokeLines: View, Equatable {
    var lines: [LyricLine]
    var index: Int
    var colors: [Color]

    static func == (a: Self, b: Self) -> Bool { a.index == b.index && a.colors == b.colors && a.lines == b.lines }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 11) {
                    ForEach(Array(lines.enumerated()), id: \.element.id) { i, line in row(i, line) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 84)
            }
            .onAppear { proxy.scrollTo(max(index, 0), anchor: .center) }
            .onChange(of: index) { _, new in
                withAnimation(.spring(response: 0.6, dampingFraction: 0.86)) { proxy.scrollTo(max(new, 0), anchor: .center) }
            }
        }
        .fadeEdges(.vertical, 40)
    }

    private func row(_ i: Int, _ line: LyricLine) -> some View {
        let away = abs(i - index)
        let on = away == 0
        return Text(line.text).font(.system(size: 22, weight: .heavy)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(.white)
            .shadow(color: on ? colors[0].opacity(0.9) : .clear, radius: 12)
            .opacity(on ? 1 : (i < index ? 0.28 : 0.45))
            .blur(radius: on ? 0 : min(CGFloat(away) * 0.8, 2.6))
            .scaleEffect(on ? 1 : 0.86, anchor: .leading)
            .animation(.spring(response: 0.5, dampingFraction: 0.8), value: index)
            .id(i)
            .contentShape(Rectangle())
            .onTapGesture { MusicStore.shared.seek(to: line.time) }
    }
}

// MARK: - VU meter

/// Warm backlit meter whose needle dances while music plays.
struct VUMeter: View {
    var channel: String
    var playing: Bool
    var seed: Int

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        ZStack {
            shape.fill(RadialGradient(colors: [Color(hex: "#FFF1C9"), Color(hex: "#FFC76B"), Color(hex: "#C8741D")], center: UnitPoint(x: 0.5, y: 0.75), startRadius: 4, endRadius: 128))
                .overlay(shape.fill(Color.black.opacity(playing ? 0 : 0.42))).animation(.easeInOut(duration: 0.7), value: playing)
            Canvas { g, size in
                let c = CGPoint(x: size.width / 2, y: size.height * 1.12), R = size.height * 0.82
                let marks: [(String, Double)] = [("20", 0), ("10", 0.24), ("7", 0.36), ("5", 0.46), ("3", 0.58), ("0", 0.76), ("3", 1)]
                func at(_ k: Double, _ r: CGFloat) -> CGPoint {
                    let a = (-90 - 42 + 84 * k) * Double.pi / 180
                    return CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r)
                }
                func arc(_ from: Double, _ to: Double) -> Path {
                    var p = Path()
                    p.addArc(center: c, radius: R, startAngle: .degrees(-132 + 84 * from), endAngle: .degrees(-132 + 84 * to), clockwise: false)
                    return p
                }
                let ink = Color(hex: "#2A1605"), red = Color(hex: "#C3170B")
                g.stroke(arc(0, 0.76), with: .color(ink), lineWidth: 1.5)
                g.stroke(arc(0.76, 1), with: .color(red), lineWidth: 5)
                for (label, k) in marks {
                    var t = Path()
                    t.move(to: at(k, R)); t.addLine(to: at(k, R + 6))
                    g.stroke(t, with: .color(k >= 0.76 ? red : ink), lineWidth: 1.4)
                    g.draw(Text(label).font(.system(size: 8.5, weight: .bold)).foregroundColor(k >= 0.76 ? red : ink), at: at(k, R + 12.5))
                }
                g.draw(Text("VU").font(.system(size: 17, weight: .bold, design: .serif)).foregroundColor(ink), at: CGPoint(x: size.width / 2, y: size.height * 0.62))
                g.draw(Text(channel).font(.system(size: 7, weight: .heavy)).foregroundColor(ink.opacity(0.65)), at: CGPoint(x: size.width / 2, y: size.height * 0.78))
            }
            VUNeedle(playing: playing, seed: seed)
            shape.fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .topLeading, endPoint: .center))
            shape.strokeBorder(LinearGradient(colors: [Color(white: 0.55), Color(white: 0.1)], startPoint: .top, endPoint: .bottom), lineWidth: 3)
        }
        .clipShape(shape)
        .shadow(color: Color(hex: "#FFB347").opacity(playing ? 0.55 : 0), radius: 14)
        .shadow(color: .black.opacity(0.5), radius: 6, y: 4)
    }
}

struct VUNeedle: NSViewRepresentable {
    var playing: Bool
    var seed: Int
    func makeNSView(context: Context) -> VUNeedleNSView { VUNeedleNSView(seed: seed) }
    func updateNSView(_ v: VUNeedleNSView, context: Context) { v.apply(playing) }
}

final class VUNeedleNSView: LayerHost {
    private let hand = CALayer()
    private let seed: Int
    private var playing = false

    init(seed: Int) {
        self.seed = seed
        super.init(frame: .zero)
        layer?.masksToBounds = true
        hand.backgroundColor = CGColor(red: 0.1, green: 0.05, blue: 0.02, alpha: 1)
        hand.anchorPoint = CGPoint(x: 0.5, y: 1)
        hand.shadowOpacity = 0.35
        hand.shadowRadius = 1.5
        hand.shadowOffset = CGSize(width: 2, height: 2)
        layer?.addSublayer(hand)
    }

    required init?(coder: NSCoder) { fatalError() }

    private static func angle(_ k: Double) -> Double { (-42 + 84 * k) * .pi / 180 }

    func apply(_ on: Bool) { if on != playing { playing = on; restart() } }

    override func arrange() {
        hand.bounds = CGRect(x: 0, y: 0, width: 1.7, height: bounds.height * 0.9)
        hand.position = CGPoint(x: bounds.midX, y: bounds.height * 1.12)
        restart()
    }

    override func restart() {
        let key = "transform.rotation.z", now = (hand.presentation()?.value(forKeyPath: key) as? Double) ?? Self.angle(0)
        hand.removeAnimation(forKey: "dance")
        Self.still { hand.setValue(Self.angle(0.02), forKeyPath: key) }
        guard playing else {
            let fall = CABasicAnimation(keyPath: key)
            fall.fromValue = now
            fall.duration = 0.7
            fall.timingFunction = CAMediaTimingFunction(name: .easeOut)
            hand.add(fall, forKey: "dance")
            return
        }
        // Kicks up on the beat and falls back between beats.
        var x = UInt64(seed) &* 0x9E3779B97F4A7C15 | 1, values: [Double] = [now]
        for i in 0..<26 {
            x ^= x << 13; x ^= x >> 7; x ^= x << 17
            let r = Double(x % 1000) / 1000
            values.append(Self.angle(i % 2 == 0 ? 0.62 + 0.3 * r : 0.3 + 0.28 * r))
        }
        values.append(values[1])
        let a = CAKeyframeAnimation(keyPath: key)
        a.values = values
        a.calculationMode = .cubic
        a.duration = 7.2
        a.autoreverses = true
        a.repeatCount = .infinity
        a.isRemovedOnCompletion = false
        hand.add(a, forKey: "dance")
    }
}

// MARK: - Crate

/// Flip through the records you played last; click one to put it back on.
struct CrateView: View {
    var items: [Played]
    /// Space above the records, so the one under the pointer can rise.
    var headroom: CGFloat = 30
    @Local private var hot: String? = nil

    var body: some View {
        if items.isEmpty {
            EmptyHint(icon: "square.stack.fill", text: "Records you play collect here.")
        } else {
            VStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: -40) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, p in sleeve(i, p) }
                    }
                    .padding(.leading, 6).padding(.trailing, 30).padding(.top, headroom).padding(.bottom, 6)
                }
                .scrollClipDisabled()
                VStack(spacing: 1) {
                    let p = items.first { $0.id == hot }
                    Text(p?.title ?? "Your crate").font(.system(size: 13, weight: .bold)).lineLimit(1)
                    Text(p?.artist ?? "Point at a record, click to play it").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.72), value: hot)
        }
    }

    private func sleeve(_ i: Int, _ p: Played) -> some View {
        let on = hot == p.id
        return Button { MusicStore.shared.play(p) } label: {
            ArtworkView(image: p.cover.flatMap(NSImage.init(data:)), size: 104, radius: 5)
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.white.opacity(on ? 0.6 : 0.2), lineWidth: 1))
                .shadow(color: .black.opacity(0.6), radius: 9, x: 4, y: 5)
                .rotation3DEffect(.degrees(on ? 0 : 42), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.45)
                .scaleEffect(on ? 1.1 : 1).offset(y: on ? -7 : 0)
        }
        .buttonStyle(PressStyle())
        .zIndex(on ? 100 : Double(-i))
        .onHover { if $0 { hot = p.id } else if hot == p.id { hot = nil } }
    }
}
