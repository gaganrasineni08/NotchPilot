import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppSettings.shared.applyAppearance()
        NSApp.mainMenu = mainMenu()
        if Demo.on {
            NotchController.shared.setup()
            AgentStore.shared.start()
            Demo.load()
            return
        }
        NotchController.shared.setup()
        SoundStore.shared.start()
        WeatherStore.shared.start()
        _ = TimerStore.shared
        ClipboardStore.shared.start()
        CalendarStore.shared.start()
        BatteryStore.shared.start()
        StatsStore.shared.start()
        AgentStore.shared.start()
        HotKey.shared.apply()
        setupStatusItem()

        if prefs.bool(forKey: "welcomed") {
            WelcomeWindow.begin()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { WelcomeWindow.shared.show() }
        }
    }

    /// Only visible while Settings is open, but its shortcuts are what make ⌘C, ⌘V, ⌘A and ⌘Z work in the island's text fields.
    private func mainMenu() -> NSMenu {
        func submenu(_ title: String, _ items: [(String, Selector, String)]) -> NSMenuItem {
            let m = NSMenu(title: title)
            for (name, action, key) in items { m.addItem(withTitle: name, action: action, keyEquivalent: key) }
            let item = NSMenuItem()
            item.submenu = m
            return item
        }
        let app = submenu("NotchPilot", [("Settings…", #selector(openSettings), ","), ("Hide NotchPilot", #selector(NSApplication.hide(_:)), "h"), ("Quit NotchPilot", #selector(quit), "q")])
        for i in app.submenu!.items where i.action != #selector(NSApplication.hide(_:)) { i.target = self }
        let menu = NSMenu()
        menu.addItem(app)
        menu.addItem(submenu("Edit", [("Undo", Selector(("undo:")), "z"), ("Redo", Selector(("redo:")), "Z"), ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
                                      ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")]))
        menu.addItem(submenu("Window", [("Close", #selector(NSWindow.performClose(_:)), "w"), ("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")]))
        return menu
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
