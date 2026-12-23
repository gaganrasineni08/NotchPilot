import SwiftUI
import AppKit

// The Clipboard tab deals everything you copied like a deck of cards that runs off into the distance.
// Scroll or click to bring a card to the front; click the front one to copy it again.

struct ClipboardView: View {
    @ObservedObject var store = ClipboardStore.shared
    @Local private var query = ""
    @Local private var only: ClipKind? = nil

    private var filtered: [ClipEntry] {
        store.entries.filter { e in
            (only == nil || e.kind == only) && (query.isEmpty || e.text.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        HStack(spacing: 26) {
            side.frame(width: 226).stagger(0)
            if filtered.isEmpty { empty.stagger(1) } else { Deck(entries: filtered).stagger(1) }
        }
    }

    private var side: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Clipboard").font(.system(size: 22, weight: .heavy))
                Spacer()
                Text("\(store.entries.count)").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.5)).contentTransition(.numericText())
            }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
                TextField("Search what you copied", text: $query).textFieldStyle(.plain).font(.system(size: 12.5))
            }
            .fieldCapsule(33)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible())], spacing: 7) {
                ForEach([ClipKind.link, .image, .colour, .code], id: \.self) { filter($0) }
            }
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                Chip(title: store.paused ? "Paused" : "Pause", icon: store.paused ? "play.fill" : "pause.fill", on: store.paused, color: .orange, height: 29) { store.paused.toggle() }
                    .help("Stop remembering copies for a while")
                Chip(title: "Forget all", icon: "trash.fill", height: 29) { withAnimation { store.clear() } }.help("Pinned cards stay").disabled(store.entries.isEmpty).opacity(store.entries.isEmpty ? 0.45 : 1)
            }
        }
        .padding(.vertical, 3)
    }

    private func filter(_ k: ClipKind) -> some View {
        let on = only == k, shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return Button { withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { only = on ? nil : k } } label: {
            HStack(spacing: 7) {
                AppIconTile(icon: k.icon, colors: k.colors, size: 20)
                Text(k == .code ? "Code" : k.name + "s").font(.system(size: 11.5, weight: .bold))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7).frame(height: 32)
            .background(on ? k.colors[0].opacity(0.32) : .white.opacity(0.07), in: shape)
            .overlay(shape.strokeBorder(on ? k.colors[0].opacity(0.8) : .white.opacity(0.1), lineWidth: 1))
        }
        .buttonStyle(PressStyle())
    }

    private var empty: some View {
        FanEmpty(tiles: [("link", ClipKind.link.colors), ("text.alignleft", ClipKind.text.colors), ("photo.fill", ClipKind.image.colors)],
                 title: store.entries.isEmpty ? "Copy something" : "Nothing matches",
                 text: store.entries.isEmpty ? "Text, links, colours and pictures you copy are dealt here. Passwords from password managers are skipped."
                                             : "Try another word, or switch the filter off.")
    }
}

private struct Deck: View {
    var entries: [ClipEntry]
    @Local private var front: UUID? = nil
    nonisolated static let card = CGSize(width: 262, height: 178), step: CGFloat = 120

    /// Where the card `k` places behind the front one stands. They bunch up towards the horizon.
    nonisolated static func x(_ k: CGFloat) -> CGFloat { k <= 0 ? k * 300 : 196 * (1 - pow(0.76, k)) / 0.24 }

    var body: some View {
        GeometryReader { g in
            ScrollView(.horizontal, showsIndicators: false) {
              HStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { i, e in
                        ClipCard(entry: e, isFront: e.id == (front ?? entries.first?.id)) { withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) { front = e.id } }
                            .frame(width: Self.card.width, height: Self.card.height)
                            .frame(width: Self.step, alignment: .leading)
                            .visualEffect { v, p in
                                let at = p.frame(in: .scrollView(axis: .horizontal)).minX, k = at / Self.step, back = max(k, 0)
                                return v.scaleEffect(pow(0.925, back), anchor: .bottomLeading)
                                    .rotation3DEffect(.degrees(Double(min(back, 1)) * -26), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.45)
                                    .offset(x: Self.x(k) - at, y: -9 * min(back, 4))
                                    .brightness(-0.035 * Double(min(back, 5)))
                                    .opacity(Double(min(1, 1 + k * 1.3)))
                            }
                            .zIndex(Double(-i))
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                .scrollTargetLayout()
                .frame(height: g.size.height, alignment: .bottom)
                .animation(.spring(response: 0.45, dampingFraction: 0.8), value: entries)
                // Room for the last card to come to the front. Content margins would do it too, but AppKit ignores clicks inside them.
                Color.clear.frame(width: max(g.size.width - Self.step, 0))
              }
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $front, anchor: .leading)
            .scrollClipDisabled()
            .onChange(of: entries.map(\.id)) { old, new in follow(old, new) }
        }
        .padding(.bottom, 8)
    }

    /// Keeps the right card in front when the deck changes: a fresh copy, the card that was just pinned, or the neighbour of one that was thrown away.
    private func follow(_ old: [UUID], _ new: [UUID]) {
        let was = front ?? old.first, added = new.filter { !old.contains($0) }
        var next = new.first
        if added.count == 1 { next = added[0] }
        else if added.isEmpty, let was {
            if new.contains(was) { next = was } else if let i = old.firstIndex(of: was), !new.isEmpty { next = new[min(i, new.count - 1)] }
        }
        front = nil
        DispatchQueue.main.async { withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) { front = next } }
    }
}

/// One copied thing. The front card copies when clicked, the ones behind it come forward.
struct ClipCard: View {
    var entry: ClipEntry
    var isFront = true
    var bring: () -> Void = {}
    @ObservedObject var store = ClipboardStore.shared
    @Local private var hover = false
    @Local private var copied = false

    private var swatch: Color? { entry.kind == .colour ? Color(hex: Self.six(entry.text)) : nil }

    /// "#abc" is short for "#aabbcc".
    private static func six(_ s: String) -> String {
        let h = s.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        return h.count == 3 ? h.map { "\($0)\($0)" }.joined() : h
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            header
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 12)
        }
        .background { face }
        .overlay { if copied { stamp } }
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
        .shadow(color: .black.opacity(0.55), radius: 14, x: -5, y: 8)
        .contentShape(shape)
        .onTapGesture { isFront ? copy() : bring() }
        .offset(y: hover ? -5 : 0)
        .onHover { hover = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: hover)
        .help(isFront ? "Click to copy again" : "Click to bring it forward")
        .contextMenu { menu }
    }

    @ViewBuilder private var face: some View {
        if entry.kind == .image, let p = entry.preview {
            Color.clear.overlay { Image(nsImage: p).resizable().aspectRatio(contentMode: .fill) }.clipped()
        } else if let swatch {
            LinearGradient(colors: [swatch, swatch.opacity(0.85)], startPoint: .top, endPoint: .bottom).background(.black)
        } else {
            ZStack {
                Color(hex: "#1B2140")
                LinearGradient(colors: [entry.kind.colors[0].opacity(0.5), entry.kind.colors[1].opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: entry.kind.icon).font(.system(size: 130, weight: .black)).foregroundStyle(.white.opacity(0.05)).rotationEffect(.degrees(-14)).offset(x: 72, y: 34)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            AppIconTile(icon: entry.kind.icon, colors: entry.kind.colors, size: 23)
            VStack(alignment: .leading, spacing: -1) {
                Text(entry.kind.name).font(.system(size: 12.5, weight: .heavy))
                Text(entry.date, format: .relative(presentation: .named, unitsStyle: .abbreviated)).font(.system(size: 9.5, weight: .semibold)).opacity(0.65).lineLimit(1)
            }
            Spacer(minLength: 0)
            if isFront || entry.pinned { buttons }
        }
        .padding(.horizontal, 12).frame(height: 40)
        .background(.black.opacity(entry.kind == .image || entry.kind == .colour ? 0.35 : 0.18))
    }

    private var buttons: some View {
        HStack(spacing: 2) {
            if let l = entry.link { IconButton(icon: "arrow.up.right", help: "Open the link", size: 11) { openOutside(l) } }
            else if entry.kind == .text || entry.kind == .code {
                IconButton(icon: "text.bubble.fill", help: "Open in Text", size: 11) {
                    TextToolStore.shared.set(entry.text, note: "From clipboard")
                    NotchController.shared.select(.text)
                }
            }
            IconButton(icon: entry.pinned ? "pin.fill" : "pin", help: entry.pinned ? "Unpin" : "Keep it", size: 11) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { store.togglePin(entry) }
            }
            IconButton(icon: "xmark", help: "Forget this one", size: 10) { withAnimation(.spring(response: 0.4)) { store.remove(entry) } }
        }
    }

    private var stamp: some View {
        ZStack {
            Color.black.opacity(0.55)
            Label("Copied", systemImage: "checkmark.circle.fill").font(.system(size: 24, weight: .heavy)).foregroundStyle(Color(hex: "#6FF7A0"))
        }
        .transition(.scale(scale: 1.3).combined(with: .opacity))
    }

    private func copy() {
        store.copy(entry)
        haptic()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { copied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { withAnimation { copied = false } }
    }

    @ViewBuilder private var menu: some View {
        Button("Copy") { store.copy(entry) }
        Button(entry.pinned ? "Unpin" : "Pin") { withAnimation { store.togglePin(entry) } }
        if let l = entry.link { Button("Open Link") { openOutside(l) } }
        if entry.kind != .image {
            Button("Open in Text") { TextToolStore.shared.set(entry.text, note: "From clipboard"); NotchController.shared.select(.text) }
            Button("Read Aloud") { TextToolStore.shared.speak(entry.text) }
            Button("Make QR Code") { if QRStore.shared.make(entry.text) { NotchController.shared.select(.tools) } }
        }
        Divider()
        Button("Forget") { withAnimation { store.remove(entry) } }
    }

    @ViewBuilder private var content: some View {
        let t = entry.text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch entry.kind {
        case .image: Color.clear
        case .colour:
            Text(t.uppercased()).font(.system(size: 31, weight: .black, design: .monospaced)).shadow(color: .black.opacity(0.45), radius: 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .link:
            VStack(alignment: .leading, spacing: 5) {
                Text(entry.link?.host?.replacingOccurrences(of: "www.", with: "") ?? t).font(.system(size: 19, weight: .heavy)).lineLimit(2).minimumScaleFactor(0.8)
                Text(t).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.65)).lineLimit(3)
            }
        case .code:
            Text(t).font(.system(size: 11.5, weight: .semibold, design: .monospaced)).lineLimit(7).foregroundStyle(Color(hex: "#C8FFE3"))
        default:
            Text(t).font(.system(size: t.count < 40 ? 20 : 14.5, weight: .bold)).lineLimit(6).foregroundStyle(.white.opacity(0.95))
        }
    }
}

/// A dark stage: blue light from behind, a glossy floor in front.
