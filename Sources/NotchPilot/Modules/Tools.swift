import SwiftUI
import AppKit
import CoreAudio
import AudioToolbox
import IOKit.pwr_mgt

// MARK: - Sound (CoreAudio)

struct AudioDevice: Identifiable, Hashable {
    let id: AudioDeviceID
    let name: String
}

final class SoundStore: ObservableObject {
    static let shared = SoundStore()

    @Published var volume: Double = 0.5
    @Published var muted = false
    @Published var deviceName = "Speakers"
    @Published var devices: [AudioDevice] = []
    @Published var deviceID: AudioDeviceID = 0

    private var timer: Timer?
    private var lastVolume: Double = -1
    private var lastMuted: Bool?
    private var settingFromUI = Date.distantPast

    func start() {
        refreshDevices()
        poll()
        timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in self?.poll() }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private static func addr(_ sel: AudioObjectPropertySelector,
                             _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func defaultOutput() -> AudioDeviceID {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = addr(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id)
        return id
    }

    static func name(of id: AudioDeviceID) -> String {
        var a = addr(kAudioObjectPropertyName)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let st = withUnsafeMutablePointer(to: &name) {
            AudioObjectGetPropertyData(id, &a, 0, nil, &size, $0)
        }
        guard st == noErr, let n = name?.takeRetainedValue() else { return "Output" }
        return n as String
    }

    static func hasOutput(_ id: AudioDeviceID) -> Bool {
        var a = addr(kAudioDevicePropertyStreams, kAudioDevicePropertyScopeOutput)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &a, 0, nil, &size) == noErr && size > 0
    }

    func refreshDevices() {
        var a = Self.addr(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        let sys = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(sys, &a, 0, nil, &size) == noErr else { return }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        AudioObjectGetPropertyData(sys, &a, 0, nil, &size, &ids)
        devices = ids.filter(Self.hasOutput).map { AudioDevice(id: $0, name: Self.name(of: $0)) }
    }

    private func readVolume(_ id: AudioDeviceID) -> Double? {
        var v = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        var a = Self.addr(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
        if AudioObjectHasProperty(id, &a), AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v) == noErr {
            return Double(v)
        }
        var b = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar,
                                           mScope: kAudioDevicePropertyScopeOutput, mElement: 1)
        if AudioObjectHasProperty(id, &b), AudioObjectGetPropertyData(id, &b, 0, nil, &size, &v) == noErr {
            return Double(v)
        }
        return nil
    }

    private func readMute(_ id: AudioDeviceID) -> Bool {
        var m = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        var a = Self.addr(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
        guard AudioObjectHasProperty(id, &a) else { return false }
        AudioObjectGetPropertyData(id, &a, 0, nil, &size, &m)
        return m != 0
    }

    private func poll() {
        let id = Self.defaultOutput()
        if id != deviceID {
            deviceID = id
            deviceName = Self.name(of: id)
            refreshDevices()
            lastVolume = -1
        }
        guard let v = readVolume(id) else { return }
        let m = readMute(id)
        let changedExternally = Date().timeIntervalSince(settingFromUI) > 0.6
        if lastVolume >= 0, (abs(v - lastVolume) > 0.004 || m != lastMuted), changedExternally,
           AppSettings.shared.volumeHUD {
            let icon = m || v < 0.01 ? "speaker.slash.fill" : (v < 0.34 ? "speaker.wave.1.fill" : (v < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"))
            onMain {
                if !NotchController.shared.isExpanded {
                    NotchController.shared.showFlash(Flash(icon: icon, text: "", color: .white, level: m ? 0 : v),
                                                     seconds: 1.6, haptics: false)
                }
            }
        }
        lastVolume = v
        lastMuted = m
        if abs(volume - v) > 0.001 { volume = v }
        if muted != m { muted = m }
    }

    func setVolume(_ v: Double) {
        settingFromUI = Date()
        volume = v
        var f = Float32(v)
        let size = UInt32(MemoryLayout<Float32>.size)
        var a = Self.addr(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
        if AudioObjectHasProperty(deviceID, &a), AudioObjectSetPropertyData(deviceID, &a, 0, nil, size, &f) == noErr { return }
        for ch: UInt32 in [1, 2] {
            var b = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar,
                                               mScope: kAudioDevicePropertyScopeOutput, mElement: ch)
            if AudioObjectHasProperty(deviceID, &b) { AudioObjectSetPropertyData(deviceID, &b, 0, nil, size, &f) }
        }
    }

    func toggleMute() {
        settingFromUI = Date()
        var m = UInt32(muted ? 0 : 1)
        var a = Self.addr(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
        AudioObjectSetPropertyData(deviceID, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m)
        muted.toggle()
    }

    func setDefault(_ d: AudioDevice) {
        var id = d.id
        var a = Self.addr(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil,
                                   UInt32(MemoryLayout<AudioDeviceID>.size), &id)
        poll()
    }

    var icon: String {
        if muted || volume < 0.01 { return "speaker.slash.fill" }
        return volume < 0.34 ? "speaker.wave.1.fill" : (volume < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill")
    }
}

// MARK: - Quick tools

final class ToolsStore: ObservableObject {
    static let shared = ToolsStore()

    @Published var keepAwake = false
    @Published var keepAwakeUntil: Date?
    @Published var colors: [String] = UserDefaults.standard.stringArray(forKey: "pickedColors") ?? [] {
        didSet { UserDefaults.standard.set(colors, forKey: "pickedColors") }
    }
    @Published var desktopIconsHidden: Bool = {
        (CFPreferencesCopyAppValue("CreateDesktop" as CFString, "com.apple.finder" as CFString) as? Bool) == false
    }()
    @Published var status = ""

    private var assertion: IOPMAssertionID = 0
    private var awakeTimer: Timer?

    func setKeepAwake(_ on: Bool, minutes: Int? = nil) {
        if on {
            if !keepAwake {
                IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                            IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                            "NotchPilot Keep Awake" as CFString, &assertion)
            }
            keepAwake = true
            awakeTimer?.invalidate()
            if let minutes {
                keepAwakeUntil = Date().addingTimeInterval(Double(minutes * 60))
                awakeTimer = Timer.scheduledTimer(withTimeInterval: Double(minutes * 60), repeats: false) { [weak self] _ in
                    self?.setKeepAwake(false)
                }
            } else {
                keepAwakeUntil = nil
            }
            onMain { NotchController.shared.showFlash(Flash(icon: "cup.and.saucer.fill", text: "Awake", color: .orange)) }
        } else {
            if keepAwake { IOPMAssertionRelease(assertion) }
            keepAwake = false
            keepAwakeUntil = nil
            awakeTimer?.invalidate()
        }
    }

    @MainActor func pickColor() {
        NotchController.shared.collapse()
        NSApp.activate(ignoringOtherApps: true)
        NSColorSampler().show { [weak self] c in
            guard let self, let c = c?.usingColorSpace(.sRGB) else { return }
            let hex = String(format: "#%02X%02X%02X", Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
            self.copy(hex)
            self.colors.removeAll { $0 == hex }
            self.colors.insert(hex, at: 0)
            if self.colors.count > 12 { self.colors.removeLast() }
            onMain { NotchController.shared.showFlash(Flash(icon: "eyedropper.full", text: hex, color: Color(hex: hex)), seconds: 3) }
        }
    }

    func copy(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
    }

    func toggleDarkMode() {
        DispatchQueue.global().async {
            var err: NSDictionary?
            NSAppleScript(source: "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode")?
                .executeAndReturnError(&err)
            if err != nil {
                DispatchQueue.main.async { self.status = "Allow NotchPilot to control System Events (Privacy & Security → Automation)." }
            }
        }
    }

    func toggleDesktopIcons() {
        let hide = !desktopIconsHidden
        run("/bin/sh", ["-c", "defaults write com.apple.finder CreateDesktop -bool \(hide ? "false" : "true") && killall Finder"])
        desktopIconsHidden = hide
    }

    @MainActor func screenshot() {
        NotchController.shared.collapse()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.run("/usr/sbin/screencapture", ["-i", "-U"]) }
    }

    func sleepDisplay() { run("/usr/bin/pmset", ["displaysleepnow"]) }

    func run(_ path: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try? p.run()
    }
}

// MARK: - Screenshot & download catcher

final class FolderWatcher {
    private var seen: [String: (size: Int, stable: Int)] = [:]
    private var announced = Set<String>()
    private let start = Date()
    private var timer: Timer?
    let folder: () -> URL
    let accept: (URL) -> Bool
    let onNew: (URL) -> Void
    let enabled: () -> Bool

    init(folder: @escaping () -> URL, enabled: @escaping () -> Bool,
         accept: @escaping (URL) -> Bool, onNew: @escaping (URL) -> Void) {
        self.folder = folder
        self.enabled = enabled
        self.accept = accept
        self.onNew = onNew
    }

    private let queue = DispatchQueue(label: "notchpilot.folderwatch", qos: .utility)
    private var scanning = false

    func startWatching() {
        // Scans run off the main thread: the first read of Desktop/Downloads can trigger a
        // macOS privacy prompt that blocks the calling thread until the user answers.
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            guard let self, !self.scanning, self.enabled() else { return }
            self.scanning = true
            self.queue.async {
                self.scan()
                DispatchQueue.main.async { self.scanning = false }
            }
        }
    }

    private func scan() {
        let keys: [URLResourceKey] = [.creationDateKey, .fileSizeKey, .isDirectoryKey]
        guard let items = try? FileManager.default.contentsOfDirectory(at: folder(), includingPropertiesForKeys: keys,
                                                                       options: [.skipsHiddenFiles]) else { return }
        for u in items {
            guard let v = try? u.resourceValues(forKeys: Set(keys)), let created = v.creationDate,
                  created > start, !announced.contains(u.path), accept(u) else { continue }
            let size = v.fileSize ?? 0
            let prev = seen[u.path]
            // Wait until the size stops changing (download/screenshot fully written).
            if let prev, prev.size == size, size > 0 {
                if prev.stable >= 1 {
                    announced.insert(u.path)
                    seen[u.path] = nil
                    DispatchQueue.main.async { self.onNew(u) }
                } else {
                    seen[u.path] = (size, prev.stable + 1)
                }
            } else {
                seen[u.path] = (size, 0)
            }
        }
    }
}

enum Watchers {
    static var screenshotFolder: URL {
        if let loc = CFPreferencesCopyAppValue("location" as CFString, "com.apple.screencapture" as CFString) as? String {
            return URL(fileURLWithPath: (loc as NSString).expandingTildeInPath)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
    }

    static let partial: Set<String> = ["download", "crdownload", "part", "partial", "tmp", "opdownload"]

    static var screenshots: FolderWatcher?
    static var downloads: FolderWatcher?

    static func start() {
        screenshots = FolderWatcher(
            folder: { screenshotFolder },
            enabled: { AppSettings.shared.catchScreenshots },
            accept: { u in
                let n = u.lastPathComponent.lowercased()
                return ["png", "jpg", "heic", "mov", "tiff"].contains(u.pathExtension.lowercased())
                    && (n.hasPrefix("screenshot") || n.hasPrefix("screen shot") || n.hasPrefix("screen recording") || n.hasPrefix("cleanshot"))
            },
            onNew: { u in
                TrayStore.shared.add([u])
                onMain {
                    NotchController.shared.showFlash(Flash(icon: "camera.viewfinder", text: "In Tray", color: .white,
                                                           image: NSImage(contentsOf: u)), seconds: 3)
                }
            })
        downloads = FolderWatcher(
            folder: { FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0] },
            enabled: { AppSettings.shared.watchDownloads },
            accept: { !partial.contains($0.pathExtension.lowercased()) },
            onNew: { u in
                if AppSettings.shared.downloadsToTray { TrayStore.shared.add([u]) }
                Notifier.post(title: "Downloaded", body: u.lastPathComponent)
                onMain {
                    NotchController.shared.showFlash(Flash(icon: "arrow.down.circle.fill", text: "Done", color: .green), seconds: 3)
                }
            })
        screenshots?.startWatching()
        downloads?.startWatching()
    }
}

// MARK: - Tools tab

struct ToolsView: View {
    @ObservedObject var t = ToolsStore.shared
    @ObservedObject var sound = SoundStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        HStack(spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 150), spacing: 10), count: 4), spacing: 10) {
                ToolTile(icon: "cup.and.saucer.fill", title: "Keep Awake",
                         subtitle: t.keepAwake ? (t.keepAwakeUntil.map { "until \($0.formatted(date: .omitted, time: .shortened))" } ?? "On") : "Off",
                         on: t.keepAwake) { t.setKeepAwake(!t.keepAwake) }
                    .contextMenu {
                        Button("For 30 minutes") { t.setKeepAwake(true, minutes: 30) }
                        Button("For 1 hour") { t.setKeepAwake(true, minutes: 60) }
                        Button("For 2 hours") { t.setKeepAwake(true, minutes: 120) }
                        Button("Until turned off") { t.setKeepAwake(true) }
                    }
                ToolTile(icon: "eyedropper.full", title: "Colour Picker", subtitle: t.colors.first ?? "Pick from screen",
                         on: false) { t.pickColor() }
                ToolTile(icon: "circle.lefthalf.filled", title: "Dark Mode", subtitle: "Toggle system", on: false) {
                    t.toggleDarkMode()
                }
                ToolTile(icon: "menubar.dock.rectangle", title: "Desktop Icons",
                         subtitle: t.desktopIconsHidden ? "Hidden" : "Visible", on: t.desktopIconsHidden) { t.toggleDesktopIcons() }
                ToolTile(icon: "camera.viewfinder", title: "Screenshot", subtitle: "Area or window", on: false) { t.screenshot() }
                ToolTile(icon: "speaker.wave.2.bubble.fill", title: "Speak Clipboard", subtitle: "Read it aloud", on: false) {
                    TextToolStore.shared.speakClipboard()
                }
                ToolTile(icon: "moon.zzz.fill", title: "Sleep Display", subtitle: "Turn screen off", on: false) { t.sleepDisplay() }
                ToolTile(icon: "lock.fill", title: "Lock Screen", subtitle: "Ctrl ⌘ Q", on: false) {
                    t.run("/usr/bin/osascript", ["-e", "tell application \"System Events\" to keystroke \"q\" using {control down, command down}"])
                }
            }
            .frame(maxWidth: .infinity)
            VDivider()
            VStack(alignment: .leading, spacing: 8) {
                WidgetLabel(text: "Picked colours")
                if t.colors.isEmpty {
                    Text("Use the colour picker; the hex code is copied for you.")
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 6), count: 5), spacing: 6) {
                        ForEach(t.colors, id: \.self) { hex in
                            RoundedRectangle(cornerRadius: 8).fill(Color(hex: hex)).frame(width: 30, height: 30)
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.2)))
                                .onTapGesture {
                                    t.copy(hex)
                                    NotchController.shared.showFlash(Flash(icon: "doc.on.doc.fill", text: hex, color: Color(hex: hex)))
                                }
                                .help("\(hex) — click to copy")
                        }
                    }
                }
                if !t.status.isEmpty {
                    Text(t.status).font(.system(size: 10)).foregroundStyle(.orange)
                }
                Spacer()
            }
            .frame(width: 190)
        }
    }
}

struct ToolTile: View {
    var icon: String
    var title: String
    var subtitle: String
    var on: Bool
    var action: () -> Void
    @ObservedObject var s = AppSettings.shared
    @Local private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(on ? .black : .white)
                    .frame(width: 34, height: 34)
                    .background(on ? s.accent : Color.white.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 12, weight: .bold)).lineLimit(1)
                    Text(subtitle).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 54, maxHeight: 54, alignment: .leading)
            .background(Color.white.opacity(hover ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(on ? 0.0 : 0.05)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
    }
}
