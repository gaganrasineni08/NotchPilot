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
        Notifier.requestAuth()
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
