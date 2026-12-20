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
}

enum LiveActivity: Equatable {
    case agent(Int)
    case flash(Flash)
    case pomodoro
    case meeting
    case music
}

/// Owns the notch panel, decides when it is open, and tracks the mouse.
@MainActor
final class NotchController: ObservableObject {
    static let shared = NotchController()

    @Published var isExpanded = false
    @Published var selected: Module = .music
    @Published var notchSize = CGSize(width: 190, height: 32)
    @Published var hasNotch = true
    @Published var flash: Flash?
    @Published var pinned = false
    @Published var hidden = false

    let wing: CGFloat = 74
    let flare: CGFloat = 8

    private(set) var panel: NotchPanel!
    private var timer: Timer?
    private var hoverStart: Date?
    private var leaveStart: Date?
    private var dragBaseline = NSPasteboard(name: .drag).changeCount
    private var autoOpened = false
    private var mouseEnteredSinceAuto = false
    private var flashTask: DispatchWorkItem?
    private var bag = Set<AnyCancellable>()
    private let settings = AppSettings.shared

    // MARK: setup

    func setup() {
        let p = NotchPanel(contentRect: .zero,
                           styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        p.isMovable = false
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.ignoresMouseEvents = true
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
        if s.safeAreaInsets.top > 0,
           let left = s.auxiliaryTopLeftArea, let right = s.auxiliaryTopRightArea {
            hasNotch = true
            notchSize = CGSize(width: s.frame.width - left.width - right.width,
                               height: s.safeAreaInsets.top)
        } else {
            hasNotch = false
            let menuBar = s.frame.maxY - s.visibleFrame.maxY
            notchSize = CGSize(width: 180, height: max(menuBar, 26))
        }
        let w = max(settings.expandedWidth, notchSize.width + 2 * wing) + 80
        let h = settings.expandedHeight + 40
        panel.setFrame(NSRect(x: s.frame.midX - w / 2, y: s.frame.maxY - h, width: w, height: h),
                       display: true)
    }

    private func updateFullScreenVisibility() {
        guard settings.hideInFullScreen else { hidden = false; return }
        // When a full-screen app is in front the menu bar is hidden: visibleFrame reaches the top.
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

    // MARK: activities

    func currentActivity() -> LiveActivity? {
        if !AgentStore.shared.pending.isEmpty { return .agent(AgentStore.shared.pending.count) }
        if let f = flash { return .flash(f) }
        guard settings.showLiveActivities else { return nil }
        if settings.isOn(.pomodoro), PomodoroStore.shared.running { return .pomodoro }
        if settings.isOn(.calendar), CalendarStore.shared.imminent != nil { return .meeting }
        if settings.isOn(.music), MusicStore.shared.isPlaying, MusicStore.shared.track != nil { return .music }
        return nil
    }

    func showFlash(_ f: Flash, seconds: Double = 3) {
        flashTask?.cancel()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { flash = f }
        haptic()
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { self?.flash = nil }
        }
        flashTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    // MARK: open / close

    func expand(_ module: Module? = nil, auto: Bool = false) {
        if let module { selected = module }
        if !settings.visibleModules.contains(selected), let first = settings.visibleModules.first {
            selected = first
        }
        if auto { autoOpened = true; mouseEnteredSinceAuto = false }
        guard !isExpanded else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { isExpanded = true }
        haptic()
    }

    func collapse() {
        guard isExpanded else { return }
        autoOpened = false
        withAnimation(.spring(response: 0.38, dampingFraction: 0.85)) { isExpanded = false }
        hoverStart = nil
        leaveStart = nil
    }

    /// Called when an auto-opened reason (e.g. agent request) is resolved.
    func autoReasonResolved() {
        if autoOpened && !mouseInside && !pinned { collapse() }
        autoOpened = false
    }

    private var mouseInside = false

    // MARK: mouse tracking

    private func tick() {
        guard let panel else { return }
        if hidden { panel.ignoresMouseEvents = true; return }
        let m = NSEvent.mouseLocation
        let rect = isExpanded
            ? topRect(width: settings.expandedWidth, height: settings.expandedHeight)
            : topRect(width: collapsedWidth, height: notchSize.height)
        let inside = rect.insetBy(dx: -4, dy: -4).contains(m)
        mouseInside = inside
        panel.ignoresMouseEvents = !inside

        // File drag detection (works for drags started in Finder or any other app).
        let buttonDown = NSEvent.pressedMouseButtons & 1 == 1
        let dragPB = NSPasteboard(name: .drag).changeCount
        if !buttonDown { dragBaseline = dragPB }
        let draggingFile = buttonDown && dragPB != dragBaseline

        if !isExpanded {
            if inside && draggingFile {
                let target: Module = settings.isOn(.tray) ? .tray : (settings.isOn(.converter) ? .converter : selected)
                expand(selected == .converter ? .converter : target)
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
                if leaveStart == nil { leaveStart = Date() }
                if Date().timeIntervalSince(leaveStart!) > 0.35 { collapse() }
            }
        }
    }
}
