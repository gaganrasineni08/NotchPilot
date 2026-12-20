import SwiftUI
import AppKit

enum Module: String, CaseIterable, Identifiable, Codable {
    case music, calendar, tray, converter, clipboard, pomodoro, todos, camera, agents, stats

    var id: String { rawValue }

    var title: String {
        switch self {
        case .music: return "Music"
        case .calendar: return "Calendar"
        case .tray: return "Tray"
        case .converter: return "Converter"
        case .clipboard: return "Clipboard"
        case .pomodoro: return "Pomodoro"
        case .todos: return "To-dos"
        case .camera: return "Mirror"
        case .agents: return "AI Agents"
        case .stats: return "System"
        }
    }

    var icon: String {
        switch self {
        case .music: return "music.note"
        case .calendar: return "calendar"
        case .tray: return "tray.full"
        case .converter: return "arrow.2.squarepath"
        case .clipboard: return "doc.on.clipboard"
        case .pomodoro: return "timer"
        case .todos: return "checklist"
        case .camera: return "camera"
        case .agents: return "sparkles"
        case .stats: return "gauge.with.dots.needle.33percent"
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

/// All user-customisable options, persisted in UserDefaults.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let d = UserDefaults.standard

    @Published var style: GlassStyle { didSet { d.set(style.rawValue, forKey: "style") } }
    @Published var accentHex: String { didSet { d.set(accentHex, forKey: "accentHex") } }
    @Published var expandedWidth: Double { didSet { d.set(expandedWidth, forKey: "expandedWidth") } }
    @Published var expandedHeight: Double { didSet { d.set(expandedHeight, forKey: "expandedHeight") } }
    @Published var cornerRadius: Double { didSet { d.set(cornerRadius, forKey: "cornerRadius") } }
    @Published var hoverDelay: Double { didSet { d.set(hoverDelay, forKey: "hoverDelay") } }
    @Published var openOnHover: Bool { didSet { d.set(openOnHover, forKey: "openOnHover") } }
    @Published var haptics: Bool { didSet { d.set(haptics, forKey: "haptics") } }
    @Published var showLiveActivities: Bool { didSet { d.set(showLiveActivities, forKey: "showLiveActivities") } }
    @Published var showLyrics: Bool { didSet { d.set(showLyrics, forKey: "showLyrics") } }
    @Published var lyricsInCollapsed: Bool { didSet { d.set(lyricsInCollapsed, forKey: "lyricsInCollapsed") } }
    @Published var moduleOrder: [Module] {
        didSet { d.set(moduleOrder.map(\.rawValue), forKey: "moduleOrder") }
    }
    @Published var enabledModules: Set<Module> {
        didSet { d.set(enabledModules.map(\.rawValue), forKey: "enabledModules") }
    }
    @Published var pomodoroFocus: Int { didSet { d.set(pomodoroFocus, forKey: "pomodoroFocus") } }
    @Published var pomodoroShortBreak: Int { didSet { d.set(pomodoroShortBreak, forKey: "pomodoroShortBreak") } }
    @Published var pomodoroLongBreak: Int { didSet { d.set(pomodoroLongBreak, forKey: "pomodoroLongBreak") } }
    @Published var clipboardLimit: Int { didSet { d.set(clipboardLimit, forKey: "clipboardLimit") } }
    @Published var agentPort: Int { didSet { d.set(agentPort, forKey: "agentPort") } }
    @Published var autoOpenOnAgentRequest: Bool { didSet { d.set(autoOpenOnAgentRequest, forKey: "autoOpenOnAgentRequest") } }
    @Published var meetingAlertMinutes: Int { didSet { d.set(meetingAlertMinutes, forKey: "meetingAlertMinutes") } }
    @Published var chargingFlash: Bool { didSet { d.set(chargingFlash, forKey: "chargingFlash") } }
    @Published var showOnAllSpaces: Bool { didSet { d.set(showOnAllSpaces, forKey: "showOnAllSpaces") } }
    @Published var hideInFullScreen: Bool { didSet { d.set(hideInFullScreen, forKey: "hideInFullScreen") } }

    private init() {
        d.register(defaults: [
            "style": GlassStyle.liquid.rawValue,
            "accentHex": "#5E9EFF",
            "expandedWidth": 660.0,
            "expandedHeight": 250.0,
            "cornerRadius": 28.0,
            "hoverDelay": 0.15,
            "openOnHover": true,
            "haptics": true,
            "showLiveActivities": true,
            "showLyrics": true,
            "lyricsInCollapsed": false,
            "pomodoroFocus": 25,
            "pomodoroShortBreak": 5,
            "pomodoroLongBreak": 15,
            "clipboardLimit": 30,
            "agentPort": 47823,
            "autoOpenOnAgentRequest": true,
            "meetingAlertMinutes": 5,
            "chargingFlash": true,
            "showOnAllSpaces": true,
            "hideInFullScreen": false,
        ])
        style = GlassStyle(rawValue: d.string(forKey: "style") ?? "") ?? .liquid
        accentHex = d.string(forKey: "accentHex") ?? "#5E9EFF"
        expandedWidth = d.double(forKey: "expandedWidth")
        expandedHeight = d.double(forKey: "expandedHeight")
        cornerRadius = d.double(forKey: "cornerRadius")
        hoverDelay = d.double(forKey: "hoverDelay")
        openOnHover = d.bool(forKey: "openOnHover")
        haptics = d.bool(forKey: "haptics")
        showLiveActivities = d.bool(forKey: "showLiveActivities")
        showLyrics = d.bool(forKey: "showLyrics")
        lyricsInCollapsed = d.bool(forKey: "lyricsInCollapsed")
        pomodoroFocus = d.integer(forKey: "pomodoroFocus")
        pomodoroShortBreak = d.integer(forKey: "pomodoroShortBreak")
        pomodoroLongBreak = d.integer(forKey: "pomodoroLongBreak")
        clipboardLimit = d.integer(forKey: "clipboardLimit")
        agentPort = d.integer(forKey: "agentPort")
        autoOpenOnAgentRequest = d.bool(forKey: "autoOpenOnAgentRequest")
        meetingAlertMinutes = d.integer(forKey: "meetingAlertMinutes")
        chargingFlash = d.bool(forKey: "chargingFlash")
        showOnAllSpaces = d.bool(forKey: "showOnAllSpaces")
        hideInFullScreen = d.bool(forKey: "hideInFullScreen")

        var order = (d.stringArray(forKey: "moduleOrder") ?? []).compactMap(Module.init(rawValue:))
        for m in Module.allCases where !order.contains(m) { order.append(m) }
        moduleOrder = order
        if let enabled = d.stringArray(forKey: "enabledModules") {
            enabledModules = Set(enabled.compactMap(Module.init(rawValue:)))
        } else {
            enabledModules = Set(Module.allCases)
        }
    }

    var accent: Color {
        get { Color(hex: accentHex) }
        set { accentHex = newValue.hexString }
    }

    var visibleModules: [Module] { moduleOrder.filter { enabledModules.contains($0) } }

    func isOn(_ m: Module) -> Bool { enabledModules.contains(m) }

    func resetAppearance() {
        style = .liquid
        accentHex = "#5E9EFF"
        expandedWidth = 660
        expandedHeight = 250
        cornerRadius = 28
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
