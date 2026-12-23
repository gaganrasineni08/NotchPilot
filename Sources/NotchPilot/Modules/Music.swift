import SwiftUI
import AppKit

struct TrackInfo: Equatable {
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var player: String
    var artworkURL: String
    /// Spotify link or Apple Music ID, to put the same record on again.
    var ref = ""
}

/// One sleeve in the crate of recently played records. Stays on this Mac.
struct Played: Codable, Identifiable, Equatable {
    var title: String
    var artist: String
    var player: String
    var ref: String
    var cover: Data?
    var id: String { "\(artist)|\(title)" }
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
    @Published var artwork: NSImage? { didSet { updatePalette() } }
    /// The most vivid colours of the album art; they light up the island.
    @Published var palette: [Color] = []
    /// The cover, blurred beyond recognition: the light that fills the room in the Music tab.
    @Published var haze: CGImage?
    @Published var lyrics: [LyricLine] = []
    @Published var lyricsSynced = false
    @Published var lyricsStatus = ""
    @Published var needsPermission = false
    /// nil when the player has no such thing (Spotify has no way to like a song from outside).
    @Published var liked: Bool?
    @Published var shuffling = false
    @Published var repeating = Repeat.off
    @Published var crate: [Played] = Storage.load([Played].self, "crate.json") ?? []

    enum Repeat: String { case off, all, one }

    private var stamp = Date()
    private let q = DispatchQueue(label: "notchpilot.music")
    private var timer: Timer?
    private var lyricsKey = ""

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in self?.poll() }
        poll()
    }

    private func updatePalette() {
        guard let img = artwork else { palette = []; return }
        DispatchQueue.global(qos: .utility).async {
            let colors = Palette.extract(img), haze = Haze.make(img)
            DispatchQueue.main.async { if self.artwork === img { self.palette = colors; self.haze = haze; self.addToCrate(img) } }
        }
    }

    var livePosition: Double {
        isPlaying ? position + Date().timeIntervalSince(stamp) : position
    }

    private static let players: [(name: String, bundle: String)] = [
        ("Spotify", "com.spotify.client"), ("Music", "com.apple.Music"),
    ]

    /// Players on this Mac, for the "nothing playing" buttons.
    static let installed: [(name: String, bundle: String)] = players.reversed()
        .filter { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.bundle) != nil }

    static func launch(_ bundle: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { return }
        launchApp(url)
    }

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
            if track != nil { track = nil; artwork = nil; haze = nil; lyrics = []; liked = nil }
            isPlaying = false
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
            loadModes(t)
        }
    }

    /// Compiled once per player and reused every second. Only touched on the music queue.
    private static var queries: [String: NSAppleScript] = [:]

    private static func query(_ player: String) -> ((TrackInfo, Bool, Double)?, Int) {
        let art = player == "Spotify" ? "artwork url of t" : "\"\""
        let ref = player == "Spotify" ? "id of t" : "persistent ID of t"
        let src = """
        tell application "\(player)"
            if player state is stopped then return "stopped"
            set t to current track
            return (player state as string) & "|||" & (name of t) & "|||" & (artist of t) & "|||" & (album of t) & "|||" & ((duration of t) as string) & "|||" & ((player position) as string) & "|||" & \(art) & "|||" & \(ref)
        end tell
        """
        if queries[player] == nil, let script = NSAppleScript(source: src), script.compileAndReturnError(nil) { queries[player] = script }
        var err: NSDictionary?
        guard let out = (queries[player] ?? NSAppleScript(source: src))?.executeAndReturnError(&err).stringValue else {
            return (nil, (err?[NSAppleScript.errorNumber] as? Int) ?? 0)
        }
        let parts = out.components(separatedBy: "|||")
        guard parts.count >= 7 else { return (nil, 0) }
        func num(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        var duration = num(parts[4])
        if player == "Spotify" { duration /= 1000 }
        let info = TrackInfo(title: parts[1], artist: parts[2], album: parts[3], duration: duration,
                             player: player, artworkURL: parts[6], ref: parts.count > 7 ? parts[7] : "")
        return ((info, parts[0] == "playing", num(parts[5])), 0)
    }

    private func loadArtwork(_ t: TrackInfo, attempt: Int = 0) {
        if t.player == "Spotify" {
            if let url = URL(string: t.artworkURL) { download(url, for: t) }
            return
        }
        q.async {
            var err: NSDictionary?
            let d = NSAppleScript(source: "tell application \"Music\" to get raw data of artwork 1 of current track")?
                .executeAndReturnError(&err).data
            let img = d.flatMap { NSImage(data: $0) }
            DispatchQueue.main.async {
                guard self.track == t, self.artwork == nil else { return }
                if let img { self.artwork = img }
                // Streamed songs often get their cover a moment after they start; some never hand it over.
                else if attempt < 2 { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.loadArtwork(t, attempt: attempt + 1) } }
                else { self.findArtwork(t) }
            }
        }
    }

    private func download(_ url: URL, for t: TrackInfo) {
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data, let img = NSImage(data: data) else { return }
            DispatchQueue.main.async { if self.track == t { self.artwork = img } }
        }.resume()
    }

    /// Apple's public song search has the cover of nearly everything in Apple Music.
    private func findArtwork(_ t: TrackInfo) {
        var c = URLComponents(string: "https://itunes.apple.com/search")!
        c.queryItems = [URLQueryItem(name: "term", value: "\(t.title) \(t.artist)"), URLQueryItem(name: "entity", value: "song"),
                        URLQueryItem(name: "limit", value: "5"), URLQueryItem(name: "country", value: Locale.current.region?.identifier ?? "US")]
        guard AppSettings.shared.findCovers, let url = c.url else { return }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            let obj = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
            let hits = obj?["results"] as? [[String: Any]] ?? []
            // Only a hit with the same title counts: a wrong cover is worse than none.
            let title = t.title.lowercased()
            let hit = hits.first { h in
                let name = (h["trackName"] as? String ?? "").lowercased()
                return !name.isEmpty && (name.hasPrefix(title) || title.hasPrefix(name))
            }
            guard let small = hit?["artworkUrl100"] as? String, let big = URL(string: small.replacingOccurrences(of: "100x100", with: "600x600")) else { return }
            self.download(big, for: t)
        }.resume()
    }

    #if DEBUG
    func showSample(_ t: TrackInfo, art: NSImage, at seconds: Double, lyrics lines: [(Double, String)]) {
        track = t; artwork = art; isPlaying = true
        position = seconds; stamp = Date()
        lyrics = lines.map { LyricLine(time: $0.0, text: $0.1) }
        lyricsSynced = true
    }
    #endif

    // MARK: controls

    func send(_ command: String) {
        guard let player = track?.player, !Demo.on else { return }
        q.async {
            var err: NSDictionary?
            NSAppleScript(source: "tell application \"\(player)\" to \(command)")?.executeAndReturnError(&err)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.poll() }
        }
    }

    /// Runs a script on the music queue and hands back its text.
    private func ask(_ src: String, _ done: @escaping (String?) -> Void) {
        q.async {
            let out = NSAppleScript(source: src)?.executeAndReturnError(nil).stringValue
            DispatchQueue.main.async { done(out) }
        }
    }

    /// Shuffle, repeat and the heart change rarely, so they are only read when the song does.
    private func loadModes(_ t: TrackInfo) {
        let spotify = t.player == "Spotify"
        liked = nil
        ask("tell application \"\(t.player)\" to return ((\(spotify ? "shuffling" : "shuffle enabled")) as string) & \"|\" & ((\(spotify ? "repeating" : "song repeat")) as string)") { out in
            guard let p = out?.split(separator: "|"), p.count == 2 else { return }
            self.shuffling = p[0] == "true"
            self.repeating = spotify ? (p[1] == "true" ? .all : .off) : (Repeat(rawValue: String(p[1])) ?? .off)
        }
        guard !spotify else { return }
        ask("tell application \"Music\" to return (favorited of current track) as string") { out in
            if self.track == t, let out { self.liked = out == "true" }
        }
    }

    func toggleShuffle() {
        shuffling.toggle()
        send("set \(track?.player == "Spotify" ? "shuffling" : "shuffle enabled") to \(shuffling)")
    }

    func cycleRepeat() {
        let spotify = track?.player == "Spotify"
        repeating = repeating == .off ? .all : (repeating == .all && !spotify ? .one : .off)
        send(spotify ? "set repeating to \(repeating != .off)" : "set song repeat to \(repeating.rawValue)")
    }

    func toggleLike() {
        guard let l = liked else { return }
        liked = !l
        send("set favorited of current track to \(!l)")
    }

    // MARK: crate

    private func addToCrate(_ img: NSImage) {
        guard let t = track else { return }
        let small = NSImage(size: NSSize(width: 150, height: 150), flipped: false) { r in img.draw(in: r); return true }
        let jpg = small.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) }?.representation(using: .jpeg, properties: [.compressionFactor: 0.8])
        let p = Played(title: t.title, artist: t.artist, player: t.player, ref: t.ref, cover: jpg)
        crate.removeAll { $0.id == p.id }
        crate.insert(p, at: 0)
        if crate.count > 14 { crate.removeLast() }
        Storage.save(crate, "crate.json")
    }

    /// Puts a record from the crate back on. Songs that are not in the library open as a search instead.
    func play(_ p: Played) {
        guard !Demo.on else { return }
        func quoted(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
        let src = p.player == "Spotify" ? "tell application \"Spotify\" to play track \"\(quoted(p.ref))\""
            : "tell application \"Music\" to play (first track of library playlist 1 whose name is \"\(quoted(p.title))\" and artist is \"\(quoted(p.artist))\")"
        q.async {
            var err: NSDictionary?
            NSAppleScript(source: src)?.executeAndReturnError(&err)
            DispatchQueue.main.async {
                if err != nil, p.player != "Spotify" {
                    var c = URLComponents(string: "music://music.apple.com/search")!
                    c.queryItems = [URLQueryItem(name: "term", value: "\(p.title) \(p.artist)")]
                    if let u = c.url { openOutside(u) }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.poll() }
            }
        }
    }

    func playPause() {
        // Hold the time where it is, instead of jumping back to the last position the player reported.
        position = livePosition; stamp = Date()
        isPlaying.toggle()
        send("playpause")
    }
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
        launchApp(url)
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
