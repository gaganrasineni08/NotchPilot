import AppKit
import SwiftUI
import Combine

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Arrow and number keys switch tabs, Escape closes. Text fields get their keys first.
    override func keyDown(with event: NSEvent) {
        if !NotchController.shared.handleKey(event) { super.keyDown(with: event) }
    }

    override func cancelOperation(_ sender: Any?) { NotchController.shared.collapse() }
}

/// Buttons react to the very first click, because the island never takes keyboard focus on hover.
final class NotchHostingView: NSHostingView<NotchRootView> {
    #if DEBUG
    /// Redraws so far, for finding what keeps the island busy.
    static var layouts = 0
    override func layout() { Self.layouts += 1; super.layout() }
    #endif
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct Flash: Equatable {
    var icon: String
    var text: String
    var color: Color
    /// When set, the right wing shows a level bar instead of text (volume, brightness…).
    var level: Double? = nil
    var image: NSImage? = nil
    /// Wide flashes use longer wings: icon and text on the left, `detail` and a small ring on the right.
    var wide = false
    var detail: String? = nil
    var ring: Double? = nil
}

enum LiveActivity: Equatable {
    case agent(Int)
    case flash(Flash)
    case dropHint
    case timer
    case stopwatch
    case pomodoro
    case converting
    case speaking
    case meeting
    case micMuted
    case music
}

/// Owns the notch panel, decides when it is open, tracks the mouse and drives the animations.
@MainActor
final class NotchController: ObservableObject {
    static let shared = NotchController()

    /// Where the island is heading. Logic and hit-testing use this; the views animate on the values below.
    @Published var isExpanded = false
    @Published var contentMounted = false
    /// The island opens like a drop of liquid: it pours out of the notch first, then spreads.
    @Published var openW = false
    @Published var openH = false
    @Published var showContent = false
    /// A band of light that runs around the edge just after opening.
    @Published var sweep = false
    /// Keeps the band of light turning while it fades in and out.
    @Published private(set) var sweeping = false
    /// The opening motion has come to rest.
    @Published private(set) var settled = false
    #if DEBUG
    /// A made-up pointer over the dock, for films and checks.
    @Published var dockPointer: CGFloat?
    #endif
    @Published var hovering = false
    @Published var selected: Module = .home
    @Published var tabDirection: Edge = .trailing
    @Published var notchSize = CGSize(width: 190, height: 32)
    /// Height of the menu bar. The open island only crosses it as wide as the notch, so menus stay visible and clickable.
    @Published var neckHeight: CGFloat = 32
    @Published var hasNotch = true
    @Published var flash: Flash?
    @Published var pinned = false
    @Published var hidden = false

    // Drag and drop
    /// A file is being dragged somewhere on screen: the closed notch lights up to show it can take it.
    @Published var dragHint = false
    @Published var dropMode = false
    @Published var dropKind: DropKind = .files
    @Published var dropPhase: DropPhase = .waiting
    @Published var dropCard: String?

    let wing: CGFloat = 78
    let flare: CGFloat = 9
    let pillSpace: CGFloat = 62
    /// The dock tells how wide it is, so clicks beside it reach the app below.
    var dockWidth: CGFloat = 600

    private(set) var panel: NotchPanel!
    private var timer: Timer?
    private var fastTicks = false
    private var hoverStart: Date?
    private var leaveStart: Date?
    private var autoOpened = false
    private var mouseEnteredSinceAuto = false
    private var autoDeadline: Date?
    private var openedByKeyboard = false
    private var flashTask: DispatchWorkItem?
    private var phaseToken = 0
    private var bag = Set<AnyCancellable>()
    private let settings = AppSettings.shared
    private(set) var mouseInside = false
    /// The closed notch the pointer was on when the island opened. It counts as "still on the island" until the pointer
    /// moves off, because the open island no longer covers that part of the menu bar.
    private var openedOver: CGRect?

    private let dragPasteboard = NSPasteboard(name: .drag)
    private lazy var dragBaseline = dragPasteboard.changeCount
    private var checkedDrag = -1
    private var ignoredDrag = -1
    private var buttonWasDown = false
    private var pressBeganInside = false
    private var dropEnding = false
    private var dropPreview = false
    private var dropRun = 0
    private var openBeforeDrop = false
    private var awayStart: Date?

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
        let host = NotchHostingView(rootView: NotchRootView())
        host.sizingOptions = []
        p.contentView = host
        panel = p
        applyCollectionBehavior()
        position()
        p.orderFrontRegardless()

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.position() }
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: p, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                // Opened with the shortcut, then the user clicked into another app: get out of the way.
                guard let self, self.openedByKeyboard, !self.mouseInside, !self.pinned else { return }
                self.collapse()
            }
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

        startTicking(fast: false)
    }

    /// Looks at the pointer 40 times a second near the notch and only 12 times a second elsewhere, to save power.
    private func startTicking(fast: Bool) {
        fastTicks = fast
        timer?.invalidate()
        let t = Timer(timeInterval: fast ? 1.0 / 40.0 : 1.0 / 12.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = fast ? 0.004 : 0.02
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func applyCollectionBehavior() {
        var b: NSWindow.CollectionBehavior = [.stationary, .fullScreenAuxiliary, .ignoresCycle]
        if settings.showOnAllSpaces { b.insert(.canJoinAllSpaces) }
        panel?.collectionBehavior = b
    }

    var screen: NSScreen {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    /// The frame of that screen, kept because the pointer is compared with it many times a second.
    private var screenFrame = NSScreen.main?.frame ?? .zero

    func position() {
        guard let panel else { return }
        let s = screen
        screenFrame = s.frame
        if s.safeAreaInsets.top > 0, let left = s.auxiliaryTopLeftArea, let right = s.auxiliaryTopRightArea {
            hasNotch = true
            notchSize = CGSize(width: s.frame.width - left.width - right.width, height: s.safeAreaInsets.top)
        } else {
            hasNotch = false
            notchSize = CGSize(width: 190, height: max(s.frame.maxY - s.visibleFrame.maxY, 26))
        }
        neckHeight = max(notchSize.height, s.frame.maxY - s.visibleFrame.maxY)
        let w = min(max(islandWidth, notchSize.width + 2 * 150) + 100, s.frame.width)
        let h = neckHeight + settings.expandedHeight + pillSpace + 48
        panel.setFrame(NSRect(x: s.frame.midX - w / 2, y: s.frame.maxY - h, width: w, height: h), display: true)
    }

    private func updateFullScreenVisibility() {
        guard settings.hideInFullScreen else { hidden = false; return }
        hidden = screen.visibleFrame.maxY >= screen.frame.maxY
    }

    // MARK: geometry

    /// The open island's width, kept inside small displays.
    var islandWidth: CGFloat { min(settings.expandedWidth, screenFrame.width - 24) }

    var wingWidth: CGFloat {
        switch currentActivity() {
        case nil: return 0
        case .flash(let f) where f.wide: return 150
        case .dropHint: return 104
        default: return wing
        }
    }

    var collapsedWidth: CGFloat { notchSize.width + 2 * flare + 2 * wingWidth }

    private func topRect(width: CGFloat, height: CGFloat) -> CGRect {
        let s = screenFrame
        return CGRect(x: s.midX - width / 2, y: s.maxY - height, width: width, height: height)
    }

    /// The part that hangs below the menu bar.
    var bodySize: CGSize { CGSize(width: islandWidth, height: settings.expandedHeight) }
    /// Tabs leave out what is only nice to have when the island is this small.
    var narrow: Bool { islandWidth < 900 }

    private var bodyRect: CGRect {
        let s = screenFrame, b = bodySize
        return CGRect(x: s.midX - b.width / 2, y: s.maxY - neckHeight - b.height, width: b.width, height: b.height)
    }

    /// Is this point on something we draw? Everything else, like the menu bar beside the notch, belongs to other apps.
    private func covers(_ m: CGPoint) -> Bool {
        guard isExpanded else { return topRect(width: collapsedWidth, height: notchSize.height).insetBy(dx: -4, dy: -4).contains(m) }
        let b = bodyRect
        if CGRect(x: b.minX - 4, y: b.minY - 4, width: b.width + 8, height: b.height + 4).contains(m) { return true }
        if topRect(width: notchSize.width, height: neckHeight + 1).contains(m) { return true }
        return CGRect(x: b.midX - dockWidth / 2 - 14, y: b.minY - pillSpace, width: dockWidth + 28, height: pillSpace).contains(m)
    }

    // MARK: live activities

    func currentActivity() -> LiveActivity? {
        if !AgentStore.shared.pending.isEmpty { return .agent(AgentStore.shared.pending.count) }
        if dragHint { return .dropHint }
        if let f = flash { return .flash(f) }
        guard settings.showLiveActivities else { return nil }
        if TimerStore.shared.timerRunning { return .timer }
        if settings.isOn(.pomodoro), PomodoroStore.shared.running { return .pomodoro }
        if TimerStore.shared.stopwatchRunning { return .stopwatch }
        if ConverterStore.shared.busy { return .converting }
        if TextToolStore.shared.speaking { return .speaking }
        if settings.isOn(.calendar), CalendarStore.shared.imminent != nil { return .meeting }
        if SoundStore.shared.micMuted { return .micMuted }
        if settings.isOn(.music), MusicStore.shared.isPlaying, MusicStore.shared.track != nil { return .music }
        return nil
    }

    func showFlash(_ f: Flash, seconds: Double = 2.5, haptics: Bool = true) {
        withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) { flash = f }
        if haptics { haptic() }
        endFlash(after: seconds)
    }

    /// Fills in details that arrive a moment later (like a headset's battery level).
    func updateFlash(seconds: Double = 3, _ change: (inout Flash) -> Void) {
        guard var f = flash else { return }
        change(&f)
        withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) { flash = f }
        endFlash(after: seconds)
    }

    private func endFlash(after seconds: Double) {
        flashTask?.cancel()
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { self?.flash = nil }
        }
        flashTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    // MARK: open / close

    /// Runs `work` later, unless the island has been opened or closed again in the meantime.
    private func step(_ delay: Double, _ token: Int, _ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.phaseToken == token else { return }
                work()
            }
        }
    }

    func select(_ m: Module, haptics: Bool = true) {
        guard m != selected else { return }
        let order = settings.visibleModules
        let from = order.firstIndex(of: selected) ?? 0
        let to = order.firstIndex(of: m) ?? 0
        tabDirection = to > from ? .trailing : .leading
        withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) { selected = m }
        if haptics { haptic() }
    }

    func expand(_ module: Module? = nil, auto: Bool = false) {
        if let module, module != selected { select(module, haptics: false) }
        if !settings.visibleModules.contains(selected), let first = settings.visibleModules.first { selected = first }
        if auto { autoOpened = true; mouseEnteredSinceAuto = false; autoDeadline = nil }
        guard !isExpanded else { return }
        phaseToken += 1
        let token = phaseToken
        let style = settings.animStyle
        isExpanded = true
        contentMounted = true
        settled = false
        sweeping = settings.lightSweep
        leaveStart = nil
        let closed = topRect(width: collapsedWidth, height: notchSize.height).insetBy(dx: -4, dy: -4)
        openedOver = closed.contains(pointer.at) ? closed : nil
        withAnimation(style.openHeight) { hovering = false; openH = true }
        step(0.07, token) { withAnimation(style.openWidth) { self.openW = true } }
        step(0.15, token) { withAnimation(.easeOut(duration: 0.34)) { self.showContent = true } }
        if settings.lightSweep {
            step(0.08, token) { withAnimation(.easeOut(duration: 0.25)) { self.sweep = true } }
            step(1.05, token) { withAnimation(.easeOut(duration: 0.7)) { self.sweep = false } }
            step(1.8, token) { self.sweeping = false }
        }
        step(0.8, token) { withAnimation(.easeOut(duration: 0.35)) { self.settled = true } }
        haptic()
    }

    func collapse() {
        guard isExpanded else { return }
        phaseToken += 1
        let token = phaseToken
        let style = settings.animStyle
        isExpanded = false
        autoOpened = false
        autoDeadline = nil
        openedByKeyboard = false
        hoverStart = nil
        leaveStart = nil
        withAnimation(.easeIn(duration: 0.12)) { showContent = false; sweep = false; settled = false }
        step(0.06, token) { withAnimation(style.closeWidth) { self.openW = false } }
        step(0.16, token) { withAnimation(style.closeHeight) { self.openH = false } }
        step(0.6, token) {
            self.sweeping = false
            self.contentMounted = false
            self.dropMode = false
            self.returnFocus()
        }
    }

    /// After typing in the island, hand the keyboard back to the app the user was in.
    private func returnFocus() {
        guard let panel, panel.isKeyWindow else { return }
        panel.orderOut(nil)
        panel.orderFrontRegardless()
    }

    func toggle() { isExpanded ? collapse() : expand() }

    /// Called when an auto-opened reason (e.g. agent request) is resolved.
    func autoReasonResolved() {
        if autoOpened && !mouseInside && !pinned { collapse() }
        autoOpened = false
    }

    // MARK: keyboard

    func toggleFromKeyboard() {
        if isExpanded { collapse(); return }
        expand(auto: true)
        openedByKeyboard = true
        panel?.makeKey()
    }

    func handleKey(_ e: NSEvent) -> Bool {
        guard isExpanded, e.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        let tabs = settings.visibleModules
        guard let i = tabs.firstIndex(of: selected) else { return false }
        switch e.keyCode {
        case 53: collapse()
        case 123: select(tabs[(i - 1 + tabs.count) % tabs.count])
        case 124: select(tabs[(i + 1) % tabs.count])
        default:
            guard let n = Int(e.charactersIgnoringModifiers ?? ""), n >= 1, n <= tabs.count else { return false }
            select(tabs[n - 1])
        }
        return true
    }

    // MARK: drag and drop

    /// Where the pointer is and what it is doing. Debug builds can play back a made-up one to check the drag logic.
    private var pointer: (at: CGPoint, down: Bool, drag: Int) {
        #if DEBUG
        if let f = fakePointer { return (f.at, f.down, f.drag) }
        #endif
        return (NSEvent.mouseLocation, NSEvent.pressedMouseButtons & 1 == 1, dragPasteboard.changeCount)
    }

    private var draggedTypes: [NSPasteboard.PasteboardType] {
        #if DEBUG
        if let f = fakePointer { return f.types }
        #endif
        return dragPasteboard.types ?? []
    }

    #if DEBUG
    struct FakePointer { var at: CGPoint; var down = false; var drag: Int; var types: [NSPasteboard.PasteboardType] = [.fileURL] }
    var fakePointer: FakePointer?
    var dragCount: Int { dragPasteboard.changeCount }
    #endif

    /// Follows drags that start in other apps. Returns true while the drop shelf is in charge.
    private func trackDrag(_ m: CGPoint, buttonDown: Bool, dragging: Bool, dragCount: Int) -> Bool {
        if dragging && !pressBeganInside && dragCount != ignoredDrag && !dropEnding {
            if checkedDrag != dragCount {
                // Only the *types* are read here, never what is being dragged.
                let types = draggedTypes
                if !types.isEmpty {
                    checkedDrag = dragCount
                    if let kind = DropKind.detect(types) { dropKind = kind } else { ignoredDrag = dragCount }
                }
            }
            if checkedDrag == dragCount && ignoredDrag != dragCount {
                if dropKind == .files && !dragHint && !isExpanded && settings.dragHint {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.66)) { dragHint = true }
                }
                if !dropMode {
                    // Files open the shelf from well before the notch. Dragged text has to come right up to it,
                    // so rearranging browser tabs or moving a paragraph never triggers it.
                    let zone: CGRect
                    if isExpanded { zone = bodyRect.insetBy(dx: -30, dy: -34) }
                    else if dropKind == .files { zone = topRect(width: max(collapsedWidth + 220, 560), height: notchSize.height + 80) }
                    else { zone = topRect(width: collapsedWidth + 60, height: notchSize.height + 14) }
                    if zone.contains(m) { beginDrop() }
                }
            }
        } else if dragHint && !dragging {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { dragHint = false }
        }

        guard dropMode else { return false }
        if panel.ignoresMouseEvents { panel.ignoresMouseEvents = false }
        if dropPreview { return true }
        if !buttonDown {
            if !dropEnding { dragReleased() }
        } else if dropPhase == .waiting {
            // The shelf never closes under your hand. Carry the file well away for a moment and it folds back
            // into the glowing notch; come near again and it reopens.
            if bodyRect.insetBy(dx: -70, dy: -110).contains(m) {
                awayStart = nil
            } else {
                if awayStart == nil { awayStart = Date() }
                if Date().timeIntervalSince(awayStart!) > 1.8 { cancelDrop() }
            }
        }
        return true
    }

    private func beginDrop() {
        dropPhase = .waiting
        dropCard = nil
        dropEnding = false
        awayStart = nil
        openBeforeDrop = isExpanded
        withAnimation(.spring(response: 0.42, dampingFraction: 0.8)) { dropMode = true; dragHint = false }
        if isExpanded { haptic() } else { expand() }
    }

    private func cancelDrop() {
        awayStart = nil
        if openBeforeDrop {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { dropMode = false }
        } else {
            collapse()
            // `collapse` keeps the shelf drawn while it shrinks; stop treating it as active right away.
            dropMode = false
        }
    }

    /// The mouse button went up. The drop itself arrives a few milliseconds later, if it landed on us.
    private func dragReleased() {
        dropEnding = true
        let run = dropRun
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.dropRun == run, self.dropPhase == .waiting else { return }
                self.endDrop(showing: nil)
            }
        }
    }

    /// A card accepted the drop and is working on it.
    func dropStarted(_ card: String, _ text: String) {
        dropRun += 1
        let run = dropRun
        dropCard = card
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { dropPhase = .working(text) }
        haptic()
        // A slow job must not hold the island open; its result arrives as an alert in the notch instead.
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.dropRun == run, case .working = self.dropPhase else { return }
                self.endDrop(showing: nil)
            }
        }
    }

    func dropDone(_ text: String, open tab: Module? = nil, failed: Bool = false) {
        guard dropMode, dropPhase != .waiting else {
            showFlash(Flash(icon: failed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill", text: text,
                            color: failed ? .orange : .green, wide: true), seconds: 3)
            return
        }
        withAnimation(.spring(response: 0.36, dampingFraction: 0.62)) { dropPhase = failed ? .failed(text) : .done(text) }
        haptic()
        let run = dropRun
        DispatchQueue.main.asyncAfter(deadline: .now() + (failed ? 2.4 : 1.0)) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.dropRun == run else { return }
                self.endDrop(showing: tab)
            }
        }
    }

    private func endDrop(showing tab: Module?) {
        dropEnding = false
        dropPreview = false
        awayStart = nil
        guard dropMode else { return }
        if let tab, settings.isOn(tab) {
            if selected != tab { selected = tab }
            autoOpened = true
            mouseEnteredSinceAuto = mouseInside
            autoDeadline = Date().addingTimeInterval(7)
            withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) { dropMode = false }
        } else if mouseInside || pinned || openBeforeDrop {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) { dropMode = false }
        } else {
            collapse()
        }
        dropPhase = .waiting
        dropCard = nil
    }

    #if DEBUG
    /// Shows the drop shelf without a real drag, for checking its layout.
    func previewDrop(_ kind: DropKind) {
        dropKind = kind
        dropPreview = true
        beginDrop()
        dropPreview = true
    }

    func endPreview() { endDrop(showing: nil) }
    #endif

    // MARK: mouse tracking

    private func tick() {
        guard let panel else { return }
        if hidden {
            if !panel.ignoresMouseEvents { panel.ignoresMouseEvents = true }
            return
        }
        let (m, buttonDown, dragCount) = pointer
        let hits = covers(m)
        if let r = openedOver, !isExpanded || !r.contains(m) { openedOver = nil }
        let inside = hits || openedOver != nil
        mouseInside = inside

        if buttonDown && !buttonWasDown { pressBeganInside = inside }
        if !buttonDown { dragBaseline = dragCount }
        buttonWasDown = buttonDown
        let dragging = buttonDown && dragCount != dragBaseline

        let wantFast = isExpanded || buttonDown || dropMode || topRect(width: 760, height: 240).contains(m)
        if wantFast != fastTicks { startTicking(fast: wantFast) }

        if trackDrag(m, buttonDown: buttonDown, dragging: dragging, dragCount: dragCount) { return }
        if panel.ignoresMouseEvents == hits { panel.ignoresMouseEvents = !hits }

        if !isExpanded {
            let hover = inside && !buttonDown
            if hovering != hover { withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { hovering = hover } }
            if hover && settings.openOnHover {
                if hoverStart == nil { hoverStart = Date() }
                if Date().timeIntervalSince(hoverStart!) >= settings.hoverDelay { expand() }
            } else {
                hoverStart = nil
            }
        } else if inside {
            leaveStart = nil
            if autoOpened { mouseEnteredSinceAuto = true }
        } else if !pinned && !dragging {
            if autoOpened && !mouseEnteredSinceAuto {
                guard let autoDeadline, Date() > autoDeadline else { return }
            }
            if NSApp.modalWindow != nil || hasOpenMenu { return }
            if leaveStart == nil { leaveStart = Date() }
            // Give people time to go and fetch a file when a file tab is open.
            let delay = [.tray, .converter].contains(selected) ? max(settings.closeDelay, 2) : settings.closeDelay
            if Date().timeIntervalSince(leaveStart!) > delay { collapse() }
        }
    }

    /// True while a SwiftUI menu/picker popped up from the island is open (it lives outside our rect).
    private var hasOpenMenu: Bool {
        NSApp.windows.contains { $0.isVisible && $0.level.rawValue >= NSWindow.Level.popUpMenu.rawValue && $0 !== panel }
    }
}
