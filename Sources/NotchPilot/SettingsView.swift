import SwiftUI
import AppKit
import ServiceManagement

@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()
    private(set) var window: NSWindow?
    let tabModel = SettingsTabModel()

    func show(tab: String? = nil) {
        if let tab { tabModel.page = SettingsPage(rawValue: tab) ?? .general }
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 860, height: 640),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "NotchPilot Settings"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: SettingsView().environmentObject(tabModel))
            w.contentMinSize = NSSize(width: 760, height: 520)
            w.center()
            w.delegate = self
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) { DockIcon.update(closing: window) }
}

final class SettingsTabModel: ObservableObject {
    @Published var page = SettingsPage.general
}

enum SettingsPage: String, CaseIterable, Identifiable {
    case general, appearance, home, tabs, music, calendar, files, focus, voice, agents, privacy, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .appearance: return "Appearance"
        case .home: return "Home"
        case .tabs: return "Tabs"
        case .music: return "Music"
        case .calendar: return "Calendar and weather"
        case .files: return "Files and clipboard"
        case .focus: return "Focus"
        case .voice: return "Voice"
        case .agents: return "AI agents"
        case .privacy: return "Privacy"
        case .about: return "About"
        }
    }

    var subtitle: String {
        switch self {
        case .general: return "How the island opens, closes and speaks up"
        case .appearance: return "Material, colour, size and motion"
        case .home: return "The widgets you see first"
        case .tabs: return "Which tabs there are, and in what order"
        case .music: return "Lyrics, covers and what stands beside the record player"
        case .calendar: return "Meetings and the forecast"
        case .files: return "What lands in the Tray and the clipboard history"
        case .focus: return "How long you work and rest"
        case .voice: return "How text is read aloud"
        case .agents: return "Approve Claude Code from the notch"
        case .privacy: return "What leaves this Mac, and what macOS may ask you"
        case .about: return "Your notch, as a Dynamic Island"
        }
    }

    var icon: String {
        switch self {
        case .general: return "gearshape.fill"
        case .appearance: return "paintpalette.fill"
        case .home: return Module.home.icon
        case .tabs: return "dock.rectangle"
        case .music: return Module.music.icon
        case .calendar: return Module.calendar.icon
        case .files: return Module.tray.icon
        case .focus: return Module.pomodoro.icon
        case .voice: return Module.text.icon
        case .agents: return Module.agents.icon
        case .privacy: return "hand.raised.fill"
        case .about: return "info"
        }
    }

    var colors: [Color] {
        switch self {
        case .general: return Module.camera.tint
        case .appearance: return [Color(hex: "#FF8AD8"), Color(hex: "#B02BFF")]
        case .home: return Module.home.tint
        case .tabs: return [Color(hex: "#6FD6FF"), Color(hex: "#1E7BFF")]
        case .music: return Module.music.tint
        case .calendar: return Module.calendar.tint
        case .files: return Module.tray.tint
        case .focus: return Module.pomodoro.tint
        case .voice: return Module.text.tint
        case .agents: return Module.agents.tint
        case .privacy: return Module.clipboard.tint
        case .about: return Module.camera.tint
        }
    }

    static let groups: [[SettingsPage]] = [[.general, .appearance, .home, .tabs], [.music, .calendar, .files, .focus, .voice, .agents], [.privacy, .about]]
}

struct SettingsView: View {
    @EnvironmentObject var model: SettingsTabModel

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 226)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 14) {
                    AppIconTile(icon: model.page.icon, colors: model.page.colors, size: 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.page.title).font(.system(size: 21, weight: .bold))
                        Text(model.page.subtitle).font(.system(size: 12.5)).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 28).padding(.top, 24).padding(.bottom, 8)
                page.id(model.page).transition(.opacity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .ignoresSafeArea()
        .frame(minWidth: 760, minHeight: 520)
        .animation(.easeOut(duration: 0.18), value: model.page)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().interpolation(.high).frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 0) {
                    Text("NotchPilot").font(.system(size: 14.5, weight: .bold))
                    Text("Version \(AboutPage.version)").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            .padding(.leading, 5).padding(.top, 46).padding(.bottom, 10)
            ForEach(SettingsPage.groups.indices, id: \.self) { i in
                if i > 0 { Color.clear.frame(height: 9) }
                ForEach(SettingsPage.groups[i]) { SidebarRow(page: $0) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.bottom, 12)
        .frame(maxHeight: .infinity)
        .background {
            ZStack {
                SidebarGlass()
                LinearGradient(colors: [Color(hex: "#6A3BFF").opacity(0.20), Color(hex: "#E0407E").opacity(0.13), Color(hex: "#FF9A5A").opacity(0.12)], startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea()
        }
    }

    @ViewBuilder private var page: some View {
        switch model.page {
        case .general: GeneralPage()
        case .appearance: AppearancePage()
        case .home: HomePage()
        case .tabs: TabsPage()
        case .music: MusicPage()
        case .calendar: CalendarPage()
        case .files: FilesPage()
        case .focus: FocusPage()
        case .voice: VoicePage()
        case .agents: AgentsPage()
        case .privacy: PrivacyPage()
        case .about: AboutPage()
        }
    }
}

private struct SidebarRow: View {
    var page: SettingsPage
    @EnvironmentObject var model: SettingsTabModel
    @Local private var hover = false

    var body: some View {
        let on = model.page == page
        Button { model.page = page } label: {
            HStack(spacing: 9) {
                AppIconTile(icon: page.icon, colors: page.colors, size: 22)
                Text(page.title).font(.system(size: 13, weight: on ? .semibold : .regular)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7).frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(on ? 0.13 : (hover ? 0.06 : 0))))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct SidebarGlass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .sidebar
        v.blendingMode = .behindWindow
        v.state = .followsWindowActiveState
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

// MARK: - Building blocks

private extension View {
    /// Native grouped form on the window's own background.
    func page() -> some View { formStyle(.grouped).scrollContentBackground(.hidden) }
}

private struct Note: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
}

private struct SliderRow: View {
    var title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    var show: (Double) -> String

    init(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, step: Double, show: @escaping (Double) -> String) {
        self.title = title
        _value = value
        self.range = range
        self.step = step
        self.show = show
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 10) {
                // Steps are rounded here instead of using step:, which would draw a tick mark for every one of them.
                Slider(value: Binding(get: { value }, set: { value = ($0 / step).rounded() * step }), in: range).frame(minWidth: 180, maxWidth: 280)
                Text(show(value)).monospacedDigit().foregroundStyle(.secondary).frame(width: 62, alignment: .trailing)
            }
        }
    }
}

// MARK: - General

private struct GeneralPage: View {
    @ObservedObject var s = AppSettings.shared
    @Local private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Local private var loginError = ""

    var body: some View {
        Form {
            Section("Opening and closing") {
                Toggle("Open when the pointer rests on the notch", isOn: $s.openOnHover)
                if s.openOnHover { SliderRow("Wait before opening", $s.hoverDelay, 0...1, step: 0.05) { String(format: "%.2f s", $0) } }
                else { Note("Click the notch to open it.") }
                SliderRow("Wait before closing", $s.closeDelay, 0.1...3, step: 0.05) { String(format: "%.2f s", $0) }
                Picker("Keyboard shortcut", selection: $s.hotKey) { ForEach(HotKeyChoice.allCases) { Text($0.title).tag($0) } }
                Note("While it is open: arrow keys and 1 to 9 switch tabs, Escape closes it.")
            }
            Section("Beside the closed notch") {
                Toggle("Live activities: music, timers, meetings and more", isOn: $s.showLiveActivities)
                Toggle("Volume changes", isOn: $s.volumeHUD)
                Toggle("Headphones and other sound devices connecting", isOn: $s.deviceAlerts)
                Toggle("Charger plugged in or out", isOn: $s.chargingFlash)
                Toggle("Light up when I start dragging a file", isOn: $s.dragHint)
            }
            Section("This Mac") {
                Toggle("Open NotchPilot at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                            loginError = ""
                        } catch {
                            loginError = "Couldn't change this: \(error.localizedDescription). Move NotchPilot to the Applications folder and try again."
                        }
                    }
                if !loginError.isEmpty { Text(loginError).foregroundStyle(.red).font(.caption) }
                Toggle("Feel a tap on the trackpad", isOn: $s.haptics)
                Toggle("Show on every Space", isOn: $s.showOnAllSpaces)
                Toggle("Hide while an app is full screen", isOn: $s.hideInFullScreen)
            }
        }
        .page()
    }
}

// MARK: - Appearance

private struct AppearancePage: View {
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var c = NotchController.shared
    private static let swatches = ["#FF9F0A", "#FF6B6B", "#FF7AC6", "#B78CFF", "#5E9EFF", "#64D2FF", "#4CD97B", "#FFFFFF"]

    var body: some View {
        Form {
            Section {
                IslandPreview().listRowInsets(EdgeInsets())
                HStack {
                    Button(c.isExpanded && c.pinned ? "Close it" : "Try it in the notch") {
                        if c.isExpanded && c.pinned { c.pinned = false; c.collapse() } else { c.expand(); c.pinned = true }
                    }
                    Spacer()
                    Button("Back to the original look") { withAnimation(.spring(response: 0.4)) { s.resetAppearance() } }
                }
            }
            Section("Material and colour") {
                Picker("Material", selection: $s.style) { ForEach(GlassStyle.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                Note(s.style.note)
                if s.style == .liquid { SliderRow("How see-through", $s.glassClarity, 0...1, step: 0.05) { "\(Int(($0 * 100).rounded())) %" } }
                LabeledContent("Accent colour") {
                    HStack(spacing: 7) {
                        ForEach(Self.swatches, id: \.self) { hex in
                            Button { s.accentHex = hex } label: {
                                Circle().fill(Color(hex: hex)).frame(width: 20, height: 20)
                                    .overlay(Circle().strokeBorder(.black.opacity(0.15), lineWidth: 0.5))
                                    .padding(3).overlay(Circle().strokeBorder(Color.primary.opacity(s.accentHex == hex ? 0.85 : 0), lineWidth: 2))
                            }
                            .buttonStyle(.plain).accessibilityLabel("Accent \(hex)")
                        }
                        ColorPicker("", selection: Binding(get: { s.accent }, set: { s.accent = $0 }), supportsOpacity: false).labelsHidden()
                    }
                }
                Toggle("Moving colours behind Home", isOn: $s.ambientGlow)
                Toggle("Keep this window dark in light mode too", isOn: $s.darkMode)
            }
            Section("Size") {
                SliderRow("Width", $s.expandedWidth, 760...1300, step: 10) { "\(Int($0)) pt" }
                SliderRow("Height", $s.expandedHeight, 236...300, step: 2) { "\(Int($0)) pt" }
                SliderRow("Corners", $s.cornerRadius, 12...48, step: 1) { "\(Int($0)) pt" }
            }
            Section("Motion") {
                Picker("Opening and closing", selection: $s.animStyle) { ForEach(AnimStyle.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                Toggle("Band of light around the edge when it opens", isOn: $s.lightSweep)
                Toggle("Tabs swell under the pointer", isOn: $s.dockMagnify)
                Toggle("Show a tab's name under the pointer", isOn: $s.showTabLabels)
            }
        }
        .page()
    }
}

/// Your screen in miniature, with the island at its real proportions.
private struct IslandPreview: View {
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var c = NotchController.shared

    var body: some View {
        GeometryReader { g in
            // Zoomed in on the top of the display, as far as the whole island fits
            let k = min(g.size.width / max(min(c.screen.frame.width, s.expandedWidth + 180), 1), (g.size.height - 14) / (c.neckHeight + s.expandedHeight + 59))
            let shape = IslandShape(neck: c.notchSize.width * k, spread: c.islandWidth * k, height: (c.neckHeight + s.expandedHeight) * k,
                                    radius: s.cornerRadius * k, flare: 0, neckHeight: c.neckHeight * k)
            ZStack(alignment: .top) {
                LinearGradient(colors: [Color(hex: "#3B2A8C"), Color(hex: "#C23F86"), Color(hex: "#FF9A5A")], startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color(hex: "#4FA8FF").opacity(0.75), .clear], center: UnitPoint(x: 0.95, y: 0.05), startRadius: 0, endRadius: 320)
                Rectangle().fill(.black.opacity(0.22)).frame(height: c.neckHeight * k)
                HStack(spacing: 9) {
                    Circle().frame(width: 7, height: 7)
                    ForEach([26.0, 18, 22, 20], id: \.self) { w in Capsule().frame(width: w, height: 4) }
                    Spacer()
                    ForEach([12.0, 12, 34], id: \.self) { w in Capsule().frame(width: w, height: 4) }
                }
                .foregroundStyle(.white.opacity(0.75)).padding(.horizontal, 12).frame(height: c.neckHeight * k)
                ZStack(alignment: .top) {
                    IslandMaterial(shape: shape)
                    shape.fill(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: c.neckHeight / (c.neckHeight + s.expandedHeight)), .init(color: .clear, location: 0.5)], startPoint: .top, endPoint: .bottom))
                    let widgets = HomeView().fitting(c.islandWidth - 40)
                    HStack(spacing: 12 * k) {
                        ForEach(widgets) { w in
                            // As on Home itself: Now Playing gets the spare width.
                            let fixed = widgets.contains(.music) && w != .music
                            card(w).frame(width: fixed ? HomeView.width(w) * k : nil).frame(maxWidth: fixed ? nil : .infinity)
                        }
                    }
                    .padding(.horizontal, 20 * k).padding(.top, (c.neckHeight + 15) * k).padding(.bottom, 17 * k)
                    .frame(width: c.islandWidth * k, height: (c.neckHeight + s.expandedHeight) * k)
                    shape.stroke(LinearGradient(colors: [.clear, .white.opacity(0.5)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
                .environment(\.colorScheme, .dark)
                Capsule().fill(.black.opacity(0.62)).overlay(HStack(spacing: 9 * k) {
                    ForEach(s.visibleModules) { m in RoundedRectangle(cornerRadius: 8 * k).fill(m.tint[1]).frame(width: 27 * k, height: 27 * k) }
                })
                .frame(width: CGFloat(s.visibleModules.count) * 36 * k + 16 * k, height: 49 * k)
                .offset(y: (c.neckHeight + s.expandedHeight + 10) * k)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .top)
        }
        .frame(height: 200)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .padding(8)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: s.style)
    }

    private func card(_ w: HomeWidget) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return shape.fill(LinearGradient(colors: [w.colors[0].opacity(0.5), w.colors[1].opacity(0.22)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(shape.strokeBorder(.white.opacity(0.4), lineWidth: 0.7))
            .overlay(Image(systemName: w.icon).font(.system(size: 17, weight: .bold)).foregroundStyle(.white.opacity(0.92)))
    }
}

// MARK: - Home

private struct HomePage: View {
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        let fits = Set(HomeView().fitting(min(s.expandedWidth, NotchController.shared.islandWidth) - 40))
        Form {
            Section {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(HomeWidget.allCases) { w in tile(w, fits: fits.contains(w)) }
                }
                .padding(.vertical, 6)
            } footer: {
                let missing = s.homeWidgets.subtracting(fits)
                Note(missing.isEmpty ? "Click a widget to switch it on or off. Spare room goes to Now Playing."
                                     : "\(missing.map(\.title).sorted().joined(separator: ", ")) doesn't fit at this width. Make the island wider under Appearance, or switch another one off.")
            }
        }
        .page()
    }

    private func tile(_ w: HomeWidget, fits: Bool) -> some View {
        let on = s.homeWidgets.contains(w), shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { if on { s.homeWidgets.remove(w) } else { s.homeWidgets.insert(w) } } } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Image(systemName: w.icon).font(.system(size: 25, weight: .bold)).shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    Spacer()
                    Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 18, weight: .semibold)).contentTransition(.symbolEffect(.replace))
                }
                Spacer()
                Text(w.title.components(separatedBy: " (").first ?? w.title).font(.system(size: 13, weight: .bold))
                Text(on && !fits ? "No room at this width" : (w == .stats ? "CPU, memory, battery" : " ")).font(.system(size: 10.5, weight: .medium)).opacity(0.85).lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(13).frame(height: 104).frame(maxWidth: .infinity)
            .background(LinearGradient(colors: w.colors, startPoint: .topLeading, endPoint: .bottomTrailing), in: shape)
            .overlay(shape.strokeBorder(.white.opacity(0.22), lineWidth: 1))
            .saturation(on ? 1 : 0).brightness(on ? 0 : -0.12).opacity(on ? (fits ? 1 : 0.7) : 0.7)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(w.title).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Tabs

private struct TabsPage: View {
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Note("Drag to change the order in the dock, and switch off what you don't need.").padding(.horizontal, 28)
            List {
                ForEach(s.moduleOrder) { m in
                    HStack(spacing: 12) {
                        AppIconTile(m, size: 26)
                        Text(m.title).font(.system(size: 13.5, weight: .medium))
                        Spacer()
                        Toggle("", isOn: Binding(get: { s.enabledModules.contains(m) }, set: { set(m, $0) })).toggleStyle(.switch).controlSize(.small).labelsHidden().accessibilityLabel(m.title)
                        Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 3)
                    .opacity(s.enabledModules.contains(m) ? 1 : 0.55)
                    .contentShape(Rectangle())
                    .contextMenu {
                        Button("Move up") { shift(m, -1) }.disabled(s.moduleOrder.first == m)
                        Button("Move down") { shift(m, 1) }.disabled(s.moduleOrder.last == m)
                    }
                    .accessibilityAction(named: "Move up") { shift(m, -1) }
                    .accessibilityAction(named: "Move down") { shift(m, 1) }
                }
                .onMove { s.moduleOrder.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.inset).scrollContentBackground(.hidden).padding(.horizontal, 12)
        }
    }

    private func shift(_ m: Module, _ by: Int) {
        guard let i = s.moduleOrder.firstIndex(of: m), s.moduleOrder.indices.contains(i + by) else { return }
        withAnimation { s.moduleOrder.swapAt(i, i + by) }
    }

    private func set(_ m: Module, _ on: Bool) {
        // Something has to be left to open.
        if !on && s.visibleModules.count <= 1 { return }
        if on { s.enabledModules.insert(m) } else { s.enabledModules.remove(m) }
        if m == .agents { on ? AgentStore.shared.start() : AgentStore.shared.server.stop() }
        if m == .calendar && on { CalendarStore.shared.start() }
    }
}

// MARK: - Features

private struct MusicPage: View {
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        Form {
            Section {
                Toggle("Show the lyrics as they are sung", isOn: $s.showLyrics)
                Note("Title, artist, album and length of the song go to lrclib.net, a free lyrics library.")
                Toggle("Look up missing covers", isOn: $s.findCovers)
                Note("Only when Music doesn't hand over the cover: title and artist go to Apple's public song search.")
                Picker("Beside the record player", selection: $s.musicWall) { ForEach(MusicWall.allCases) { Text($0.help).tag($0) } }
            }
        }
        .page()
    }
}

private struct CalendarPage: View {
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var w = WeatherStore.shared
    @Local private var city = AppSettings.shared.weatherCity

    var body: some View {
        Form {
            Section("Calendar") {
                Stepper("Show the next meeting \(s.meetingAlertMinutes) min before it starts", value: $s.meetingAlertMinutes, in: 1...30)
                Note("With Zoom, Meet, Teams and Webex links you get a Join button right in the notch.")
            }
            Section("Weather") {
                HStack {
                    TextField("City", text: $city, prompt: Text("Lisbon")).onSubmit { w.setCity(city) }
                    Button("Save") { w.setCity(city) }.disabled(city == s.weatherCity)
                }
                HStack {
                    Button(w.locating ? "Finding you…" : "Use where I am now") { w.useMyLocation() }.disabled(w.locating)
                    Spacer()
                    Text(w.status.isEmpty ? w.place : w.status).foregroundStyle(.secondary).lineLimit(1)
                }
                Toggle("Fahrenheit", isOn: $s.fahrenheit).onChange(of: s.fahrenheit) { _, _ in w.refresh() }
                Note("The city, or your position rounded to about a kilometre, goes to open-meteo.com.")
            }
        }
        .page()
        .onChange(of: s.weatherCity) { _, new in city = new }
    }
}

private struct FilesPage: View {
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        Form {
            Section("Tray") {
                Toggle("Put new screenshots in the Tray", isOn: $s.catchScreenshots)
                Toggle("Tell me when a download has finished", isOn: $s.watchDownloads)
                Toggle("Put finished downloads in the Tray as well", isOn: $s.downloadsToTray).disabled(!s.watchDownloads)
                Note("The Tray only remembers where files are. Clearing it never deletes them.")
            }
            Section("Clipboard") {
                Stepper("Keep the last \(s.clipboardLimit) things", value: $s.clipboardLimit, in: 5...200, step: 5)
                Note("The history lives in memory only and is gone when NotchPilot quits. Passwords copied from password managers are skipped.")
            }
        }
        .page()
    }
}

private struct FocusPage: View {
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        Form {
            Section("Pomodoro") {
                Stepper("Focus for \(s.pomodoroFocus) min", value: $s.pomodoroFocus, in: 5...120, step: 5)
                Stepper("Short break of \(s.pomodoroShortBreak) min", value: $s.pomodoroShortBreak, in: 1...30)
                Stepper("Long break of \(s.pomodoroLongBreak) min", value: $s.pomodoroLongBreak, in: 5...60, step: 5)
            }
        }
        .page()
    }
}

private struct VoicePage: View {
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        Form {
            Section("Read aloud") {
                LabeledContent("Speed") {
                    HStack { Image(systemName: "tortoise"); Slider(value: $s.speechRate, in: 0.25...0.75).frame(minWidth: 180, maxWidth: 280); Image(systemName: "hare") }.foregroundStyle(.secondary)
                }
                Picker("Voice", selection: $s.speechVoice) {
                    Text("System voice").tag("")
                    ForEach(TextToolStore.voices.prefix(80), id: \.identifier) { v in Text("\(v.name) (\(v.language))").tag(v.identifier) }
                }
                Button("Hear it") { TextToolStore.shared.speak("Hi! This is how I'll read your text to you.") }
                Note("More natural voices can be downloaded in System Settings, under Accessibility.")
            }
        }
        .page()
    }
}

private struct AgentsPage: View {
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var a = AgentStore.shared
    @Local private var status = ""
    @Local private var installed = AgentStore.shared.claudeHooksInstalled

    private var codexLine: String { #"notify = ["\#(Demo.on ? "/Users/you/.notchpilot" : AgentStore.hookDir.path)/codex-notify.sh"]"# }

    var body: some View {
        Form {
            Section("Claude Code") {
                LabeledContent("Status") {
                    Label(installed ? "Connected" : "Not connected", systemImage: installed ? "checkmark.circle.fill" : "circle.dashed").foregroundStyle(installed ? .green : .secondary)
                }
                HStack {
                    Button(installed ? "Connect again" : "Connect Claude Code") {
                        do { let p = try a.installClaudeHooks(); status = "Updated \(p)"; installed = true } catch { status = error.localizedDescription }
                    }
                    if installed {
                        Button("Disconnect") {
                            do { try a.uninstallClaudeHooks(); status = "NotchPilot's hooks are gone"; installed = false } catch { status = error.localizedDescription }
                        }
                    }
                }
                Toggle("Open the notch when an agent asks for permission", isOn: $s.autoOpenOnAgentRequest)
                if !a.alwaysAllow.isEmpty {
                    LabeledContent("Always allowed") {
                        HStack {
                            Text(a.alwaysAllow.sorted().joined(separator: ", ")).lineLimit(2)
                            Button("Ask again") { a.alwaysAllow.removeAll() }
                        }
                    }
                }
                Note("Connecting adds hooks to ~/.claude/settings.json and saves a copy of it first. When NotchPilot isn't running, Claude Code asks in the terminal as usual.")
            }
            Section("Codex CLI") {
                Note("Add this line to ~/.codex/config.toml and Codex tells the notch when it has finished:")
                HStack {
                    Text(codexLine).font(.system(.caption, design: .monospaced)).textSelection(.enabled).lineLimit(2)
                    Spacer()
                    Button("Copy") {
                        _ = try? a.writeScripts()
                        board.clearContents()
                        board.setString(codexLine, forType: .string)
                        status = "Copied, and the script it needs was written to \(AgentStore.hookDir.path)"
                    }
                }
            }
            Section("Local server") {
                LabeledContent("Status", value: a.serverStatus)
                LabeledContent("Port") {
                    TextField("", value: $s.agentPort, format: .number.grouping(.never)).frame(width: 80).onSubmit { a.start(); _ = try? a.writeScripts() }
                }
                Note("Only programs on this Mac can reach it, and web pages are turned away.")
            }
            if !status.isEmpty { Text(status).font(.caption).foregroundStyle(.secondary) }
        }
        .page()
    }
}

// MARK: - Privacy

private struct PrivacyPage: View {
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        Form {
            Section("What leaves this Mac") {
                row("Lyrics", "lrclib.net", "Title, artist, album and length of the song that plays", $s.showLyrics)
                row("Missing covers", "itunes.apple.com", "Title and artist, only when the player has no cover", $s.findCovers)
                row("Spotify covers", "i.scdn.co", "Fetched from the address Spotify gives, only while Spotify plays", nil)
                row("Weather", "open-meteo.com", s.weatherCity.isEmpty ? "Nothing until you choose a city" : "The city, or your position rounded to about a kilometre", nil)
                row("Exchange rates", "frankfurter.dev", "Only asked for today's rates, once you type a currency in Tools", nil)
                Note("Nothing else is sent anywhere. No account, no analytics, no tracking. Text actions use Apple Intelligence on this Mac.")
            }
            Section("What macOS may ask you") {
                ask("Control Music and Spotify", "To see what plays and to press play for you", "music.note", Module.music.tint, "Privacy_Automation")
                ask("Calendars", "To show your next events and add new ones", "calendar", Module.calendar.tint, "Privacy_Calendars")
                ask("Camera", "For the mirror, only while it is open", "camera.fill", Module.camera.tint, "Privacy_Camera")
                ask("Location", "Only when you press Use where I am now", "location.fill", Module.weather.tint, "Privacy_LocationServices")
                ask("Desktop and Downloads", "To notice new screenshots and finished downloads", "folder.fill", Module.tray.tint, "Privacy_FilesAndFolders")
                Note("Every one of these is optional. Say no and only that feature stays empty.")
            }
        }
        .page()
    }

    private func row(_ title: String, _ host: String, _ what: String, _ on: Binding<Bool>?) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                    Text(host).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                }
                Text(what).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let on { Toggle("", isOn: on).labelsHidden().accessibilityLabel(title) }
        }
    }

    private func ask(_ title: String, _ why: String, _ icon: String, _ colors: [Color], _ pane: String) -> some View {
        HStack(spacing: 12) {
            AppIconTile(icon: icon, colors: colors, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(why).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Open") { openOutside(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!) }.controlSize(.small).accessibilityLabel("Open System Settings for \(title)")
        }
    }
}

// MARK: - About

struct AboutPage: View {
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    static let home = URL(string: "https://github.com/gaganrasineni08/NotchPilot")!

    var body: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage).resizable().interpolation(.high).frame(width: 148, height: 148).shadow(color: Color(hex: "#E0407E").opacity(0.45), radius: 34, y: 12)
            Text("NotchPilot").font(.system(size: 30, weight: .heavy))
            Text("The one part of your screen that did nothing now does a bit of everything.").font(.system(size: 13.5)).foregroundStyle(.secondary)
            Text("Version \(Self.version)").font(.system(size: 12)).foregroundStyle(.tertiary).padding(.bottom, 10)
            HStack(spacing: 10) {
                Button("Project on GitHub") { openOutside(Self.home) }
                Button("Show the welcome again") { WelcomeWindow.shared.show() }
                Button("Quit NotchPilot") { NSApp.terminate(nil) }
            }
            .controlSize(.large)
            Spacer()
            Text("Lyrics from LRCLIB. Weather from Open-Meteo. Exchange rates from Frankfurter.").font(.caption).foregroundStyle(.tertiary).padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
