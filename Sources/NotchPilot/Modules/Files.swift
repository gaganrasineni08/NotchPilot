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
    if Demo.on { Demo.note("AirDrop \(urls.count) files"); return }
    guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop) else { return }
    NSApp.activate(ignoringOtherApps: true)
    service.perform(withItems: urls)
}

/// Lets people pick files the ordinary way when dragging is awkward.
@MainActor func chooseFiles(_ prompt: String, many: Bool = true) -> [URL] {
    let p = NSOpenPanel()
    p.canChooseDirectories = many
    p.allowsMultipleSelection = many
    p.prompt = prompt
    p.level = .modalPanel
    NSApp.activate(ignoringOtherApps: true)
    return p.runModal() == .OK ? p.urls : []
}

func fileSize(_ url: URL) -> String {
    let v = try? url.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
    if v?.isDirectory == true { return "Folder" }
    return v?.fileSize.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) } ?? ""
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

// MARK: - Clipboard history

enum ClipKind: String {
    case text, link, email, colour, code, image

    var name: String {
        switch self {
        case .text: return "Text"
        case .link: return "Link"
        case .email: return "Email"
        case .colour: return "Colour"
        case .code: return "Code"
        case .image: return "Image"
        }
    }

    var icon: String {
        switch self {
        case .text: return "text.alignleft"
        case .link: return "link"
        case .email: return "envelope.fill"
        case .colour: return "paintpalette.fill"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .image: return "photo.fill"
        }
    }

    var colors: [Color] {
        switch self {
        case .text: return Module.text.tint
        case .link: return Module.weather.tint
        case .email: return Module.calendar.tint
        case .colour: return Module.agents.tint
        case .code: return Module.stats.tint
        case .image: return Module.converter.tint
        }
    }

    static func of(_ s: String) -> ClipKind {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        func matches(_ p: String) -> Bool { t.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil }
        if matches(#"^#([0-9a-f]{3}|[0-9a-f]{6})$"#) { return .colour }
        if matches(#"^(https?://|www\.)\S+$"#) { return .link }
        if matches(#"^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$"#) { return .email }
        let marks = ["{\n", "};", "</", "=> ", "func ", "def ", "import ", "const ", "#include", "SELECT ", "$ "]
        if marks.contains(where: t.contains), t.contains("\n") || t.contains(";") || t.contains("(") { return .code }
        return .text
    }
}

struct ClipEntry: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var kind: ClipKind
    var date = Date()
    var pinned = false
    /// Copied pictures: a small preview, and the original to paste again.
    var preview: NSImage? = nil
    var data: Data? = nil
    var type: NSPasteboard.PasteboardType? = nil

    static func == (a: ClipEntry, b: ClipEntry) -> Bool { a.id == b.id && a.pinned == b.pinned }

    var link: URL? {
        guard kind == .link else { return nil }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return URL(string: t.lowercased().hasPrefix("www.") ? "https://" + t : t)
    }
}

/// Recent copies, kept in memory only: quitting the app forgets everything.
final class ClipboardStore: ObservableObject {
    static let shared = ClipboardStore()
    @Published var entries: [ClipEntry] = []
    @Published var paused = false
    private var lastChange = board.changeCount
    private var timer: Timer?
    private var ignoreNext = false
    private static let maxImages = 12
    private static let maxImageBytes = 25_000_000

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in self?.poll() }
        timer?.tolerance = 0.2
    }

    private func poll() {
        let pb = board
        guard pb.changeCount != lastChange else { return }
        lastChange = pb.changeCount
        if ignoreNext { ignoreNext = false; return }
        guard !paused, AppSettings.shared.isOn(.clipboard) else { return }
        // Respect password managers: skip concealed / transient clipboard contents.
        let types = pb.types ?? []
        let names = types.map(\.rawValue)
        if names.contains("org.nspasteboard.ConcealedType") || names.contains("org.nspasteboard.TransientType") { return }
        if let s = pb.string(forType: .string), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // Files copied in Finder also carry their name as text; that is not worth keeping.
            guard !types.contains(.fileURL) else { return }
            entries.removeAll { $0.kind != .image && $0.text == s && !$0.pinned }
            insert(ClipEntry(text: s, kind: ClipKind.of(s)))
        } else if !types.contains(.fileURL), let t = [NSPasteboard.PasteboardType.png, .tiff].first(where: types.contains),
                  let d = pb.data(forType: t), d.count < Self.maxImageBytes {
            DispatchQueue.global(qos: .utility).async {
                guard let small = Self.shrink(d) else { return }
                DispatchQueue.main.async {
                    self.insert(ClipEntry(text: "", kind: .image, preview: small, data: d, type: t))
                    var seen = 0
                    self.entries.removeAll { e in
                        guard e.kind == .image, !e.pinned else { return false }
                        seen += 1
                        return seen > Self.maxImages
                    }
                }
            }
        }
    }

    private func insert(_ e: ClipEntry) {
        entries.insert(e, at: entries.firstIndex { !$0.pinned } ?? entries.count)
        let limit = AppSettings.shared.clipboardLimit
        while entries.filter({ !$0.pinned }).count > limit, let i = entries.lastIndex(where: { !$0.pinned }) { entries.remove(at: i) }
    }

    private static func shrink(_ d: Data) -> NSImage? {
        guard let src = CGImageSourceCreateWithData(d as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                    kCGImageSourceThumbnailMaxPixelSize: 480] as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width / 2, height: cg.height / 2))
    }

    @MainActor func copy(_ e: ClipEntry) {
        ignoreNext = true
        board.clearContents()
        if let d = e.data, let t = e.type { board.setData(d, forType: t) }
        else { board.setString(e.text, forType: .string) }
        NotchController.shared.showFlash(Flash(icon: "doc.on.doc.fill", text: "Copied", color: .green), seconds: 1.5)
    }

    func togglePin(_ e: ClipEntry) {
        guard let i = entries.firstIndex(where: { $0.id == e.id }) else { return }
        var x = entries.remove(at: i)
        x.pinned.toggle()
        entries.insert(x, at: x.pinned ? 0 : (entries.firstIndex { !$0.pinned } ?? entries.count))
    }

    func remove(_ e: ClipEntry) { entries.removeAll { $0.id == e.id } }
    func clear() { entries.removeAll { !$0.pinned } }
}
