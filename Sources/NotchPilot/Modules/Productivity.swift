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
        running = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer!, forMode: .common)
    }

    func pause() { running = false; timer?.invalidate() }

    func reset() { pause(); remaining = total }

    func skip() { finish(notify: false) }

    func set(_ p: Phase) { pause(); phase = p; remaining = total }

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

struct PomodoroView: View {
    @ObservedObject var p = PomodoroStore.shared
    @ObservedObject var s = AppSettings.shared

    var color: Color { p.phase == .focus ? .red : .green }

    var body: some View {
        HStack(spacing: 22) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.12), lineWidth: 9)
                Circle().trim(from: 0, to: p.progress)
                    .stroke(color, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1), value: p.progress)
                VStack(spacing: 2) {
                    Text(p.remainingText).font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(p.phase.title).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                }
            }
            .frame(width: 140, height: 140)

            VStack(alignment: .leading, spacing: 12) {
                Picker("", selection: Binding(get: { p.phase }, set: { p.set($0) })) {
                    Text("Focus").tag(PomodoroStore.Phase.focus)
                    Text("Short").tag(PomodoroStore.Phase.shortBreak)
                    Text("Long").tag(PomodoroStore.Phase.longBreak)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 220)

                HStack(spacing: 10) {
                    Button(p.running ? "Pause" : "Start") { p.toggle() }
                        .buttonStyle(.borderedProminent).tint(color)
                    Button("Reset") { p.reset() }.buttonStyle(.bordered)
                    Button("Skip") { p.skip() }.buttonStyle(.bordered)
                }
                .controlSize(.large)

                HStack(spacing: 4) {
                    ForEach(0..<4, id: \.self) { i in
                        Circle().fill(i < p.completedFocus % 4 || (p.completedFocus > 0 && p.completedFocus % 4 == 0 && p.phase == .longBreak) ? color : .white.opacity(0.2))
                            .frame(width: 8, height: 8)
                    }
                    Text("\(p.completedFocus) sessions today").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                        .padding(.leading, 6)
                }
                Text("\(s.pomodoroFocus) / \(s.pomodoroShortBreak) / \(s.pomodoroLongBreak) min · change in Settings")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.4))
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - To-dos

struct Todo: Identifiable, Codable, Equatable {
    var id = UUID()
    var text: String
    var done = false
    var created = Date()
}

final class TodoStore: ObservableObject {
    static let shared = TodoStore()
    @Published var items: [Todo] = Storage.load([Todo].self, "todos.json") ?? [] {
        didSet { Storage.save(items, "todos.json") }
    }

    func add(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        items.insert(Todo(text: t), at: 0)
    }

    func toggle(_ t: Todo) {
        guard let i = items.firstIndex(of: t) else { return }
        items[i].done.toggle()
        if items[i].done { haptic() }
    }

    func remove(_ t: Todo) { items.removeAll { $0.id == t.id } }
    func clearDone() { items.removeAll { $0.done } }
}

struct TodosView: View {
    @ObservedObject var store = TodoStore.shared
    @Local private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "plus.circle.fill").foregroundStyle(.white.opacity(0.6))
                TextField("Add a to-do and press Return", text: $draft)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit { store.add(draft); draft = "" }
                if store.items.contains(where: \.done) {
                    Button("Clear done") { store.clearDone() }.buttonStyle(.plain)
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                }
            }
            .padding(8)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))

            if store.items.isEmpty {
                EmptyHint(icon: "checklist", text: "Nothing to do. Enjoy it.")
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                        ForEach(store.items) { t in TodoRow(todo: t) }
                    }
                }
            }
        }
    }
}

struct TodoRow: View {
    var todo: Todo
    @ObservedObject var store = TodoStore.shared
    @Local private var hover = false

    var body: some View {
        HStack(spacing: 8) {
            Button { withAnimation { store.toggle(todo) } } label: {
                Image(systemName: todo.done ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(todo.done ? Color.green : .white.opacity(0.6))
            }
            .buttonStyle(.plain)
            Text(todo.text).strikethrough(todo.done).foregroundStyle(.white.opacity(todo.done ? 0.4 : 0.95))
                .lineLimit(1).font(.system(size: 12))
            Spacer()
            if hover {
                IconButton(icon: "xmark", size: 9) { withAnimation { store.remove(todo) } }
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(Color.white.opacity(hover ? 0.1 : 0.05), in: RoundedRectangle(cornerRadius: 8))
        .onHover { hover = $0 }
    }
}

// MARK: - Notifications

enum Notifier {
    static var available: Bool { Bundle.main.bundleIdentifier != nil }

    static func requestAuth() {
        guard available else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func post(title: String, body: String) {
        guard available else { return }
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }
}
