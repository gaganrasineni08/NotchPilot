import AppKit
import SwiftUI
import Combine

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

struct Flash: Equatable {
    var icon: String
    var text: String
    var color: Color
    /// When set, the right wing shows a level bar instead of text (volume, brightness…).
    var level: Double? = nil
    var image: NSImage? = nil
}

enum LiveActivity: Equatable {
    case agent(Int)
    case flash(Flash)
    case timer
    case stopwatch
    case pomodoro
    case speaking
    case meeting
    case music
}

/// Owns the notch panel, decides when it is open, tracks the mouse and drives the animations.
@MainActor
final class NotchController: ObservableObject {
    static let shared = NotchController()

    @Published var isExpanded = false
    /// Second animation phase: content fades/blurs in after the shape has started growing.
    @Published var showContent = false
    @Published var hovering = false
    @Published var selected: Module = .home
    @Published var tabDirection: Edge = .trailing
    @Published var notchSize = CGSize(width: 190, height: 32)
    @Published var hasNotch = true
    @Published var flash: Flash?
    @Published var pinned = false
    @Published var hidden = false

    let wing: CGFloat = 78
    let flare: CGFloat = 9
    let pillSpace: CGFloat = 56

    private(set) var panel: NotchPanel!
    private var timer: Timer?
    private var hoverStart: Date?
    private var leaveStart: Date?
    private var dragBaseline = NSPasteboard(name: .drag).changeCount
    private var autoOpened = false
    private var mouseEnteredSinceAuto = false
    private var flashTask: DispatchWorkItem?
    private var phaseToken = 0
    private var bag = Set<AnyCancellable>()
    private let settings = AppSettings.shared
    private var mouseInside = false

    // MARK: setup

    func setup() {
        let p = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        p.isMovable = false
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.ignoresMouseEvents = true
        p.appearance = NSAppearance(named: .darkAqua)
        p.contentView = NSHostingView(rootView: NotchRootView())
        panel = p
        applyCollectionBehavior()
        position()
        p.orderFrontRegardless()

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.position() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateFullScreenVisibility() }
        }
        settings.$expandedWidth.merge(with: settings.$expandedHeight)
            .debounce(for: .milliseconds(50), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.position() }
            .store(in: &bag)
        settings.$showOnAllSpaces.sink { [weak self] _ in
            DispatchQueue.main.async { self?.applyCollectionBehavior() }
        }.store(in: &bag)

        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 40.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func applyCollectionBehavior() {
        var b: NSWindow.CollectionBehavior = [.stationary, .fullScreenAuxiliary, .ignoresCycle]
        if settings.showOnAllSpaces { b.insert(.canJoinAllSpaces) }
        panel?.collectionBehavior = b
    }

    var screen: NSScreen {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    func position() {
        guard let panel else { return }
        let s = screen
        if s.safeAreaInsets.top > 0, let left = s.auxiliaryTopLeftArea, let right = s.auxiliaryTopRightArea {
            hasNotch = true
            notchSize = CGSize(width: s.frame.width - left.width - right.width, height: s.safeAreaInsets.top)
        } else {
            hasNotch = false
            let menuBar = s.frame.maxY - s.visibleFrame.maxY
            notchSize = CGSize(width: 190, height: max(menuBar, 26))
        }
        let w = min(max(settings.expandedWidth, notchSize.width + 2 * wing) + 100, s.frame.width)
        let h = settings.expandedHeight + pillSpace + 40
        panel.setFrame(NSRect(x: s.frame.midX - w / 2, y: s.frame.maxY - h, width: w, height: h), display: true)
    }

    private func updateFullScreenVisibility() {
        guard settings.hideInFullScreen else { hidden = false; return }
        hidden = screen.visibleFrame.maxY >= screen.frame.maxY
    }

    // MARK: geometry

    var collapsedWidth: CGFloat {
        notchSize.width + 2 * flare + (currentActivity() != nil ? 2 * wing : 0)
    }

    private func topRect(width: CGFloat, height: CGFloat) -> CGRect {
        let s = screen.frame
        return CGRect(x: s.midX - width / 2, y: s.maxY - height, width: width, height: height)
    }

    // MARK: live activities

    func currentActivity() -> LiveActivity? {
        if !AgentStore.shared.pending.isEmpty { return .agent(AgentStore.shared.pending.count) }
        if let f = flash { return .flash(f) }
        guard settings.showLiveActivities else { return nil }
        if TimerStore.shared.timerRunning { return .timer }
        if settings.isOn(.pomodoro), PomodoroStore.shared.running { return .pomodoro }
        if TimerStore.shared.stopwatchRunning { return .stopwatch }
        if TextToolStore.shared.speaking { return .speaking }
        if settings.isOn(.calendar), CalendarStore.shared.imminent != nil { return .meeting }
        if settings.isOn(.music), MusicStore.shared.isPlaying, MusicStore.shared.track != nil { return .music }
        return nil
    }

    func showFlash(_ f: Flash, seconds: Double = 2.5, haptics: Bool = true) {
        flashTask?.cancel()
        withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) { flash = f }
        if haptics { haptic() }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { self?.flash = nil }
        }
        flashTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    // MARK: open / close (two-phase animation)

    func select(_ m: Module) {
        guard m != selected else { return }
        let order = settings.visibleModules
        let from = order.firstIndex(of: selected) ?? 0
        let to = order.firstIndex(of: m) ?? 0
        tabDirection = to > from ? .trailing : .leading
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) { selected = m }
        haptic()
    }

    func expand(_ module: Module? = nil, auto: Bool = false) {
        if let module, module != selected { select(module) }
        if !settings.visibleModules.contains(selected), let first = settings.visibleModules.first { selected = first }
        if auto { autoOpened = true; mouseEnteredSinceAuto = false }
        guard !isExpanded else { return }
        phaseToken += 1
        let token = phaseToken
        hovering = false
        withAnimation(settings.animStyle.open) { isExpanded = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) { [weak self] in
            guard let self, self.phaseToken == token else { return }
            withAnimation(.easeOut(duration: 0.32)) { self.showContent = true }
        }
        haptic()
    }

    func collapse() {
        guard isExpanded else { return }
        phaseToken += 1
        let token = phaseToken
        autoOpened = false
        hoverStart = nil
        leaveStart = nil
        withAnimation(.easeIn(duration: 0.12)) { showContent = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let self, self.phaseToken == token else { return }
            withAnimation(self.settings.animStyle.close) { self.isExpanded = false }
        }
    }

    func toggle() { isExpanded ? collapse() : expand() }

    /// Called when an auto-opened reason (e.g. agent request) is resolved.
    func autoReasonResolved() {
        if autoOpened && !mouseInside && !pinned { collapse() }
        autoOpened = false
    }

    // MARK: mouse tracking

    private func tick() {
        guard let panel else { return }
        if hidden { panel.ignoresMouseEvents = true; return }
        let m = NSEvent.mouseLocation
        let rect = isExpanded
            ? topRect(width: settings.expandedWidth, height: settings.expandedHeight + pillSpace)
            : topRect(width: collapsedWidth, height: notchSize.height)
        let inside = rect.insetBy(dx: -4, dy: -4).contains(m)
        mouseInside = inside
        panel.ignoresMouseEvents = !inside

        let buttonDown = NSEvent.pressedMouseButtons & 1 == 1
        let dragPB = NSPasteboard(name: .drag).changeCount
        if !buttonDown { dragBaseline = dragPB }
        let draggingFile = buttonDown && dragPB != dragBaseline

        if !isExpanded {
            if hovering != inside { withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { hovering = inside } }
            if inside && draggingFile {
                let target: Module = selected == .converter ? .converter : (settings.isOn(.tray) ? .tray : selected)
                expand(target)
                return
            }
            if inside && settings.openOnHover && !buttonDown {
                if hoverStart == nil { hoverStart = Date() }
                if Date().timeIntervalSince(hoverStart!) >= settings.hoverDelay { expand() }
            } else {
                hoverStart = nil
            }
        } else {
            if inside {
                leaveStart = nil
                if autoOpened { mouseEnteredSinceAuto = true }
                if !panel.isKeyWindow { panel.makeKey() }
            } else if !pinned && !draggingFile {
                if autoOpened && !mouseEnteredSinceAuto { return }
                if NSApp.modalWindow != nil || hasOpenMenu { return }
                if leaveStart == nil { leaveStart = Date() }
                if Date().timeIntervalSince(leaveStart!) > 0.4 { collapse() }
            }
        }
    }

    /// True while a SwiftUI menu/picker popped up from the island is open (it lives outside our rect).
    private var hasOpenMenu: Bool {
        NSApp.windows.contains { $0.isVisible && $0.level.rawValue >= NSWindow.Level.popUpMenu.rawValue && $0 !== panel }
    }
}
