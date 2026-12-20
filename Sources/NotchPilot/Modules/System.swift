import SwiftUI
import AppKit
import AVFoundation
import EventKit
import IOKit.ps
import Darwin

// MARK: - Camera mirror

final class CameraModel: ObservableObject {
    static let shared = CameraModel()
    let session = AVCaptureSession()
    @Published var denied = false
    @Published var noCamera = false
    private var configured = false
    private let q = DispatchQueue(label: "notchpilot.camera")

    func start() {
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
                self.session.commitConfiguration()
                self.configured = true
            }
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    func stop() { q.async { if self.session.isRunning { self.session.stopRunning() } } }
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

struct CameraView: View {
    @ObservedObject var cam = CameraModel.shared
    @Local private var zoom: CGFloat = 1

    var body: some View {
        Group {
            if cam.denied {
                EmptyHint(icon: "video.slash", text: "Camera access is off.\nSystem Settings → Privacy & Security → Camera")
            } else if cam.noCamera {
                EmptyHint(icon: "video.slash", text: "No camera found")
            } else {
                HStack(spacing: 12) {
                    CameraPreview(session: cam.session)
                        .scaleEffect(zoom)
                        .frame(width: 300)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.15)))
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Mirror").font(.system(size: 15, weight: .bold))
                        Text("Check your hair before the call. The camera turns off as soon as the notch closes.")
                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                        HStack {
                            Image(systemName: "minus.magnifyingglass")
                            Slider(value: $zoom, in: 1...2.5).controlSize(.mini)
                            Image(systemName: "plus.magnifyingglass")
                        }
                        .font(.system(size: 11))
                        Spacer()
                    }
                }
            }
        }
        .onAppear { cam.start() }
        .onDisappear { cam.stop() }
    }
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
    private var timer: Timer?

    private static let dayKey: DateFormatter = { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f }()
    func hasEvents(on d: Date) -> Bool { eventDays.contains(Self.dayKey.string(from: d)) }

    func start() {
        guard AppSettings.shared.isOn(.calendar) else { return }
        store.requestFullAccessToEvents { ok, _ in
            DispatchQueue.main.async {
                self.access = ok
                if ok { self.refresh() }
            }
        }
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.refresh()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func refresh() {
        guard access == true else { return }
        let now = Date()
        let cal = Calendar.current
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: now))!
        let weekStart = cal.date(byAdding: .day, value: -7, to: monthStart)!
        let weekEnd = cal.date(byAdding: .day, value: 45, to: monthStart)!
        let weekEvents = store.events(matching: store.predicateForEvents(withStart: weekStart, end: weekEnd, calendars: nil))
        eventDays = Set(weekEvents.map { Self.dayKey.string(from: $0.startDate) })
        let pred = store.predicateForEvents(withStart: now.addingTimeInterval(-3600),
                                            end: now.addingTimeInterval(36 * 3600), calendars: nil)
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

struct CalendarView: View {
    @ObservedObject var cal = CalendarStore.shared

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            MonthGrid().frame(width: 230)
            VDivider()
            if cal.access == false {
                EmptyHint(icon: "calendar.badge.exclamationmark", text: "Calendar access is off.\nSystem Settings → Privacy & Security → Calendars")
            } else if cal.events.isEmpty {
                EmptyHint(icon: "calendar.badge.checkmark", text: "No more events in the next day and a half 🎉")
            } else {
                HStack(alignment: .top, spacing: 12) {
                    if let next = cal.events.first { NextMeetingCard(e: next).frame(width: 250) }
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(cal.events.dropFirst()) { e in EventRow(e: e) }
                        }
                    }
                }
            }
        }
    }
}

struct MonthGrid: View {
    @ObservedObject var cal = CalendarStore.shared
    @ObservedObject var s = AppSettings.shared

    var days: [Date?] {
        let c = Calendar.current
        let now = Date()
        let start = c.date(from: c.dateComponents([.year, .month], from: now))!
        let count = c.range(of: .day, in: .month, for: now)!.count
        let lead = (c.component(.weekday, from: start) - c.firstWeekday + 7) % 7
        return Array(repeating: nil, count: lead) + (0..<count).map { c.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(Date().formatted(.dateTime.month(.wide).year())).font(.system(size: 13, weight: .bold))
            let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
            let first = Calendar.current.firstWeekday - 1
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 3) {
                ForEach(0..<7, id: \.self) { i in
                    Text(symbols[(i + first) % 7]).font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.35))
                }
                ForEach(Array(days.enumerated()), id: \.offset) { _, d in
                    if let d {
                        let today = Calendar.current.isDateInToday(d)
                        VStack(spacing: 1) {
                            Text(d.formatted(.dateTime.day()))
                                .font(.system(size: 10.5, weight: today ? .bold : .medium)).monospacedDigit()
                                .foregroundStyle(today ? .black : .white.opacity(d < Calendar.current.startOfDay(for: Date()) ? 0.35 : 0.8))
                                .frame(width: 20, height: 18)
                                .background(today ? s.accent : .clear, in: Circle())
                            Circle().fill(cal.hasEvents(on: d) ? s.accent.opacity(0.8) : .clear).frame(width: 3, height: 3)
                        }
                    } else {
                        Color.clear.frame(height: 22)
                    }
                }
            }
        }
    }
}

struct NextMeetingCard: View {
    var e: MeetingEvent
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                Text(e.start <= Date() ? "NOW" : "NEXT").font(.system(size: 10, weight: .bold)).foregroundStyle(e.color)
                Text(e.title).font(.system(size: 15, weight: .bold)).lineLimit(2)
                Text(e.allDay ? "All day" : "\(e.start.formatted(date: .omitted, time: .shortened)) – \(e.end.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                if !e.allDay {
                    Text(e.start, style: .relative).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                }
                Spacer()
                if let link = e.link {
                    Button { NSWorkspace.shared.open(link) } label: {
                        Label("Join \(e.service ?? "")", systemImage: "video.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).tint(.green).controlSize(.large)
                }
            }
        }
    }
}

struct EventRow: View {
    var e: MeetingEvent
    var body: some View {
        HStack(spacing: 8) {
            Capsule().fill(e.color).frame(width: 3, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Text(e.allDay ? "All day" : e.start.formatted(date: Calendar.current.isDateInToday(e.start) ? .omitted : .abbreviated, time: .shortened))
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
            }
            Spacer()
            if let link = e.link {
                Button(e.service ?? "Join") { NSWorkspace.shared.open(link) }.buttonStyle(.bordered).controlSize(.small)
            }
        }
        .padding(6)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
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
    private var prev: (UInt32, UInt32, UInt32, UInt32)?
    private var timer: Timer?

    func start() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            onMain {
                guard NotchController.shared.isExpanded, [.stats, .home].contains(NotchController.shared.selected) else { return }
                self?.refresh()
            }
        }
    }

    func refresh() {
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
}

func bytes(_ b: Double) -> String { ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .memory) }

struct StatsView: View {
    @ObservedObject var st = StatsStore.shared
    @ObservedObject var b = BatteryStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        HStack(spacing: 10) {
            Gauge3(title: "CPU", value: st.cpu, detail: "\(Int(st.cpu * 100))%", color: s.accent) {
                Sparkline(values: st.cpuHistory, color: s.accent)
            }
            Gauge3(title: "Memory", value: st.memTotal > 0 ? st.memUsed / st.memTotal : 0,
                   detail: "\(bytes(st.memUsed)) of \(bytes(st.memTotal))", color: .purple) { EmptyView() }
            Gauge3(title: "Disk", value: st.diskTotal > 0 ? 1 - st.diskFree / st.diskTotal : 0,
                   detail: "\(bytes(st.diskFree)) free", color: .orange) { EmptyView() }
            if b.hasBattery {
                Gauge3(title: "Battery", value: Double(b.percent) / 100,
                       detail: b.isCharging ? "Charging" : (b.timeRemaining.map { "\($0 / 60)h \($0 % 60)m left" } ?? (b.pluggedIn ? "Plugged in" : "On battery")),
                       color: b.percent <= 20 ? .red : .green) { EmptyView() }
            }
        }
        .onAppear { st.refresh() }
    }
}

struct Gauge3<Extra: View>: View {
    var title: String
    var value: Double
    var detail: String
    var color: Color
    @ViewBuilder var extra: Extra

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                Text("\(Int(value * 100))%").font(.system(size: 24, weight: .bold, design: .rounded)).monospacedDigit()
                ProgressView(value: min(max(value, 0), 1)).tint(color)
                Text(detail).font(.system(size: 10)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                extra
            }
        }
    }
}

struct Sparkline: View {
    var values: [Double]
    var color: Color
    var body: some View {
        GeometryReader { g in
            Path { p in
                guard values.count > 1 else { return }
                for (i, v) in values.enumerated() {
                    let pt = CGPoint(x: g.size.width * CGFloat(i) / CGFloat(values.count - 1),
                                     y: g.size.height * (1 - CGFloat(v)))
                    i == 0 ? p.move(to: pt) : p.addLine(to: pt)
                }
            }
            .stroke(color, lineWidth: 1.5)
        }
        .frame(height: 20)
    }
}
