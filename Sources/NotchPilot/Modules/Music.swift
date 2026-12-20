import SwiftUI
import AppKit

struct TrackInfo: Equatable {
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var player: String
    var artworkURL: String
}

struct LyricLine: Identifiable, Equatable {
    let id = UUID()
    let time: Double
    let text: String
}

/// Now Playing for Apple Music and Spotify (AppleScript), with synced lyrics from LRCLIB.
final class MusicStore: ObservableObject {
    static let shared = MusicStore()

    @Published var track: TrackInfo?
    @Published var isPlaying = false
    @Published var position: Double = 0
    @Published var artwork: NSImage?
    @Published var lyrics: [LyricLine] = []
    @Published var lyricsSynced = false
    @Published var lyricsStatus = ""
    @Published var needsPermission = false

    private var stamp = Date()
    private let q = DispatchQueue(label: "notchpilot.music")
    private var timer: Timer?
    private var lyricsKey = ""

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in self?.poll() }
        poll()
    }

    var livePosition: Double {
        isPlaying ? position + Date().timeIntervalSince(stamp) : position
    }

    private static let players: [(name: String, bundle: String)] = [
        ("Spotify", "com.spotify.client"), ("Music", "com.apple.Music"),
    ]

    private func runningPlayers() -> [String] {
        let ids = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        return Self.players.filter { ids.contains($0.bundle) }.map(\.name)
    }

    func poll() {
        guard AppSettings.shared.isOn(.music) else { return }
        let players = runningPlayers()
        if players.isEmpty {
            if track != nil { track = nil; isPlaying = false; artwork = nil; lyrics = [] }
            return
        }
        q.async {
            var best: (TrackInfo, Bool, Double)?
            var denied = false
            for p in players {
                let (res, err) = Self.query(p)
                if err == -1743 { denied = true }
                guard let res else { continue }
                if res.1 { best = res; break }
                if best == nil { best = res }
            }
            DispatchQueue.main.async { self.apply(best, denied: denied) }
        }
    }

    private func apply(_ r: (TrackInfo, Bool, Double)?, denied: Bool) {
        needsPermission = denied
        guard let (t, playing, pos) = r else {
            track = nil; isPlaying = false
            return
        }
        let changed = track?.title != t.title || track?.artist != t.artist
        track = t
        isPlaying = playing
        position = pos
        stamp = Date()
        if changed {
            artwork = nil
            loadArtwork(t)
            loadLyrics(t)
        }
    }

    private static func query(_ player: String) -> ((TrackInfo, Bool, Double)?, Int) {
        let art = player == "Spotify" ? "artwork url of t" : "\"\""
        let src = """
        tell application "\(player)"
            if player state is stopped then return "stopped"
            set t to current track
            return (player state as string) & "|||" & (name of t) & "|||" & (artist of t) & "|||" & (album of t) & "|||" & ((duration of t) as string) & "|||" & ((player position) as string) & "|||" & \(art)
        end tell
        """
        var err: NSDictionary?
        guard let out = NSAppleScript(source: src)?.executeAndReturnError(&err).stringValue else {
            return (nil, (err?[NSAppleScript.errorNumber] as? Int) ?? 0)
        }
        let parts = out.components(separatedBy: "|||")
        guard parts.count >= 7 else { return (nil, 0) }
        func num(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        var duration = num(parts[4])
        if player == "Spotify" { duration /= 1000 }
        let info = TrackInfo(title: parts[1], artist: parts[2], album: parts[3], duration: duration,
                             player: player, artworkURL: parts[6])
        return ((info, parts[0] == "playing", num(parts[5])), 0)
    }

    private func loadArtwork(_ t: TrackInfo) {
        if t.player == "Spotify", let url = URL(string: t.artworkURL) {
            URLSession.shared.dataTask(with: url) { data, _, _ in
                guard let data, let img = NSImage(data: data) else { return }
                DispatchQueue.main.async { if self.track == t { self.artwork = img } }
            }.resume()
        } else if t.player == "Music" {
            q.async {
                var err: NSDictionary?
                let d = NSAppleScript(source: "tell application \"Music\" to get raw data of artwork 1 of current track")?
                    .executeAndReturnError(&err).data
                guard let d, let img = NSImage(data: d) else { return }
                DispatchQueue.main.async { if self.track == t { self.artwork = img } }
            }
        }
    }

    // MARK: controls

    func send(_ command: String) {
        guard let player = track?.player else { return }
        q.async {
            var err: NSDictionary?
            NSAppleScript(source: "tell application \"\(player)\" to \(command)")?.executeAndReturnError(&err)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.poll() }
        }
    }

    func playPause() { isPlaying.toggle(); send("playpause") }
    func next() { send("next track") }
    func previous() { send("previous track") }

    func seek(to seconds: Double) {
        position = seconds; stamp = Date()
        send("set player position to \(Int(seconds))")
    }

    func openPlayer() {
        guard let player = track?.player,
              let bundle = Self.players.first(where: { $0.name == player })?.bundle,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    // MARK: lyrics

    private func loadLyrics(_ t: TrackInfo) {
        lyrics = []
        lyricsSynced = false
        guard AppSettings.shared.showLyrics else { lyricsStatus = ""; return }
        let key = "\(t.artist)|\(t.title)"
        lyricsKey = key
        lyricsStatus = "Looking for lyrics…"

        var comps = URLComponents(string: "https://lrclib.net/api/get")!
        comps.queryItems = [
            URLQueryItem(name: "artist_name", value: t.artist),
            URLQueryItem(name: "track_name", value: t.title),
            URLQueryItem(name: "album_name", value: t.album),
            URLQueryItem(name: "duration", value: String(Int(t.duration.rounded()))),
        ]
        fetch(comps.url!) { obj in
            if let obj = obj as? [String: Any] { self.applyLyrics(obj, key: key); return }
            var s = URLComponents(string: "https://lrclib.net/api/search")!
            s.queryItems = [URLQueryItem(name: "q", value: "\(t.artist) \(t.title)")]
            self.fetch(s.url!) { obj in
                if let first = (obj as? [[String: Any]])?.first {
                    self.applyLyrics(first, key: key)
                } else if self.lyricsKey == key {
                    self.lyricsStatus = "No lyrics found"
                }
            }
        }
    }

    private func fetch(_ url: URL, done: @escaping (Any?) -> Void) {
        var req = URLRequest(url: url)
        req.setValue("NotchPilot/1.0 (macOS notch utility)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { data, resp, _ in
            let ok = (resp as? HTTPURLResponse)?.statusCode == 200
            let obj = ok ? data.flatMap { try? JSONSerialization.jsonObject(with: $0) } : nil
            DispatchQueue.main.async { done(obj) }
        }.resume()
    }

    private func applyLyrics(_ obj: [String: Any], key: String) {
        guard lyricsKey == key else { return }
        if let synced = obj["syncedLyrics"] as? String, !synced.isEmpty {
            lyrics = Self.parseLRC(synced)
            lyricsSynced = true
        } else if let plain = obj["plainLyrics"] as? String, !plain.isEmpty {
            lyrics = plain.split(separator: "\n").map { LyricLine(time: 0, text: String($0)) }
        }
        lyricsStatus = lyrics.isEmpty ? "No lyrics found" : ""
    }

    static func parseLRC(_ s: String) -> [LyricLine] {
        var out: [LyricLine] = []
        let re = try! NSRegularExpression(pattern: #"\[(\d+):(\d+(?:[.:]\d+)?)\]"#)
        for raw in s.split(separator: "\n") {
            let line = String(raw)
            let ns = line as NSString
            let matches = re.matches(in: line, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }
            let text = ns.substring(from: last.range.location + last.range.length).trimmingCharacters(in: .whitespaces)
            for m in matches {
                let mins = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let secs = Double(ns.substring(with: m.range(at: 2)).replacingOccurrences(of: ":", with: ".")) ?? 0
                out.append(LyricLine(time: mins * 60 + secs, text: text.isEmpty ? "♪" : text))
            }
        }
        return out.sorted { $0.time < $1.time }
    }

    func currentLyricIndex(at t: Double) -> Int? {
        guard lyricsSynced, !lyrics.isEmpty else { return nil }
        return lyrics.lastIndex { $0.time <= t + 0.3 }
    }
}

func timeString(_ s: Double) -> String {
    guard s.isFinite, s >= 0 else { return "0:00" }
    let i = Int(s)
    return String(format: "%d:%02d", i / 60, i % 60)
}

struct MusicView: View {
    @ObservedObject var m = MusicStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        if let t = m.track {
            HStack(spacing: 14) {
                ArtworkView(image: m.artwork, size: 118, radius: 16)
                    .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                    .onTapGesture { m.openPlayer() }
                VStack(alignment: .leading, spacing: 6) {
                    Text(t.title).font(.system(size: 15, weight: .bold)).lineLimit(1)
                    Text(t.artist).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                        let p = min(m.livePosition, t.duration)
                        VStack(spacing: 2) {
                            Slider(value: Binding(get: { p }, set: { m.seek(to: $0) }),
                                   in: 0...max(t.duration, 1))
                                .controlSize(.mini)
                            HStack {
                                Text(timeString(p)); Spacer(); Text("-" + timeString(t.duration - p))
                            }
                            .font(.system(size: 9, weight: .medium)).monospacedDigit()
                            .foregroundStyle(.white.opacity(0.55))
                        }
                    }
                    HStack(spacing: 22) {
                        IconButton(icon: "backward.fill", size: 15) { m.previous() }
                        IconButton(icon: m.isPlaying ? "pause.fill" : "play.fill", size: 20) { m.playPause() }
                        IconButton(icon: "forward.fill", size: 15) { m.next() }
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(width: 210)
                if s.showLyrics { LyricsPane().frame(maxWidth: .infinity) }
            }
        } else if m.needsPermission {
            EmptyHint(icon: "lock", text: "Allow NotchPilot to control Music/Spotify in\nSystem Settings → Privacy & Security → Automation")
        } else {
            EmptyHint(icon: "music.note", text: "Play something in Apple Music or Spotify")
        }
    }
}

struct LyricsPane: View {
    @ObservedObject var m = MusicStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        Card {
            if m.lyrics.isEmpty {
                Text(m.lyricsStatus.isEmpty ? "Lyrics" : m.lyricsStatus)
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !m.lyricsSynced {
                ScrollView {
                    Text(m.lyrics.map(\.text).joined(separator: "\n"))
                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.8))
                }
            } else {
                TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                    let idx = m.currentLyricIndex(at: m.livePosition)
                    ScrollViewReader { proxy in
                        ScrollView(showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(Array(m.lyrics.enumerated()), id: \.element.id) { i, line in
                                    Text(line.text)
                                        .font(.system(size: i == idx ? 15 : 12, weight: i == idx ? .bold : .medium))
                                        .foregroundStyle(i == idx ? s.accent : .white.opacity(i < (idx ?? 0) ? 0.35 : 0.6))
                                        .id(i)
                                        .onTapGesture { m.seek(to: line.time) }
                                }
                            }
                            .padding(.vertical, 40)
                        }
                        .onChange(of: idx) { _, new in
                            withAnimation(.easeInOut(duration: 0.3)) { proxy.scrollTo(new ?? 0, anchor: .center) }
                        }
                    }
                }
            }
        }
    }
}
