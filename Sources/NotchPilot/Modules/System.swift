import SwiftUI
import AppKit
import AVFoundation
import EventKit
import IOKit.ps
import Darwin

// MARK: - Camera mirror

final class CameraModel: ObservableObject {
    /// The softbox: the Mirror tab turns white and lights your face.
    @Published var light = false
    static let shared = CameraModel()
    let session = AVCaptureSession()
    @Published var denied = false
    @Published var noCamera = false
    private var configured = false
    private let q = DispatchQueue(label: "notchpilot.camera")
    private let photo = AVCapturePhotoOutput()
    private var grabber: PhotoGrabber?

    func start() {
        #if DEBUG
        // Layout checks must not switch the camera on.
        if Demo.on || UserDefaults.standard.bool(forKey: "debugNoCamera") { return }
        #endif
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: run()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async { ok ? self.run() : (self.denied = true) }
            }
        default: denied = true
        }
    }

    private func run() {
        q.async {
            if !self.configured {
                self.session.beginConfiguration()
                self.session.sessionPreset = .high
                guard let dev = AVCaptureDevice.default(for: .video),
                      let input = try? AVCaptureDeviceInput(device: dev), self.session.canAddInput(input) else {
                    self.session.commitConfiguration()
                    DispatchQueue.main.async { self.noCamera = true }
                    return
                }
                self.session.addInput(input)
                if self.session.canAddOutput(self.photo) { self.session.addOutput(self.photo) }
                self.session.commitConfiguration()
                self.configured = true
            }
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    func stop() { q.async { if self.session.isRunning { self.session.stopRunning() } } }

    /// Takes a picture and puts it in the Tray.
    func snap(_ done: @escaping (URL?) -> Void) {
        q.async {
            guard self.configured, self.session.isRunning, self.photo.connection(with: .video) != nil else {
                DispatchQueue.main.async { done(nil) }
                return
            }
            let grabber = PhotoGrabber { data in
                let stamp = Date().formatted(.dateTime.year().month().day().hour().minute().second())
                let url = FileActions.output("Photo \(stamp)", "jpg")
                let saved = data.map { (try? $0.write(to: url)) != nil } ?? false
                DispatchQueue.main.async { done(saved ? url : nil) }
                self.q.async { self.grabber = nil }
            }
            self.grabber = grabber
            let jpeg = self.photo.availablePhotoCodecTypes.contains(.jpeg)
            let settings = jpeg ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg]) : AVCapturePhotoSettings()
            self.photo.capturePhoto(with: settings, delegate: grabber)
        }
    }
}

final class PhotoGrabber: NSObject, AVCapturePhotoCaptureDelegate {
    private let done: (Data?) -> Void
    init(_ done: @escaping (Data?) -> Void) { self.done = done }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        done(error == nil ? photo.fileDataRepresentation() : nil)
    }
}

final class PreviewNSView: NSView {
    let preview: AVCaptureVideoPreviewLayer
    init(session: AVCaptureSession) {
        preview = AVCaptureVideoPreviewLayer(session: session)
        super.init(frame: .zero)
        wantsLayer = true
        preview.videoGravity = .resizeAspectFill
        layer = CALayer()
        layer?.addSublayer(preview)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        preview.frame = bounds
        if let c = preview.connection, c.isVideoMirroringSupported {
            c.automaticallyAdjustsVideoMirroring = false
            c.isVideoMirrored = true
        }
    }
}

struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession
    func makeNSView(context: Context) -> PreviewNSView { PreviewNSView(session: session) }
    func updateNSView(_ v: PreviewNSView, context: Context) { v.needsLayout = true }
}

// MARK: - Calendar

struct MeetingEvent: Identifiable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let color: Color
    let link: URL?
    let service: String?
    let allDay: Bool
}

final class CalendarStore: ObservableObject {
    static let shared = CalendarStore()
    private let store = EKEventStore()
    @Published var events: [MeetingEvent] = []
    @Published var access: Bool? = nil
    @Published var eventDays: Set<String> = []
    /// Which month the grid shows, counted from this one.
    @Published var monthOffset = 0 { didSet { refresh() } }
    private var timer: Timer?

    private static let dayKey: DateFormatter = { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f }()
    func hasEvents(on d: Date) -> Bool { eventDays.contains(Self.dayKey.string(from: d)) }

    /// macOS asks for permission only when someone presses "Show my calendar" (`ask`). Until then `access` stays nil.
    func start(ask: Bool = false) {
        guard !Demo.on, AppSettings.shared.isOn(.calendar) else { return }
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: access = true
        case .notDetermined: guard ask else { return }
        default: access = false
        }
        if access == true { refresh() } else {
            store.requestFullAccessToEvents { ok, _ in
                DispatchQueue.main.async {
                    self.access = ok
                    if ok { self.refresh() }
                }
            }
        }
        guard timer == nil else { return }
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.refresh()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func refresh() {
        guard access == true, !Demo.on else { return }
        let now = Date()
        let cal = Calendar.current
        let thisMonth = cal.date(from: cal.dateComponents([.year, .month], from: now))!
        let monthStart = cal.date(byAdding: .month, value: monthOffset, to: thisMonth)!
        let weekStart = cal.date(byAdding: .day, value: -7, to: monthStart)!
        let weekEnd = cal.date(byAdding: .day, value: 45, to: monthStart)!
        var marked = store.events(matching: store.predicateForEvents(withStart: weekStart, end: weekEnd, calendars: nil))
        if monthOffset != 0 {
            // Home's week strip always needs the days around today.
            marked += store.events(matching: store.predicateForEvents(withStart: now.addingTimeInterval(-5 * 86_400),
                                                                      end: now.addingTimeInterval(5 * 86_400), calendars: nil))
        }
        eventDays = Set(marked.map { Self.dayKey.string(from: $0.startDate) })
        let pred = store.predicateForEvents(withStart: now.addingTimeInterval(-3600),
                                            end: now.addingTimeInterval(7 * 86_400), calendars: nil)
        events = store.events(matching: pred)
            .filter { $0.endDate > now && $0.status != .canceled }
            .sorted { $0.startDate < $1.startDate }
            .prefix(8)
            .map { e in
                let link = Self.meetingLink(e)
                return MeetingEvent(id: e.eventIdentifier ?? UUID().uuidString, title: e.title ?? "Untitled",
                                    start: e.startDate, end: e.endDate, color: Color(nsColor: e.calendar.color),
                                    link: link?.0, service: link?.1, allDay: e.isAllDay)
            }
    }

    #if DEBUG
    func showSample(_ e: [MeetingEvent], marked: [Date]) {
        access = true
        events = e
        eventDays = Set(marked.map { Self.dayKey.string(from: $0) })
    }
    #endif

    /// "Dentist Friday 4pm" becomes an hour-long event in the default calendar. Returns what went wrong, if anything.
    func quickAdd(_ hit: QuickDate.Hit) -> String? {
        if Demo.on {
            let e = MeetingEvent(id: UUID().uuidString, title: hit.title, start: hit.date, end: hit.date.addingTimeInterval(3600), color: .pink, link: nil, service: nil, allDay: false)
            events = (events + [e]).sorted { $0.start < $1.start }
            return nil
        }
        guard access == true else { return "Calendar access is off" }
        guard let target = store.defaultCalendarForNewEvents else { return "No calendar to add it to" }
        let e = EKEvent(eventStore: store)
        e.title = hit.title.isEmpty ? "New event" : hit.title
        e.startDate = hit.date
        e.endDate = hit.date.addingTimeInterval(3600)
        e.calendar = target
        do { try store.save(e, span: .thisEvent) } catch { return error.localizedDescription }
        refresh()
        return nil
    }

    static let services: [(String, String)] = [
        ("meet.google.com", "Meet"), ("zoom.us", "Zoom"), ("teams.microsoft.com", "Teams"),
        ("teams.live.com", "Teams"), ("webex.com", "Webex"), ("facetime.apple.com", "FaceTime"),
    ]

    static func meetingLink(_ e: EKEvent) -> (URL, String)? {
        let fields = [e.url?.absoluteString, e.location, e.notes].compactMap { $0 }
        let re = try! NSRegularExpression(pattern: #"https?://[^\s<>"')]+"#)
        for f in fields {
            for m in re.matches(in: f, range: NSRange(f.startIndex..., in: f)) {
                guard let r = Range(m.range, in: f), let url = URL(string: String(f[r])) else { continue }
                let host = url.host ?? ""
                if let s = services.first(where: { host.contains($0.0) }) { return (url, s.1) }
            }
        }
        return nil
    }

    /// The next meeting starting within the alert window (or already running with a link).
    var imminent: MeetingEvent? {
        let mins = Double(AppSettings.shared.meetingAlertMinutes)
        let now = Date()
        return events.first { !$0.allDay && $0.start.timeIntervalSince(now) <= mins * 60 && $0.start.timeIntervalSince(now) > -300 }
    }

    var imminentText: String {
        guard let e = imminent else { return "" }
        let m = Int(ceil(e.start.timeIntervalSinceNow / 60))
        return m <= 0 ? "Now" : "in \(m)m"
    }
}

// MARK: - Battery

final class BatteryStore: ObservableObject {
    static let shared = BatteryStore()
    @Published var percent = 100
    @Published var isCharging = false
    @Published var pluggedIn = false
    @Published var hasBattery = false
    @Published var timeRemaining: Int? = nil
    private var timer: Timer?
    private var first = true

    var symbol: String {
        if isCharging { return "battery.100percent.bolt" }
        switch percent {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    func start() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func refresh() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            hasBattery = true
            let cur = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            percent = max > 0 ? Int((Double(cur) / Double(max) * 100).rounded()) : cur
            isCharging = d[kIOPSIsChargingKey] as? Bool ?? false
            let plugged = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let t = d[kIOPSTimeToEmptyKey] as? Int
            timeRemaining = (t ?? -1) > 0 ? t : nil
            if !first && plugged != pluggedIn && AppSettings.shared.chargingFlash {
                let f = plugged ? Flash(icon: "bolt.fill", text: "\(percent)%", color: .green)
                                : Flash(icon: "powerplug", text: "\(percent)%", color: .white)
                onMain { NotchController.shared.showFlash(f) }
            }
            if !first && !plugged && percent == 20 && pluggedIn == plugged {
                onMain {
                    NotchController.shared.showFlash(Flash(icon: "battery.25percent", text: "Low 20%", color: .red), seconds: 5)
                }
            }
            pluggedIn = plugged
            first = false
        }
    }
}

// MARK: - System stats

final class StatsStore: ObservableObject {
    static let shared = StatsStore()
    @Published var cpu: Double = 0
    @Published var memUsed: Double = 0
    @Published var memTotal: Double = Double(ProcessInfo.processInfo.physicalMemory)
    @Published var diskFree: Double = 0
    @Published var diskTotal: Double = 0
    @Published var uptime: TimeInterval = 0
    @Published var cpuHistory: [Double] = []
    /// Bytes per second over Wi-Fi and Ethernet.
    @Published var netDown: Double = 0
    @Published var netUp: Double = 0
    @Published var netHistory: [(down: Double, up: Double)] = []
    @Published var topApps: [AppLoad] = []
    /// Load of every processor core, 0...1.
    @Published var cores: [Double] = []
    /// Graphics load, when the Mac reports it.
    @Published var gpu: Double?
    @Published var heat = ProcessInfo.ThermalState.nominal
    private var corePrev: [(busy: UInt32, all: UInt32)] = []
    private var ticks = 0
    private var listingApps = false
    private var icons: [String: (image: NSImage?, at: Int)] = [:]
    private var netPrev: (at: Date, counters: [String: (UInt32, UInt32)])?
    private var prev: (UInt32, UInt32, UInt32, UInt32)?
    private var timer: Timer?

    func start() {
        sample()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            onMain {
                guard let self else { return }
                self.ticks += 1
                let c = NotchController.shared, even = self.ticks % 2 == 0
                let open = c.isExpanded && c.selected == .stats
                // Processor and network are two cheap reads, taken all the time so the graphs are already drawn when you look.
                if even || open { self.sample() }
                if open { self.refreshCores() }
                guard even, c.isExpanded, [.stats, .home].contains(c.selected) else { return }
                self.refresh()
                if open { self.refreshApps() }
            }
        }
        timer?.tolerance = 0.1
    }

    private func sample() {
        if Demo.on { return }
        refreshNetwork()
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        if r == KERN_SUCCESS {
            let t = info.cpu_ticks
            if let p = prev {
                let user = Double(t.0 &- p.0), sys = Double(t.1 &- p.1), idle = Double(t.2 &- p.2), nice = Double(t.3 &- p.3)
                let total = user + sys + idle + nice
                if total > 0 { cpu = (user + sys + nice) / total }
                cpuHistory.append(cpu)
                if cpuHistory.count > 40 { cpuHistory.removeFirst() }
            }
            prev = t
        }
    }

    /// Every core on its own, plus the graphics chip and how warm things are.
    func refreshCores() {
        if Demo.on { return }
        var n: natural_t = 0, info: processor_info_array_t?, size: mach_msg_type_number_t = 0
        if host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &n, &info, &size) == KERN_SUCCESS, let info {
            var now: [(busy: UInt32, all: UInt32)] = []
            for i in 0..<Int(n) {
                let at = i * Int(CPU_STATE_MAX)
                let user = UInt32(bitPattern: info[at + Int(CPU_STATE_USER)]), sys = UInt32(bitPattern: info[at + Int(CPU_STATE_SYSTEM)])
                let idle = UInt32(bitPattern: info[at + Int(CPU_STATE_IDLE)]), nice = UInt32(bitPattern: info[at + Int(CPU_STATE_NICE)])
                let busy = user &+ sys &+ nice
                now.append((busy, busy &+ idle))
            }
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)), vm_size_t(size) * vm_size_t(MemoryLayout<integer_t>.stride))
            if corePrev.count == now.count {
                cores = zip(now, corePrev).map { a, b in
                    let all = Double(a.all &- b.all)
                    return all > 0 ? min(Double(a.busy &- b.busy) / all, 1) : 0
                }
            }
            corePrev = now
        }
        gpu = Self.graphicsLoad()
        heat = ProcessInfo.processInfo.thermalState
    }

    private static func graphicsLoad() -> Double? {
        var list: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &list) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(list) }
        var best: Double?
        while true {
            let one = IOIteratorNext(list)
            guard one != 0 else { return best }
            defer { IOObjectRelease(one) }
            let p = IORegistryEntryCreateCFProperty(one, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any]
            if let v = p?["Device Utilization %"] as? Int { best = max(best ?? 0, Double(v) / 100) }
        }
    }

    /// Memory and storage, only while someone is looking.
    func refresh() {
        if Demo.on { return }
        var vm = vm_statistics64()
        var vmCount = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let vr = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(vmCount)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &vmCount)
            }
        }
        if vr == KERN_SUCCESS {
            let page = Double(vm_kernel_page_size)
            memUsed = (Double(vm.active_count) + Double(vm.wire_count) + Double(vm.compressor_page_count)) * page
        }

        if let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]) {
            diskFree = Double(v.volumeAvailableCapacityForImportantUsage ?? 0)
            diskTotal = Double(v.volumeTotalCapacity ?? 0)
        }
        uptime = ProcessInfo.processInfo.systemUptime
    }

    /// Which apps are using the processor right now. Helper processes count towards the app they belong to.
    func refreshApps() {
        guard !listingApps, !Demo.on else { return }
        listingApps = true
        DispatchQueue.global(qos: .utility).async {
            let found = Self.listApps()
            DispatchQueue.main.async {
                self.listingApps = false
                guard !found.isEmpty else { return }
                self.topApps = found.map { AppLoad(name: $0.name, cpu: $0.cpu, memory: $0.memory, icon: self.icon($0.name)) }
            }
        }
    }

    /// An app's icon, looked up once. Background programs have none; those are asked about again after half a minute.
    private func icon(_ name: String) -> NSImage? {
        if let known = icons[name], known.image != nil || ticks - known.at < 30 { return known.image }
        let found = NSWorkspace.shared.runningApplications.first { $0.localizedName == name }?.icon
        icons[name] = (found, ticks)
        return found
    }

    private static func listApps() -> [AppLoad] {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/ps")
        p.arguments = ["-Aceo", "pcpu=,rss=,comm="]
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return [] }
        let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        var cpu: [String: Double] = [:], mem: [String: Double] = [:]
        for line in out.split(separator: "\n") {
            let f = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard f.count == 3, let c = Double(f[0].replacingOccurrences(of: ",", with: ".")), let m = Double(f[1]) else { continue }
            var name = f[2].trimmingCharacters(in: .whitespaces)
            if let r = name.range(of: " Helper") { name = String(name[..<r.lowerBound]) }
            if name.hasPrefix("com.apple.WebKit") { name = "Web pages" }
            cpu[name, default: 0] += c
            mem[name, default: 0] += m * 1024
        }
        return cpu.sorted { $0.value > $1.value }.prefix(5).map { AppLoad(name: $0.key, cpu: $0.value, memory: mem[$0.key] ?? 0) }
    }

    private func refreshNetwork() {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return }
        defer { freeifaddrs(list) }
        var now: [String: (UInt32, UInt32)] = [:]
        var p = list
        while let i = p {
            p = i.pointee.ifa_next
            guard let a = i.pointee.ifa_addr, a.pointee.sa_family == UInt8(AF_LINK), let raw = i.pointee.ifa_data else { continue }
            let name = String(cString: i.pointee.ifa_name)
            guard name.hasPrefix("en") else { continue }
            let d = raw.assumingMemoryBound(to: if_data.self).pointee
            now[name] = (d.ifi_ibytes, d.ifi_obytes)
        }
        let t = Date()
        if let last = netPrev {
            let dt = t.timeIntervalSince(last.at)
            if dt > 0.4, dt < 10 {
                var down = 0.0, up = 0.0
                // The counters are 32-bit and wrap around, so subtract with overflow.
                for (name, c) in now { if let o = last.counters[name] { down += Double(c.0 &- o.0); up += Double(c.1 &- o.1) } }
                netDown = down / dt
                netUp = up / dt
                netHistory.append((netDown, netUp))
                if netHistory.count > 40 { netHistory.removeFirst() }
            } else if dt <= 0.4 { return }
        }
        netPrev = (t, now)
    }
}

/// "1.2 MB/s"
func speed(_ bytesPerSecond: Double) -> String {
    if bytesPerSecond < 1000 { return "0 KB/s" }
    if bytesPerSecond < 1_000_000 { return "\(Int(bytesPerSecond / 1000)) KB/s" }
    return String(format: bytesPerSecond < 10_000_000 ? "%.1f MB/s" : "%.0f MB/s", bytesPerSecond / 1_000_000)
}

func bytes(_ b: Double) -> String { ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .memory) }

struct AppLoad: Identifiable, Equatable {
    var name: String
    var cpu: Double
    var memory: Double
    var icon: NSImage?
    var id: String { name }
}
