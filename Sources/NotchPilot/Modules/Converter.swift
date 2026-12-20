import SwiftUI
import AppKit
import AVFoundation
import PDFKit
import UniformTypeIdentifiers
import ImageIO
import CoreText

enum ConvertTarget: String, CaseIterable, Identifiable {
    case png = "PNG", jpg = "JPG", heic = "HEIC", tiff = "TIFF", pdf = "PDF", txt = "TXT"
    case pngPages = "PNG pages", mp4 = "MP4", mov = "MOV", m4a = "M4A", gif = "GIF"
    var id: String { rawValue }
}

final class ConverterStore: ObservableObject {
    static let shared = ConverterStore()

    @Published var input: URL?
    @Published var targets: [ConvertTarget] = []
    @Published var busy = false
    @Published var progress: Double = 0
    @Published var message = ""
    @Published var lastOutput: URL?

    private var exportTimer: Timer?

    func load(_ url: URL) {
        input = url
        lastOutput = nil
        message = ""
        targets = Self.targets(for: url)
        if targets.isEmpty { message = "This file type isn't supported yet." }
    }

    static func targets(for url: URL) -> [ConvertTarget] {
        guard let t = UTType(filenameExtension: url.pathExtension.lowercased()) else { return [] }
        if t.conforms(to: .pdf) { return [.txt, .pngPages, .jpg] }
        if t.conforms(to: .image) { return [.png, .jpg, .heic, .tiff, .pdf] }
        if t.conforms(to: .movie) || t.conforms(to: .video) { return [.mp4, .mov, .m4a, .gif] }
        if t.conforms(to: .audio) { return [.m4a] }
        if t.conforms(to: .rtf) || t.conforms(to: .plainText) || t.conforms(to: .text)
            || ["md", "markdown", "rtf", "txt", "html", "htm", "json", "csv", "swift", "py", "js"].contains(url.pathExtension.lowercased()) {
            return [.pdf, .txt]
        }
        return []
    }

    private func outputURL(_ input: URL, ext: String, folder: Bool = false) -> URL {
        let dir = input.deletingLastPathComponent()
        let base = input.deletingPathExtension().lastPathComponent
        var n = 0
        while true {
            let name = n == 0 ? "\(base) converted" : "\(base) converted \(n)"
            let u = folder ? dir.appendingPathComponent(name, isDirectory: true) : dir.appendingPathComponent(name).appendingPathExtension(ext)
            if !FileManager.default.fileExists(atPath: u.path) { return u }
            n += 1
        }
    }

    func convert(_ target: ConvertTarget) {
        guard let input, !busy else { return }
        busy = true
        progress = 0
        message = "Converting to \(target.rawValue)…"
        let work: () throws -> URL = { [self] in
            switch target {
            case .png: return try image(input, to: .png, ext: "png")
            case .jpg:
                if UTType(filenameExtension: input.pathExtension)?.conforms(to: .pdf) == true {
                    return try pdfPages(input, type: .jpeg, ext: "jpg")
                }
                return try image(input, to: .jpeg, ext: "jpg")
            case .heic: return try image(input, to: .heic, ext: "heic")
            case .tiff: return try image(input, to: .tiff, ext: "tiff")
            case .gif: return try videoToGIF(input)
            case .pdf:
                if UTType(filenameExtension: input.pathExtension)?.conforms(to: .image) == true { return try imageToPDF(input) }
                return try textToPDF(input)
            case .txt:
                if UTType(filenameExtension: input.pathExtension)?.conforms(to: .pdf) == true { return try pdfToText(input) }
                return try richToText(input)
            case .pngPages: return try pdfPages(input, type: .png, ext: "png")
            case .mp4, .mov, .m4a: throw NSError(domain: "async", code: 0)
            }
        }
        if [.mp4, .mov, .m4a].contains(target) {
            exportAV(input, target: target)
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let out = try work()
                DispatchQueue.main.async { self.done(out) }
            } catch {
                DispatchQueue.main.async { self.fail(error) }
            }
        }
    }

    private func done(_ out: URL) {
        busy = false
        progress = 1
        lastOutput = out
        message = "Saved \(out.lastPathComponent)"
        TrayStore.shared.add([out])
        onMain { NotchController.shared.showFlash(Flash(icon: "checkmark.circle.fill", text: "Converted", color: .green)) }
    }

    private func fail(_ e: Error) {
        busy = false
        message = "Failed: \(e.localizedDescription)"
    }

    private struct ConvertError: LocalizedError {
        var errorDescription: String?
        init(_ s: String) { errorDescription = s }
    }

    // MARK: images

    private func image(_ input: URL, to type: UTType, ext: String) throws -> URL {
        guard let src = CGImageSourceCreateWithURL(input as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { throw ConvertError("Can't read image") }
        let out = outputURL(input, ext: ext)
        guard let dst = CGImageDestinationCreateWithURL(out as CFURL, type.identifier as CFString, 1, nil)
        else { throw ConvertError("Can't write \(ext.uppercased())") }
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] ?? [:]
        var opts = props
        opts[kCGImageDestinationLossyCompressionQuality] = 0.9
        CGImageDestinationAddImage(dst, img, opts as CFDictionary)
        guard CGImageDestinationFinalize(dst) else { throw ConvertError("Encoding failed") }
        return out
    }

    private func imageToPDF(_ input: URL) throws -> URL {
        guard let img = NSImage(contentsOf: input), let page = PDFPage(image: img) else { throw ConvertError("Can't read image") }
        let doc = PDFDocument()
        doc.insert(page, at: 0)
        let out = outputURL(input, ext: "pdf")
        guard doc.write(to: out) else { throw ConvertError("Can't write PDF") }
        return out
    }

    // MARK: PDF

    private func pdfToText(_ input: URL) throws -> URL {
        guard let doc = PDFDocument(url: input) else { throw ConvertError("Can't open PDF") }
        let text = doc.string ?? ""
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw ConvertError("No text layer (scanned PDF?)")
        }
        let out = outputURL(input, ext: "txt")
        try text.write(to: out, atomically: true, encoding: .utf8)
        return out
    }

    private func pdfPages(_ input: URL, type: UTType, ext: String) throws -> URL {
        guard let doc = PDFDocument(url: input) else { throw ConvertError("Can't open PDF") }
        let folder = outputURL(input, ext: "", folder: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            let b = page.bounds(for: .mediaBox)
            let scale: CGFloat = 2
            let img = page.thumbnail(of: NSSize(width: b.width * scale, height: b.height * scale), for: .mediaBox)
            guard let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
            let u = folder.appendingPathComponent(String(format: "page-%03d.%@", i + 1, ext))
            if let dst = CGImageDestinationCreateWithURL(u as CFURL, type.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dst, cg, nil)
                CGImageDestinationFinalize(dst)
            }
            let p = Double(i + 1) / Double(max(doc.pageCount, 1))
            DispatchQueue.main.async { self.progress = p }
        }
        return folder
    }

    // MARK: text

    private func attributed(_ input: URL) throws -> NSAttributedString {
        let ext = input.pathExtension.lowercased()
        if ext == "rtf" {
            return try NSAttributedString(url: input, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil)
        }
        if ext == "html" || ext == "htm" {
            return try NSAttributedString(url: input, options: [.documentType: NSAttributedString.DocumentType.html], documentAttributes: nil)
        }
        let s = try String(contentsOf: input, encoding: .utf8)
        if ext == "md" || ext == "markdown",
           let md = try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            let ns = NSMutableAttributedString(md)
            ns.addAttribute(.foregroundColor, value: NSColor.black, range: NSRange(location: 0, length: ns.length))
            ns.enumerateAttribute(.font, in: NSRange(location: 0, length: ns.length)) { v, r, _ in
                if v == nil { ns.addAttribute(.font, value: NSFont.systemFont(ofSize: 12), range: r) }
            }
            return ns
        }
        let mono = ["swift", "py", "js", "json", "csv"].contains(ext)
        return NSAttributedString(string: s, attributes: [
            .font: mono ? NSFont.monospacedSystemFont(ofSize: 10, weight: .regular) : NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor.black,
        ])
    }

    private func richToText(_ input: URL) throws -> URL {
        let s = try attributed(input).string
        let out = outputURL(input, ext: "txt")
        try s.write(to: out, atomically: true, encoding: .utf8)
        return out
    }

    private func textToPDF(_ input: URL) throws -> URL {
        let text = try attributed(input)
        let out = outputURL(input, ext: "pdf")
        var page = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter
        guard let ctx = CGContext(out as CFURL, mediaBox: &page, nil) else { throw ConvertError("Can't create PDF") }
        let framesetter = CTFramesetterCreateWithAttributedString(text as CFAttributedString)
        var start = 0
        let inset = page.insetBy(dx: 54, dy: 54)
        repeat {
            ctx.beginPDFPage(nil)
            let path = CGPath(rect: inset, transform: nil)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: start, length: 0), path, nil)
            CTFrameDraw(frame, ctx)
            let visible = CTFrameGetVisibleStringRange(frame)
            start += visible.length
            ctx.endPDFPage()
            if visible.length == 0 { break }
        } while start < text.length
        ctx.closePDF()
        return out
    }

    // MARK: audio / video

    private func exportAV(_ input: URL, target: ConvertTarget) {
        let asset = AVURLAsset(url: input)
        let preset = target == .m4a ? AVAssetExportPresetAppleM4A : AVAssetExportPresetHighestQuality
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            fail(ConvertError("Can't export this file")); return
        }
        let ext = target == .mp4 ? "mp4" : (target == .mov ? "mov" : "m4a")
        let out = outputURL(input, ext: ext)
        session.outputURL = out
        session.outputFileType = target == .mp4 ? .mp4 : (target == .mov ? .mov : .m4a)
        session.shouldOptimizeForNetworkUse = true
        exportTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            self?.progress = Double(session.progress)
        }
        session.exportAsynchronously {
            DispatchQueue.main.async {
                self.exportTimer?.invalidate()
                if session.status == .completed { self.done(out) }
                else { self.fail(session.error ?? ConvertError("Export failed")) }
            }
        }
    }

    private func videoToGIF(_ input: URL) throws -> URL {
        let asset = AVURLAsset(url: input)
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 480, height: 480)
        gen.requestedTimeToleranceBefore = .zero
        gen.requestedTimeToleranceAfter = .zero
        let duration = min(CMTimeGetSeconds(asset.duration), 15) // cap GIFs at 15 s
        let fps = 10.0
        let count = max(Int(duration * fps), 1)
        let out = outputURL(input, ext: "gif")
        guard let dst = CGImageDestinationCreateWithURL(out as CFURL, UTType.gif.identifier as CFString, count, nil) else {
            throw ConvertError("Can't write GIF")
        }
        CGImageDestinationSetProperties(dst, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let frameProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1 / fps]] as CFDictionary
        for i in 0..<count {
            let t = CMTime(seconds: Double(i) / fps, preferredTimescale: 600)
            if let img = try? gen.copyCGImage(at: t, actualTime: nil) {
                CGImageDestinationAddImage(dst, img, frameProps)
            }
            let p = Double(i + 1) / Double(count)
            DispatchQueue.main.async { self.progress = p }
        }
        guard CGImageDestinationFinalize(dst) else { throw ConvertError("GIF encoding failed") }
        return out
    }
}

struct ConverterView: View {
    @ObservedObject var c = ConverterStore.shared
    @ObservedObject var s = AppSettings.shared
    @Local private var targeted = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(targeted ? s.accent : .white.opacity(0.18), style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                    .background(Color.white.opacity(targeted ? 0.12 : 0.05), in: RoundedRectangle(cornerRadius: 16))
                if let u = c.input {
                    VStack(spacing: 6) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: u.path)).resizable().frame(width: 56, height: 56)
                        Text(u.lastPathComponent).font(.system(size: 11)).lineLimit(2).multilineTextAlignment(.center)
                    }
                    .padding(8)
                } else {
                    EmptyHint(icon: "arrow.down.doc", text: "Drop a file to convert\nImages · PDF · Text · Video · Audio")
                }
            }
            .frame(width: 190)
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                loadFileURLs(providers) { if let u = $0.first { c.load(u) } }
                return true
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Convert to").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                if c.targets.isEmpty {
                    Text("PNG · JPG · HEIC · TIFF · PDF · TXT · MP4 · MOV · M4A · GIF")
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.4))
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                        ForEach(c.targets) { t in
                            Button(t.rawValue) { c.convert(t) }
                                .buttonStyle(.bordered).controlSize(.regular)
                                .disabled(c.busy)
                        }
                    }
                }
                if c.busy {
                    ProgressView(value: c.progress).tint(s.accent)
                }
                if !c.message.isEmpty {
                    HStack {
                        Text(c.message).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).lineLimit(2)
                        if let out = c.lastOutput {
                            Button("Show") { NSWorkspace.shared.activateFileViewerSelecting([out]) }
                                .buttonStyle(.link).font(.system(size: 11))
                        }
                    }
                }
                Text("Saved next to the original and added to the Tray.")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.35))
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
