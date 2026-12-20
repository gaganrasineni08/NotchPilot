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
}

enum HomeWidget: String, CaseIterable, Identifiable {
    case music, timer, sound, stats, weather, calendar
    var id: String { rawValue }
    var title: String {
        switch self {
        case .music: return "Now Playing"
        case .timer: return "Focus Timer"
        case .sound: return "Sound"
        case .stats: return "CPU & Battery"
        case .weather: return "Weather"
        case .calendar: return "Calendar"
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
}

/// All user-customisable options, persisted in UserDefaults.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let d = UserDefaults.standard

    @Published var style: GlassStyle { didSet { d.set(style.rawValue, forKey: "style") } }
    @Published var animStyle: AnimStyle { didSet { d.set(animStyle.rawValue, forKey: "animStyle") } }
    @Published var darkMode: Bool { didSet { d.set(darkMode, forKey: "darkMode"); applyAppearance() } }
    @Published var accentHex: String { didSet { d.set(accentHex, forKey: "accentHex") } }
    @Published var expandedWidth: Double { didSet { d.set(expandedWidth, forKey: "expandedWidth2") } }
    @Published var expandedHeight: Double { didSet { d.set(expandedHeight, forKey: "expandedHeight2") } }
    @Published var cornerRadius: Double { didSet { d.set(cornerRadius, forKey: "cornerRadius") } }
    @Published var hoverDelay: Double { didSet { d.set(hoverDelay, forKey: "hoverDelay") } }
    @Published var openOnHover: Bool { didSet { d.set(openOnHover, forKey: "openOnHover") } }
    @Published var haptics: Bool { didSet { d.set(haptics, forKey: "haptics") } }
    @Published var showLiveActivities: Bool { didSet { d.set(showLiveActivities, forKey: "showLiveActivities") } }
    @Published var showTabLabels: Bool { didSet { d.set(showTabLabels, forKey: "showTabLabels") } }
    @Published var showLyrics: Bool { didSet { d.set(showLyrics, forKey: "showLyrics") } }
    @Published var moduleOrder: [Module] { didSet { d.set(moduleOrder.map(\.rawValue), forKey: "moduleOrder") } }
    @Published var enabledModules: Set<Module> { didSet { d.set(enabledModules.map(\.rawValue), forKey: "enabledModules") } }
    @Published var homeWidgets: Set<HomeWidget> { didSet { d.set(homeWidgets.map(\.rawValue), forKey: "homeWidgets") } }
    @Published var pomodoroFocus: Int { didSet { d.set(pomodoroFocus, forKey: "pomodoroFocus") } }
    @Published var pomodoroShortBreak: Int { didSet { d.set(pomodoroShortBreak, forKey: "pomodoroShortBreak") } }
    @Published var pomodoroLongBreak: Int { didSet { d.set(pomodoroLongBreak, forKey: "pomodoroLongBreak") } }
    @Published var clipboardLimit: Int { didSet { d.set(clipboardLimit, forKey: "clipboardLimit") } }
    @Published var agentPort: Int { didSet { d.set(agentPort, forKey: "agentPort") } }
    @Published var autoOpenOnAgentRequest: Bool { didSet { d.set(autoOpenOnAgentRequest, forKey: "autoOpenOnAgentRequest") } }
    @Published var meetingAlertMinutes: Int { didSet { d.set(meetingAlertMinutes, forKey: "meetingAlertMinutes") } }
    @Published var chargingFlash: Bool { didSet { d.set(chargingFlash, forKey: "chargingFlash") } }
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
            "expandedWidth2": 1060.0,
            "expandedHeight2": 214.0,
            "cornerRadius": 32.0,
            "hoverDelay": 0.12,
            "openOnHover": true,
            "haptics": true,
            "showLiveActivities": true,
            "showTabLabels": true,
            "showLyrics": true,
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
        expandedWidth = d.double(forKey: "expandedWidth2")
        expandedHeight = d.double(forKey: "expandedHeight2")
        cornerRadius = d.double(forKey: "cornerRadius")
        hoverDelay = d.double(forKey: "hoverDelay")
        openOnHover = d.bool(forKey: "openOnHover")
        haptics = d.bool(forKey: "haptics")
        showLiveActivities = d.bool(forKey: "showLiveActivities")
        showTabLabels = d.bool(forKey: "showTabLabels")
        showLyrics = d.bool(forKey: "showLyrics")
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
        for m in Module.allCases where !order.contains(m) { order.append(m) }
        moduleOrder = order
        var enabled = d.stringArray(forKey: "enabledModules").map { Set($0.compactMap(Module.init(rawValue:))) }
            ?? Set(Module.allCases)
        for m in Module.allCases where !known.contains(m.rawValue) { enabled.insert(m) }
        enabledModules = enabled
        d.set(Module.allCases.map(\.rawValue), forKey: "knownModules")

        if let w = d.stringArray(forKey: "homeWidgets") {
            homeWidgets = Set(w.compactMap(HomeWidget.init(rawValue:)))
        } else {
            homeWidgets = [.music, .timer, .sound, .stats, .calendar]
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
        expandedWidth = 1060
        expandedHeight = 214
        cornerRadius = 32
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
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("NotchPilot", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func load<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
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
