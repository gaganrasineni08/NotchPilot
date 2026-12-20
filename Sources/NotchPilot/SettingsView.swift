import SwiftUI
import AppKit
import ServiceManagement

@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()
    private var window: NSWindow?
    let tabModel = SettingsTabModel()

    func show(tab: String? = nil) {
        if let tab { tabModel.tab = tab }
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 520),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "NotchPilot Settings"
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: SettingsView().environmentObject(tabModel))
            w.center()
            w.delegate = self
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

final class SettingsTabModel: ObservableObject {
    @Published var tab = "general"
}

struct SettingsView: View {
    @EnvironmentObject var tabs: SettingsTabModel

    var body: some View {
        TabView(selection: $tabs.tab) {
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }.tag("general")
            AppearanceSettings().tabItem { Label("Appearance", systemImage: "paintpalette") }.tag("appearance")
            HomeSettings().tabItem { Label("Home", systemImage: "house") }.tag("home")
            ModulesSettings().tabItem { Label("Tabs", systemImage: "square.grid.2x2") }.tag("modules")
            FeatureSettings().tabItem { Label("Features", systemImage: "slider.horizontal.3") }.tag("features")
            AgentSettings().tabItem { Label("AI Agents", systemImage: "sparkles") }.tag("agents")
            AboutSettings().tabItem { Label("About", systemImage: "info.circle") }.tag("about")
        }
        .padding(20)
        .frame(minWidth: 640, minHeight: 480)
    }
}

struct GeneralSettings: View {
    @ObservedObject var s = AppSettings.shared
    @Local private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Local private var loginError = ""

    var body: some View {
        Form {
            Section("Behaviour") {
                Toggle("Open when the pointer hovers over the notch", isOn: $s.openOnHover)
                if s.openOnHover {
                    LabeledContent("Hover delay") {
                        HStack {
                            Slider(value: $s.hoverDelay, in: 0...1, step: 0.05)
                            Text(String(format: "%.2fs", s.hoverDelay)).monospacedDigit().frame(width: 44)
                        }
                    }
                } else {
                    Text("Click the notch to open it.").foregroundStyle(.secondary)
                }
                Toggle("Haptic feedback on the trackpad", isOn: $s.haptics)
                Toggle("Show live activities beside the notch", isOn: $s.showLiveActivities)
                Toggle("Show on every Space", isOn: $s.showOnAllSpaces)
                Toggle("Hide when an app is full screen", isOn: $s.hideInFullScreen)
            }
            Section("Startup") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                            loginError = ""
                        } catch {
                            loginError = "Couldn't change this: \(error.localizedDescription). Move NotchPilot to /Applications and try again."
                        }
                    }
                if !loginError.isEmpty { Text(loginError).foregroundStyle(.red).font(.caption) }
            }
        }
        .formStyle(.grouped)
    }
}

struct AppearanceSettings: View {
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var c = NotchController.shared

    var body: some View {
        Form {
            Section("Style") {
                Toggle("Dark mode for NotchPilot (settings and menus)", isOn: $s.darkMode)
                Picker("Material", selection: $s.style) {
                    ForEach(GlassStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if s.style == .liquid {
                    if #available(macOS 26.0, *) {
                        Text("Uses the system Liquid Glass material.").foregroundStyle(.secondary).font(.caption)
                    } else {
                        Text("Liquid Glass needs macOS 26; a frosted material is used instead.").foregroundStyle(.secondary).font(.caption)
                    }
                }
                ColorPicker("Accent colour", selection: Binding(get: { s.accent }, set: { s.accent = $0 }), supportsOpacity: false)
                HStack {
                    ForEach(["#FF9F0A", "#5E9EFF", "#FF6B6B", "#4CD97B", "#B78CFF", "#FF7AC6", "#64D2FF", "#FFFFFF"], id: \.self) { hex in
                        Circle().fill(Color(hex: hex)).frame(width: 20, height: 20)
                            .overlay(Circle().strokeBorder(.primary.opacity(s.accentHex == hex ? 0.9 : 0), lineWidth: 2))
                            .onTapGesture { s.accentHex = hex }
                    }
                }
                Toggle("Show the tab name in the tab bar", isOn: $s.showTabLabels)
            }
            Section("Animation") {
                Picker("Open & close", selection: $s.animStyle) {
                    ForEach(AnimStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Text("Bouncy overshoots a little like the iPhone island; Smooth glides; Snappy is quickest.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Size") {
                LabeledContent("Width") {
                    HStack { Slider(value: $s.expandedWidth, in: 640...1300, step: 10); Text("\(Int(s.expandedWidth))").monospacedDigit().frame(width: 40) }
                }
                LabeledContent("Height") {
                    HStack { Slider(value: $s.expandedHeight, in: 190...420, step: 2); Text("\(Int(s.expandedHeight))").monospacedDigit().frame(width: 40) }
                }
                LabeledContent("Corner radius") {
                    HStack { Slider(value: $s.cornerRadius, in: 12...48, step: 1); Text("\(Int(s.cornerRadius))").monospacedDigit().frame(width: 40) }
                }
            }
            Section {
                HStack {
                    Button("Preview in the notch") { c.expand(); c.pinned = true }
                    Button("Close preview") { c.pinned = false; c.collapse() }
                    Spacer()
                    Button("Reset appearance") { s.resetAppearance() }
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct HomeSettings: View {
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        Form {
            Section("Widgets on the Home tab") {
                ForEach(HomeWidget.allCases) { w in
                    Toggle(w.title, isOn: Binding(
                        get: { s.homeWidgets.contains(w) },
                        set: { on in if on { s.homeWidgets.insert(w) } else { s.homeWidgets.remove(w) } }))
                }
                Text("Five widgets fit well at the default width; widen the island in Appearance for all six.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct ModulesSettings: View {
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Turn tabs on or off, and drag to change their order in the tab bar.")
                .foregroundStyle(.secondary)
            List {
                ForEach(s.moduleOrder) { m in
                    HStack {
                        Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                        Image(systemName: m.icon).frame(width: 22)
                        Text(m.title)
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { s.enabledModules.contains(m) },
                            set: { on in
                                if on { s.enabledModules.insert(m) } else { s.enabledModules.remove(m) }
                                if m == .agents { on ? AgentStore.shared.start() : AgentStore.shared.server.stop() }
                                if m == .calendar && on { CalendarStore.shared.start() }
                            })).toggleStyle(.switch).labelsHidden()
                    }
                    .padding(.vertical, 2)
                }
                .onMove { s.moduleOrder.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.inset(alternatesRowBackgrounds: true))
        }
    }
}

struct FeatureSettings: View {
    @ObservedObject var s = AppSettings.shared
    @Local private var city = AppSettings.shared.weatherCity

    var body: some View {
        Form {
            Section("Music & lyrics") {
                Toggle("Show synced lyrics (from LRCLIB.net)", isOn: $s.showLyrics)
                Text("Track and artist names are sent to lrclib.net to find lyrics.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Sound") {
                Toggle("Show volume changes in the notch", isOn: $s.volumeHUD)
            }
            Section("Weather") {
                HStack {
                    TextField("City", text: $city).onSubmit { WeatherStore.shared.setCity(city) }
                    Button("Save") { WeatherStore.shared.setCity(city) }
                }
                Toggle("Use Fahrenheit", isOn: $s.fahrenheit).onChange(of: s.fahrenheit) { _, _ in WeatherStore.shared.refresh() }
                Text("The city name is sent to open-meteo.com to get the forecast.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Read aloud") {
                LabeledContent("Speed") {
                    HStack { Image(systemName: "tortoise"); Slider(value: $s.speechRate, in: 0.25...0.75); Image(systemName: "hare") }
                }
                Picker("Voice", selection: $s.speechVoice) {
                    Text("System default").tag("")
                    ForEach(TextToolStore.voices.prefix(80), id: \.identifier) { v in
                        Text("\(v.name) (\(v.language))").tag(v.identifier)
                    }
                }
                Button("Test voice") { TextToolStore.shared.speak("Hi! This is how NotchPilot reads your text aloud.") }
                Text("For more natural voices, download Enhanced or Premium voices in System Settings → Accessibility → Spoken Content.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Tray") {
                Toggle("Catch new screenshots in the Tray", isOn: $s.catchScreenshots)
                Toggle("Show a notch alert when a download finishes", isOn: $s.watchDownloads)
                Toggle("Also add finished downloads to the Tray", isOn: $s.downloadsToTray).disabled(!s.watchDownloads)
            }
            Section("Timers") {
                Stepper("Focus: \(s.pomodoroFocus) min", value: $s.pomodoroFocus, in: 1...120)
                Stepper("Short break: \(s.pomodoroShortBreak) min", value: $s.pomodoroShortBreak, in: 1...30)
                Stepper("Long break: \(s.pomodoroLongBreak) min", value: $s.pomodoroLongBreak, in: 5...60, step: 5)
            }
            Section("Calendar") {
                Stepper("Show the next meeting \(s.meetingAlertMinutes) min before it starts", value: $s.meetingAlertMinutes, in: 1...30)
            }
            Section("Clipboard") {
                Stepper("Keep the last \(s.clipboardLimit) items", value: $s.clipboardLimit, in: 5...200, step: 5)
                Text("History is kept in memory only and is cleared when NotchPilot quits.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Battery") {
                Toggle("Flash the notch when charging starts or stops", isOn: $s.chargingFlash)
            }
        }
        .formStyle(.grouped)
    }
}

struct AgentSettings: View {
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var a = AgentStore.shared
    @Local private var status = ""
    @Local private var installed = AgentStore.shared.claudeHooksInstalled

    var codexLine: String { #"notify = ["\#(AgentStore.hookDir.path)/codex-notify.sh"]"# }

    var body: some View {
        Form {
            Section("Local server") {
                LabeledContent("Status", value: a.serverStatus)
                LabeledContent("Port") {
                    TextField("", value: $s.agentPort, format: .number.grouping(.never)).frame(width: 80)
                        .onSubmit { a.start(); try? a.writeScripts() }
                }
                Toggle("Open the notch when an agent asks for permission", isOn: $s.autoOpenOnAgentRequest)
            }
            Section("Claude Code") {
                Text("Adds hooks to ~/.claude/settings.json so permission prompts, “finished” and “needs attention” events show up in the notch. A backup is saved as settings.json.notchpilot.bak. If NotchPilot isn't running, Claude Code asks in the terminal as usual.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button(installed ? "Reinstall hooks" : "Connect Claude Code") {
                        do { let p = try a.installClaudeHooks(); status = "Updated \(p)"; installed = true }
                        catch { status = error.localizedDescription }
                    }
                    if installed {
                        Button("Disconnect") {
                            do { try a.uninstallClaudeHooks(); status = "Removed NotchPilot hooks"; installed = false }
                            catch { status = error.localizedDescription }
                        }
                    }
                    Spacer()
                    if installed { Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                }
                if !a.alwaysAllow.isEmpty {
                    LabeledContent("Always allowed") {
                        HStack {
                            Text(a.alwaysAllow.sorted().joined(separator: ", ")).lineLimit(2)
                            Button("Reset") { a.alwaysAllow.removeAll() }
                        }
                    }
                }
            }
            Section("Codex CLI") {
                Text("Codex can tell NotchPilot when a turn finishes. Add this line to ~/.codex/config.toml:")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Text(codexLine).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    Spacer()
                    Button("Copy") {
                        try? a.writeScripts()
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(codexLine, forType: .string)
                        status = "Copied. The script was written to \(AgentStore.hookDir.path)"
                    }
                }
            }
            if !status.isEmpty { Text(status).font(.caption).foregroundStyle(.secondary) }
        }
        .formStyle(.grouped)
    }
}

struct AboutSettings: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "capsule.portrait.tophalf.filled").font(.system(size: 44)).foregroundStyle(.tint)
            Text("NotchPilot").font(.title.bold())
            Text("Your MacBook notch, as a Dynamic Island.").foregroundStyle(.secondary)
            Text("Version 0.2.0").font(.caption).foregroundStyle(.tertiary)
            Divider().padding(.vertical, 6)
            VStack(alignment: .leading, spacing: 4) {
                Text("Permissions NotchPilot may ask for").font(.headline)
                Text("• Automation (Music, Spotify) for now playing and controls")
                Text("• Calendars for meetings and join buttons")
                Text("• Camera for the mirror (only while it's open)")
                Text("• Notifications for Pomodoro and agent alerts")
            }
            .font(.callout)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding()
    }
}
