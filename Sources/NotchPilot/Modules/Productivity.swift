import SwiftUI
import AppKit
import UserNotifications

// MARK: - Pomodoro

final class PomodoroStore: ObservableObject {
    static let shared = PomodoroStore()

    enum Phase: String { case focus, shortBreak, longBreak
        var title: String {
            switch self { case .focus: return "Focus"; case .shortBreak: return "Short break"; case .longBreak: return "Long break" }
        }
    }

    @Published var phase: Phase = .focus
    @Published var remaining: Int = AppSettings.shared.pomodoroFocus * 60
    @Published var running = false
    @Published var completedFocus = 0

    private var timer: Timer?

    var total: Int {
        let s = AppSettings.shared
        switch phase {
        case .focus: return s.pomodoroFocus * 60
        case .shortBreak: return s.pomodoroShortBreak * 60
        case .longBreak: return s.pomodoroLongBreak * 60
        }
    }

    var progress: Double { total == 0 ? 0 : 1 - Double(remaining) / Double(total) }
    var remainingText: String { String(format: "%02d:%02d", remaining / 60, remaining % 60) }

    func toggle() { running ? pause() : start() }

    func start() {
        Notifier.requestAuth()
        running = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer!, forMode: .common)
    }

    func pause() { running = false; timer?.invalidate() }

    func reset() { pause(); remaining = total }

    func skip() { finish(notify: false) }

    func set(_ p: Phase) { pause(); phase = p; remaining = total }

    var minutes: Int { total / 60 }

    /// Ruler/stepper change for the current phase; only allowed while the timer is idle.
    func setMinutes(_ m: Int) {
        let s = AppSettings.shared
        switch phase {
        case .focus: s.pomodoroFocus = m
        case .shortBreak: s.pomodoroShortBreak = m
        case .longBreak: s.pomodoroLongBreak = m
        }
        if !running { remaining = total }
    }

    private func tick() {
        remaining -= 1
        if remaining <= 0 { finish(notify: true) }
    }

    private func finish(notify: Bool) {
        let ended = phase
        if phase == .focus {
            completedFocus += 1
            phase = completedFocus % 4 == 0 ? .longBreak : .shortBreak
        } else {
            phase = .focus
        }
        remaining = total
        if notify {
            NSSound(named: "Glass")?.play()
            Notifier.post(title: "\(ended.title) finished", body: "Next: \(phase.title)")
            onMain {
                NotchController.shared.showFlash(Flash(icon: "timer", text: "\(self.phase.title)", color: .orange), seconds: 4)
            }
            // keep going automatically into the next phase
            start()
        }
    }
}

// MARK: - To-dos

struct Todo: Identifiable, Codable, Equatable {
    var id = UUID()
    var text: String
    var done = false
    var created = Date()
    // Optional, so lists saved by earlier versions still load.
    var due: Date?
    var reminded: Bool?

    var overdue: Bool { !done && (due.map { $0 < Date() } ?? false) }
}

final class TodoStore: ObservableObject {
    static let shared = TodoStore()
    @Published var items: [Todo] = Storage.load([Todo].self, "todos.json") ?? [] {
        didSet { Storage.save(items, "todos.json") }
    }
    private var timer: Timer?

    init() {
        let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.remind() }
        t.tolerance = 2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// "Call Mom at 5pm" becomes "Call Mom" with a reminder at five.
    func add(_ text: String, findDate: Bool = true) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let hit = findDate ? QuickDate.parse(t) : nil
        if hit != nil { Notifier.requestAuth() }
        items.insert(Todo(text: hit.map { $0.title.isEmpty ? t : $0.title } ?? t, due: hit?.date), at: 0)
    }

    private func remind() {
        let now = Date()
        for i in items.indices {
            guard let due = items[i].due, due <= now, !items[i].done, items[i].reminded != true else { continue }
            items[i].reminded = true
            // The Mac was off or asleep for hours: the list shows it in red, no need to shout about it.
            guard now.timeIntervalSince(due) < 3 * 3600 else { continue }
            let text = items[i].text
            NSSound(named: "Glass")?.play()
            Notifier.post(title: "Reminder", body: text)
            onMain {
                NotchController.shared.showFlash(Flash(icon: "bell.fill", text: text, color: .yellow, wide: true, detail: "Now"), seconds: 8)
            }
        }
    }

    func toggle(_ t: Todo) {
        guard let i = items.firstIndex(of: t) else { return }
        items[i].done.toggle()
        if items[i].done { haptic() }
    }

    func remove(_ t: Todo) { items.removeAll { $0.id == t.id } }
    func clearDone() { items.removeAll { $0.done } }
}

// MARK: - Notifications

enum Notifier {
    static var available: Bool { Bundle.main.bundleIdentifier != nil }

    /// Called when a timer or a reminder is set, so the question is settled before the first one is due.
    static func requestAuth() {
        guard available, !Demo.on else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func post(title: String, body: String) {
        guard available, !Demo.on else { return }
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        let center = UNUserNotificationCenter.current()
        // Asks the first time only; afterwards macOS answers at once with what was chosen.
        center.requestAuthorization(options: [.alert, .sound]) { ok, _ in
            if ok { center.add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil)) }
        }
    }
}
