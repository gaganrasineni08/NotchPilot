import SwiftUI
import AppKit

/// Countdown timer + stopwatch (Pomodoro lives in PomodoroStore).
final class TimerStore: ObservableObject {
    static let shared = TimerStore()

    // Countdown
    @Published var timerMinutes: Int = 5
    @Published var timerRemaining: TimeInterval = 0
    @Published var timerRunning = false
    @Published var timerPaused = false
    private var timerEnd: Date?

    // Stopwatch
    @Published var stopwatchRunning = false
    @Published var laps: [TimeInterval] = []
    private var swStart: Date?
    private var swAccum: TimeInterval = 0

    private var ticker: Timer?

    init() {
        ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(ticker!, forMode: .common)
    }

    var stopwatchElapsed: TimeInterval { swAccum + (swStart.map { Date().timeIntervalSince($0) } ?? 0) }
    var timerText: String { Self.format(timerRemaining, tenths: false) }
    var timerProgress: Double {
        let total = Double(timerMinutes * 60)
        return total > 0 ? 1 - timerRemaining / total : 0
    }

    static func format(_ t: TimeInterval, tenths: Bool) -> String {
        let total = max(t, 0)
        let h = Int(total) / 3600, m = (Int(total) % 3600) / 60, s = Int(total) % 60
        let base = h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
        return tenths ? base + String(format: ".%d", Int((total * 10).truncatingRemainder(dividingBy: 10))) : base
    }

    func startTimer(minutes: Int? = nil) {
        if let minutes { timerMinutes = minutes }
        timerRemaining = Double(timerMinutes * 60)
        timerEnd = Date().addingTimeInterval(timerRemaining)
        timerRunning = true
        timerPaused = false
        haptic()
    }

    func pauseResumeTimer() {
        if timerPaused {
            timerEnd = Date().addingTimeInterval(timerRemaining)
            timerPaused = false
        } else {
            timerPaused = true
            timerEnd = nil
        }
    }

    func cancelTimer() { timerRunning = false; timerPaused = false; timerEnd = nil; timerRemaining = 0 }

    func toggleStopwatch() {
        if stopwatchRunning {
            swAccum += Date().timeIntervalSince(swStart ?? Date())
            swStart = nil
            stopwatchRunning = false
        } else {
            swStart = Date()
            stopwatchRunning = true
        }
        haptic()
    }

    func lap() { laps.insert(stopwatchElapsed, at: 0) }
    func resetStopwatch() { swStart = nil; swAccum = 0; stopwatchRunning = false; laps = [] }

    private func tick() {
        if timerRunning, !timerPaused, let end = timerEnd {
            timerRemaining = max(end.timeIntervalSinceNow, 0)
            if timerRemaining <= 0 {
                timerRunning = false
                timerEnd = nil
                NSSound(named: "Glass")?.play()
                Notifier.post(title: "Timer finished", body: "\(timerMinutes) minute timer is done")
                onMain {
                    NotchController.shared.showFlash(Flash(icon: "bell.fill", text: "Time's up", color: .orange), seconds: 5)
                }
            }
        }
        if stopwatchRunning { objectWillChange.send() }
    }
}

// MARK: - Ruler picker (drag left/right to choose minutes)

struct RulerPicker: View {
    @Binding var value: Int
    var range: ClosedRange<Int> = 1...90
    var color: Color
    var spacing: CGFloat = 7
    @Local private var dragStart: Int? = nil

    var body: some View {
        Canvas { ctx, size in
            let mid = size.width / 2
            for m in range {
                let x = mid + CGFloat(m - value) * spacing
                guard x > -4, x < size.width + 4 else { continue }
                let major = m % 5 == 0
                let fade = 1 - min(abs(x - mid) / (size.width / 2), 1) * 0.75
                var p = Path()
                p.move(to: CGPoint(x: x, y: size.height - (major ? 16 : 10)))
                p.addLine(to: CGPoint(x: x, y: size.height))
                ctx.stroke(p, with: .color(.white.opacity((major ? 0.7 : 0.35) * fade)), lineWidth: major ? 1.5 : 1)
                if major {
                    ctx.draw(Text("\(m)").font(.system(size: 10, weight: m == value ? .bold : .medium))
                                .foregroundStyle(m == value ? Color.white : Color.white.opacity(0.5 * fade)),
                             at: CGPoint(x: x, y: 6))
                }
            }
            var tri = Path()
            tri.move(to: CGPoint(x: mid, y: size.height - 20))
            tri.addLine(to: CGPoint(x: mid - 4, y: size.height - 26))
            tri.addLine(to: CGPoint(x: mid + 4, y: size.height - 26))
            tri.closeSubpath()
            ctx.fill(tri, with: .color(color))
            var line = Path()
            line.move(to: CGPoint(x: mid, y: size.height - 20))
            line.addLine(to: CGPoint(x: mid, y: size.height))
            ctx.stroke(line, with: .color(color), lineWidth: 2)
        }
        .frame(height: 40)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 1)
            .onChanged { g in
                if dragStart == nil { dragStart = value }
                let v = (dragStart ?? value) - Int((g.translation.width / spacing).rounded())
                let clamped = min(max(v, range.lowerBound), range.upperBound)
                if clamped != value {
                    value = clamped
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
            }
            .onEnded { _ in dragStart = nil })
        .mask(LinearGradient(colors: [.clear, .black, .black, .clear], startPoint: .leading, endPoint: .trailing))
        .help("Drag to set minutes")
    }
}

// MARK: - Timers tab

struct TimersView: View {
    @Local private var mode = 0

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(["Focus", "Timer", "Stopwatch"].enumerated()), id: \.offset) { i, name in
                    Button { withAnimation(.spring(response: 0.3)) { mode = i } } label: {
                        HStack(spacing: 8) {
                            Image(systemName: ["brain.head.profile", "hourglass", "stopwatch"][i]).frame(width: 16)
                            Text(name)
                            Spacer()
                        }
                        .font(.system(size: 12.5, weight: .semibold))
                        .padding(.horizontal, 10).frame(height: 32)
                        .background(mode == i ? Color.white.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(mode == i ? .white : .white.opacity(0.55))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                }
                Spacer()
            }
            .frame(width: 140)
            VDivider()
            Group {
                switch mode {
                case 0: PomodoroPanel()
                case 1: CountdownPanel()
                default: StopwatchPanel()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct PomodoroPanel: View {
    @ObservedObject var p = PomodoroStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        HStack(spacing: 26) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.1), lineWidth: 8)
                Circle().trim(from: 0, to: p.progress)
                    .stroke(p.phase == .focus ? s.accent : .green, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1), value: p.progress)
                VStack(spacing: 0) {
                    Text(p.remainingText).font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(p.phase.title).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55))
                }
            }
            .frame(width: 124, height: 124)
            FocusTimerControls(compact: false)
        }
    }
}

/// Shared by the Home widget and the Timers tab.
struct FocusTimerControls: View {
    var compact: Bool
    @ObservedObject var p = PomodoroStore.shared
    @ObservedObject var s = AppSettings.shared

    var color: Color { p.phase == .focus ? s.accent : .green }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 10) {
            HStack(spacing: 6) {
                phaseChip("Focus", .focus)
                phaseChip("Break", .shortBreak)
                if !compact { phaseChip("Long", .longBreak) }
                if compact {
                    Spacer(minLength: 4)
                    Text(p.remainingText)
                        .font(.system(size: 28, weight: .bold, design: .rounded)).monospacedDigit()
                        .lineLimit(1).fixedSize()
                        .foregroundStyle(color)
                        .contentTransition(.numericText())
                        .animation(.default, value: p.remaining)
                }
            }
            if p.running || p.remaining != p.total {
                ProgressView(value: p.progress).tint(color).frame(height: 40)
            } else {
                RulerPicker(value: Binding(get: { p.minutes }, set: { p.setMinutes($0) }),
                            range: 1...90, color: color)
            }
            HStack(spacing: 8) {
                PillButton(title: p.running ? "Pause" : (p.remaining != p.total ? "Resume" : "Start"),
                           icon: p.running ? "pause.fill" : "play.fill", color: color) { p.toggle() }
                RoundButton(icon: "arrow.counterclockwise", size: 30) { p.reset() }
                RoundButton(icon: "forward.end.fill", size: 30) { p.skip() }
                if !compact {
                    Text("\(p.completedFocus) sessions today").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                        .padding(.leading, 6)
                }
            }
        }
    }

    func phaseChip(_ title: String, _ phase: PomodoroStore.Phase) -> some View {
        let on = p.phase == phase
        return Button { p.set(phase) } label: {
            Text(title).font(.system(size: 12, weight: .bold)).lineLimit(1).fixedSize()
                .padding(.horizontal, 11).frame(height: 26)
                .background(on ? color.opacity(0.22) : Color.white.opacity(0.07), in: Capsule())
                .foregroundStyle(on ? color : .white.opacity(0.6))
        }
        .buttonStyle(PressStyle())
    }
}

struct CountdownPanel: View {
    @ObservedObject var t = TimerStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(t.timerRunning ? t.timerText : TimerStore.format(Double(t.timerMinutes * 60), tenths: false))
                    .font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(s.accent)
                Spacer()
                HStack(spacing: 6) {
                    ForEach([1, 3, 5, 10, 15, 30, 60], id: \.self) { m in
                        Button("\(m)m") { t.startTimer(minutes: m) }
                            .buttonStyle(.plain).font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 9).frame(height: 24)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }
                }
            }
            if t.timerRunning {
                ProgressView(value: t.timerProgress).tint(s.accent)
            } else {
                RulerPicker(value: $t.timerMinutes, range: 1...180, color: s.accent)
            }
            HStack(spacing: 8) {
                if t.timerRunning {
                    PillButton(title: t.timerPaused ? "Resume" : "Pause", icon: t.timerPaused ? "play.fill" : "pause.fill",
                               color: s.accent) { t.pauseResumeTimer() }
                    PillButton(title: "Cancel", icon: "xmark", color: .red, filled: false) { t.cancelTimer() }
                } else {
                    PillButton(title: "Start Timer", icon: "play.fill", color: s.accent) { t.startTimer() }
                }
            }
        }
    }
}

struct StopwatchPanel: View {
    @ObservedObject var t = TimerStore.shared

    var body: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                    Text(TimerStore.format(t.stopwatchElapsed, tenths: true))
                        .font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(.cyan)
                }
                HStack(spacing: 8) {
                    PillButton(title: t.stopwatchRunning ? "Stop" : "Start", icon: t.stopwatchRunning ? "pause.fill" : "play.fill",
                               color: .cyan) { t.toggleStopwatch() }
                    PillButton(title: "Lap", icon: "flag.fill", color: .white, filled: false) { t.lap() }
                        .disabled(!t.stopwatchRunning)
                    PillButton(title: "Reset", icon: "arrow.counterclockwise", color: .white, filled: false) { t.resetStopwatch() }
                }
            }
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(Array(t.laps.enumerated()), id: \.offset) { i, lap in
                        HStack {
                            Text("Lap \(t.laps.count - i)").foregroundStyle(.white.opacity(0.5))
                            Spacer()
                            Text(TimerStore.format(lap, tenths: true)).monospacedDigit()
                        }
                        .font(.system(size: 12))
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}
