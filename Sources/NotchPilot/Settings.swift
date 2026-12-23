import SwiftUI
import AppKit

enum Module: String, CaseIterable, Identifiable, Codable {
    case home, music, calendar, weather, tray, converter, text, clipboard, pomodoro, todos, camera, agents, stats, tools

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .music: return "Music"
        case .calendar: return "Calendar"
        case .weather: return "Weather"
        case .tray: return "Tray"
        case .converter: return "Convert"
        case .text: return "Text"
        case .clipboard: return "Clipboard"
        case .pomodoro: return "Timers"
        case .todos: return "To-dos"
        case .camera: return "Mirror"
        case .agents: return "Agents"
        case .stats: return "System"
        case .tools: return "Tools"
        }
    }

    var icon: String {
        switch self {
        case .home: return "square.grid.2x2.fill"
        case .music: return "play.fill"
        case .calendar: return "calendar"
        case .weather: return "cloud.sun.fill"
        case .tray: return "tray.full.fill"
        case .converter: return "arrow.triangle.2.circlepath"
        case .text: return "text.bubble.fill"
        case .clipboard: return "doc.on.clipboard.fill"
        case .pomodoro: return "timer"
        case .todos: return "checklist"
        case .camera: return "camera.fill"
        case .agents: return "sparkles"
        case .stats: return "cpu"
        case .tools: return "wand.and.stars"
        }
    }

    /// Two-stop gradient for the module's app-icon tile in the dock.
    var tint: [Color] {
        switch self {
        case .home: return [Color(hex: "#8E8BFF"), Color(hex: "#5B4BFF")]
        case .music: return [Color(hex: "#FF6F91"), Color(hex: "#FF2D55")]
        case .calendar: return [Color(hex: "#FF7A6B"), Color(hex: "#F2353B")]
        case .weather: return [Color(hex: "#6FD6FF"), Color(hex: "#1E7BFF")]
        case .tray: return [Color(hex: "#5BF0D0"), Color(hex: "#00A88F")]
        case .converter: return [Color(hex: "#FFB74D"), Color(hex: "#FF6A00")]
        case .text: return [Color(hex: "#FFD966"), Color(hex: "#F5A300")]
        case .clipboard: return [Color(hex: "#7FB2FF"), Color(hex: "#3366FF")]
        case .pomodoro: return [Color(hex: "#FF9966"), Color(hex: "#FF4E50")]
        case .todos: return [Color(hex: "#7AE582"), Color(hex: "#1FAA59")]
        case .camera: return [Color(hex: "#B8BCC6"), Color(hex: "#5F6470")]
        case .agents: return [Color(hex: "#E28CFF"), Color(hex: "#8A2BFF")]
        case .stats: return [Color(hex: "#5EF2B5"), Color(hex: "#0EA5A5")]
        case .tools: return [Color(hex: "#A79BFF"), Color(hex: "#6246EA")]
        }
    }
}

enum HomeWidget: String, CaseIterable, Identifiable {
    case music, calendar, timer, stats, weather, sound
    var id: String { rawValue }
    var title: String {
        switch self {
        case .music: return "Now Playing"
        case .calendar: return "Clock & Calendar"
        case .timer: return "Focus Timer"
        case .stats: return "System (CPU, memory, battery)"
        case .weather: return "Weather"
        case .sound: return "Sound"
        }
    }

    /// How Settings draws the widget.
    var icon: String {
        switch self {
        case .music: return "music.note"
        case .calendar: return "clock.fill"
        case .timer: return "timer"
        case .stats: return "waveform.path.ecg"
        case .weather: return "cloud.sun.fill"
        case .sound: return "dial.medium.fill"
        }
    }

    var colors: [Color] {
        switch self {
        case .music: return [Color(hex: "#FF6F91"), Color(hex: "#7B5CFF")]
        case .calendar: return [Color(hex: "#4A4E59"), Color(hex: "#1B1D22")]
        case .timer: return [Color(hex: "#FFB03D"), Color(hex: "#FF5E3A")]
        case .stats: return [Color(hex: "#A8D92A"), Color(hex: "#3B5A12")]
        case .weather: return [Color(hex: "#6FD6FF"), Color(hex: "#1E7BFF")]
        case .sound: return [Color(hex: "#B8BCC6"), Color(hex: "#5F6470")]
        }
    }
}

enum GlassStyle: String, CaseIterable, Identifiable {
    case liquid, black, tinted
    var id: String { rawValue }
    var title: String {
        switch self {
        case .liquid: return "Liquid Glass"
        case .black: return "Notch Black"
        case .tinted: return "Tinted Frost"
        }
    }
    var note: String {
        switch self {
        case .liquid:
            if #available(macOS 26.0, *) { return "Apple's own Liquid Glass. Your wallpaper and windows shine through it, tinted by each tab's own light." }
            return "Liquid Glass needs macOS 26, so a frosted material stands in for it on this Mac."
        case .black: return "Deep black, like the notch itself. Nothing shines through."
        case .tinted: return "Frosted glass in your accent colour."
        }
    }
}

enum AnimStyle: String, CaseIterable, Identifiable {
    case bouncy, smooth, snappy
    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var open: Animation {
        switch self {
        case .bouncy: return .spring(response: 0.48, dampingFraction: 0.68)
        case .smooth: return .spring(response: 0.5, dampingFraction: 0.86)
        case .snappy: return .spring(response: 0.3, dampingFraction: 0.82)
        }
    }

    var close: Animation {
        switch self {
        case .bouncy: return .spring(response: 0.4, dampingFraction: 0.8)
        case .smooth: return .spring(response: 0.42, dampingFraction: 0.92)
        case .snappy: return .spring(response: 0.26, dampingFraction: 0.9)
        }
    }

    /// The island opens in two overlapping motions, like a drop of liquid: it pours out of the notch first, then spreads.
    var openWidth: Animation {
        switch self {
        case .bouncy: return .spring(response: 0.42, dampingFraction: 0.64)
        case .smooth: return .spring(response: 0.5, dampingFraction: 0.86)
        case .snappy: return .spring(response: 0.3, dampingFraction: 0.78)
        }
    }

    var openHeight: Animation {
        switch self {
        case .bouncy: return .spring(response: 0.5, dampingFraction: 0.7)
        case .smooth: return .spring(response: 0.56, dampingFraction: 0.9)
        case .snappy: return .spring(response: 0.34, dampingFraction: 0.82)
        }
    }

    var closeHeight: Animation {
        switch self {
        case .bouncy: return .spring(response: 0.34, dampingFraction: 0.86)
        case .smooth: return .spring(response: 0.4, dampingFraction: 0.95)
        case .snappy: return .spring(response: 0.24, dampingFraction: 0.92)
        }
    }

    var closeWidth: Animation {
        switch self {
        case .bouncy: return .spring(response: 0.38, dampingFraction: 0.74)
        case .smooth: return .spring(response: 0.44, dampingFraction: 0.92)
        case .snappy: return .spring(response: 0.26, dampingFraction: 0.88)
        }
    }
}

/// Where settings are kept. Sample-content runs for the README pictures use a throwaway set instead (see Demo.swift).
let prefs: UserDefaults = Demo.on ? Demo.prefs : .standard

/// The clipboard. Sample-content runs get a private one, so trying things out never replaces what you have copied.
let board: NSPasteboard = Demo.on ? NSPasteboard(name: .init("app.notchpilot.demo")) : .general

/// Links, files and apps are opened through these two, so sample-content runs can note it down instead.
func openOutside(_ url: URL) {
    if Demo.on { Demo.note("opened \(url.absoluteString)") } else { NSWorkspace.shared.open(url) }
}

func launchApp(_ url: URL) {
    if Demo.on { Demo.note("launched \(url.lastPathComponent)") } else { NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
}

func showInFinder(_ url: URL) {
    if Demo.on { Demo.note("showed \(url.lastPathComponent) in Finder") } else { NSWorkspace.shared.activateFileViewerSelecting([url]) }
}

/// All user-customisable options, persisted in UserDefaults.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let d = prefs

    @Published var style: GlassStyle { didSet { d.set(style.rawValue, forKey: "style") } }
    @Published var animStyle: AnimStyle { didSet { d.set(animStyle.rawValue, forKey: "animStyle") } }
    @Published var darkMode: Bool { didSet { d.set(darkMode, forKey: "darkMode"); applyAppearance() } }
    @Published var accentHex: String { didSet { d.set(accentHex, forKey: "accentHex") } }
    @Published var expandedWidth: Double { didSet { d.set(expandedWidth, forKey: "expandedWidth3") } }
    @Published var expandedHeight: Double { didSet { d.set(expandedHeight, forKey: "bodyHeight") } }
    @Published var ambientGlow: Bool { didSet { d.set(ambientGlow, forKey: "ambientGlow") } }
    @Published var lightSweep: Bool { didSet { d.set(lightSweep, forKey: "lightSweep") } }
    @Published var dockMagnify: Bool { didSet { d.set(dockMagnify, forKey: "dockMagnify") } }
    @Published var cornerRadius: Double { didSet { d.set(cornerRadius, forKey: "cornerRadius") } }
    @Published var hoverDelay: Double { didSet { d.set(hoverDelay, forKey: "hoverDelay") } }
    @Published var openOnHover: Bool { didSet { d.set(openOnHover, forKey: "openOnHover") } }
    @Published var closeDelay: Double { didSet { d.set(closeDelay, forKey: "closeDelay") } }
    @Published var dragHint: Bool { didSet { d.set(dragHint, forKey: "dragHint") } }
    @Published var hotKey: HotKeyChoice { didSet { d.set(hotKey.rawValue, forKey: "hotKey"); HotKey.shared.apply() } }
    @Published var deviceAlerts: Bool { didSet { d.set(deviceAlerts, forKey: "deviceAlerts") } }
    @Published var haptics: Bool { didSet { d.set(haptics, forKey: "haptics") } }
    @Published var showLiveActivities: Bool { didSet { d.set(showLiveActivities, forKey: "showLiveActivities") } }
    @Published var showTabLabels: Bool { didSet { d.set(showTabLabels, forKey: "showTabLabels") } }
    @Published var musicWall: MusicWall { didSet { d.set(musicWall.rawValue, forKey: "musicWall") } }
    @Published var showLyrics: Bool { didSet { d.set(showLyrics, forKey: "showLyrics") } }
    @Published var findCovers: Bool { didSet { d.set(findCovers, forKey: "findCovers") } }
    @Published var moduleOrder: [Module] { didSet { d.set(moduleOrder.map(\.rawValue), forKey: "moduleOrder") } }
    @Published var enabledModules: Set<Module> { didSet { d.set(enabledModules.map(\.rawValue), forKey: "enabledModules") } }
    @Published var homeWidgets: Set<HomeWidget> { didSet { d.set(homeWidgets.map(\.rawValue), forKey: "homeWidgets2") } }
    @Published var pomodoroFocus: Int { didSet { d.set(pomodoroFocus, forKey: "pomodoroFocus") } }
    @Published var pomodoroShortBreak: Int { didSet { d.set(pomodoroShortBreak, forKey: "pomodoroShortBreak") } }
    @Published var pomodoroLongBreak: Int { didSet { d.set(pomodoroLongBreak, forKey: "pomodoroLongBreak") } }
    @Published var clipboardLimit: Int { didSet { d.set(clipboardLimit, forKey: "clipboardLimit") } }
    @Published var agentPort: Int { didSet { d.set(agentPort, forKey: "agentPort") } }
    @Published var autoOpenOnAgentRequest: Bool { didSet { d.set(autoOpenOnAgentRequest, forKey: "autoOpenOnAgentRequest") } }
    @Published var meetingAlertMinutes: Int { didSet { d.set(meetingAlertMinutes, forKey: "meetingAlertMinutes") } }
    @Published var chargingFlash: Bool { didSet { d.set(chargingFlash, forKey: "chargingFlash") } }
    /// 0 is smoky, 1 is almost clear.
    @Published var glassClarity: Double { didSet { d.set(glassClarity, forKey: "glassClarity") } }
    @Published var volumeHUD: Bool { didSet { d.set(volumeHUD, forKey: "volumeHUD") } }
    @Published var showOnAllSpaces: Bool { didSet { d.set(showOnAllSpaces, forKey: "showOnAllSpaces") } }
    @Published var hideInFullScreen: Bool { didSet { d.set(hideInFullScreen, forKey: "hideInFullScreen") } }
    @Published var weatherCity: String { didSet { d.set(weatherCity, forKey: "weatherCity") } }
    @Published var fahrenheit: Bool { didSet { d.set(fahrenheit, forKey: "fahrenheit") } }
    @Published var speechRate: Double { didSet { d.set(speechRate, forKey: "speechRate") } }
    @Published var speechVoice: String { didSet { d.set(speechVoice, forKey: "speechVoice") } }
    @Published var catchScreenshots: Bool { didSet { d.set(catchScreenshots, forKey: "catchScreenshots") } }
    @Published var watchDownloads: Bool { didSet { d.set(watchDownloads, forKey: "watchDownloads") } }
    @Published var downloadsToTray: Bool { didSet { d.set(downloadsToTray, forKey: "downloadsToTray") } }

    private init() {
        d.register(defaults: [
            "style": GlassStyle.liquid.rawValue,
            "animStyle": AnimStyle.bouncy.rawValue,
            "darkMode": true,
            "accentHex": "#FF9F0A",
            "expandedWidth3": 1080.0,
            "bodyHeight": 236.0,
            "ambientGlow": true,
            "glassClarity": 0.6,
            "lightSweep": true,
            "dockMagnify": true,
            "cornerRadius": 32.0,
            "hoverDelay": 0.12,
            "openOnHover": true,
            "closeDelay": 0.45,
            "dragHint": true,
            "hotKey": HotKeyChoice.ctrlOptN.rawValue,
            "deviceAlerts": true,
            "haptics": true,
            "showLiveActivities": true,
            "showTabLabels": true,
            "showLyrics": true,
            "findCovers": true,
            "pomodoroFocus": 25,
            "pomodoroShortBreak": 5,
            "pomodoroLongBreak": 15,
            "clipboardLimit": 40,
            "agentPort": 47823,
            "autoOpenOnAgentRequest": true,
            "meetingAlertMinutes": 5,
            "chargingFlash": true,
            "volumeHUD": true,
            "showOnAllSpaces": true,
            "hideInFullScreen": false,
            "weatherCity": "",
            "fahrenheit": false,
            "speechRate": 0.5,
            "speechVoice": "",
            "catchScreenshots": true,
            "watchDownloads": true,
            "downloadsToTray": false,
        ])
        style = GlassStyle(rawValue: d.string(forKey: "style") ?? "") ?? .liquid
        animStyle = AnimStyle(rawValue: d.string(forKey: "animStyle") ?? "") ?? .bouncy
        darkMode = d.bool(forKey: "darkMode")
        accentHex = d.string(forKey: "accentHex") ?? "#FF9F0A"
        expandedWidth = max(d.double(forKey: "expandedWidth3"), 760)
        expandedHeight = min(max(d.double(forKey: "bodyHeight"), 236), 300)
        ambientGlow = d.bool(forKey: "ambientGlow")
        glassClarity = d.double(forKey: "glassClarity")
        lightSweep = d.bool(forKey: "lightSweep")
        dockMagnify = d.bool(forKey: "dockMagnify")
        cornerRadius = d.double(forKey: "cornerRadius")
        hoverDelay = d.double(forKey: "hoverDelay")
        openOnHover = d.bool(forKey: "openOnHover")
        closeDelay = d.double(forKey: "closeDelay")
        dragHint = d.bool(forKey: "dragHint")
        hotKey = HotKeyChoice(rawValue: d.string(forKey: "hotKey") ?? "") ?? .ctrlOptN
        deviceAlerts = d.bool(forKey: "deviceAlerts")
        haptics = d.bool(forKey: "haptics")
        showLiveActivities = d.bool(forKey: "showLiveActivities")
        showTabLabels = d.bool(forKey: "showTabLabels")
        showLyrics = d.bool(forKey: "showLyrics")
        findCovers = d.bool(forKey: "findCovers")
        musicWall = MusicWall(rawValue: d.string(forKey: "musicWall") ?? "") ?? .lyrics
        pomodoroFocus = d.integer(forKey: "pomodoroFocus")
        pomodoroShortBreak = d.integer(forKey: "pomodoroShortBreak")
        pomodoroLongBreak = d.integer(forKey: "pomodoroLongBreak")
        clipboardLimit = d.integer(forKey: "clipboardLimit")
        agentPort = d.integer(forKey: "agentPort")
        autoOpenOnAgentRequest = d.bool(forKey: "autoOpenOnAgentRequest")
        meetingAlertMinutes = d.integer(forKey: "meetingAlertMinutes")
        chargingFlash = d.bool(forKey: "chargingFlash")
        volumeHUD = d.bool(forKey: "volumeHUD")
        showOnAllSpaces = d.bool(forKey: "showOnAllSpaces")
        hideInFullScreen = d.bool(forKey: "hideInFullScreen")
        weatherCity = d.string(forKey: "weatherCity") ?? ""
        fahrenheit = d.bool(forKey: "fahrenheit")
        speechRate = d.double(forKey: "speechRate")
        speechVoice = d.string(forKey: "speechVoice") ?? ""
        catchScreenshots = d.bool(forKey: "catchScreenshots")
        watchDownloads = d.bool(forKey: "watchDownloads")
        downloadsToTray = d.bool(forKey: "downloadsToTray")

        // Module order: Home always first for new installs; new modules get appended and switched on.
        let known = Set(d.stringArray(forKey: "knownModules") ?? [])
        var order = (d.stringArray(forKey: "moduleOrder") ?? []).compactMap(Module.init(rawValue:))
        if !order.contains(.home) { order.insert(.home, at: 0) }
        for (i, m) in Module.allCases.enumerated() where !order.contains(m) {
            // New tabs slot in next to their usual neighbour.
            let at = i > 0 ? order.firstIndex(of: Module.allCases[i - 1]).map { $0 + 1 } : nil
            order.insert(m, at: at ?? order.count)
        }
        moduleOrder = order
        var enabled = d.stringArray(forKey: "enabledModules").map { Set($0.compactMap(Module.init(rawValue:))) }
            ?? Set(Module.allCases)
        for m in Module.allCases where !known.contains(m.rawValue) { enabled.insert(m) }
        enabledModules = enabled
        d.set(Module.allCases.map(\.rawValue), forKey: "knownModules")

        if let w = d.stringArray(forKey: "homeWidgets2") {
            homeWidgets = Set(w.compactMap(HomeWidget.init(rawValue:)))
        } else {
            homeWidgets = [.music, .calendar, .timer, .stats, .weather]
        }
    }

    var accent: Color {
        get { Color(hex: accentHex) }
        set { accentHex = newValue.hexString }
    }

    var visibleModules: [Module] { moduleOrder.filter { enabledModules.contains($0) } }
    func isOn(_ m: Module) -> Bool { enabledModules.contains(m) }

    func applyAppearance() {
        NSApp?.appearance = darkMode ? NSAppearance(named: .darkAqua) : nil
    }

    func resetAppearance() {
        style = .liquid
        animStyle = .bouncy
        accentHex = "#FF9F0A"
        expandedWidth = 1080
        expandedHeight = 236
        cornerRadius = 32
        glassClarity = 0.6
        ambientGlow = true
        lightSweep = true
        dockMagnify = true
    }
}

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255)
    }

    var hexString: String {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .white
        return String(format: "#%02X%02X%02X",
                      Int(round(c.redComponent * 255)),
                      Int(round(c.greenComponent * 255)),
                      Int(round(c.blueComponent * 255)))
    }
}

enum Storage {
    static var dir: URL {
        if Demo.on { return Demo.dir }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("NotchPilot", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func load<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        let file = dir.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: file) else { return nil }
        if let v = try? JSONDecoder().decode(T.self, from: data) { return v }
        // Unreadable: keep a copy, because the next save replaces the file.
        try? data.write(to: file.appendingPathExtension("bak"))
        return nil
    }

    static func save<T: Encodable>(_ value: T, _ name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: dir.appendingPathComponent(name), options: .atomic)
    }
}

func haptic() {
    guard AppSettings.shared.haptics else { return }
    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
}
