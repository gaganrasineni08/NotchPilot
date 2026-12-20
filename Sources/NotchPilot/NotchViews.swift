import SwiftUI

/// Notch silhouette: flat top that flares outward into the menu bar, rounded bottom corners.
struct NotchShape: Shape {
    var bottomRadius: CGFloat
    var flare: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(bottomRadius, flare) }
        set { bottomRadius = newValue.first; flare = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        let f = flare
        let br = min(bottomRadius, r.height / 2, (r.width - 2 * f) / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + f, y: r.minY + f), control: CGPoint(x: r.minX + f, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + f, y: r.maxY - br))
        p.addQuadCurve(to: CGPoint(x: r.minX + f + br, y: r.maxY), control: CGPoint(x: r.minX + f, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - f - br, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - f, y: r.maxY - br), control: CGPoint(x: r.maxX - f, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - f, y: r.minY + f))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - f, y: r.minY))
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
            if #available(macOS 26.0, *) {
                Color.clear.glassEffect(.regular.tint(Color.black.opacity(0.55)), in: shape)
            } else {
                shape.fill(.ultraThinMaterial).overlay(shape.fill(Color.black.opacity(0.55)))
            }
        case .tinted:
            shape.fill(.ultraThinMaterial)
                .overlay(shape.fill(LinearGradient(colors: [.black.opacity(0.88), s.accent.opacity(0.32)],
                                                   startPoint: .top, endPoint: .bottom)))
        case .black:
            shape.fill(Color.black)
        }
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

    var shape: NotchShape {
        NotchShape(bottomRadius: c.isExpanded ? s.cornerRadius : (c.hasNotch ? 11 : 14), flare: c.flare)
    }

    var width: CGFloat { c.isExpanded ? s.expandedWidth : c.collapsedWidth }
    var height: CGFloat { c.isExpanded ? s.expandedHeight : c.notchSize.height }

    var body: some View {
        VStack(spacing: 12) {
            island
            if c.isExpanded && c.showContent {
                TabPill()
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.6, anchor: .top).combined(with: .opacity).combined(with: .offset(y: -18)),
                        removal: .scale(scale: 0.8, anchor: .top).combined(with: .opacity)))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.4, dampingFraction: 0.78), value: c.currentActivity())
        .environment(\.colorScheme, .dark)
        .tint(s.accent)
        .opacity(c.hidden ? 0 : 1)
    }

    var island: some View {
        ZStack(alignment: .top) {
            if c.isExpanded {
                IslandMaterial(shape: shape)
                    .overlay(alignment: .top) {
                        // Solid black at the very top so the island melts into the hardware notch.
                        LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                            .frame(height: c.notchSize.height * 1.5)
                            .clipShape(shape)
                    }
                    .overlay(shape.stroke(Color.white.opacity(0.08), lineWidth: 1))
            } else {
                shape.fill(Color.black)
            }
            if c.isExpanded {
                ExpandedView()
                    .opacity(c.showContent ? 1 : 0)
                    .blur(radius: c.showContent ? 0 : 14)
                    .scaleEffect(c.showContent ? 1 : 0.94, anchor: .top)
            } else {
                CollapsedView().transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .shadow(color: .black.opacity(c.isExpanded ? 0.55 : 0), radius: 24, y: 10)
        .scaleEffect(c.hovering && !c.isExpanded ? CGSize(width: 1.07, height: 1.14) : CGSize(width: 1, height: 1), anchor: .top)
        .contentShape(shape)
        .onTapGesture { if !c.isExpanded { c.expand() } }
    }
}

// MARK: - Floating tab bar

struct TabPill: View {
    @ObservedObject var c = NotchController.shared
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var agents = AgentStore.shared
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(s.visibleModules) { m in
                let sel = c.selected == m
                Button { c.select(m) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: m.icon).font(.system(size: 12, weight: .semibold))
                        if sel && s.showTabLabels {
                            Text(m.title).font(.system(size: 12, weight: .semibold)).fixedSize()
                        }
                    }
                    .padding(.horizontal, sel && s.showTabLabels ? 12 : 9)
                    .frame(height: 30)
                    .background {
                        if sel {
                            Capsule().fill(Color.white.opacity(0.16))
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.12)))
                                .matchedGeometryEffect(id: "tab", in: ns)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if m == .agents && !agents.pending.isEmpty {
                            Circle().fill(.orange).frame(width: 7, height: 7).offset(x: -3, y: 3)
                        }
                    }
                    .foregroundStyle(sel ? .white : .white.opacity(0.55))
                    .contentShape(Capsule())
                }
                .buttonStyle(PressStyle())
                .help(m.title)
            }
        }
        .padding(4)
        .background(IslandMaterial(shape: Capsule()))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.1)))
        .shadow(color: .black.opacity(0.4), radius: 12, y: 6)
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
    @ObservedObject var c = NotchController.shared
    @ObservedObject var music = MusicStore.shared
    @ObservedObject var pomodoro = PomodoroStore.shared
    @ObservedObject var timers = TimerStore.shared
    @ObservedObject var calendar = CalendarStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        if let a = c.currentActivity() {
            HStack(spacing: 0) {
                left(a).frame(width: c.wing - 8, alignment: .leading).padding(.leading, c.flare + 12)
                Color.clear.frame(width: c.notchSize.width - 8)
                right(a).frame(width: c.wing - 8, alignment: .trailing).padding(.trailing, c.flare + 12)
            }
            .frame(height: c.notchSize.height)
            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .transition(.opacity)
        }
    }

    @ViewBuilder func left(_ a: LiveActivity) -> some View {
        switch a {
        case .agent:
            Image(systemName: "sparkles").foregroundStyle(.orange).symbolEffect(.pulse)
        case .flash(let f):
            if let img = f.image {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill).frame(width: 22, height: 16)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            } else {
                Image(systemName: f.icon).foregroundStyle(f.color).contentTransition(.symbolEffect(.replace))
            }
        case .timer:
            Image(systemName: "hourglass").foregroundStyle(s.accent).symbolEffect(.pulse)
        case .stopwatch:
            Image(systemName: "stopwatch.fill").foregroundStyle(.cyan)
        case .pomodoro:
            Image(systemName: pomodoro.phase == .focus ? "brain.head.profile" : "cup.and.saucer.fill")
                .foregroundStyle(pomodoro.phase == .focus ? s.accent : .green)
        case .speaking:
            Image(systemName: "speaker.wave.2.fill").foregroundStyle(s.accent).symbolEffect(.variableColor.iterative)
        case .meeting:
            Image(systemName: "video.fill").foregroundStyle(.green)
        case .music:
            ArtworkView(image: music.artwork, size: 21, radius: 6)
        }
    }

    @ViewBuilder func right(_ a: LiveActivity) -> some View {
        switch a {
        case .agent(let n):
            Text(n == 1 ? "Approve" : "\(n) asks").foregroundStyle(.orange)
        case .flash(let f):
            if let level = f.level {
                LevelBar(value: level, color: f.color)
            } else {
                Text(f.text).lineLimit(1)
            }
        case .timer:
            Text(timers.timerText).monospacedDigit().foregroundStyle(s.accent)
        case .stopwatch:
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                Text(TimerStore.format(timers.stopwatchElapsed, tenths: false)).monospacedDigit()
            }
        case .pomodoro:
            Text(pomodoro.remainingText).monospacedDigit()
        case .speaking:
            MusicBars(playing: true, color: s.accent)
        case .meeting:
            Text(calendar.imminentText).lineLimit(1)
        case .music:
            MusicBars(playing: music.isPlaying, color: s.accent)
        }
    }
}

struct LevelBar: View {
    var value: Double
    var color: Color
    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color.white.opacity(0.18))
            Capsule().fill(color).frame(width: 52 * min(max(value, 0), 1))
        }
        .frame(width: 52, height: 5)
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: value)
    }
}

struct MusicBars: View {
    var playing: Bool
    var color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.1, paused: !playing)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(color)
                        .frame(width: 3, height: playing ? 4 + 10 * abs(sin(t * (2.6 + Double(i) * 0.9) + Double(i))) : 3)
                }
            }
            .frame(height: 15)
        }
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
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var battery = BatteryStore.shared
    @ObservedObject var tools = ToolsStore.shared

    var sideWidth: CGFloat { (s.expandedWidth - c.notchSize.width) / 2 - 30 }

    var body: some View {
        VStack(spacing: 8) {
            // Header around the camera housing
            HStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: c.selected.icon).font(.system(size: 11, weight: .bold)).foregroundStyle(s.accent)
                    Text(c.selected.title).font(.system(size: 13, weight: .bold))
                    TimelineView(.everyMinute) { ctx in
                        Text(ctx.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.45))
                    }
                }
                .frame(width: sideWidth, alignment: .leading)
                Spacer(minLength: c.notchSize.width)
                HStack(spacing: 10) {
                    if tools.keepAwake {
                        Image(systemName: "cup.and.saucer.fill").font(.system(size: 11)).foregroundStyle(s.accent)
                            .help("Keep awake is on")
                    }
                    if battery.hasBattery {
                        HStack(spacing: 4) {
                            Text("\(battery.percent)%").monospacedDigit()
                            Image(systemName: battery.symbol)
                                .foregroundStyle(battery.isCharging ? .green : (battery.percent <= 20 ? .red : .white))
                        }
                        .font(.system(size: 11, weight: .semibold))
                    }
                    IconButton(icon: c.pinned ? "pin.fill" : "pin", help: "Keep open") { c.pinned.toggle() }
                    IconButton(icon: "gearshape.fill", help: "Settings") { SettingsWindow.shared.show() }
                }
                .frame(width: sideWidth, alignment: .trailing)
            }
            .frame(height: max(c.notchSize.height - 4, 24))
            .padding(.top, 2)

            ZStack {
                content
                    .id(c.selected)
                    .transition(.asymmetric(
                        insertion: .move(edge: c.tabDirection).combined(with: .opacity),
                        removal: .identity))
            }
            .frame(maxWidth: .infinity)
            .frame(height: max(s.expandedHeight - 58 - max(c.notchSize.height - 28, 0), 80))
            .clipped()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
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
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size, weight: .semibold))
                .frame(width: max(22, size * 1.7), height: max(22, size * 1.7))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .foregroundStyle(.white.opacity(0.88))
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
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.06)))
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

/// Staggered entrance: each widget slides up and fades in a little after the previous one.
struct Stagger: ViewModifier {
    var index: Int
    @ObservedObject var c = NotchController.shared
    func body(content: Content) -> some View {
        content
            .opacity(c.showContent ? 1 : 0)
            .offset(y: c.showContent ? 0 : 14)
            .animation(.spring(response: 0.45, dampingFraction: 0.78).delay(c.showContent ? Double(index) * 0.045 : 0),
                       value: c.showContent)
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
