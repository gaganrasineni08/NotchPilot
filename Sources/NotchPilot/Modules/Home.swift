import SwiftUI
import AppKit

/// The dashboard: several compact widgets side by side, like a mini control centre.
struct HomeView: View {
    @ObservedObject var s = AppSettings.shared

    static func minWidth(_ w: HomeWidget) -> CGFloat {
        switch w {
        case .music: return 210
        case .timer: return 212
        case .sound: return 140
        case .stats: return 152
        case .weather: return 118
        case .calendar: return 185
        }
    }

    /// Widgets in order, keeping only as many as fit the island's width.
    func fitting(_ width: CGFloat) -> [HomeWidget] {
        var used: CGFloat = 0
        var out: [HomeWidget] = []
        for w in HomeWidget.allCases where s.homeWidgets.contains(w) {
            let need = Self.minWidth(w) + (out.isEmpty ? 0 : 25)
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
                HStack(spacing: 12) {
                    ForEach(Array(widgets.enumerated()), id: \.element) { i, w in
                        if i > 0 { VDivider() }
                        widget(w)
                            .frame(minWidth: Self.minWidth(w), maxWidth: w == .stats || w == .weather ? Self.minWidth(w) : .infinity,
                                   maxHeight: .infinity, alignment: .topLeading)
                            .stagger(i)
                    }
                }
                .frame(width: g.size.width, height: g.size.height)
            }
        }
    }

    @ViewBuilder func widget(_ w: HomeWidget) -> some View {
        switch w {
        case .music: NowPlayingWidget()
        case .timer: FocusTimerControls(compact: true)
        case .sound: SoundWidget()
        case .stats: StatsWidget()
        case .weather: WeatherWidget()
        case .calendar: CalendarWidget()
        }
    }
}

// MARK: - Now playing

struct NowPlayingWidget: View {
    @ObservedObject var m = MusicStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        if let t = m.track {
            HStack(spacing: 12) {
                ArtworkView(image: m.artwork, size: 96, radius: 18)
                    .shadow(color: .black.opacity(0.5), radius: 10, y: 5)
                    .scaleEffect(m.isPlaying ? 1 : 0.92)
                    .animation(.spring(response: 0.4, dampingFraction: 0.6), value: m.isPlaying)
                    .onTapGesture { m.openPlayer() }
                VStack(alignment: .leading, spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.title).font(.system(size: 14, weight: .bold)).lineLimit(1)
                        Text(t.artist).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                    }
                    HStack(spacing: 14) {
                        IconButton(icon: "backward.fill", size: 14) { m.previous() }
                        IconButton(icon: m.isPlaying ? "pause.fill" : "play.fill", size: 20) { m.playPause() }
                        IconButton(icon: "forward.fill", size: 14) { m.next() }
                    }
                    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                        let p = min(m.livePosition, t.duration)
                        HStack(spacing: 6) {
                            Text(timeString(p))
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.white.opacity(0.15))
                                    Capsule().fill(Color.white.opacity(0.85))
                                        .frame(width: g.size.width * (t.duration > 0 ? p / t.duration : 0))
                                }
                                .contentShape(Rectangle())
                                .onTapGesture { loc in m.seek(to: Double(loc.x / g.size.width) * t.duration) }
                            }
                            .frame(height: 4)
                            Text("-" + timeString(t.duration - p))
                        }
                        .font(.system(size: 9.5, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
                    }
                    if s.showLyrics, let i = m.currentLyricIndex(at: m.livePosition), i < m.lyrics.count {
                        Text(m.lyrics[i].text).font(.system(size: 11, weight: .semibold)).foregroundStyle(s.accent).lineLimit(1)
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                WidgetLabel(text: "Now playing")
                HStack(spacing: 10) {
                    ArtworkView(image: nil, size: 50, radius: 12).opacity(0.7)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Nothing playing").font(.system(size: 13, weight: .semibold))
                        Text("Start music to see it here").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.45))
                    }
                }
                HStack(spacing: 6) {
                    PillButton(title: "Music", icon: "music.note", color: .pink, filled: false) { launch("com.apple.Music") }
                    PillButton(title: "Spotify", icon: "play.fill", color: .green, filled: false) { launch("com.spotify.client") }
                }
            }
        }
    }

    func launch(_ bundle: String) {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }
}

// MARK: - Sound

struct SoundWidget: View {
    @ObservedObject var snd = SoundStore.shared
    @ObservedObject var m = MusicStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WidgetLabel(text: "Sound")
            VolumeRow(icon: snd.icon, name: snd.deviceName, value: snd.muted ? 0 : snd.volume, color: .white,
                      onIcon: { snd.toggleMute() }) { snd.setVolume($0) }
            Menu {
                ForEach(snd.devices) { d in
                    Button {
                        snd.setDefault(d)
                    } label: {
                        if d.id == snd.deviceID { Label(d.name, systemImage: "checkmark") } else { Text(d.name) }
                    }
                }
            } label: {
                Label(snd.deviceName, systemImage: "hifispeaker.2.fill").font(.system(size: 11, weight: .semibold)).lineLimit(1)
            }
            .menuStyle(.borderlessButton).tint(.white.opacity(0.75))
            .help("Choose the sound output")
            if let t = m.track {
                HStack(spacing: 8) {
                    Image(systemName: t.player == "Spotify" ? "dot.radiowaves.left.and.right" : "music.note")
                        .foregroundStyle(t.player == "Spotify" ? .green : .pink)
                    Text(t.player).font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    MusicBars(playing: m.isPlaying, color: t.player == "Spotify" ? .green : .pink)
                }
                .padding(.horizontal, 10).frame(height: 30)
                .background(Color.white.opacity(0.07), in: Capsule())
            }
        }
    }
}

/// Capsule slider with an icon and percentage, like a mixer channel.
struct VolumeRow: View {
    var icon: String
    var name: String
    var value: Double
    var color: Color
    var onIcon: () -> Void = {}
    var set: (Double) -> Void

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule().fill(Color.white.opacity(0.2)).frame(width: max(34, g.size.width * value))
                HStack(spacing: 8) {
                    Image(systemName: icon).font(.system(size: 11, weight: .semibold)).frame(width: 16)
                        .contentTransition(.symbolEffect(.replace))
                        .onTapGesture { onIcon() }
                    Text(name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    Text("\(Int((value * 100).rounded()))%").font(.system(size: 11.5, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(.white.opacity(0.7))
                }
                .padding(.horizontal, 10)
            }
            .contentShape(Capsule())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                set(min(max(Double(v.location.x / g.size.width), 0), 1))
            })
        }
        .frame(height: 32)
    }
}

// MARK: - Stats

struct StatsWidget: View {
    @ObservedObject var st = StatsStore.shared
    @ObservedObject var b = BatteryStore.shared

    var body: some View {
        HStack(spacing: 8) {
            MiniStat(icon: "cpu", value: st.cpu, color: .green, history: st.cpuHistory)
            if b.hasBattery {
                MiniStat(icon: b.isCharging ? "bolt.fill" : "battery.75percent", value: Double(b.percent) / 100,
                         color: b.percent <= 20 ? .red : .yellow, history: nil)
            } else {
                MiniStat(icon: "memorychip", value: st.memTotal > 0 ? st.memUsed / st.memTotal : 0, color: .purple, history: nil)
            }
        }
        .onAppear { st.refresh() }
    }
}

struct MiniStat: View {
    var icon: String
    var value: Double
    var color: Color
    var history: [Double]?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                Text("\(Int(value * 100))%").font(.system(size: 14, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(color)
            }
            Spacer(minLength: 0)
            if let history, history.count > 1 {
                Sparkline(values: history, color: color).frame(height: 40)
            } else {
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 6).fill(color.opacity(0.12))
                    RoundedRectangle(cornerRadius: 6)
                        .fill(LinearGradient(colors: [color.opacity(0.7), color.opacity(0.25)], startPoint: .top, endPoint: .bottom))
                        .frame(height: 56 * min(max(value, 0), 1))
                }
                .frame(height: 56)
            }
        }
        .padding(9)
        .frame(width: 72)
        .frame(maxHeight: .infinity)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.07)))
    }
}

// MARK: - Weather

struct WeatherWidget: View {
    @ObservedObject var w = WeatherStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            WidgetLabel(text: w.place.isEmpty ? "Weather" : String(w.place.split(separator: ",").first ?? ""))
            if s.weatherCity.isEmpty {
                Text("Set a city in the Weather tab").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            } else {
                Image(systemName: WeatherStore.symbol(w.code, day: w.isDay)).symbolRenderingMode(.multicolor).font(.system(size: 28))
                Text(deg(w.temp)).font(.system(size: 30, weight: .semibold, design: .rounded))
                Text(WeatherStore.describe(w.code)).font(.system(size: 11, weight: .semibold))
                Text("H \(deg(w.high)) L \(deg(w.low))").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
            }
        }
        .onTapGesture { NotchController.shared.select(.weather) }
    }
}

// MARK: - Calendar

struct CalendarWidget: View {
    @ObservedObject var cal = CalendarStore.shared
    @ObservedObject var s = AppSettings.shared

    var week: [Date] {
        let c = Calendar.current
        let today = c.startOfDay(for: Date())
        return (-2...3).compactMap { c.date(byAdding: .day, value: $0, to: today) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(Date().formatted(.dateTime.month(.abbreviated))).font(.system(size: 22, weight: .bold))
                HStack(spacing: 0) {
                    ForEach(week, id: \.self) { d in
                        let isToday = Calendar.current.isDateInToday(d)
                        VStack(spacing: 2) {
                            Text(d.formatted(.dateTime.weekday(.narrow)))
                                .font(.system(size: 8.5, weight: .bold)).foregroundStyle(.white.opacity(isToday ? 0.9 : 0.35))
                            Text(d.formatted(.dateTime.day(.twoDigits)))
                                .font(.system(size: isToday ? 17 : 13, weight: isToday ? .bold : .medium)).monospacedDigit()
                                .foregroundStyle(isToday ? s.accent : .white.opacity(0.55))
                            Circle().fill(cal.hasEvents(on: d) ? Color.white.opacity(0.6) : .clear).frame(width: 3, height: 3)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            if cal.access == false {
                Text("Allow Calendar access to see events").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            } else if let e = cal.events.first(where: { Calendar.current.isDateInToday($0.start) || $0.start <= Date() }) ?? cal.events.first {
                HStack(spacing: 8) {
                    Capsule().fill(e.color).frame(width: 3, height: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(e.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                        Text(e.allDay ? "All day" : e.start.formatted(date: Calendar.current.isDateInToday(e.start) ? .omitted : .abbreviated, time: .shortened))
                            .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5))
                    }
                    Spacer(minLength: 0)
                    if let link = e.link {
                        Button { NSWorkspace.shared.open(link) } label: {
                            Image(systemName: "video.fill").font(.system(size: 10, weight: .bold))
                                .frame(width: 26, height: 26).background(Color.green.opacity(0.25), in: Circle())
                                .foregroundStyle(.green)
                        }
                        .buttonStyle(PressStyle()).help("Join \(e.service ?? "")")
                    }
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "calendar.badge.checkmark").foregroundStyle(.white.opacity(0.5))
                    Text("Nothing for today").font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                }
                .frame(maxWidth: .infinity)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { NotchController.shared.select(.calendar) }
    }
}
