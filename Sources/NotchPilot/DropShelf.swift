import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Vision
import CoreImage
import PDFKit
import ImageIO

// MARK: - What is being dragged

enum DropKind: Equatable {
    case files, text

    /// Looks only at the *types* on the drag pasteboard, never at what is being dragged.
    static func detect(_ types: [NSPasteboard.PasteboardType]) -> DropKind? {
        let raw = types.map(\.rawValue)
        if types.contains(.fileURL) || raw.contains("NSFilenamesPboardType")
            || raw.contains(where: { $0.hasPrefix("com.apple.pasteboard.promised-file") })
            || types.contains(.tiff) || types.contains(.png) || raw.contains("public.jpeg") { return .files }
        if types.contains(.string) || types.contains(.URL) { return .text }
        return nil
    }

    var types: [UTType] {
        switch self {
        case .files: return [.fileURL, .image]
        case .text: return [.plainText, .utf8PlainText, .url, .text]
        }
    }
}

enum DropPhase: Equatable {
    case waiting
    case working(String)
    case done(String)
    case failed(String)

    var text: String? {
        switch self {
        case .waiting: return nil
        case .working(let s), .done(let s), .failed(let s): return s
        }
    }
}

// MARK: - Actions

struct DropAction: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let colors: [Color]
    let perform: ([NSItemProvider]) -> Void

    static func all(for kind: DropKind) -> [DropAction] { kind == .files ? files : text }

    static let files: [DropAction] = [
        .init(id: "tray", title: "Tray", subtitle: "Keep it handy", icon: "tray.and.arrow.down.fill",
              colors: Module.tray.tint, perform: onFiles("tray", "Adding…") { urls in
                  TrayStore.shared.add(urls)
                  finish(urls.count == 1 ? "In your Tray" : "\(urls.count) files in your Tray", open: .tray)
              }),
        .init(id: "airdrop", title: "AirDrop", subtitle: "Send to a device", icon: "dot.radiowaves.left.and.right",
              colors: [Color(hex: "#5AC8FF"), Color(hex: "#0A6CFF")], perform: onFiles("airdrop", "Opening AirDrop…") { urls in
                  airDrop(urls)
                  finish("Choose a device")
              }),
        .init(id: "convert", title: "Convert", subtitle: "MP4, PDF, PNG, TXT…", icon: "arrow.triangle.2.circlepath",
              colors: Module.converter.tint, perform: onFiles("convert", "Loading…") { urls in
                  ConverterStore.shared.load(urls[0])
                  finish("Pick a format", open: .converter)
              }),
        .init(id: "ocr", title: "Copy Text", subtitle: "From images and PDFs", icon: "text.viewfinder",
              colors: Module.text.tint, perform: onFiles("ocr", "Reading the text…") { urls in
                  FileActions.background({ try FileActions.readText(urls) }) { (text: String) in
                      board.clearContents()
                      board.setString(text, forType: .string)
                      TextToolStore.shared.set(text, note: "Text from \(urls[0].lastPathComponent)")
                      finish("Copied \(text.count) characters", open: .text)
                  }
              }),
        .init(id: "cutout", title: "Remove Background", subtitle: "Cut out the subject", icon: "person.and.background.dotted",
              colors: [Color(hex: "#FF8AD8"), Color(hex: "#C930FF")], perform: onFiles("cutout", "Cutting it out…") { urls in
                  FileActions.background({ try urls.map(FileActions.cutout) }) { (out: [URL]) in
                      TrayStore.shared.add(out)
                      finish("Saved as PNG in your Tray", open: .tray)
                  }
              }),
        .init(id: "zip", title: "Compress", subtitle: "Make a ZIP", icon: "doc.zipper",
              colors: [Color(hex: "#C9CED9"), Color(hex: "#6A7183")], perform: onFiles("zip", "Compressing…") { urls in
                  FileActions.background({ try FileActions.zip(urls) }) { (out: URL) in
                      TrayStore.shared.add([out])
                      finish("ZIP is in your Tray", open: .tray)
                  }
              }),
    ]

    static let text: [DropAction] = [
        .init(id: "speak", title: "Read Aloud", subtitle: "Listen to it", icon: "speaker.wave.2.fill",
              colors: Module.text.tint, perform: onText("speak") { s in
                  TextToolStore.shared.set(s, note: "Dropped text")
                  TextToolStore.shared.speak()
                  finish("Reading it to you")
              }),
        .init(id: "edit", title: "Open in Text", subtitle: "Rewrite, translate, clean", icon: "text.bubble.fill",
              colors: Module.clipboard.tint, perform: onText("edit") { s in
                  TextToolStore.shared.set(s, note: "Dropped text")
                  finish("Ready to edit", open: .text)
              }),
        .init(id: "todo", title: "To-do", subtitle: "Add it to your list", icon: "checklist",
              colors: Module.todos.tint, perform: onText("todo") { s in
                  TodoStore.shared.add(String(s.replacingOccurrences(of: "\n", with: " ").prefix(300)))
                  finish("Added to your list", open: .todos)
              }),
        .init(id: "qr", title: "QR Code", subtitle: "Open it on your phone", icon: "qrcode",
              colors: Module.tools.tint, perform: onText("qr") { s in
                  if QRStore.shared.make(s) { finish("QR code ready", open: .tools) } else { fail("Too long for a QR code") }
              }),
        .init(id: "note", title: "Save as Note", subtitle: "Text file in your Tray", icon: "note.text",
              colors: Module.tray.tint, perform: onText("note") { s in
                  do {
                      TrayStore.shared.add([try FileActions.saveNote(s)])
                      finish("Note saved in your Tray", open: .tray)
                  } catch { fail(error.localizedDescription) }
              }),
    ]

    private static func onFiles(_ id: String, _ working: String, _ work: @escaping ([URL]) -> Void) -> ([NSItemProvider]) -> Void {
        { providers in
            onMain { NotchController.shared.dropStarted(id, working) }
            loadDroppedFiles(providers) { urls in
                if urls.isEmpty { fail("Couldn't read that file") } else { work(urls) }
            }
        }
    }

    private static func onText(_ id: String, _ work: @escaping (String) -> Void) -> ([NSItemProvider]) -> Void {
        { providers in
            onMain { NotchController.shared.dropStarted(id, "Reading…") }
            loadDroppedText(providers) { s in
                if let s { work(s) } else { fail("Couldn't read that text") }
            }
        }
    }

    static func finish(_ text: String, open: Module? = nil) {
        onMain { NotchController.shared.dropDone(text, open: open) }
    }

    static func fail(_ text: String) {
        onMain { NotchController.shared.dropDone(text, failed: true) }
    }
}

// MARK: - Reading the drop

/// Files from Finder arrive as URLs. Pictures dragged out of a web page or Photos arrive as image data,
/// so those are saved to the app's own folder first.
func loadDroppedFiles(_ providers: [NSItemProvider], _ done: @escaping ([URL]) -> Void) {
    let direct = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
    if !direct.isEmpty { loadFileURLs(direct, done); return }

    let group = DispatchGroup()
    let lock = NSLock()
    var out: [URL] = []
    for p in providers {
        guard let id = p.registeredTypeIdentifiers.first(where: { UTType($0)?.conforms(to: .image) == true }) else { continue }
        group.enter()
        p.loadDataRepresentation(forTypeIdentifier: id) { data, _ in
            defer { group.leave() }
            guard let data else { return }
            let ext = UTType(id)?.preferredFilenameExtension ?? "png"
            let base = (p.suggestedName as NSString?)?.deletingPathExtension ?? "Dropped image"
            let url = FileActions.output(base, ext)
            guard (try? data.write(to: url)) != nil else { return }
            lock.lock(); out.append(url); lock.unlock()
        }
    }
    group.notify(queue: .main) { done(out) }
}

func loadDroppedText(_ providers: [NSItemProvider], _ done: @escaping (String?) -> Void) {
    func clean(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }
    if let p = providers.first(where: { $0.canLoadObject(ofClass: NSString.self) }) {
        _ = p.loadObject(ofClass: NSString.self) { obj, _ in
            let s = clean(obj as? String)
            DispatchQueue.main.async { done(s) }
        }
    } else if let p = providers.first(where: { $0.canLoadObject(ofClass: NSURL.self) }) {
        _ = p.loadObject(ofClass: NSURL.self) { obj, _ in
            let s = clean((obj as? URL)?.absoluteString)
            DispatchQueue.main.async { done(s) }
        }
    } else {
        done(nil)
    }
}

// MARK: - Working on files

enum FileActions {
    struct Problem: LocalizedError {
        var errorDescription: String?
        init(_ s: String) { errorDescription = s }
    }

    /// Results go to the app's own folder, never next to the original, so nothing on the Desktop changes by surprise.
    static var exports: URL {
        let u = Storage.dir.appendingPathComponent("Exports", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    private static let nameLock = NSLock()

    static func output(_ base: String, _ ext: String) -> URL {
        nameLock.lock()
        defer { nameLock.unlock() }
        let safe = base.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: ".")
        var n = 1
        while true {
            let u = exports.appendingPathComponent(n == 1 ? safe : "\(safe) \(n)").appendingPathExtension(ext)
            if !FileManager.default.fileExists(atPath: u.path) { return u }
            n += 1
        }
    }

    static func background<T>(_ work: @escaping () throws -> T, then: @escaping (T) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let r = try work()
                DispatchQueue.main.async { then(r) }
            } catch {
                DispatchQueue.main.async { DropAction.fail(error.localizedDescription) }
            }
        }
    }

    static func saveNote(_ s: String) throws -> URL {
        let firstLine = s.split(separator: "\n").first.map(String.init) ?? "Note"
        let u = output(String(firstLine.prefix(40)).trimmingCharacters(in: .whitespaces), "txt")
        try s.write(to: u, atomically: true, encoding: .utf8)
        return u
    }

    // MARK: text recognition

    static func readText(_ urls: [URL]) throws -> String {
        let parts = try urls.map { try readText($0) }.filter { !$0.isEmpty }
        if parts.isEmpty { throw Problem("No text found in it") }
        return parts.joined(separator: "\n\n")
    }

    private static func readText(_ url: URL) throws -> String {
        let type = UTType(filenameExtension: url.pathExtension.lowercased())
        if type?.conforms(to: .pdf) == true {
            guard let doc = PDFDocument(url: url) else { throw Problem("Can't open that PDF") }
            let layer = (doc.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !layer.isEmpty { return layer }
            // A scan: read the first ten pages as pictures.
            var pages: [String] = []
            for i in 0..<min(doc.pageCount, 10) {
                guard let page = doc.page(at: i) else { continue }
                let b = page.bounds(for: .mediaBox)
                let img = page.thumbnail(of: NSSize(width: b.width * 2, height: b.height * 2), for: .mediaBox)
                if let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    pages.append(try recognize(VNImageRequestHandler(cgImage: cg)))
                }
            }
            return pages.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if type?.conforms(to: .image) == true { return try recognize(VNImageRequestHandler(url: url)) }
        if type?.conforms(to: .text) == true { return try String(contentsOf: url, encoding: .utf8) }
        throw Problem("That's not an image or a PDF")
    }

    private static func recognize(_ handler: VNImageRequestHandler) throws -> String {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = true
        req.automaticallyDetectsLanguage = true
        try handler.perform([req])
        return (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    // MARK: background removal

    static func cutout(_ url: URL) throws -> URL {
        guard UTType(filenameExtension: url.pathExtension.lowercased())?.conforms(to: .image) == true else {
            throw Problem("That's not a picture")
        }
        let handler = VNImageRequestHandler(url: url)
        let req = VNGenerateForegroundInstanceMaskRequest()
        try handler.perform([req])
        guard let r = req.results?.first, !r.allInstances.isEmpty else { throw Problem("No clear subject in that picture") }
        let buf = try r.generateMaskedImage(ofInstances: r.allInstances, from: handler, croppedToInstancesExtent: false)
        let ci = CIImage(cvPixelBuffer: buf)
        guard let cg = CIContext().createCGImage(ci, from: ci.extent) else { throw Problem("Couldn't cut it out") }
        let out = output(url.deletingPathExtension().lastPathComponent + " cutout", "png")
        guard let dst = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw Problem("Couldn't save the PNG")
        }
        CGImageDestinationAddImage(dst, cg, nil)
        guard CGImageDestinationFinalize(dst) else { throw Problem("Couldn't save the PNG") }
        return out
    }

    // MARK: zip

    static func zip(_ urls: [URL]) throws -> URL {
        let fm = FileManager.default
        // Copy in-process first (instant on APFS): dropped files are readable by us, not by a helper tool.
        let stage = fm.temporaryDirectory.appendingPathComponent("notchpilot-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: stage, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stage) }
        for u in urls {
            var target = stage.appendingPathComponent(u.lastPathComponent)
            var n = 2
            while fm.fileExists(atPath: target.path) {
                target = stage.appendingPathComponent("\(n) \(u.lastPathComponent)")
                n += 1
            }
            try fm.copyItem(at: u, to: target)
        }
        let base = urls.count == 1 ? urls[0].deletingPathExtension().lastPathComponent : "Archive"
        let out = output(base, "zip")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = ["-c", "-k", "--sequesterRsrc", stage.path, out.path]
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw Problem("Couldn't make the ZIP") }
        return out
    }
}

// MARK: - The shelf

/// Shown while something is dragged over the island: one big target per action.
struct DropShelf: View {
    @ObservedObject var c = NotchController.shared

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Array(DropAction.all(for: c.dropKind).enumerated()), id: \.element.id) { i, a in
                DropCard(action: a).stagger(i)
            }
        }
    }
}

struct DropCard: View {
    var action: DropAction
    @ObservedObject var c = NotchController.shared
    @Local private var targeted = false

    private var chosen: Bool { c.dropCard == action.id }

    var body: some View {
        let hot = targeted || chosen
        let dimmed = c.dropCard != nil && !chosen
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        VStack(spacing: 12) {
            icon(hot)
            VStack(spacing: 2) {
                Text(chosen ? (c.dropPhase.text ?? action.title) : action.title)
                    .font(.system(size: 13.5, weight: .bold)).multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.8)
                if !chosen {
                    Text(action.subtitle).font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(hot ? 0.85 : 0.5)).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .padding(.horizontal, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                Color.clear.glassPanel(24)
                shape.fill(LinearGradient(colors: [action.colors[0].opacity(0.75), action.colors[1].opacity(0.5)],
                                          startPoint: .top, endPoint: .bottom))
                    .opacity(hot ? 1 : 0)
            }
        }
        .overlay { MarchingBorder(radius: 24, active: hot).allowsHitTesting(false) }
        .contentShape(shape)
        .scaleEffect(hot ? 1.045 : 1)
        .shadow(color: action.colors[1].opacity(hot ? 0.75 : 0), radius: 22, y: 6)
        .opacity(dimmed ? 0.3 : 1)
        .zIndex(hot ? 1 : 0)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: hot)
        .animation(.easeOut(duration: 0.25), value: dimmed)
        .onDrop(of: c.dropKind.types, isTargeted: $targeted) { providers in
            action.perform(providers)
            return true
        }
        .onChange(of: targeted) { _, on in if on { haptic() } }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(action.title)
    }

    @ViewBuilder private func icon(_ hot: Bool) -> some View {
        ZStack {
            AppIconTile(icon: action.icon, colors: action.colors, size: 56)
                .scaleEffect(hot ? 1.12 : 1).offset(y: hot && !chosen ? -3 : 0)
                .opacity(chosen && c.dropPhase != .waiting ? 0 : 1)
            if chosen {
                switch c.dropPhase {
                case .waiting: EmptyView()
                case .working: ProgressView().controlSize(.large).tint(.white).transition(.opacity)
                case .done:
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 50, weight: .bold))
                        .foregroundStyle(.white).transition(.scale(scale: 0.2).combined(with: .opacity))
                case .failed:
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 42, weight: .bold))
                        .foregroundStyle(.yellow).transition(.scale(scale: 0.2).combined(with: .opacity))
                }
            }
        }
        .frame(height: 64)
    }
}
