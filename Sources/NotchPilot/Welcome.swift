import SwiftUI
import AppKit
import ServiceManagement

/// Shown once, on the very first start. Nothing asks macOS for a permission until you switch it on here
/// or use the feature for the first time.
@MainActor
final class WelcomeWindow: NSObject, NSWindowDelegate {
    static let shared = WelcomeWindow()
    private(set) var window: NSWindow?

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 780, height: 600), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Welcome to NotchPilot"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.appearance = NSAppearance(named: .darkAqua)
            let host = NSHostingView(rootView: WelcomeView())
            // The colours run under the title bar, so the window keeps its own size instead of growing by the bar's height.
            host.sizingOptions = []
            w.contentView = host
            w.setContentSize(NSSize(width: 780, height: 600))
            w.center()
            w.delegate = self
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// The parts that make macOS ask something: reading the Desktop and Downloads folders, and talking to Music or Spotify.
    static func begin() {
        Watchers.start()
        MusicStore.shared.start()
    }

    /// Closing the window counts as "that's fine" too.
    func windowWillClose(_ notification: Notification) {
        DockIcon.update(closing: window)
        guard !Demo.on, !prefs.bool(forKey: "welcomed") else { return }
        prefs.set(true, forKey: "welcomed")
        Self.begin()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { NotchController.shared.expand(.home, auto: true) }
    }
}

/// NotchPilot lives in the notch and the menu bar. It only shows up in the Dock while one of its windows is open.
@MainActor
enum DockIcon {
    static func update(closing: NSWindow?) {
        let open = [SettingsWindow.shared.window, WelcomeWindow.shared.window].compactMap { $0 }.contains { $0 !== closing && $0.isVisible }
        if !open { NSApp.setActivationPolicy(.accessory) }
    }
}

struct WelcomeView: View {
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var cal = CalendarStore.shared
    @ObservedObject var w = WeatherStore.shared
    @Local private var login = SMAppService.mainApp.status == .enabled
    @Local private var claude = AgentStore.shared.claudeHooksInstalled
    @Local private var shown = false

    private var hasClaude: Bool { Demo.on || FileManager.default.fileExists(atPath: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude").path) }

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage).resizable().interpolation(.high).frame(width: 106, height: 106)
                .shadow(color: Color(hex: "#FF4F8B").opacity(0.6), radius: 30, y: 8).scaleEffect(shown ? 1 : 0.6)
            Text("Your notch just woke up").font(.system(size: 32, weight: .heavy)).padding(.top, 6)
            Text(s.hotKey == .off ? "Rest the pointer on it to open it." : "Rest the pointer on it, or press \(s.hotKey.title).").font(.system(size: 15, weight: .medium)).foregroundStyle(.white.opacity(0.75)).padding(.top, 3)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                card("tray.full.fill", Module.tray.tint, "Catch files for me", "Screenshots land in the Tray, finished downloads show up too", on: s.catchScreenshots) {
                    s.catchScreenshots.toggle(); s.watchDownloads = s.catchScreenshots
                }
                card("calendar", Module.calendar.tint, "Show my calendar", cal.access == false ? "macOS says no. Allow it under Privacy & Security" : "Next meetings with a Join button", on: cal.access == true || Demo.on) {
                    if cal.access != true { cal.start(ask: true) }
                }
                card("cloud.sun.fill", Module.weather.tint, "Weather where I am", w.locating ? "Looking around…" : (w.place.isEmpty ? (w.status.isEmpty || w.status == "Set your city" ? "Your rough position, asked once" : w.status) : w.place), on: !s.weatherCity.isEmpty) {
                    if s.weatherCity.isEmpty { w.useMyLocation() }
                }
                card("quote.opening", Module.music.tint, "Lyrics while music plays", "Looked up on lrclib.net by title and artist", on: s.showLyrics) { s.showLyrics.toggle() }
                card("power", Module.home.tint, "Open at login", "Ready whenever your Mac is", on: login) {
                    if login { try? SMAppService.mainApp.unregister() } else { try? SMAppService.mainApp.register() }
                    login = SMAppService.mainApp.status == .enabled
                }
                if hasClaude {
                    card("sparkles", Module.agents.tint, "Connect Claude Code", "Allow or deny its commands from the notch", on: claude) {
                        if claude { try? AgentStore.shared.uninstallClaudeHooks() } else { _ = try? AgentStore.shared.installClaudeHooks() }
                        claude = AgentStore.shared.claudeHooksInstalled
                    }
                } else {
                    card("wand.and.stars", Module.tools.tint, "Everything else", "\(Module.allCases.count) tabs, all switched on. Settings has the switches", on: true) { SettingsWindow.shared.show(tab: "tabs") }
                }
            }
            .padding(.horizontal, 40).padding(.top, 24)

            Spacer(minLength: 14)
            Button { WelcomeWindow.shared.window?.close() } label: {
                Text("Let's go").font(.system(size: 16, weight: .bold)).foregroundStyle(.black).frame(width: 210, height: 44).background(.white, in: Capsule())
                    .shadow(color: .white.opacity(0.35), radius: 16)
            }
            .buttonStyle(PressStyle()).keyboardShortcut(.defaultAction)
            Text("Everything here can be changed later in Settings.").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6)).padding(.top, 9).padding(.bottom, 20)
        }
        .padding(.top, 14)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                LinearGradient(colors: [Color(hex: "#160C3D"), Color(hex: "#4B1B8C"), Color(hex: "#B93275"), Color(hex: "#F0824A")], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [Color(hex: "#5B2BFF").opacity(0.7), .clear], center: UnitPoint(x: 0, y: 0.6), startRadius: 0, endRadius: 420)
                RadialGradient(colors: [Color(hex: "#2B6BFF").opacity(0.6), .clear], center: UnitPoint(x: 1, y: 0.4), startRadius: 0, endRadius: 420)
                Color.black.opacity(0.22)
                Grain(opacity: 0.5)
            }
            .ignoresSafeArea()
        }
        .ignoresSafeArea()
        .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.55).delay(0.1)) { shown = true } }
    }

    private func card(_ icon: String, _ colors: [Color], _ title: String, _ text: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button { haptic(); withAnimation(.spring(response: 0.3, dampingFraction: 0.7), action) } label: {
            HStack(spacing: 13) {
                AppIconTile(icon: icon, colors: colors, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14.5, weight: .bold))
                    Text(text).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.75)).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 21, weight: .semibold)).foregroundStyle(on ? Color(hex: "#5BF08A") : .white.opacity(0.5)).contentTransition(.symbolEffect(.replace))
            }
            .padding(.horizontal, 14).frame(height: 72).frame(maxWidth: .infinity)
            .background(.white.opacity(on ? 0.17 : 0.09), in: shape)
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(title).accessibilityValue(on ? "On" : "Off")
    }
}
