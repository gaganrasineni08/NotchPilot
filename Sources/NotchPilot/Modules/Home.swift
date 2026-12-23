import SwiftUI
import AppKit

/// A row of small windows into the other tabs, each with its own light and material.
struct HomeView: View {
    @ObservedObject var s = AppSettings.shared
    private let gap: CGFloat = 11

    static func width(_ w: HomeWidget) -> CGFloat {
        switch w {
        case .music: return 300
        case .calendar: return 184
        case .timer: return 158
        case .stats: return 196
        case .weather: return 150
        case .sound: return 150
        }
    }

    /// Widgets in order, keeping only as many as fit the island's width.
    func fitting(_ width: CGFloat) -> [HomeWidget] {
        var used: CGFloat = 0
        var out: [HomeWidget] = []
        for w in HomeWidget.allCases where s.homeWidgets.contains(w) {
            let need = Self.width(w) + (out.isEmpty ? 0 : gap)
            if used + need > width { continue }
            used += need
            out.append(w)
        }
        return out
    }

    var body: some View {
        GeometryReader { g in
            let widgets = fitting(g.size.width)
            if widgets.isEmpty {
                EmptyHint(icon: "square.grid.2x2", text: "Pick widgets for Home in Settings → Home")
            } else {
                // Spare width goes to Now Playing, or is shared out when it is switched off.
                let flexible = widgets.contains(.music)
                HStack(spacing: gap) {
                    ForEach(Array(widgets.enumerated()), id: \.element) { i, w in
                        card(w)
                            .frame(minWidth: Self.width(w), maxWidth: w == .music || !flexible ? .infinity : Self.width(w), maxHeight: .infinity)
                            .stagger(i)
                    }
                }
                .frame(width: g.size.width, height: g.size.height)
            }
        }
    }

    @ViewBuilder func card(_ w: HomeWidget) -> some View {
        switch w {
        case .music: NowPlayingCard()
        case .calendar: ClockCard()
        case .timer: FocusCard()
        case .stats: PerformanceCard()
        case .weather: WeatherCard()
        case .sound: SoundCard()
        }
    }
}

/// A small window into one of the worlds. It lifts under the pointer.
struct WorldCard<Back: View, Content: View>: View {
    var padding: CGFloat = 13
    var onTap: (() -> Void)?
    var back: Back
    var content: Content
    @Local private var hover = false

    init(padding: CGFloat = 13, onTap: (() -> Void)? = nil, @ViewBuilder back: () -> Back, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.onTap = onTap
        self.back = back()
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { back.allowsHitTesting(false) }
            .background(Color.white.opacity(hover ? 0.08 : 0))
            .glassPanel(22)
            .contentShape(shape)
            .scaleEffect(hover ? 1.018 : 1)
            .offset(y: hover ? -2 : 0)
            .onHover { hover = $0 }
            .animation(.spring(response: 0.32, dampingFraction: 0.65), value: hover)
            .zIndex(hover ? 1 : 0)
            .tappable(onTap)
    }
}

// MARK: - Now playing

struct NowPlayingCard: View {
    @ObservedObject var m = MusicStore.shared

    private var colors: [Color] { m.palette.isEmpty ? [Color(hex: "#FF5C8A"), Color(hex: "#7B5CFF")] : m.palette }

    var body: some View {
        WorldCard(padding: 14, onTap: { NotchController.shared.select(.music) }) {
            ZStack {
                if let h = m.haze ?? Haze.lamplight { DriftingImage(image: h).opacity(0.5) } else { LinearGradient(colors: [colors[0].opacity(0.55), colors[1 % colors.count].opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing) }
                LinearGradient(colors: [.black.opacity(0.08), .black.opacity(0.28)], startPoint: .top, endPoint: .bottom)
            }
        } content: {
            if let t = m.track { playing(t) } else { idle }
        }
    }

    private func playing(_ t: TrackInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 15) {
                MiniPlayer(art: m.artwork, colors: colors, playing: m.isPlaying).frame(width: 138, height: 118)
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.title).font(.system(size: 17, weight: .heavy)).lineLimit(2).minimumScaleFactor(0.8)
                    Text(t.artist).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                    Spacer(minLength: 0)
                    HStack(spacing: 3) {
                        RoundButton(icon: "backward.fill", size: 32, tint: .clear) { m.previous() }
                        RoundButton(icon: m.isPlaying ? "pause.fill" : "play.fill", size: 40, tint: .white, fg: .black) { m.playPause() }
                        RoundButton(icon: "forward.fill", size: 32, tint: .clear) { m.next() }
                    }
                    .offset(x: -6)
                }
                .shadow(color: .black.opacity(0.35), radius: 4, y: 1)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 118)
            Spacer(minLength: 0)
            TrackProgress(track: t, colors: colors)
            LyricTicker(color: colors[0])
        }
    }

    private var idle: some View {
        HStack(spacing: 16) {
            MiniPlayer(art: nil, colors: colors, playing: false).frame(width: 138, height: 118)
            VStack(alignment: .leading, spacing: 4) {
                Text("Put a record on").font(.system(size: 17, weight: .heavy))
                Text("Press play and the cover, its colours and the lyrics land here.").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
                ForEach(MusicStore.installed, id: \.bundle) { p in
                    PillButton(title: p.name, icon: p.name == "Spotify" ? "dot.radiowaves.left.and.right" : "music.note", color: p.name == "Spotify" ? .green : Color(hex: "#FF8FA9")) { MusicStore.launch(p.bundle) }
                }
                .padding(.top, 5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The record player from the Music tab, shrunk to a tile.
struct MiniPlayer: View {
    var art: NSImage?
    var colors: [Color]
    var playing: Bool

    var body: some View {
        ZStack {
            LinearGradient(colors: [.white.opacity(0.2), .white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing).glassPanel(14)
            Circle().fill(AngularGradient(colors: [0.85, 0.35, 0.7, 0.3, 0.8, 0.4, 0.85].map { Color(white: $0) }, center: .center)).frame(width: 108, height: 108).offset(x: -10)
                .shadow(color: playing ? colors[0].opacity(0.8) : .clear, radius: 12)
            RecordDisc(art: art, colors: colors, spinning: playing).frame(width: 101, height: 101).offset(x: -10)
            Circle().fill(AngularGradient(stops: [.init(color: .clear, location: 0), .init(color: .white.opacity(0.22), location: 0.07), .init(color: .clear, location: 0.15),
                                                  .init(color: .clear, location: 0.5), .init(color: .white.opacity(0.16), location: 0.57), .init(color: .clear, location: 0.65)], center: .center, angle: .degrees(-65)))
                .mask(Circle().strokeBorder(lineWidth: 23)).frame(width: 101, height: 101).offset(x: -10)
            arm.offset(x: 52, y: -9)
        }
        .animation(.easeInOut(duration: 0.8), value: playing)
    }

    private var arm: some View {
        ZStack(alignment: .top) {
            Capsule().fill(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.55)], startPoint: .leading, endPoint: .trailing)).frame(width: 3, height: 70)
            RoundedRectangle(cornerRadius: 1.5).fill(Color(white: 0.12)).frame(width: 7, height: 13).offset(y: 64)
            Circle().fill(RadialGradient(colors: [Color(white: 0.95), Color(white: 0.4)], center: .topLeading, startRadius: 0, endRadius: 15)).frame(width: 15, height: 15).offset(y: -7)
        }
        .shadow(color: .black.opacity(0.6), radius: 3, x: 2, y: 3)
        .frame(height: 77, alignment: .top)
        .rotationEffect(.degrees(playing ? 25 : 1), anchor: .top)
    }
}

/// Seek bar in the song's own colours; thickens under the pointer.
struct TrackProgress: View {
    var track: TrackInfo
    var colors: [Color]
    @ObservedObject var m = MusicStore.shared
    @Local private var hover = false

    private var position: Double { min(max(m.livePosition, 0), track.duration) }

    var body: some View {
        HStack(spacing: 8) {
            Every(1, on: m.isPlaying) { Text(timeString(position)) }
            GeometryReader { g in
                GlideBar(position: position, duration: track.duration, playing: m.isPlaying, colors: colors)
                    .frame(height: hover ? 8 : 5)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { loc in m.seek(to: Double(loc.x / max(g.size.width, 1)) * track.duration) }
            }
            .frame(height: 14)
            .onHover { hover = $0 }
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: hover)
            Every(1, on: m.isPlaying) { Text("-" + timeString(track.duration - position)) }
        }
        .font(.system(size: 9.5, weight: .semibold)).monospacedDigit().foregroundStyle(.white.opacity(0.7))
    }
}

/// The line being sung right now; each new line rolls up into place.
struct LyricTicker: View {
    var color: Color
    @ObservedObject var m = MusicStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        Every(0.25, on: m.isPlaying) {
            let i = s.showLyrics ? m.currentLyricIndex(at: m.livePosition) : nil
            ZStack(alignment: .leading) {
                if let i, i < m.lyrics.count {
                    Text(m.lyrics[i].text).font(.system(size: 13, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.75)
                        .foregroundStyle(LinearGradient(colors: [.white, color], startPoint: .leading, endPoint: .trailing))
                        .id(i)
                        .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity)))
                } else if let t = m.track {
                    Text(t.album.isEmpty ? t.player : t.album).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 18, maxHeight: 18, alignment: .leading)
            .clipped()
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: i)
        }
    }
}

// MARK: - Flip clock

struct ClockCard: View {
    @ObservedObject var cal = CalendarStore.shared
    private let amber = Color(hex: "#FFC933")

    var body: some View {
        WorldCard(padding: 14, onTap: { NotchController.shared.select(.calendar) }) {
            EllipticalGradient(colors: [Color(hex: "#FFC24D").opacity(0.26), .clear], center: .bottom, startRadiusFraction: 0, endRadiusFraction: 0.7)
        } content: {
            TimelineView(.everyMinute) { ctx in
                VStack(spacing: 0) {
                    clock(ctx.date)
                    HStack(spacing: 5) {
                        Text(ctx.date.formatted(.dateTime.weekday(.wide)).uppercased()).foregroundStyle(amber)
                        Text(ctx.date.formatted(.dateTime.day().month(.abbreviated)).uppercased()).foregroundStyle(.white.opacity(0.85))
                    }
                    .font(.system(size: 11.5, weight: .heavy)).tracking(0.8).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 11)
                    Spacer(minLength: 6)
                    next(ctx.date)
                }
            }
        }
    }

    private func clock(_ d: Date) -> some View {
        let text = d.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute(.twoDigits)), parts = text.split(separator: ":").map(String.init)
        let hour = (parts.first ?? "").count < 2 ? " " + (parts.first ?? "") : (parts.first ?? ""), digits = Array(hour + (parts.count > 1 ? parts[1] : ""))
        return HStack(spacing: 3) {
            ForEach(Array(digits.enumerated()), id: \.offset) { i, ch in
                if i == 2 { VStack(spacing: 11) { Circle().frame(width: 4, height: 4); Circle().frame(width: 4, height: 4) }.foregroundStyle(amber).frame(width: 8) }
                BigFlap(text: String(ch), delay: 0.15 + Double(i) * 0.09, size: CGSize(width: 34, height: 66))
            }
        }
    }

    @ViewBuilder private func next(_ now: Date) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        HStack(spacing: 8) {
            if let e = cal.events.first(where: { !$0.allDay }) ?? cal.events.first {
                Capsule().fill(e.color).frame(width: 3, height: 27).shadow(color: e.color, radius: 4)
                VStack(alignment: .leading, spacing: 1) {
                    Text(e.title.uppercased()).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(Color(hex: "#FFF6E0")).lineLimit(1)
                    Text(when(e, now)).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(e.start.timeIntervalSince(now) < 3600 && !e.allDay ? Color(hex: "#5BF08A") : amber.opacity(0.85)).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let link = e.link { RoundButton(icon: "video.fill", size: 28, tint: Color(hex: "#2BD576"), fg: .black) { openOutside(link) }.help("Join \(e.service ?? "")") }
            } else {
                Image(systemName: cal.access == true ? "checkmark.circle.fill" : "calendar.badge.exclamationmark").foregroundStyle(cal.access == true ? Color(hex: "#5BF08A") : .orange)
                Text(cal.access == true ? "Nothing coming up" : (cal.access == nil ? "Show my calendar" : "Calendar is off")).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 9).frame(height: 48)
        .background(shape.fill(.black.opacity(0.22))).overlay(shape.strokeBorder(.white.opacity(0.16), lineWidth: 1))
    }

    private func when(_ e: MeetingEvent, _ now: Date) -> String {
        let m = Int((e.start.timeIntervalSince(now) / 60).rounded(.up))
        if e.allDay { return "ALL DAY" }
        return m <= 0 ? "NOW" : (m < 60 ? "IN \(m) MIN" : QuickDate.short(e.start).uppercased())
    }
}

// MARK: - Focus watch

struct FocusCard: View {
    @ObservedObject var p = PomodoroStore.shared
    @ObservedObject var s = AppSettings.shared

    private var color: Color { p.phase == .focus ? s.accent : Color(hex: "#3BE07E") }
    private var colors: [Color] { p.phase == .focus ? [Color(hex: "#FFD057"), s.accent, Color(hex: "#FF5A3C")] : [Color(hex: "#C6F47A"), Color(hex: "#3BE07E"), Color(hex: "#0FA968")] }
    private var full: Int { p.minutes > 60 ? 120 : 60 }

    var body: some View {
        WorldCard(padding: 12) {
            RadialGradient(colors: [color.opacity(0.4), .clear], center: UnitPoint(x: 0.5, y: 0.4), startRadius: 10, endRadius: 130)
        } content: {
            VStack(spacing: 0) {
                ZStack {
                    WatchCase(accent: color, numbers: (0..<12).map { $0 % 3 == 0 ? "\($0 * full / 12)" : "" }).equatable()
                    Wedge(left: min(Double(p.remaining) / Double(full * 60), 1), seconds: Double(p.remaining), running: p.running, colors: colors).padding(30).opacity(0.95)
                    Text(p.remainingText).font(.system(size: 16, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText()).animation(.default, value: p.remaining)
                        .frame(width: 54, height: 54).background(Circle().fill(.black.opacity(0.72))).overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 0.8)).shadow(color: .black.opacity(0.6), radius: 4, y: 2)
                }
                .frame(width: 134, height: 134)
                Spacer(minLength: 0)
                HStack(spacing: 9) {
                    RoundButton(icon: "arrow.counterclockwise", size: 27) { p.reset() }.help("Start over")
                    RoundButton(icon: p.running ? "pause.fill" : "play.fill", size: 36, tint: color, fg: .black) { p.toggle() }
                    RoundButton(icon: "forward.end.fill", size: 27) { p.skip() }.help("Next phase")
                }
            }
        }
    }
}

// MARK: - Performance

struct PerformanceCard: View {
    @ObservedObject var st = StatsStore.shared
    @ObservedObject var b = BatteryStore.shared

    private var ram: Double { st.memTotal > 0 ? st.memUsed / st.memTotal : 0 }
    private var disk: Double { st.diskTotal > 0 ? 1 - st.diskFree / st.diskTotal : 0 }

    var body: some View {
        WorldCard(padding: 13, onTap: { NotchController.shared.select(.stats) }) {
            ZStack(alignment: .bottom) {
                RadialGradient(colors: [Power.volt.opacity(0.22), .clear], center: UnitPoint(x: 0.5, y: 1), startRadius: 0, endRadius: 170)
                LiveGraph(values: st.cpuHistory, colors: [Power.volt, Power.amber, Power.red]).frame(height: 84).padding(.bottom, 46)
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text("\(Int((st.cpu * 100).rounded()))").font(.sport(40)).monospacedDigit()
                    Text("%").font(.sport(15)).foregroundStyle(.white.opacity(0.55))
                    Spacer(minLength: 0)
                    Text("CPU").font(.sport(10)).foregroundStyle(.white.opacity(0.7))
                }
                .foregroundStyle(st.cpu > 0.8 ? Power.red : .white)
                Spacer(minLength: 0)
                HStack(spacing: 12) {
                    level("MEMORY", ram)
                    if b.hasBattery { level("BATTERY", Double(b.percent) / 100, color: b.percent <= 20 ? Power.red : Power.volt) } else { level("STORAGE", disk) }
                }
            }
        }
        .onAppear { st.refresh() }
    }

    private func level(_ name: String, _ v: Double, color: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(name).font(.sport(7.5)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                Spacer(minLength: 0)
                Text("\(Int((v * 100).rounded()))").font(.sport(12)).monospacedDigit()
            }
            PowerBar(value: v, color: color).frame(height: 6)
        }
    }
}

// MARK: - Window to the sky

struct WeatherCard: View {
    @ObservedObject var w = WeatherStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        WorldCard(onTap: { NotchController.shared.select(.weather) }) { SkyScene() } content: {
            if s.weatherCity.isEmpty { ask } else { now }
        }
    }

    private var now: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(w.place.split(separator: ",").first ?? Substring(s.weatherCity))).font(.system(size: 13, weight: .heavy)).lineLimit(1)
            Text(deg(w.temp)).font(.system(size: 60, weight: .bold, design: .rounded)).tracking(-2).contentTransition(.numericText()).frame(height: 60)
            Spacer(minLength: 0)
            Text(WeatherStore.describe(w.code)).font(.system(size: 14, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.8)
            Text("H \(deg(w.high))   L \(deg(w.low))").font(.system(size: 11.5, weight: .bold)).foregroundStyle(.white.opacity(0.9))
        }
        .shadow(color: .black.opacity(0.32), radius: 5, y: 1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var ask: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Weather").font(.system(size: 17, weight: .heavy))
            Text(w.status.isEmpty || w.status == "Set your city" ? "For where you are, or any city." : w.status).font(.system(size: 11, weight: .semibold)).lineLimit(3)
            Spacer(minLength: 0)
            Button { w.useMyLocation() } label: {
                Label(w.locating ? "Finding you…" : "Use location", systemImage: "location.fill").font(.system(size: 11.5, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity).frame(height: 30).background(.white, in: Capsule()).foregroundStyle(Color(hex: "#1467C8"))
            }
            .buttonStyle(PressStyle())
        }
        .shadow(color: .black.opacity(0.25), radius: 4, y: 1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Amplifier knob

struct SoundCard: View {
    @ObservedObject var snd = SoundStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        WorldCard(padding: 11) {
            RadialGradient(colors: [s.accent.opacity(0.3), .clear], center: UnitPoint(x: 0.5, y: 0.35), startRadius: 0, endRadius: 130)
        } content: {
            VStack(spacing: 6) {
                VolumeKnob(colors: [s.accent, s.accent]).scaleEffect(1.75).frame(width: 104, height: 104)
                Text(snd.muted ? "MUTED" : "\(Int((snd.volume * 100).rounded()))").font(.system(size: 14, weight: .heavy, design: .monospaced)).contentTransition(.numericText()).foregroundStyle(snd.muted ? .red : s.accent)
                Spacer(minLength: 0)
                Menu {
                    ForEach(snd.devices) { d in
                        Button { snd.setDefault(d) } label: {
                            if d.id == snd.deviceID { Label(d.name, systemImage: "checkmark") } else { Text(d.name) }
                        }
                    }
                } label: { Label(snd.deviceName, systemImage: SoundStore.symbol(for: snd.deviceName, bluetooth: false)).font(.system(size: 11, weight: .semibold)).lineLimit(1) }
                .menuStyle(.borderlessButton).tint(.white.opacity(0.85)).help("Choose the sound output")
                PillButton(title: snd.micMuted ? "Mic muted" : "Mute mic", icon: snd.micMuted ? "mic.slash.fill" : "mic.fill", color: snd.micMuted ? .red : .white, filled: snd.micMuted) { snd.toggleMic() }
            }
        }
    }
}
