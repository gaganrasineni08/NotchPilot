import SwiftUI

/// The island's outline. Closed, it is the notch with short wings. Open, a neck exactly as wide as the notch crosses the
/// menu bar and a wide body hangs below it, joined by liquid curves. It is drawn centred at the top of a fixed frame,
/// so nothing has to be laid out again while it moves.
struct IslandShape: Shape {
    /// Width at the very top, inside the menu bar.
    var neck: CGFloat
    /// Width below the menu bar.
    var spread: CGFloat
    var height: CGFloat
    var radius: CGFloat
    /// Little outward curve where the closed notch meets the top of the screen.
    var flare: CGFloat
    var neckHeight: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>>> {
        get { .init(.init(neck, spread), .init(height, .init(radius, flare))) }
        set {
            neck = newValue.first.first; spread = newValue.first.second
            height = newValue.second.first; radius = newValue.second.second.first; flare = newValue.second.second.second
        }
    }

    func path(in r: CGRect) -> Path {
        let cx = r.midX, top = r.minY, h = max(height, 4), n = max(neck, 8) / 2, f = max(flare, 0)
        let below = h - neckHeight, b = max(spread / 2, n), shoulder = b - n
        var p = Path()

        // Everything is drawn down the left side, then mirrored up the right.
        func pt(_ dx: CGFloat, _ y: CGFloat, _ side: CGFloat) -> CGPoint { CGPoint(x: cx + dx * side, y: top + y) }

        if below < 1 || shoulder < 0.5 {
            let w = below < 1 ? n : max(n, b), br = min(radius, h / 2, w)
            p.move(to: pt(n + f, 0, -1))
            p.addQuadCurve(to: pt(n, f, -1), control: pt(n, 0, -1))
            p.addLine(to: pt(n, h - br, -1))
            p.addQuadCurve(to: pt(n - br, h, -1), control: pt(n, h, -1))
            p.addLine(to: pt(n - br, h, 1))
            p.addQuadCurve(to: pt(n, h - br, 1), control: pt(n, h, 1))
            p.addLine(to: pt(n, f, 1))
            p.addQuadCurve(to: pt(n + f, 0, 1), control: pt(n, 0, 1))
            p.closeSubpath()
            return p
        }

        let hollow = min(16, shoulder / 2, neckHeight / 2)
        let tr = min(radius * 0.9, shoulder - hollow, below / 2)
        let br = min(radius, below - tr, b)
        let nh = neckHeight
        p.move(to: pt(n + f, 0, -1))
        p.addQuadCurve(to: pt(n, f, -1), control: pt(n, 0, -1))
        p.addLine(to: pt(n, nh - hollow, -1))
        p.addQuadCurve(to: pt(n + hollow, nh, -1), control: pt(n, nh, -1))
        p.addLine(to: pt(b - tr, nh, -1))
        p.addQuadCurve(to: pt(b, nh + tr, -1), control: pt(b, nh, -1))
        p.addLine(to: pt(b, h - br, -1))
        p.addQuadCurve(to: pt(b - br, h, -1), control: pt(b, h, -1))
        p.addLine(to: pt(b - br, h, 1))
        p.addQuadCurve(to: pt(b, h - br, 1), control: pt(b, h, 1))
        p.addLine(to: pt(b, nh + tr, 1))
        p.addQuadCurve(to: pt(b - tr, nh, 1), control: pt(b, nh, 1))
        p.addLine(to: pt(n + hollow, nh, 1))
        p.addQuadCurve(to: pt(n, nh - hollow, 1), control: pt(n, nh, 1))
        p.addLine(to: pt(n, f, 1))
        p.addQuadCurve(to: pt(n + f, 0, 1), control: pt(n, 0, 1))
        p.closeSubpath()
        return p
    }
}

/// Glass/black material used by the island and the tab pill.
struct IslandMaterial<S: Shape>: View {
    var shape: S
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        switch s.style {
        case .liquid:
            // Clear enough to see the wallpaper bend through it, dark enough to read white text on a white window.
            let dark = 0.62 - 0.5 * s.glassClarity
            // Apple's tools before version 26 don't know Liquid Glass at all.
            #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                Color.clear.glassEffect(.regular.tint(.black.opacity(dark)), in: shape)
            } else {
                shape.fill(.ultraThinMaterial).overlay(shape.fill(Color.black.opacity(dark)))
            }
            #else
            shape.fill(.ultraThinMaterial).overlay(shape.fill(Color.black.opacity(dark)))
            #endif
        case .tinted:
            shape.fill(.ultraThinMaterial)
                .overlay(shape.fill(LinearGradient(colors: [.black.opacity(0.62), s.accent.opacity(0.32)],
                                                   startPoint: .top, endPoint: .bottom)))
        case .black:
            shape.fill(Color.black)
        }
    }
}

/// A pane of glass laid on the island: what one group of controls sits on.
struct GlassPanel: ViewModifier {
    var radius: CGFloat = 18
    var tint: Color?
    /// Light along the lower edge.
    var glow: Color?
    @ObservedObject var s = AppSettings.shared

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .clipShape(shape)
            .background { pane(shape) }
            .overlay {
                shape.strokeBorder(LinearGradient(stops: [.init(color: .white.opacity(0.55), location: 0), .init(color: .white.opacity(0.12), location: 0.3),
                                                          .init(color: .white.opacity(0.06), location: 0.7), .init(color: (glow ?? .white).opacity(glow == nil ? 0.28 : 0.75), location: 1)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }

    @ViewBuilder private func pane(_ shape: RoundedRectangle) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), s.style == .liquid {
            Color.clear.glassEffect(.clear.tint((tint ?? .black).opacity(tint == nil ? 0.2 : 0.38)), in: shape)
        } else { plain(shape) }
        #else
        plain(shape)
        #endif
    }

    private func plain(_ shape: RoundedRectangle) -> some View {
        shape.fill(Color.white.opacity(0.07)).overlay(shape.fill((tint ?? .clear).opacity(0.3)))
    }
}

extension View {
    func glassPanel(_ radius: CGFloat = 18, tint: Color? = nil, glow: Color? = nil) -> some View { modifier(GlassPanel(radius: radius, tint: tint, glow: glow)) }
}

/// A shape with a hole: used to paint shadows and glows only *outside* the island, so they never muddy the glass.
struct Outside<S: Shape>: Shape {
    var shape: S
    var reach: CGFloat = 90

    var animatableData: S.AnimatableData {
        get { shape.animatableData }
        set { shape.animatableData = newValue }
    }

    func path(in r: CGRect) -> Path {
        var p = Path(r.insetBy(dx: -reach, dy: -reach))
        p.addPath(shape.path(in: r))
        return p
    }
}

struct OuterGlow<S: Shape>: View {
    var shape: S
    var color: Color
    var radius: CGFloat
    var y: CGFloat = 0

    var body: some View {
        shape.fill(color).blur(radius: radius).offset(y: y)
            .mask(Outside(shape: shape).fill(style: FillStyle(eoFill: true)))
            .allowsHitTesting(false)
    }
}

/// The band of light that runs around the edge while the island opens. It is drawn with the outline itself, so it grows and
/// springs along with it. It has to be there from the start for that, which costs nothing while it is off.
struct OpeningBand: View {
    var shape: IslandShape
    var colors: [Color]
    var on: Bool
    var turning: Bool

    var body: some View {
        TimelineView(.animation(paused: !turning)) { t in
            let angle = Angle.degrees((t.date.timeIntervalSinceReferenceDate * 300).truncatingRemainder(dividingBy: 360))
            let paint = AngularGradient(colors: colors + [colors[0]], center: .center, angle: angle)
            ZStack {
                shape.stroke(paint, lineWidth: 10).blur(radius: 10).opacity(0.75)
                shape.stroke(paint, lineWidth: 2.2)
            }
        }
        .opacity(on ? 1 : 0)
        .allowsHitTesting(false)
    }
}

struct NotchRootView: View {
    @ObservedObject var c = NotchController.shared
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var music = MusicStore.shared
    @ObservedObject var agents = AgentStore.shared
    @ObservedObject var pomodoro = PomodoroStore.shared
    @ObservedObject var timers = TimerStore.shared
    @ObservedObject var text = TextToolStore.shared
    @ObservedObject var calendar = CalendarStore.shared
    @ObservedObject var converter = ConverterStore.shared
    @ObservedObject var sound = SoundStore.shared

    var shape: IslandShape {
        let closed = c.collapsedWidth - 2 * c.flare, notch = c.notchSize.width
        return IslandShape(neck: c.openH ? notch : closed,
                           spread: c.openW ? c.bodySize.width : (c.openH ? notch + 90 : closed),
                           height: c.openH ? c.neckHeight + c.bodySize.height : c.notchSize.height,
                           radius: c.openH ? s.cornerRadius : (c.hasNotch ? 11 : 14),
                           flare: c.openH || c.wingWidth == 0 ? 0 : c.flare,
                           neckHeight: c.neckHeight)
    }

    /// The island is laid out once at its open size; only the outline moves.
    var frame: CGSize { CGSize(width: c.islandWidth, height: c.neckHeight + s.expandedHeight) }

    /// The light inside the island takes its colours from whatever is going on.
    var palette: [Color] {
        if c.dropMode { return [Color(hex: "#27D3FF"), Color(hex: "#5B7BFF"), Color(hex: "#B55CFF")] }
        if !agents.pending.isEmpty { return [Color(hex: "#FFB020"), Color(hex: "#FF5E3A"), Color(hex: "#FFD84D")] }
        if music.isPlaying, !music.palette.isEmpty { return music.palette }
        return s.ambientPalette
    }

    var body: some View {
        VStack(spacing: 10) {
            island
            if c.isExpanded && c.showContent && !c.dropMode {
                TabDock()
                    .transition(.asymmetric(
                        insertion: .opacity,
                        removal: .scale(scale: 0.7, anchor: .top).combined(with: .opacity).combined(with: .offset(y: -22))))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.42, dampingFraction: 0.74), value: c.currentActivity())
        .environment(\.colorScheme, .dark)
        .tint(s.accent)
        .opacity(c.hidden ? 0 : 1)
    }

    var island: some View {
        ZStack(alignment: .top) {
            background
            if c.contentMounted {
                ExpandedView()
                    .padding(.top, c.neckHeight)
                    .opacity(c.showContent ? 1 : 0)
            }
            if !c.openH, let a = c.currentActivity() {
                CollapsedView(a: a).transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .frame(width: frame.width, height: frame.height, alignment: .top)
        .clipShape(shape)
        .overlay { edge }
        .background { glow }
        .scaleEffect(c.hovering && !c.isExpanded ? CGSize(width: 1.07, height: 1.16) : CGSize(width: 1, height: 1), anchor: .top)
        .contentShape(shape)
        .onTapGesture { if !c.isExpanded { c.expand() } }
        // Catches drops that miss a card, and keeps the window registered for drags before the shelf appears.
        .onDrop(of: [.fileURL, .image, .plainText, .url], isTargeted: nil) { providers in
            DropAction.all(for: c.dropKind).first?.perform(providers)
            return true
        }
    }

    var background: some View {
        ZStack(alignment: .top) {
            shape.fill(Color.black).opacity(c.openH && s.style != .black ? 0 : 1)
            if c.contentMounted {
                if s.style != .black { IslandMaterial(shape: shape) }
                Backdrop(palette: palette)
                    .frame(width: c.bodySize.width, height: c.bodySize.height)
                    // Starts a little too large and settles, so the edges stay covered while the outline springs past its size.
                    .scaleEffect(c.settled ? 1 : 1.08, anchor: .top)
                    .padding(.top, c.neckHeight)
                    .opacity(c.openH ? 1 : 0)
                // The body melts into the black of the notch it hangs from.
                VStack(spacing: 0) {
                    Color.black.frame(height: c.neckHeight + 1)
                    EllipticalGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.75), location: 0.4),
                                               .init(color: .black.opacity(0), location: 1)], center: .top, startRadiusFraction: 0, endRadiusFraction: 0.5)
                        .frame(width: c.notchSize.width * 2.6, height: 90)
                }
            }
        }
    }

    /// Rim light, plus the band of colour that runs around the edge on opening, drops and agent requests.
    var edge: some View {
        ZStack {
            let neck = c.neckHeight / max(frame.height, 1)
            shape.stroke(LinearGradient(stops: [.init(color: .white.opacity(0), location: neck * 0.7), .init(color: .white.opacity(0.24), location: neck + 0.02),
                                                .init(color: .white.opacity(0.07), location: 0.55), .init(color: .white.opacity(0.32), location: 1)],
                                        startPoint: .top, endPoint: .bottom), lineWidth: 1)
                .opacity(c.openH ? 1 : 0)
            Group {
                OpeningBand(shape: shape, colors: glowBand, on: c.sweep, turning: c.sweeping)
                if c.contentMounted && c.settled && (c.dropMode || (!agents.pending.isEmpty && c.isExpanded)) {
                    BorderGlow(shape: shape, colors: glowBand, width: 2, speed: 90).transition(.opacity)
                }
            }
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0.16), .init(color: .black, location: 0.3)],
                                 startPoint: .top, endPoint: .bottom).padding(-40))
        }
        .allowsHitTesting(false)
    }

    var glowBand: [Color] { [palette[0], .white, palette[1 % palette.count], palette[2 % palette.count]] }

    @ViewBuilder var glow: some View {
        if c.contentMounted {
            OuterGlow(shape: shape, color: .black.opacity(0.62), radius: 26, y: 12).opacity(c.openH ? 1 : 0)
        }
        if let a = c.currentActivity(), !c.openH {
            // A coloured light under the notch while something is going on.
            OuterGlow(shape: shape, color: activityColor(a), radius: a == .dropHint ? 13 : 9, y: a == .dropHint ? 5 : 2)
                .opacity(a == .dropHint ? 0.95 : 0.6)
                .transition(.opacity)
        }
    }

    func activityColor(_ a: LiveActivity) -> Color {
        switch a {
        case .agent: return .orange
        case .flash(let f): return f.color
        case .dropHint: return Color(hex: "#37B6FF")
        case .timer, .converting, .speaking: return s.accent
        case .pomodoro: return pomodoro.phase == .focus ? s.accent : .green
        case .stopwatch: return .cyan
        case .meeting: return .green
        case .micMuted: return .red
        case .music: return music.palette.first ?? s.accent
        }
    }
}

/// Small press-down scale for every button in the island.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Collapsed (live activities)

struct CollapsedView: View {
    var a: LiveActivity
    @ObservedObject var c = NotchController.shared
    @ObservedObject var music = MusicStore.shared
    @ObservedObject var pomodoro = PomodoroStore.shared
    @ObservedObject var timers = TimerStore.shared
    @ObservedObject var calendar = CalendarStore.shared
    @ObservedObject var converter = ConverterStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        HStack(spacing: 0) {
            left(a).frame(width: c.wingWidth - 8, alignment: .leading).padding(.leading, c.flare + 12)
            Color.clear.frame(width: c.notchSize.width - 8)
            right(a).frame(width: c.wingWidth - 8, alignment: .trailing).padding(.trailing, c.flare + 12)
        }
        .frame(height: c.notchSize.height)
        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
        .foregroundStyle(.white)
    }

    @ViewBuilder func left(_ a: LiveActivity) -> some View {
        switch a {
        case .agent:
            Image(systemName: "sparkles").foregroundStyle(.orange).symbolEffect(.pulse)
        case .flash(let f):
            HStack(spacing: 7) {
                if let img = f.image {
                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fill).frame(width: 22, height: 16)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                } else {
                    Image(systemName: f.icon).foregroundStyle(f.color).contentTransition(.symbolEffect(.replace))
                }
                if f.wide { Text(f.text).lineLimit(1).truncationMode(.tail) }
            }
        case .dropHint:
            HStack(spacing: 7) {
                Image(systemName: "tray.and.arrow.down.fill").foregroundStyle(Color(hex: "#5CC8FF")).symbolEffect(.pulse)
                Text("Drop here").fixedSize()
            }
        case .timer:
            ProgressRing(progress: 1 - timers.timerProgress, colors: [s.accent.opacity(0.6), s.accent], lineWidth: 3)
                .frame(width: 18, height: 18)
        case .stopwatch:
            Image(systemName: "stopwatch.fill").foregroundStyle(.cyan)
        case .pomodoro:
            ZStack {
                ProgressRing(progress: 1 - pomodoro.progress, colors: [focusColor.opacity(0.6), focusColor], lineWidth: 2.6)
                Image(systemName: pomodoro.phase == .focus ? "brain.fill" : "cup.and.saucer.fill")
                    .font(.system(size: 8, weight: .bold)).foregroundStyle(focusColor)
            }
            .frame(width: 22, height: 22)
        case .converting:
            Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(s.accent).symbolEffect(.pulse)
        case .speaking:
            Image(systemName: "speaker.wave.2.fill").foregroundStyle(s.accent).symbolEffect(.variableColor.iterative)
        case .meeting:
            Image(systemName: "video.fill").foregroundStyle(.green)
        case .micMuted:
            Image(systemName: "mic.slash.fill").foregroundStyle(.red)
        case .music:
            ArtworkView(image: music.artwork, size: 21, radius: 6)
        }
    }

    var focusColor: Color { pomodoro.phase == .focus ? s.accent : .green }

    @ViewBuilder func right(_ a: LiveActivity) -> some View {
        switch a {
        case .agent(let n):
            Text(n == 1 ? "Approve" : "\(n) asks").foregroundStyle(.orange)
        case .flash(let f):
            if let level = f.level {
                LevelBar(value: level, color: f.color)
            } else if f.wide {
                HStack(spacing: 7) {
                    if let d = f.detail { Text(d).lineLimit(1).foregroundStyle(.white.opacity(0.75)) }
                    if let r = f.ring {
                        ProgressRing(progress: r, colors: [ringColor(r).opacity(0.7), ringColor(r)], lineWidth: 3).frame(width: 18, height: 18)
                    }
                }
            } else {
                Text(f.text).lineLimit(1)
            }
        case .dropHint:
            Image(systemName: "arrow.down").foregroundStyle(Color(hex: "#5CC8FF")).symbolEffect(.pulse)
        case .timer:
            Text(timers.timerText).monospacedDigit().foregroundStyle(s.accent)
        case .stopwatch:
            Every(0.5, on: timers.stopwatchRunning) {
                Text(TimerStore.format(timers.stopwatchElapsed, tenths: false)).monospacedDigit()
            }
        case .pomodoro:
            Text(pomodoro.remainingText).monospacedDigit()
        case .converting:
            ProgressRing(progress: converter.progress, colors: [s.accent.opacity(0.6), s.accent], lineWidth: 3).frame(width: 18, height: 18)
        case .speaking:
            MusicBars(playing: true, colors: [s.accent])
        case .meeting:
            Text(calendar.imminentText).lineLimit(1)
        case .micMuted:
            Text("Muted").foregroundStyle(.red)
        case .music:
            MusicBars(playing: music.isPlaying, colors: music.palette.isEmpty ? [s.accent] : music.palette)
        }
    }

    private func ringColor(_ v: Double) -> Color { v <= 0.2 ? .red : .green }
}

struct LevelBar: View {
    var value: Double
    var color: Color
    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color.white.opacity(0.18))
            Capsule().fill(color).frame(width: 56 * min(max(value, 0), 1))
        }
        .frame(width: 56, height: 6)
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: value)
    }
}

struct ArtworkView: View {
    var image: NSImage?
    var size: CGFloat
    var radius: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    LinearGradient(colors: [Color(hex: "#FF6B6B"), Color(hex: "#7B5CFF")],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note").font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

// MARK: - Expanded

struct ExpandedView: View {
    @ObservedObject var c = NotchController.shared

    var body: some View {
        ZStack {
            if c.dropMode {
                VStack(spacing: 10) {
                    Text(c.dropKind == .files ? "What should I do with it?" : "What should I do with this text?")
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(.white.opacity(0.8))
                    DropShelf()
                }
                .transition(.asymmetric(insertion: .opacity, removal: .modifier(active: SlideBlur(x: 0, blur: 12, opacity: 0),
                                                                                 identity: SlideBlur(x: 0, blur: 0, opacity: 1))))
            } else {
                content
                    .id(c.selected)
                    .transition(.slideBlur(c.tabDirection))
            }
        }
        .padding(.horizontal, 20).padding(.top, 15).padding(.bottom, 17)
        .frame(width: c.bodySize.width, height: c.bodySize.height)
        .foregroundStyle(.white)
    }

    @ViewBuilder var content: some View {
        switch c.selected {
        case .home: HomeView()
        case .music: MusicView()
        case .calendar: CalendarView()
        case .weather: WeatherView()
        case .tray: TrayView()
        case .converter: ConverterView()
        case .text: TextToolView()
        case .clipboard: ClipboardView()
        case .pomodoro: TimersView()
        case .todos: TodosView()
        case .camera: CameraView()
        case .agents: AgentsView()
        case .stats: StatsView()
        case .tools: ToolsView()
        }
    }
}

// MARK: - Shared components

struct IconButton: View {
    var icon: String
    var help: String = ""
    var size: CGFloat = 12
    var color: Color = .white.opacity(0.88)
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: max(22, size * 1.7), height: max(22, size * 1.7))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .foregroundStyle(color)
        .help(help)
    }
}

/// Round glass control button (play/pause etc.).
struct RoundButton: View {
    var icon: String
    var size: CGFloat = 34
    var tint: Color = .white.opacity(0.12)
    var fg: Color = .white
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size * 0.4, weight: .bold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size, height: size)
                .background(tint, in: Circle())
                .foregroundStyle(fg)
        }
        .buttonStyle(PressStyle())
    }
}

/// Capsule button used across widgets ("Start Timer", "Read aloud" …).
struct PillButton: View {
    var title: String
    var icon: String? = nil
    var color: Color
    var filled = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 11, weight: .bold)) }
                Text(title).font(.system(size: 12.5, weight: .bold)).lineLimit(1).fixedSize()
            }
            .padding(.horizontal, 14)
            .frame(height: 30)
            .background(filled ? color.opacity(0.22) : Color.white.opacity(0.08), in: Capsule())
            .overlay(Capsule().strokeBorder(filled ? color.opacity(0.35) : Color.white.opacity(0.08)))
            .foregroundStyle(filled ? color : .white.opacity(0.85))
        }
        .buttonStyle(PressStyle())
    }
}

/// A rounded "card" used by the modules.
struct Card<Content: View>: View {
    var padding: CGFloat = 12
    var tint: Color? = nil
    @ViewBuilder var content: Content
    var body: some View {
        GlowCard(tint: tint, padding: padding, radius: 18) { content }
    }
}

struct EmptyHint: View {
    var icon: String
    var text: String
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 22, weight: .medium)).foregroundStyle(.white.opacity(0.45))
            Text(text).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Small uppercase caption above a widget.
struct WidgetLabel: View {
    var text: String
    var body: some View {
        Text(text.uppercased()).font(.system(size: 9.5, weight: .bold)).tracking(0.8)
            .foregroundStyle(.white.opacity(0.4))
    }
}

/// Staggered entrance: cards pour out of the notch one after another and sharpen as they land.
struct Stagger: ViewModifier {
    var index: Int
    @ObservedObject var c = NotchController.shared
    @Local private var appeared = false

    func body(content: Content) -> some View {
        let on = c.showContent && appeared
        content
            .scaleEffect(on ? 1 : 0.82, anchor: .top)
            .offset(y: on ? 0 : -26)
            .blur(radius: on ? 0 : 9)
            .opacity(on ? 1 : 0)
            .animation(.spring(response: 0.5, dampingFraction: 0.72).delay(on ? Double(index) * 0.05 : 0), value: on)
            .onAppear { appeared = true }
    }
}

extension View {
    func stagger(_ i: Int) -> some View { modifier(Stagger(index: i)) }
}

struct VDivider: View {
    var body: some View {
        Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1).padding(.vertical, 8)
    }
}
