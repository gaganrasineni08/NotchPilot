import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppSettings.shared.applyAppearance()
        Notifier.requestAuth()
        NotchController.shared.setup()
        SoundStore.shared.start()
        WeatherStore.shared.start()
        Watchers.start()
        _ = TimerStore.shared
        MusicStore.shared.start()
        ClipboardStore.shared.start()
        CalendarStore.shared.start()
        BatteryStore.shared.start()
        StatsStore.shared.start()
        AgentStore.shared.start()
        setupStatusItem()

        if !UserDefaults.standard.bool(forKey: "welcomed") {
            UserDefaults.standard.set(true, forKey: "welcomed")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotchController.shared.showFlash(Flash(icon: "sparkles", text: "Hi!", color: .white), seconds: 3)
                SettingsWindow.shared.show()
            }
        }
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "capsule.portrait.tophalf.filled", accessibilityDescription: "NotchPilot")
            ?? NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "NotchPilot")
        let menu = NSMenu()
        menu.addItem(withTitle: "Open Notch", action: #selector(openNotch), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Read Clipboard Aloud", action: #selector(speakClipboard), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit NotchPilot", action: #selector(quit), keyEquivalent: "q").target = self
        item.menu = menu
        statusItem = item
    }

    @objc private func openNotch() { NotchController.shared.expand(); NotchController.shared.pinned = false }
    @objc private func speakClipboard() { TextToolStore.shared.speakClipboard() }
    @objc private func openSettings() { SettingsWindow.shared.show() }
    @objc private func quit() { NSApp.terminate(nil) }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
