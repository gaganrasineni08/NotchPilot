import SwiftUI

/// The tabs hang under the island as a little dock of app icons that swell under the pointer.
struct TabDock: View {
    @ObservedObject var c = NotchController.shared
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var agents = AgentStore.shared
    @ObservedObject var tray = TrayStore.shared
    @ObservedObject var sound = SoundStore.shared
    @ObservedObject var tools = ToolsStore.shared
    @Local private var pointer: CGFloat? = nil
    @Local private var shown = false

    private let base: CGFloat = 27
    private let gap: CGFloat = 9
    private let pad: CGFloat = 11
    private let reach: CGFloat = 98
    private let biggest: CGFloat = 1.62

    struct Slot: Identifiable {
        var module: Module
        var center: CGFloat
        var scale: CGFloat
        var id: String { module.rawValue }
    }

    struct Layout {
        var slots: [Slot]
        var left: CGFloat
        var right: CGFloat
    }

    private var spot: CGFloat? {
        #if DEBUG
        return c.dockPointer ?? pointer
        #else
        return pointer
        #endif
    }

    /// Icons near the pointer grow and push their neighbours aside, while the spot under the pointer stays put.
    private func layout(_ mods: [Module]) -> Layout {
        let cell = base + gap
        let full = CGFloat(mods.count) * cell - gap
        guard let raw = spot, s.dockMagnify, !mods.isEmpty else {
            return Layout(slots: mods.enumerated().map { Slot(module: $1, center: CGFloat($0) * cell + base / 2, scale: 1) },
                          left: 0, right: full)
        }
        let x = min(max(raw, 0), full)
        let scales = mods.indices.map { i -> CGFloat in
            let d = abs(CGFloat(i) * cell + base / 2 - x)
            guard d < reach else { return 1 }
            let k = cos(d / reach * .pi / 2)
            return 1 + (biggest - 1) * k * k
        }
        var starts: [CGFloat] = []
        var run: CGFloat = 0
        for v in scales {
            starts.append(run)
            run += base * v + gap
        }
        let k = min(max(Int(x / cell), 0), mods.count - 1)
        let f = min(max((x - CGFloat(k) * cell) / cell, 0), 1)
        let shift = starts[k] + f * (base * scales[k] + gap) - x
        let slots = mods.indices.map { i in
            Slot(module: mods[i], center: starts[i] + base * scales[i] / 2 - shift, scale: scales[i])
        }
        return Layout(slots: slots, left: -shift, right: run - gap - shift)
    }

    private func nearest(_ l: Layout) -> Slot? {
        guard let x = spot else { return nil }
        return l.slots.min { abs($0.center - x) < abs($1.center - x) }
    }

    /// Pin and settings, plus reminders that the microphone is muted or the Mac is being kept awake.
    private var extras: Int { 2 + (sound.micMuted ? 1 : 0) + (tools.keepAwake ? 1 : 0) }
    private var extrasWidth: CGFloat { CGFloat(extras) * 25 + 13 }

    private var extraButtons: some View {
        HStack(spacing: 0) {
            Capsule().fill(Color.white.opacity(0.2)).frame(width: 1, height: 20).padding(.leading, 6).padding(.trailing, 6)
            Group {
                if sound.micMuted { IconButton(icon: "mic.slash.fill", help: "Microphone is muted. Click to unmute", size: 11.5, color: .red) { sound.toggleMic() } }
                if tools.keepAwake { IconButton(icon: "cup.and.saucer.fill", help: "Keep Awake is on. Click to turn it off", size: 11, color: s.accent) { tools.setKeepAwake(false) } }
                IconButton(icon: c.pinned ? "pin.fill" : "pin", help: c.pinned ? "Let it close by itself" : "Keep open", size: 11.5, color: c.pinned ? s.accent : .white.opacity(0.8)) { c.pinned.toggle() }
                IconButton(icon: "gearshape.fill", help: "Settings", size: 11.5, color: .white.opacity(0.8)) { SettingsWindow.shared.show() }
            }
            .frame(width: 25, height: base)
        }
        .frame(width: extrasWidth, alignment: .leading)
    }

    var body: some View {
        let mods = s.visibleModules
        let l = layout(mods)
        let full = CGFloat(mods.count) * (base + gap) - gap
        let height = base + pad * 2
        let hot = nearest(l)

        ZStack(alignment: .topLeading) {
            // Capsule: stretches with the icons.
            Capsule()
                .fill(.clear)
                .background { IslandMaterial(shape: Capsule()) }
                .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.34), .white.opacity(0.06)],
                                                               startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .frame(width: max(l.right - l.left + pad * 2 + extrasWidth, height), height: height)
                .background { OuterGlow(shape: Capsule(), color: .black.opacity(0.5), radius: 12, y: 5) }
                .offset(x: l.left)
                .scaleEffect(x: shown ? 1 : 0.3, y: shown ? 1 : 0.6, anchor: .top)
                .opacity(shown ? 1 : 0)
                .animation(.spring(response: 0.42, dampingFraction: 0.7), value: shown)

            // Light above the selected tab; slides from icon to icon.
            if let sel = l.slots.first(where: { $0.module == c.selected }) {
                Capsule().fill(.white).frame(width: 12, height: 3)
                    .shadow(color: sel.module.tint[0], radius: 5).shadow(color: sel.module.tint[0], radius: 3)
                    .offset(x: pad + sel.center - 6, y: 4)
                    .opacity(shown ? 1 : 0)
                    .animation(.spring(response: 0.4, dampingFraction: 0.72), value: c.selected)
            }

            ForEach(Array(l.slots.enumerated()), id: \.element.id) { i, slot in
                icon(slot, index: i, count: mods.count)
                    .offset(x: pad + slot.center - base / 2, y: pad)
            }

            extraButtons
                .offset(x: pad + l.right + 3, y: pad)
                .opacity(shown ? 1 : 0)
                .animation(.easeOut(duration: 0.3).delay(0.18), value: shown)

            if let hot, s.showTabLabels {
                Text(hot.module.title).font(.system(size: 11.5, weight: .semibold)).fixedSize()
                    .padding(.horizontal, 10).frame(height: 22)
                    .background(Color.black.opacity(0.86), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.16)))
                    .frame(width: 0)
                    .offset(x: pad + hot.center, y: pad + base * hot.scale + 7)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .frame(width: full + pad * 2 + extrasWidth, height: height, alignment: .topLeading)
        .contentShape(Rectangle())
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            // Past the last tab are the pin and settings buttons, which hold still.
            case .active(let p): pointer = p.x - pad <= full + 4 ? p.x - pad : nil
            case .ended: pointer = nil
            }
        }
        .animation(.interactiveSpring(response: 0.2, dampingFraction: 0.82), value: spot)
        .onAppear { shown = true; c.dockWidth = full + pad * 2 + extrasWidth }
        .onChange(of: full + extrasWidth) { _, w in c.dockWidth = w + pad * 2 }
        .foregroundStyle(.white)
    }

    private func icon(_ slot: Slot, index: Int, count: Int) -> some View {
        let m = slot.module
        let fromMiddle = abs(CGFloat(index) - CGFloat(count - 1) / 2)
        return Button { c.select(m) } label: {
            // Drawn at the largest size and scaled down, so it stays sharp when it grows.
            AppIconTile(m, size: base * biggest)
                .overlay(alignment: .topTrailing) { badge(m) }
                .scaleEffect(slot.scale / biggest, anchor: .top)
                .frame(width: base, height: base, alignment: .top)
                .saturation(c.selected == m || pointer != nil ? 1 : 0.85)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(m.title)
        .scaleEffect(shown ? 1 : 0.2, anchor: .top)
        .offset(y: shown ? 0 : -24)
        .opacity(shown ? 1 : 0)
        .animation(.spring(response: 0.44, dampingFraction: 0.6).delay(0.03 + Double(fromMiddle) * 0.022), value: shown)
    }

    @ViewBuilder private func badge(_ m: Module) -> some View {
        let n = m == .agents ? agents.pending.count : (m == .tray ? tray.items.count : 0)
        if n > 0 {
            Text("\(min(n, 99))").font(.system(size: 13, weight: .bold, design: .rounded))
                .padding(.horizontal, 5).frame(minWidth: 20, minHeight: 20)
                .background(m == .agents ? Color.red : Color(hex: "#3B82F6"), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.5), lineWidth: 1))
                .offset(x: 7, y: -7)
        }
    }
}
