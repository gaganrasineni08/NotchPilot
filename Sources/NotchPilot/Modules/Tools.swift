import SwiftUI
import AppKit
import CoreAudio
import AudioToolbox
import CoreImage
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
    @Published var micMuted = false
    @Published var hasMic = false

    private var timer: Timer?
    private var micVolumeBeforeMute: Float32 = 0.75
    private var micPolls = 0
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

    // MARK: microphone

    private static func defaultInput() -> AudioDeviceID {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = addr(kAudioHardwarePropertyDefaultInputDevice)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id)
        return id
    }

    private static func settable(_ id: AudioDeviceID, _ a: inout AudioObjectPropertyAddress) -> Bool {
        var ok = DarwinBoolean(false)
        return AudioObjectHasProperty(id, &a) && AudioObjectIsPropertySettable(id, &a, &ok) == noErr && ok.boolValue
    }

    private func readMic() {
        let id = Self.defaultInput()
        let there = id != 0
        if hasMic != there { hasMic = there }
        guard there else { if micMuted { micMuted = false }; return }
        var muted = false
        var m = UInt32(0), v = Float32(1)
        var size = UInt32(MemoryLayout<UInt32>.size)
        var a = Self.addr(kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput)
        if AudioObjectHasProperty(id, &a), AudioObjectGetPropertyData(id, &a, 0, nil, &size, &m) == noErr, m != 0 { muted = true }
        var b = Self.addr(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeInput)
        size = UInt32(MemoryLayout<Float32>.size)
        if AudioObjectHasProperty(id, &b), AudioObjectGetPropertyData(id, &b, 0, nil, &size, &v) == noErr, v < 0.001 { muted = true }
        if micMuted != muted { micMuted = muted }
    }

    /// Mutes the microphone for every app at once, whichever call you are in.
    func toggleMic() {
        if Demo.on { micMuted.toggle(); return }
        let id = Self.defaultInput()
        guard id != 0 else { return }
        let mute = !micMuted
        var done = false
        var a = Self.addr(kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput)
        if Self.settable(id, &a) {
            var m = UInt32(mute ? 1 : 0)
            done = AudioObjectSetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m) == noErr
        }
        // Not every microphone has a mute switch: turn its input level down to zero instead.
        var b = Self.addr(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeInput)
        if !done || !mute, Self.settable(id, &b) {
            var v = Float32(0)
            var size = UInt32(MemoryLayout<Float32>.size)
            AudioObjectGetPropertyData(id, &b, 0, nil, &size, &v)
            if mute {
                if v > 0.01 { micVolumeBeforeMute = v }
                v = 0
            } else if v < 0.01 { v = micVolumeBeforeMute }
            done = AudioObjectSetPropertyData(id, &b, 0, nil, size, &v) == noErr || done
        }
        readMic()
        let ok = done
        onMain {
            NotchController.shared.showFlash(ok
                ? Flash(icon: mute ? "mic.slash.fill" : "mic.fill", text: mute ? "Muted" : "Mic on", color: mute ? .red : .green)
                : Flash(icon: "mic.fill", text: "Can't mute this mic", color: .orange, wide: true), seconds: 1.8)
        }
    }

    // MARK: headphones

    static func isBluetooth(_ id: AudioDeviceID) -> Bool {
        var t = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        var a = addr(kAudioDevicePropertyTransportType)
        AudioObjectGetPropertyData(id, &a, 0, nil, &size, &t)
        return t == kAudioDeviceTransportTypeBluetooth || t == kAudioDeviceTransportTypeBluetoothLE
    }

    static func symbol(for name: String, bluetooth: Bool) -> String {
        let n = name.lowercased()
        if n.contains("airpods max") { return "airpodsmax" }
        if n.contains("airpods pro") { return "airpodspro" }
        if n.contains("airpods") { return "airpods" }
        if n.contains("beats") { return "beats.headphones" }
        if n.contains("homepod") { return "homepod.fill" }
        if n.contains("tv") || n.contains("display") || n.contains("hdmi") { return "tv.fill" }
        if n.contains("speaker") && !bluetooth { return "laptopcomputer" }
        return bluetooth ? "headphones" : "hifispeaker.fill"
    }

    /// Sound moved to another device: say so in the notch, with the battery level when it is a headset.
    private func announce(_ id: AudioDeviceID, _ name: String) {
        let bt = Self.isBluetooth(id)
        onMain {
            NotchController.shared.showFlash(Flash(icon: Self.symbol(for: name, bluetooth: bt), text: name, color: bt ? .cyan : .white,
                                                   wide: true, detail: bt ? "Connected" : "Sound"), seconds: bt ? 6 : 2.5)
        }
        guard bt else { return }
        DispatchQueue.global(qos: .utility).async {
            guard let level = Self.batteryLevel(of: name) else { return }
            onMain {
                guard NotchController.shared.flash?.text == name else { return }
                NotchController.shared.updateFlash(seconds: 4) { $0.detail = "\(level)%"; $0.ring = Double(level) / 100 }
            }
        }
    }

    /// Lowest battery reading macOS reports for a connected Bluetooth device.
    private static func batteryLevel(of name: String) -> Int? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        p.arguments = ["SPBluetoothDataType", "-json"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]] else { return nil }
        for sec in sections {
            for entry in sec["device_connected"] as? [[String: Any]] ?? [] {
                guard let info = entry[name] as? [String: Any] else { continue }
                let levels = ["device_batteryLevelLeft", "device_batteryLevelRight", "device_batteryLevelMain", "device_batteryLevel"]
                    .compactMap { info[$0] as? String }.compactMap { Int($0.filter(\.isNumber)) }
                return levels.min()
            }
        }
        return nil
    }

    private func poll() {
        micPolls += 1
        if micPolls % 3 == 1 { readMic() }
        let id = Self.defaultOutput()
        if id != deviceID {
            let first = deviceID == 0
            deviceID = id
            deviceName = Self.name(of: id)
            refreshDevices()
            lastVolume = -1
            if !first && id != 0 && AppSettings.shared.deviceAlerts { announce(id, deviceName) }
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
        if Demo.on { return }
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
        if Demo.on { muted.toggle(); return }
        var m = UInt32(muted ? 0 : 1)
        var a = Self.addr(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
        AudioObjectSetPropertyData(deviceID, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m)
        muted.toggle()
    }

    func setDefault(_ d: AudioDevice) {
        if Demo.on { return }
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

// MARK: - QR codes

final class QRStore: ObservableObject {
    static let shared = QRStore()
    @Published var text = ""
    @Published var image: NSImage?

    /// False when the text is too long to fit in a QR code.
    @discardableResult
    func make(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let f = CIFilter(name: "CIQRCodeGenerator") else { return false }
        f.setValue(Data(t.utf8), forKey: "inputMessage")
        f.setValue(t.utf8.count > 400 ? "L" : "M", forKey: "inputCorrectionLevel")
        guard let out = f.outputImage, out.extent.width > 1 else { return false }
        let big = out.transformed(by: CGAffineTransform(scaleX: 16, y: 16))
        guard let cg = CIContext().createCGImage(big, from: big.extent) else { return false }
        text = t
        image = NSImage(cgImage: cg, size: big.extent.size)
        return true
    }

    func clear() { text = ""; image = nil }

    func copy() {
        guard let image else { return }
        board.clearContents()
        board.writeObjects([image])
        onMain { NotchController.shared.showFlash(Flash(icon: "qrcode", text: "Copied", color: .white), seconds: 1.5) }
    }

    func saveToTray() {
        guard let tiff = image?.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        let u = FileActions.output("QR code", "png")
        guard (try? png.write(to: u)) != nil else { return }
        TrayStore.shared.add([u])
        onMain { NotchController.shared.showFlash(Flash(icon: "tray.and.arrow.down.fill", text: "In Tray", color: .white), seconds: 1.5) }
    }
}

// MARK: - Exchange rates

/// Daily European Central Bank rates from frankfurter.dev. Fetched only once someone types a currency
/// conversion; the amounts themselves never leave the Mac.
final class RatesStore: ObservableObject {
    static let shared = RatesStore()
    @Published var rates: [String: Double] = (prefs.dictionary(forKey: "fxRates") as? [String: Double]) ?? [:]
    @Published var failed = false
    private var loading = false

    func loadIfNeeded() {
        let d = prefs
        let fresh = (d.object(forKey: "fxDate") as? Date).map { Date().timeIntervalSince($0) < 12 * 3600 } ?? false
        guard !loading, rates.isEmpty || !fresh else { return }
        loading = true
        URLSession.shared.dataTask(with: URL(string: "https://api.frankfurter.dev/v1/latest?base=USD")!) { data, _, _ in
            let obj = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let r = (obj?["rates"] as? [String: Any])?.compactMapValues { ($0 as? NSNumber)?.doubleValue }
            DispatchQueue.main.async {
                self.loading = false
                guard var r, !r.isEmpty else { self.failed = self.rates.isEmpty; return }
                r["USD"] = 1
                self.failed = false
                self.rates = r
                d.set(r, forKey: "fxRates")
                d.set(Date(), forKey: "fxDate")
            }
        }.resume()
    }
}

// MARK: - Quick tools

final class ToolsStore: ObservableObject {
    static let shared = ToolsStore()

    @Published var keepAwake = false
    @Published var keepAwakeUntil: Date?
    @Published var colors: [String] = prefs.stringArray(forKey: "pickedColors") ?? [] {
        didSet { prefs.set(colors, forKey: "pickedColors") }
    }
    @Published var desktopIconsHidden: Bool = {
        (CFPreferencesCopyAppValue("CreateDesktop" as CFString, "com.apple.finder" as CFString) as? Bool) == false
    }()
    /// A message for the display above the keys. It goes away on its own.
    @Published var status = "" {
        didSet {
            guard !status.isEmpty else { return }
            let said = status
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in if self?.status == said { self?.status = "" } }
        }
    }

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
        if Demo.on { Demo.note("pick a colour"); return }
        NotchController.shared.collapse()
        NSApp.activate(ignoringOtherApps: true)
        NSColorSampler().show { picked in
            guard let c = picked?.usingColorSpace(.sRGB) else { return }
            let hex = String(format: "#%02X%02X%02X", Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
            onMain {
                let t = ToolsStore.shared
                t.copy(hex)
                t.colors.removeAll { $0 == hex }
                t.colors.insert(hex, at: 0)
                if t.colors.count > 12 { t.colors.removeLast() }
                NotchController.shared.showFlash(Flash(icon: "eyedropper.full", text: hex, color: Color(hex: hex)), seconds: 3)
            }
        }
    }

    func copy(_ s: String) {
        board.clearContents()
        board.setString(s, forType: .string)
    }

    func toggleDarkMode() {
        if Demo.on { Demo.note("switch dark mode"); return }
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

    /// Straight to the lock screen, the way the Apple menu does it. Sending ⌃⌘Q instead would need the Accessibility permission.
    func lock() {
        if Demo.on { Demo.note("lock"); return }
        typealias Lock = @convention(c) () -> Int32
        if let login = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_NOW), let f = dlsym(login, "SACLockScreenImmediate") {
            _ = unsafeBitCast(f, to: Lock.self)()
        } else { sleepDisplay() }
    }

    func run(_ path: String, _ args: [String]) {
        if Demo.on { Demo.note(([path] + args).joined(separator: " ")); return }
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
    private var lastChange: Date?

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
        // Listing a big Downloads folder every second and a half is wasteful: skip it unless something changed
        // or a new file is still being written.
        let changed = (try? FileManager.default.attributesOfItem(atPath: folder().path))?[.modificationDate] as? Date
        if let changed, changed == lastChange, seen.isEmpty { return }
        lastChange = changed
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
