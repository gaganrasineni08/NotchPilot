import SwiftUI
import AppKit
import UniformTypeIdentifiers

func loadFileURLs(_ providers: [NSItemProvider], _ done: @escaping ([URL]) -> Void) {
    let group = DispatchGroup()
    var urls: [URL] = []
    let lock = NSLock()
    for p in providers where p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
        group.enter()
        p.loadItem(forTypeIdentifier: UTType.fileURL.identifier) { item, _ in
            defer { group.leave() }
            var url: URL?
            if let d = item as? Data { url = URL(dataRepresentation: d, relativeTo: nil) }
            else if let u = item as? URL { url = u }
            if let url { lock.lock(); urls.append(url); lock.unlock() }
        }
    }
    group.notify(queue: .main) { done(urls) }
}

func airDrop(_ urls: [URL]) {
    guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop) else { return }
    NSApp.activate(ignoringOtherApps: true)
    service.perform(withItems: urls)
}

// MARK: - Tray

struct TrayItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var path: String
    var url: URL { URL(fileURLWithPath: path) }
}

final class TrayStore: ObservableObject {
    static let shared = TrayStore()
    @Published var items: [TrayItem] = (Storage.load([TrayItem].self, "tray.json") ?? [])
        .filter { FileManager.default.fileExists(atPath: $0.path) } {
        didSet { Storage.save(items, "tray.json") }
    }

    func add(_ urls: [URL]) {
        for u in urls where !items.contains(where: { $0.path == u.path }) {
            items.insert(TrayItem(path: u.path), at: 0)
        }
        haptic()
    }

    func remove(_ i: TrayItem) { items.removeAll { $0.id == i.id } }
    func clear() { items.removeAll() }
}

struct TrayView: View {
    @ObservedObject var tray = TrayStore.shared
    @ObservedObject var s = AppSettings.shared
    @Local private var targeted = false
    @Local private var airTargeted = false

    var body: some View {
        HStack(spacing: 10) {
            // Tray
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(targeted ? s.accent : .white.opacity(0.15),
                                  style: StrokeStyle(lineWidth: 1.5, dash: tray.items.isEmpty ? [6] : []))
                    .background(Color.white.opacity(targeted ? 0.12 : 0.05),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                if tray.items.isEmpty {
                    EmptyHint(icon: "tray.and.arrow.down", text: "Drop files here to keep them handy.\nDrag them out anywhere later.")
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(tray.items) { TrayTile(item: $0) }
                        }
                        .padding(10)
                    }
                }
            }
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                loadFileURLs(providers) { tray.add($0) }
                return true
            }

            VStack(spacing: 8) {
                // AirDrop drop target
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(airTargeted ? Color.blue.opacity(0.35) : Color.white.opacity(0.07))
                    VStack(spacing: 4) {
                        Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 20))
                            .foregroundStyle(.blue)
                        Text("AirDrop").font(.system(size: 11, weight: .semibold))
                    }
                }
                .onDrop(of: [.fileURL], isTargeted: $airTargeted) { providers in
                    loadFileURLs(providers) { airDrop($0) }
                    return true
                }
                .onTapGesture { airDrop(tray.items.map(\.url)) }
                .help("Drop files to AirDrop them, or click to AirDrop the whole tray")

                HStack(spacing: 6) {
                    IconButton(icon: "square.and.arrow.up", help: "Share tray") {
                        shareAll()
                    }
                    IconButton(icon: "trash", help: "Clear tray") { tray.clear() }
                }
            }
            .frame(width: 96)
        }
    }

    private func shareAll() {
        guard let view = NotchController.shared.panel.contentView else { return }
        let picker = NSSharingServicePicker(items: tray.items.map(\.url))
        NSApp.activate(ignoringOtherApps: true)
        picker.show(relativeTo: NSRect(x: view.bounds.midX, y: view.bounds.maxY - 120, width: 1, height: 1),
                    of: view, preferredEdge: .minY)
    }
}

struct TrayTile: View {
    var item: TrayItem
    @ObservedObject var tray = TrayStore.shared
    @Local private var hover = false

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.path))
                .resizable().frame(width: 52, height: 52)
            Text(item.url.lastPathComponent).font(.system(size: 10)).lineLimit(2)
                .multilineTextAlignment(.center).frame(width: 78)
        }
        .padding(6)
        .background(Color.white.opacity(hover ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 10))
        .overlay(alignment: .topTrailing) {
            if hover {
                Button { tray.remove(item) } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.white, .black.opacity(0.6))
                }.buttonStyle(.plain)
            }
        }
        .onHover { hover = $0 }
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(item.url) }
        .contextMenu {
            Button("Open") { NSWorkspace.shared.open(item.url) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
            Button("AirDrop") { airDrop([item.url]) }
            Button("Convert…") {
                ConverterStore.shared.load(item.url)
                NotchController.shared.selected = .converter
            }
            Divider()
            Button("Remove from Tray") { tray.remove(item) }
        }
    }
}

// MARK: - Clipboard history

struct ClipEntry: Identifiable, Equatable, Codable {
    var id = UUID()
    var text: String
    var date = Date()
    var pinned = false
}

final class ClipboardStore: ObservableObject {
    static let shared = ClipboardStore()
    @Published var entries: [ClipEntry] = []
    @Published var paused = false
    private var lastChange = NSPasteboard.general.changeCount
    private var timer: Timer?
    private var ignoreNext = false

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in self?.poll() }
    }

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChange else { return }
        lastChange = pb.changeCount
        if ignoreNext { ignoreNext = false; return }
        guard !paused, AppSettings.shared.isOn(.clipboard) else { return }
        // Respect password managers: skip concealed / transient clipboard contents.
        let types = pb.types?.map(\.rawValue) ?? []
        if types.contains("org.nspasteboard.ConcealedType") || types.contains("org.nspasteboard.TransientType") { return }
        guard let s = pb.string(forType: .string), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        entries.removeAll { $0.text == s && !$0.pinned }
        entries.insert(ClipEntry(text: s), at: entries.firstIndex { !$0.pinned } ?? entries.count)
        let limit = AppSettings.shared.clipboardLimit
        while entries.filter({ !$0.pinned }).count > limit, let i = entries.lastIndex(where: { !$0.pinned }) {
            entries.remove(at: i)
        }
    }

    @MainActor func copy(_ e: ClipEntry) {
        ignoreNext = true
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(e.text, forType: .string)
        NotchController.shared.showFlash(Flash(icon: "doc.on.doc.fill", text: "Copied", color: .green), seconds: 1.5)
    }

    func togglePin(_ e: ClipEntry) {
        guard let i = entries.firstIndex(where: { $0.id == e.id }) else { return }
        entries[i].pinned.toggle()
        entries.sort { $0.pinned && !$1.pinned }
    }

    func remove(_ e: ClipEntry) { entries.removeAll { $0.id == e.id } }
    func clear() { entries.removeAll { !$0.pinned } }
}

struct ClipboardView: View {
    @ObservedObject var store = ClipboardStore.shared
    @Local private var query = ""

    var filtered: [ClipEntry] {
        query.isEmpty ? store.entries : store.entries.filter { $0.text.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.5))
                TextField("Search clipboard history", text: $query).textFieldStyle(.plain)
                Toggle("Pause", isOn: $store.paused).toggleStyle(.switch).controlSize(.mini)
                    .font(.system(size: 11))
                IconButton(icon: "trash", help: "Clear (keeps pinned)") { store.clear() }
            }
            .padding(8)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))

            if filtered.isEmpty {
                EmptyHint(icon: "doc.on.clipboard", text: "Copied text shows up here.\nPassword-manager copies are skipped.")
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                        ForEach(filtered) { e in ClipTile(entry: e) }
                    }
                }
            }
        }
    }
}

struct ClipTile: View {
    var entry: ClipEntry
    @ObservedObject var store = ClipboardStore.shared
    @Local private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(entry.text.trimmingCharacters(in: .whitespacesAndNewlines))
                .font(.system(size: 11)).lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Text(entry.date, style: .relative).font(.system(size: 9)).foregroundStyle(.white.opacity(0.4))
                Spacer()
                if entry.pinned || hover {
                    Button { store.togglePin(entry) } label: {
                        Image(systemName: entry.pinned ? "pin.fill" : "pin").font(.system(size: 9))
                    }.buttonStyle(.plain)
                }
            }
        }
        .padding(7)
        .frame(height: 62, alignment: .top)
        .background(Color.white.opacity(hover ? 0.13 : 0.06), in: RoundedRectangle(cornerRadius: 9))
        .onHover { hover = $0 }
        .onTapGesture { store.copy(entry) }
        .contextMenu {
            Button("Copy") { store.copy(entry) }
            Button(entry.pinned ? "Unpin" : "Pin") { store.togglePin(entry) }
            Button("Delete") { store.remove(entry) }
        }
    }
}
