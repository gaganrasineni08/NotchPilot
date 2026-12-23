import SwiftUI
import AppKit
import UniformTypeIdentifiers

// The Tray tab is a glass shelf lit from below. Whatever you drop stands on it until you drag it off again.
// Next to it a radar sweeps for people nearby: that is AirDrop.

private let mint = Color(hex: "#5BF0D0")

struct TrayView: View {
    @ObservedObject var tray = TrayStore.shared
    @Local private var targeted = false
    @Local private var airTargeted = false

    var body: some View {
        HStack(spacing: 22) {
            VStack(spacing: 11) {
                shelf
                actions
            }
            .stagger(0)
            radar.stagger(1)
        }
    }

    // MARK: shelf

    private var shelf: some View {
        ZStack(alignment: .bottom) {
            plank
            if tray.items.isEmpty { empty } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .bottom, spacing: 12) {
                        ForEach(tray.items) { TrayTile(item: $0).transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .scale(scale: 0.4).combined(with: .opacity))) }
                    }
                    .padding(.horizontal, 18)
                    .animation(.spring(response: 0.45, dampingFraction: 0.62), value: tray.items)
                }
                .fadeEdges(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .overlay { MarchingBorder(radius: 20, active: targeted).opacity(targeted || tray.items.isEmpty ? 1 : 0).allowsHitTesting(false) }
        .contentShape(Rectangle())
        .onDrop(of: [.fileURL, .image], isTargeted: $targeted) { providers in
            loadDroppedFiles(providers) { tray.add($0) }
            return true
        }
    }

    private var plank: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return shape.fill(LinearGradient(colors: [.white.opacity(0.42), mint.opacity(0.2), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .top) { Capsule().fill(.white.opacity(0.95)).frame(height: 1.6).padding(.horizontal, 5).shadow(color: mint, radius: 5) }
            .overlay(shape.strokeBorder(.white.opacity(0.3), lineWidth: 0.8))
            .frame(height: 37)
            .shadow(color: mint.opacity(targeted ? 1 : 0.6), radius: targeted ? 26 : 16, y: 9)
            .animation(.easeOut(duration: 0.25), value: targeted)
    }

    private var empty: some View {
        HStack(alignment: .bottom, spacing: 26) {
            HStack(alignment: .bottom, spacing: -14) {
                ghost("photo.fill", [Color(hex: "#6FD6FF"), Color(hex: "#1E7BFF")], 62, -7)
                ghost("doc.fill", Module.tray.tint, 78, 0)
                ghost("film.fill", [Color(hex: "#FF9966"), Color(hex: "#FF4E50")], 62, 7)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(targeted ? "Let go!" : "Put something on the shelf").font(.system(size: 19, weight: .heavy))
                Text("Drop files here, switch apps, and drag them out wherever you need them.").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.7))
            }
            .padding(.bottom, 26)
        }
        .padding(.bottom, 37)
        .frame(maxWidth: .infinity)
    }

    private func ghost(_ icon: String, _ colors: [Color], _ size: CGFloat, _ angle: Double) -> some View {
        AppIconTile(icon: icon, colors: colors, size: size).rotationEffect(.degrees(angle), anchor: .bottom)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Chip(title: "Add files", icon: "plus", color: mint, height: 30) { tray.add(chooseFiles("Add to Tray")) }
            Group {
                Chip(title: "Copy", icon: "doc.on.doc.fill", height: 30) { copyAll() }
                Chip(title: "Share", icon: "square.and.arrow.up", height: 30) { shareAll() }
                Chip(title: "Clear the shelf", icon: "xmark", height: 30) { withAnimation { tray.clear() } }.help("The files themselves stay where they are")
            }
            .disabled(tray.items.isEmpty).opacity(tray.items.isEmpty ? 0.4 : 1)
            Spacer(minLength: 0)
            if !tray.items.isEmpty {
                Text("\(tray.items.count) \(tray.items.count == 1 ? "file" : "files")" + (NotchController.shared.narrow ? "" : "  ·  double-click to open")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            }
        }
    }

    // MARK: AirDrop

    private var radar: some View {
        let blue = Color(hex: "#5AC8FF")
        return Button { airDrop(tray.items.isEmpty ? chooseFiles("AirDrop") : tray.items.map(\.url)) } label: {
            ZStack {
                Circle().fill(RadialGradient(colors: [Color(hex: "#1E8BFF").opacity(0.42), Color(hex: "#0B4A8F").opacity(0.3)], center: .center, startRadius: 0, endRadius: 104))
                ForEach([1.0, 0.7, 0.4], id: \.self) { k in Circle().strokeBorder(blue.opacity(0.35), lineWidth: 1).scaleEffect(k) }
                Rectangle().fill(blue.opacity(0.22)).frame(width: 1)
                Rectangle().fill(blue.opacity(0.22)).frame(height: 1)
                SpinningConic(colors: [blue.opacity(0), blue.opacity(0), blue.opacity(0), blue.opacity(0), blue.opacity(0.12), blue.opacity(0.75), blue.opacity(0)], speed: airTargeted ? 300 : 80).clipShape(Circle())
                blip(-52, -38, 7, blue); blip(46, -56, 5, .white); blip(62, 30, 6, blue); blip(-40, 58, 5, .white)
                VStack(spacing: 4) {
                    Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 27, weight: .bold)).foregroundStyle(blue).shadow(color: blue, radius: 8)
                    Text(airTargeted ? "Let go!" : "AirDrop").font(.system(size: 16, weight: .heavy))
                    Text(tray.items.isEmpty ? "Drop a file, or click" : "Drop one, or click to send all").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center).frame(width: 104)
                }
                .padding(14).background(Circle().fill(Color(hex: "#06264F").opacity(0.5)).blur(radius: 12))
                Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.75), blue.opacity(0.25)], startPoint: .top, endPoint: .bottom), lineWidth: airTargeted ? 3.5 : 1.6)
            }
            .frame(width: 200, height: 200)
            .shadow(color: blue.opacity(airTargeted ? 0.9 : 0.4), radius: airTargeted ? 26 : 16)
            .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .scaleEffect(airTargeted ? 1.05 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: airTargeted)
        .onDrop(of: [.fileURL, .image], isTargeted: $airTargeted) { providers in
            loadDroppedFiles(providers) { airDrop($0) }
            return true
        }
    }

    private func blip(_ x: CGFloat, _ y: CGFloat, _ d: CGFloat, _ c: Color) -> some View {
        Circle().fill(c).frame(width: d, height: d).shadow(color: c, radius: 6).offset(x: x, y: y)
    }

    private func copyAll() {
        board.clearContents()
        board.writeObjects(tray.items.map { $0.url as NSURL })
        NotchController.shared.showFlash(Flash(icon: "doc.on.doc.fill", text: "Copied", color: .green), seconds: 1.5)
    }

    private func shareAll() {
        guard let view = NotchController.shared.panel.contentView else { return }
        let picker = NSSharingServicePicker(items: tray.items.map(\.url))
        NSApp.activate(ignoringOtherApps: true)
        picker.show(relativeTo: NSRect(x: view.bounds.midX, y: view.bounds.maxY - 120, width: 1, height: 1), of: view, preferredEdge: .minY)
    }
}

/// A file standing on the shelf, with its name on a label at the front edge.
struct TrayTile: View {
    var item: TrayItem
    @ObservedObject var tray = TrayStore.shared
    @Local private var hover = false

    var body: some View {
        VStack(spacing: 5) {
            FileThumb(url: item.url, side: 104)
                .overlay(alignment: .bottom) { Ellipse().fill(.black.opacity(0.45)).frame(width: 80, height: 7).blur(radius: 4).offset(y: 6) }
                .offset(y: hover ? -9 : 0)
            VStack(spacing: -1) {
                Text(item.url.lastPathComponent).font(.system(size: 11, weight: .bold)).lineLimit(1).truncationMode(.middle)
                Text(fileSize(item.url)).font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
            }
            .shadow(color: .black.opacity(0.55), radius: 2, y: 1)
            .frame(width: 118, height: 32)
        }
        .padding(.bottom, 2)
        .overlay(alignment: .topTrailing) {
            if hover {
                Button { withAnimation { tray.remove(item) } } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(.white, .black.opacity(0.75))
                }
                .buttonStyle(PressStyle())
                .help("Take it off the shelf. The file itself stays where it is")
            }
        }
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.55), value: hover)
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .onTapGesture(count: 2) { openOutside(item.url) }
        .contextMenu {
            Button("Open") { openOutside(item.url) }
            Button("Show in Finder") { showInFinder(item.url) }
            Button("AirDrop") { airDrop([item.url]) }
            Button("Convert…") {
                ConverterStore.shared.load(item.url)
                NotchController.shared.select(.converter)
            }
            Divider()
            Button("Remove from Tray") { tray.remove(item) }
        }
    }
}

/// A display case: deep teal wall, spotlights from the ceiling.
