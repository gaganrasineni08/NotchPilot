import SwiftUI
import AppKit

#if DEBUG
/// Debug builds only, `open NotchPilot.app --args -demo YES`: sample content for the README pictures.
/// It has its own settings and a temporary folder and starts none of the watchers,
/// so nothing of yours is shown, changed or sent anywhere.
enum Demo {
    static let on = UserDefaults.standard.bool(forKey: "demo")
    static let suite = "app.notchpilot.demo"
    /// What a click would have opened, for the checks.
    static var notes: [String] = []
    static func note(_ s: String) { notes.append(s) }
    static let prefs: UserDefaults = {
        let d = UserDefaults(suiteName: suite) ?? .standard
        d.removePersistentDomain(forName: suite)
        d.set("Lisbon", forKey: "weatherCity")
        d.set("Lisbon, PT", forKey: "weatherPlace")
        d.set(["#FF7A5C", "#FFD166", "#06D6A0", "#118AB2", "#7B5CFF", "#EF476F"], forKey: "pickedColors")
        return d
    }()
    static let dir: URL = {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("NotchPilotDemo", isDirectory: true)
        try? FileManager.default.removeItem(at: u)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    @MainActor static func load() {
        let now = Date(), cal = Calendar.current
        func at(_ day: Int, _ h: Int, _ m: Int = 0) -> Date {
            cal.date(bySettingHour: h, minute: m, second: 0, of: cal.date(byAdding: .day, value: day, to: now)!)!
        }

        let cover = art([0xFF3D77, 0xFF8A3D, 0x5B2BFF], sun: 0xFFE08A)
        MusicStore.shared.showSample(
            TrackInfo(title: "Neon Tides", artist: "Luma Coast", album: "Afterglow", duration: 214, player: "Music", artworkURL: ""),
            art: cover, at: 61.5,
            lyrics: [(48, "City lights are folding into blue"), (54, "Every wave is humming something new"),
                     (60, "We were only chasing the afterglow"), (67, "Neon tides, carry me home"),
                     (74, "Hold the night a little longer"), (81, "Let the colours pull us under"),
                     (88, "Neon tides, carry me home"), (96, "All the way home")])
        MusicStore.shared.liked = true
        MusicStore.shared.shuffling = true
        let crate: [(String, String, [Int], Int)] = [
            ("Glass Harbour", "Mira Vale", [0x2AF5C0, 0x1E8BFF, 0x101A5C], 0xF4FFD6), ("Slow Orbit", "The Paper Moons", [0x9B5CFF, 0x3D2BFF, 0x120A3A], 0xFFC2F0),
            ("Golden Hour Radio", "Sunday Drivers", [0xFFB03D, 0xFF5E3A, 0x7A1E2B], 0xFFF3B0), ("Moss", "Fern & Field", [0x8FE36B, 0x1FAA59, 0x0B3A2A], 0xF6FFB8),
            ("Midnight Tram", "Nadia Quill", [0x3D7BFF, 0x0B1E5C, 0x05081F], 0xD8E6FF), ("Papaya", "Los Caracoles", [0xFF6F91, 0xFF9A3D, 0xC2255C], 0xFFE08A),
        ]
        let sleeves: [Played] = crate.map { t, a, sky, sun in
            let img = art(sky, sun: sun, side: 220)
            let data = img.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) }?.representation(using: .jpeg, properties: [:])
            return Played(title: t, artist: a, player: "Music", ref: "", cover: data)
        }
        MusicStore.shared.crate = sleeves

        CalendarStore.shared.showSample([
            MeetingEvent(id: "1", title: "Team sync", start: now.addingTimeInterval(24 * 60), end: now.addingTimeInterval(54 * 60),
                         color: Color(hex: "#5B8CFF"), link: URL(string: "https://meet.google.com/abc-defg-hij"), service: "Meet", allDay: false),
            MeetingEvent(id: "2", title: "Dinner with the team", start: at(0, 20), end: at(0, 22), color: Color(hex: "#FF8A3D"), link: nil, service: nil, allDay: false),
            MeetingEvent(id: "3", title: "Launch planning", start: at(1, 10, 30), end: at(1, 11, 30), color: Color(hex: "#B55CFF"),
                         link: URL(string: "https://zoom.us/j/123"), service: "Zoom", allDay: false),
            MeetingEvent(id: "4", title: "Dentist", start: at(2, 16), end: at(2, 17), color: Color(hex: "#2BD576"), link: nil, service: nil, allDay: false),
        ], marked: [-3, -1, 0, 1, 2, 5, 6].map { at($0, 12) })

        let w = WeatherStore.shared
        w.temp = 24; w.feels = 25; w.high = 26; w.low = 16; w.code = 1; w.wind = 11; w.humidity = 48; w.sun = 0.46
        w.sunrise = WeatherStore.clock("06:42", minutes: true); w.sunset = WeatherStore.clock("20:21", minutes: true)
        let temps: [Double] = [24, 25, 26, 25, 23, 21, 20, 18, 17, 16], codes = [0, 1, 1, 2, 2, 1, 0, 0, 0, 2]
        w.hours = temps.indices.map { i in
            let label = i == 0 ? "Now" : WeatherStore.clock("\(13 + i):00", minutes: false)
            return WeatherHour(label: label, temp: temps[i], code: codes[i], isDay: i < 7)
        }
        let week: [(Double, Double, Int)] = [(26, 16, 1), (27, 17, 0), (23, 15, 61), (21, 13, 3), (24, 14, 2), (28, 17, 0)]
        w.days = week.enumerated().map { i, d in
            let label = i == 0 ? "Today" : at(i, 12).formatted(.dateTime.weekday(.abbreviated))
            return WeatherDay(label: label, high: d.0, low: d.1, code: d.2)
        }

        let b = BatteryStore.shared
        b.hasBattery = true; b.percent = 86; b.timeRemaining = 412

        let st = StatsStore.shared
        func wave(_ i: Int, _ speed: Double, _ shift: Double = 0) -> Double { sin(Double(i) * speed + shift) }
        st.cpuHistory = (0..<40).map { i -> Double in 0.26 + 0.13 * wave(i, 0.42) + 0.09 * wave(i, 1.1, 2) }
        st.cpu = 0.31
        st.memTotal = 16 * 1_073_741_824; st.memUsed = 9.4 * 1_073_741_824
        st.diskTotal = 494e9; st.diskFree = 212e9
        st.netHistory = (0..<40).map { i -> (down: Double, up: Double) in
            let down: Double = 2.4e6 + 1.7e6 * wave(i, 0.5) + 0.6e6 * wave(i, 1.7)
            let up: Double = 0.7e6 + 0.4e6 * wave(i, 0.33, 1)
            return (down: down, up: up)
        }
        st.netDown = 3.4e6; st.netUp = 0.82e6
        st.cores = [0.62, 0.48, 0.71, 0.36, 0.22, 0.54, 0.16, 0.3]
        st.gpu = 0.44; st.uptime = 274_512
        st.topApps = [AppLoad(name: "Safari", cpu: 18, memory: 1.2e9), AppLoad(name: "Music", cpu: 9, memory: 3e8),
                      AppLoad(name: "Photos", cpu: 6, memory: 7e8), AppLoad(name: "Notes", cpu: 3, memory: 2e8), AppLoad(name: "Mail", cpu: 2, memory: 4e8)].map {
            let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.\($0.name)")?.path ?? "/System/Applications/\($0.name).app"
            return AppLoad(name: $0.name, cpu: $0.cpu, memory: $0.memory, icon: NSWorkspace.shared.icon(forFile: app))
        }

        SoundStore.shared.volume = 0.62
        SoundStore.shared.hasMic = true
        SoundStore.shared.deviceName = "AirPods Pro"

        let p = PomodoroStore.shared
        p.completedFocus = 3
        p.remaining = 17 * 60 + 42

        TodoStore.shared.items = [
            Todo(text: "Send the invoice", due: at(0, 23, 30)), Todo(text: "Book train tickets", due: at(1, 9)),
            Todo(text: "Pick up the cake", due: at(2, 17)), Todo(text: "Back up the photos"), Todo(text: "Plan the weekend"),
            Todo(text: "Water the plants", done: true), Todo(text: "Read 20 pages", done: true), Todo(text: "Call the bank", done: true),
        ]

        let sunset = write(cover, "Afterglow cover.png")
        let lake = write(art([0x2AF5C0, 0x1E8BFF, 0x101A5C], sun: 0xF4FFD6), "Lake at dawn.png")
        TrayStore.shared.add([page("Trip plan.pdf"), note("Packing list.txt"), sunset, lake])

        ClipboardStore.shared.entries = [
            ClipEntry(text: "https://developer.apple.com/design/human-interface-guidelines", kind: .link, date: now.addingTimeInterval(-20)),
            ClipEntry(text: "#7B5CFF", kind: .colour, date: now.addingTimeInterval(-95)),
            ClipEntry(text: "", kind: .image, date: now.addingTimeInterval(-240), preview: art([0x2AF5C0, 0x1E8BFF, 0x101A5C], sun: 0xF4FFD6)),
            ClipEntry(text: "func greet(_ name: String) {\n    print(\"Hello, \\(name)!\")\n}", kind: .code, date: now.addingTimeInterval(-600)),
            ClipEntry(text: "Meet at the north entrance at half past six, I'll have the tickets.", kind: .text, date: now.addingTimeInterval(-1500)),
            ClipEntry(text: "hello@example.com", kind: .email, date: now.addingTimeInterval(-4000)),
        ]

        TextToolStore.shared.text = "The notch used to be the one part of the screen that did nothing. Now it plays your music, keeps your files, watches the clock and reads this paragraph to you while you make coffee."
        AgentStore.shared.events = [
            AgentEvent(source: "Claude Code", text: "Finished: all 42 tests pass", cwd: "/work/aurora-site", date: now.addingTimeInterval(-38)),
            AgentEvent(source: "Claude Code", text: "Allowed Bash: npm test", cwd: "/work/aurora-site", date: now.addingTimeInterval(-121)),
            AgentEvent(source: "Claude Code", text: "Allowed Bash: npm run build", cwd: "/work/aurora-site", date: now.addingTimeInterval(-164)),
            AgentEvent(source: "Codex", text: "Refactored the date parser", cwd: "/work/tide-clock", date: now.addingTimeInterval(-583)),
            AgentEvent(source: "Claude Code", text: "Denied Bash: rm -rf dist", cwd: "/work/aurora-site", date: now.addingTimeInterval(-1290)),
        ]
    }

    /// Puts one situation on screen: /demo/<name>
    @MainActor static func scene(_ name: String) {
        let c = NotchController.shared
        switch name {
        case "quiet":
            MusicStore.shared.isPlaying = false
            PomodoroStore.shared.pause()
            TimerStore.shared.cancelTimer()
            AgentStore.shared.pending = []
            TextToolStore.shared.speaking = false
            c.dragHint = false
            c.flash = nil
        case "music": MusicStore.shared.isPlaying = true
        case "focus": PomodoroStore.shared.start()
        case "timer": TimerStore.shared.startTimer(minutes: 10)
        case "speaking":
            let t = TextToolStore.shared
            t.speaking = true; t.currentWord = "music"; t.progress = 0.38
        case "request":
            let r = AgentRequest(source: "Claude Code", tool: "Bash", summary: "npm run build && npm test", cwd: "/work/aurora-site", respond: { _ in })
            withAnimation { AgentStore.shared.pending = [r] }
            c.expand(.agents, auto: true)
        case "convert": if let f = TrayStore.shared.items.first(where: { $0.path.hasSuffix("png") }) { ConverterStore.shared.load(f.url) }
        case "fail": if let f = TrayStore.shared.items.first(where: { $0.path.hasSuffix("txt") }) {
            let bad = dir.appendingPathComponent("Broken picture.png")
            try? FileManager.default.removeItem(at: bad)
            try? FileManager.default.copyItem(at: f.url, to: bad)
            ConverterStore.shared.load(bad)
            ConverterStore.shared.convert(.jpg)
        }
        case "odd":
            let odd = dir.appendingPathComponent("Backup.zip")
            try? Data(count: 900).write(to: odd)
            ConverterStore.shared.load(odd)
        case let sky where sky.hasPrefix("sky-"):
            let w = WeatherStore.shared, p = sky.split(separator: "-"), day = !p.contains("night")
            w.code = Int(p[1]) ?? 0; w.isDay = day
            w.sun = p.contains("golden") ? 0.95 : 0.46
            if (71...77).contains(w.code) { w.temp = -3; w.feels = -8; w.high = 1; w.low = -6 } else { w.temp = 14; w.feels = 12; w.high = 17; w.low = 9 }
        case "empty":
            TodoStore.shared.items = []; ClipboardStore.shared.entries = []; AgentStore.shared.events = []; AgentStore.shared.pending = []
            TrayStore.shared.items = []; CalendarStore.shared.showSample([], marked: [])
            let m = MusicStore.shared
            m.track = nil; m.artwork = nil; m.haze = nil; m.isPlaying = false; m.lyrics = []; m.liked = nil
            TextToolStore.shared.text = ""
            ToolsStore.shared.colors = []
            BatteryStore.shared.hasBattery = false
        case "nocrate": MusicStore.shared.crate = []
        case "nocity": AppSettings.shared.weatherCity = ""
        case let w where w.hasPrefix("width-"): AppSettings.shared.expandedWidth = Double(w.dropFirst(6)) ?? 1080
        case let h where h.hasPrefix("height-"): AppSettings.shared.expandedHeight = Double(h.dropFirst(7)) ?? 236
        case "drag": withAnimation(.spring(response: 0.42, dampingFraction: 0.66)) { c.dragHint = true }
        case "headphones": c.showFlash(Flash(icon: "airpods.pro", text: "AirPods Pro", color: .white, wide: true, detail: "86%", ring: 0.86), seconds: 6)
        case "volume": c.showFlash(Flash(icon: "speaker.wave.2.fill", text: "", color: .white, level: 0.62), seconds: 6)
        case "charging": c.showFlash(Flash(icon: "bolt.fill", text: "86%", color: .green), seconds: 6)
        case let g where g.hasPrefix("glide-"):
            // glide-<from tab>-<to tab>-<milliseconds>: a made-up pointer runs along the dock.
            let n = g.dropFirst(6).split(separator: "-").compactMap { Double($0) }
            if n.count == 3 { glide(n[0], n[1], n[2] / 1000) }
        case "unglide": c.dockPointer = nil
        case "reminder": c.showFlash(Flash(icon: "bell.fill", text: "Send the invoice", color: .yellow, wide: true, detail: "Now"), seconds: 6)
        default: break
        }
    }

    @MainActor private static func glide(_ from: Double, _ to: Double, _ seconds: Double) {
        let start = Date()
        Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { t in
            let k = min(Date().timeIntervalSince(start) / max(seconds, 0.01), 1), e = k * k * (3 - 2 * k)
            onMain { NotchController.shared.dockPointer = CGFloat(from + (to - from) * e) * 36 + 13.5 }
            if k >= 1 { t.invalidate() }
        }
    }

    // MARK: drawn on the spot, so no pictures ship with the app

    /// A striped sun over water, in any colours.
    static func art(_ sky: [Int], sun: Int, side: Int = 640) -> NSImage {
        func rgb(_ v: Int, _ a: CGFloat = 1) -> CGColor {
            CGColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: a)
        }
        let s = CGFloat(side), space = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.drawLinearGradient(CGGradient(colorsSpace: space, colors: [rgb(sky[2]), rgb(sky[0]), rgb(sky[1])] as CFArray, locations: [0, 0.55, 1])!,
                               start: CGPoint(x: s * 0.2, y: s), end: CGPoint(x: s * 0.7, y: s * 0.3), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        let c = CGPoint(x: s * 0.5, y: s * 0.52), r = s * 0.27
        ctx.drawRadialGradient(CGGradient(colorsSpace: space, colors: [rgb(sun, 0.75), rgb(sun, 0)] as CFArray, locations: [0, 1])!,
                               startCenter: c, startRadius: r * 0.7, endCenter: c, endRadius: r * 2, options: [])
        ctx.saveGState()
        // Stripes cut out of the lower half of the sun.
        for i in 0..<7 {
            let y = c.y - r + CGFloat(i) * r * 0.17
            ctx.addRect(CGRect(x: 0, y: y + CGFloat(6 - i) * s * 0.0042, width: s, height: r * 0.17 - CGFloat(6 - i) * s * 0.0042))
        }
        ctx.addRect(CGRect(x: 0, y: c.y + r * 0.19, width: s, height: s))
        ctx.clip()
        ctx.setFillColor(rgb(sun))
        ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        ctx.restoreGState()
        for i in 0..<5 {
            let base = s * (0.27 - CGFloat(i) * 0.055), p = CGMutablePath()
            p.move(to: CGPoint(x: 0, y: 0))
            for x in stride(from: 0, through: s, by: 8) {
                p.addLine(to: CGPoint(x: x, y: base + sin(x / s * 7 + CGFloat(i) * 1.4) * s * 0.022))
            }
            p.addLine(to: CGPoint(x: s, y: 0))
            p.closeSubpath()
            ctx.addPath(p)
            ctx.setFillColor(rgb(sky[2], 0.32 + CGFloat(i) * 0.12))
            ctx.fillPath()
        }
        return NSImage(cgImage: ctx.makeImage()!, size: NSSize(width: side, height: side))
    }

    private static func write(_ image: NSImage, _ name: String) -> URL {
        let u = dir.appendingPathComponent(name)
        if let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.write(to: u)
        }
        return u
    }

    private static func note(_ name: String) -> URL {
        let u = dir.appendingPathComponent(name)
        try? "Passport\nCharger\nHeadphones\nSunscreen\nBook for the train\n".write(to: u, atomically: true, encoding: .utf8)
        return u
    }

    private static func page(_ name: String) -> URL {
        let u = dir.appendingPathComponent(name)
        var box = CGRect(x: 0, y: 0, width: 420, height: 560)
        guard let ctx = CGContext(u as CFURL, mediaBox: &box, nil) else { return u }
        ctx.beginPDFPage(nil)
        ctx.setFillColor(.white); ctx.fill(box)
        ctx.setFillColor(CGColor(red: 1, green: 0.42, blue: 0.3, alpha: 1)); ctx.fill(CGRect(x: 0, y: 430, width: 420, height: 130))
        ctx.setFillColor(CGColor(gray: 0.82, alpha: 1))
        for i in 0..<11 { ctx.fill(CGRect(x: 40, y: 380 - i * 32, width: i % 4 == 3 ? 200 : 340, height: 12)) }
        ctx.endPDFPage(); ctx.closePDF()
        return u
    }
}
#else
enum Demo {
    static let on = false
    static let prefs = UserDefaults.standard
    static let dir = URL(fileURLWithPath: NSTemporaryDirectory())
    static func note(_ s: String) {}
    @MainActor static func load() {}
}
#endif
