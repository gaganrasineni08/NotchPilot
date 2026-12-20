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

struct NotchRootView: View {
    @ObservedObject var c = NotchController.shared
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var music = MusicStore.shared
    @ObservedObject var agents = AgentStore.shared
    @ObservedObject var pomodoro = PomodoroStore.shared
    @ObservedObject var calendar = CalendarStore.shared

    var shape: NotchShape {
        NotchShape(bottomRadius: c.isExpanded ? s.cornerRadius : (c.hasNotch ? 10 : 13), flare: c.flare)
    }

    var width: CGFloat { c.isExpanded ? s.expandedWidth : c.collapsedWidth }
    var height: CGFloat { c.isExpanded ? s.expandedHeight : c.notchSize.height }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                background
                if c.isExpanded {
                    ExpandedView()
                        .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.92, anchor: .top)),
                                                removal: .opacity))
                } else {
                    CollapsedView()
                        .transition(.opacity)
                }
            }
            .frame(width: width, height: height)
            .clipShape(shape)
            .shadow(color: .black.opacity(c.isExpanded ? 0.45 : 0), radius: 18, y: 8)
            .contentShape(shape)
            .onTapGesture { if !c.isExpanded { c.expand() } }
            .opacity(c.hidden ? 0 : 1)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.42, dampingFraction: 0.8), value: c.isExpanded)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: c.currentActivity())
        .environment(\.colorScheme, .dark)
        .tint(s.accent)
    }

    @ViewBuilder var background: some View {
        if c.isExpanded {
            switch s.style {
            case .liquid:
                if #available(macOS 26.0, *) {
                    Color.clear
                        .glassEffect(.regular.tint(Color.black.opacity(0.42)), in: shape)
                        .overlay(alignment: .top) { topFade }
                } else {
                    shape.fill(.ultraThinMaterial).overlay(shape.fill(Color.black.opacity(0.45)))
                        .overlay(alignment: .top) { topFade }
                }
            case .tinted:
                shape.fill(.ultraThinMaterial)
                    .overlay(shape.fill(LinearGradient(colors: [.black.opacity(0.85), s.accent.opacity(0.35)],
                                                       startPoint: .top, endPoint: .bottom)))
            case .black:
                shape.fill(Color.black)
            }
        } else {
            shape.fill(Color.black)
        }
    }

    /// Keeps the camera area solid black so the glass blends into the hardware notch.
    var topFade: some View {
        LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
            .frame(height: c.notchSize.height * 1.4)
    }
}

// MARK: - Collapsed (live activities)

struct CollapsedView: View {
    @ObservedObject var c = NotchController.shared
    @ObservedObject var music = MusicStore.shared
    @ObservedObject var pomodoro = PomodoroStore.shared
    @ObservedObject var calendar = CalendarStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        if let a = c.currentActivity() {
            HStack(spacing: 0) {
                left(a).frame(width: c.wing - 6, alignment: .leading).padding(.leading, c.flare + 10)
                Color.clear.frame(width: c.notchSize.width - 8)
                right(a).frame(width: c.wing - 6, alignment: .trailing).padding(.trailing, c.flare + 10)
            }
            .frame(height: c.notchSize.height)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
        }
    }

    @ViewBuilder func left(_ a: LiveActivity) -> some View {
        switch a {
        case .agent:
            Image(systemName: "sparkles").foregroundStyle(.orange).symbolEffect(.pulse)
        case .flash(let f):
            Image(systemName: f.icon).foregroundStyle(f.color)
        case .pomodoro:
            Image(systemName: pomodoro.phase == .focus ? "brain.head.profile" : "cup.and.saucer.fill")
                .foregroundStyle(pomodoro.phase == .focus ? .red : .green)
        case .meeting:
            Image(systemName: "video.fill").foregroundStyle(.green)
        case .music:
            ArtworkView(image: music.artwork, size: 20, radius: 5)
        }
    }

    @ViewBuilder func right(_ a: LiveActivity) -> some View {
        switch a {
        case .agent(let n):
            Text(n == 1 ? "Approve" : "\(n) asks").foregroundStyle(.orange)
        case .flash(let f):
            Text(f.text).lineLimit(1)
        case .pomodoro:
            Text(pomodoro.remainingText).monospacedDigit()
        case .meeting:
            Text(calendar.imminentText).lineLimit(1)
        case .music:
            MusicBars(playing: music.isPlaying, color: s.accent)
        }
    }
}

struct MusicBars: View {
    var playing: Bool
    var color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.12, paused: !playing)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(color)
                        .frame(width: 3, height: playing ? 4 + 9 * abs(sin(t * (3 + Double(i)) + Double(i))) : 3)
                }
            }
            .frame(height: 14)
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
                    LinearGradient(colors: [.purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note").font(.system(size: size * 0.45)).foregroundStyle(.white)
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
    @ObservedObject var agents = AgentStore.shared

    var sideWidth: CGFloat { (s.expandedWidth - c.notchSize.width) / 2 - 22 }

    /// Tabs that fit left of the notch; the rest go to its right, before the controls.
    var leftCapacity: Int { max(Int((sideWidth + 4) / 30), 1) }
    var leftTabs: [Module] { Array(s.visibleModules.prefix(leftCapacity)) }
    var rightTabs: [Module] { Array(s.visibleModules.dropFirst(leftCapacity)) }

    func tab(_ m: Module) -> some View {
        TabButton(module: m, selected: c.selected == m, badge: m == .agents && !agents.pending.isEmpty)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                HStack(spacing: 4) {
                    ForEach(leftTabs) { tab($0) }
                }
                .frame(width: sideWidth, alignment: .leading)
                Spacer(minLength: c.notchSize.width)
                HStack(spacing: 10) {
                    if !rightTabs.isEmpty {
                        HStack(spacing: 4) { ForEach(rightTabs) { tab($0) } }
                    }
                    if battery.hasBattery && rightTabs.count < 3 {
                        HStack(spacing: 3) {
                            Text("\(battery.percent)%").monospacedDigit()
                            Image(systemName: battery.symbol)
                                .foregroundStyle(battery.isCharging ? .green : (battery.percent <= 20 ? .red : .white))
                        }
                        .font(.system(size: 11, weight: .medium))
                    }
                    IconButton(icon: c.pinned ? "pin.fill" : "pin", help: "Keep open") { c.pinned.toggle() }
                    IconButton(icon: "gearshape", help: "Settings") { SettingsWindow.shared.show() }
                }
                .frame(width: sideWidth, alignment: .trailing)
            }
            .frame(height: max(c.notchSize.height - 4, 24))
            .padding(.top, 2)

            Group {
                switch c.selected {
                case .music: MusicView()
                case .calendar: CalendarView()
                case .tray: TrayView()
                case .converter: ConverterView()
                case .clipboard: ClipboardView()
                case .pomodoro: PomodoroView()
                case .todos: TodosView()
                case .camera: CameraView()
                case .agents: AgentsView()
                case .stats: StatsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .id(c.selected)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 16)
        .foregroundStyle(.white)
    }
}

struct TabButton: View {
    var module: Module
    var selected: Bool
    var badge: Bool
    @ObservedObject var c = NotchController.shared

    var body: some View {
        Button { c.selected = module } label: {
            Image(systemName: module.icon)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 26, height: 22)
                .background(selected ? Color.white.opacity(0.18) : .clear, in: Capsule())
                .overlay(alignment: .topTrailing) {
                    if badge { Circle().fill(.orange).frame(width: 6, height: 6) }
                }
                .foregroundStyle(selected ? .white : .white.opacity(0.6))
        }
        .buttonStyle(.plain)
        .help(module.title)
    }
}

struct IconButton: View {
    var icon: String
    var help: String = ""
    var size: CGFloat = 12
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size, weight: .semibold))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(0.85))
        .help(help)
    }
}

/// A rounded "card" used by the modules.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct EmptyHint: View {
    var icon: String
    var text: String
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 22)).foregroundStyle(.white.opacity(0.5))
            Text(text).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
