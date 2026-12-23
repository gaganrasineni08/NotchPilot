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

    var hint: String {
        switch self {
        case .png: return "Sharp, keeps see-through areas"
        case .jpg: return "Small, opens anywhere"
        case .heic: return "Smallest, best on Apple"
        case .tiff: return "Full quality, for print"
        case .pdf: return "Easy to send and print"
        case .txt: return "Just the words"
        case .pngPages: return "One picture per page"
        case .mp4: return "Plays everywhere"
        case .mov: return "Best for editing on a Mac"
        case .m4a: return "Only the sound"
        case .gif: return "Loops, no sound"
        }
    }

    var icon: String {
        switch self {
        case .png, .jpg, .heic, .tiff: return "photo.fill"
        case .pdf: return "doc.richtext.fill"
        case .txt: return "doc.plaintext.fill"
        case .pngPages: return "photo.stack.fill"
        case .mp4, .mov: return "film.fill"
        case .m4a: return "waveform"
        case .gif: return "sparkles.rectangle.stack.fill"
        }
    }

    var colors: [Color] {
        switch self {
        case .png, .pngPages: return Module.weather.tint
        case .jpg: return Module.converter.tint
        case .heic: return Module.agents.tint
        case .tiff: return Module.tools.tint
        case .pdf: return Module.calendar.tint
        case .txt: return Module.camera.tint
        case .mp4: return Module.clipboard.tint
        case .mov: return Module.stats.tint
        case .m4a: return Module.music.tint
        case .gif: return Module.text.tint
        }
    }
}

final class ConverterStore: ObservableObject {
    static let shared = ConverterStore()

    @Published var input: URL?
    @Published var targets: [ConvertTarget] = []
    @Published var busy = false
    @Published var progress: Double = 0
    @Published var message = ""
    @Published var failed = false
    @Published var lastOutput: URL?
    /// The format being made right now.
    @Published var current: ConvertTarget?

    private var exportTimer: Timer?

    func load(_ url: URL) {
        input = url
        lastOutput = nil
        current = nil
        failed = false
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
        // Next to the original. Downloads stands in when that place can't be written to, like a disk image or a locked folder.
        var dir = input.deletingLastPathComponent()
        if !FileManager.default.isWritableFile(atPath: dir.path) { dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0] }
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
        current = target
        lastOutput = nil
        failed = false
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
        failed = true
        message = e.localizedDescription
    }

    private struct ConvertError: LocalizedError {
        var errorDescription: String?
        init(_ s: String) { errorDescription = s }
    }

    // MARK: images

    private func image(_ input: URL, to type: UTType, ext: String) throws -> URL {
        guard let src = CGImageSourceCreateWithURL(input as CFURL, nil),
              var img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { throw ConvertError("This picture can't be opened. The file may be damaged.") }
        let out = outputURL(input, ext: ext)
        guard let dst = CGImageDestinationCreateWithURL(out as CFURL, type.identifier as CFString, 1, nil)
        else { throw ConvertError("Can't write \(ext.uppercased())") }
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] ?? [:]
        var opts = props
        opts[kCGImageDestinationLossyCompressionQuality] = 0.9
        // Phone photos are often stored sideways with a note saying which way is up. Not every app reads that note, so turn the picture itself.
        if let turn = props[kCGImagePropertyOrientation] as? Int, turn != 1,
           let upright = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                                                      kCGImageSourceThumbnailMaxPixelSize: max(img.width, img.height)] as CFDictionary) {
            img = upright
            opts[kCGImagePropertyOrientation] = 1
            if var tiff = opts[kCGImagePropertyTIFFDictionary] as? [CFString: Any] { tiff[kCGImagePropertyTIFFOrientation] = 1; opts[kCGImagePropertyTIFFDictionary] = tiff }
        }
        // JPG has no see-through areas: put the picture on white, or they come out black.
        if type == .jpeg, ![.none, .noneSkipFirst, .noneSkipLast].contains(img.alphaInfo),
           let ctx = CGContext(data: nil, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: 0,
                               space: img.colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) {
            let all = CGRect(x: 0, y: 0, width: img.width, height: img.height)
            ctx.setFillColor(.white); ctx.fill(all); ctx.draw(img, in: all)
            img = ctx.makeImage() ?? img
        }
        CGImageDestinationAddImage(dst, img, opts as CFDictionary)
        guard CGImageDestinationFinalize(dst) else { throw ConvertError("Encoding failed") }
        return out
    }

    private func imageToPDF(_ input: URL) throws -> URL {
        guard let img = NSImage(contentsOf: input), let page = PDFPage(image: img) else { throw ConvertError("This picture can't be opened. The file may be damaged.") }
        let doc = PDFDocument()
        doc.insert(page, at: 0)
        let out = outputURL(input, ext: "pdf")
        guard doc.write(to: out) else { throw ConvertError("Can't write PDF") }
        return out
    }

    // MARK: PDF

    private func pdfToText(_ input: URL) throws -> URL {
        guard let doc = PDFDocument(url: input) else { throw ConvertError("This PDF can't be opened. It may be damaged or locked with a password.") }
        let text = doc.string ?? ""
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw ConvertError("There are no words in this PDF, only pictures of them.")
        }
        let out = outputURL(input, ext: "txt")
        try text.write(to: out, atomically: true, encoding: .utf8)
        return out
    }

    private func pdfPages(_ input: URL, type: UTType, ext: String) throws -> URL {
        guard let doc = PDFDocument(url: input) else { throw ConvertError("This PDF can't be opened. It may be damaged or locked with a password.") }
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
            // macOS reads web pages on the main thread only. Pictures, styles and scripts are left out, so the page can't load anything from the internet.
            let raw = try Data(contentsOf: input), page = String(data: raw, encoding: .utf8) ?? String(data: raw, encoding: .isoLatin1) ?? ""
            let bare = page.replacingOccurrences(of: "(?is)<(script|style|iframe|object|video|audio)\\b.*?</\\1\\s*>|<(img|link|script|iframe|object|embed|source|video|audio|base|meta)\\b[^>]*>", with: "", options: .regularExpression)
            let data = Data(bare.utf8)
            return try DispatchQueue.main.sync {
                try NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.html, .characterEncoding: String.Encoding.utf8.rawValue], documentAttributes: nil)
            }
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
        guard target == .m4a else { export(asset, input, target); return }
        asset.loadTracks(withMediaType: .audio) { tracks, _ in
            let silent = tracks?.isEmpty ?? true
            DispatchQueue.main.async { silent ? self.fail(ConvertError("This video has no sound")) : self.export(asset, input, target) }
        }
    }

    private func export(_ asset: AVURLAsset, _ input: URL, _ target: ConvertTarget) {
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

    /// The length of a film. Waits for it, so only for work that is already off the main thread.
    private func seconds(_ asset: AVURLAsset) -> Double {
        final class Box: @unchecked Sendable { var value = 0.0 }
        let box = Box(), done = DispatchSemaphore(value: 0)
        Task.detached {
            if let d = try? await asset.load(.duration), d.isNumeric { box.value = d.seconds }
            done.signal()
        }
        done.wait()
        return box.value
    }

    private func videoToGIF(_ input: URL) throws -> URL {
        let asset = AVURLAsset(url: input)
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 480, height: 480)
        gen.requestedTimeToleranceBefore = .zero
        gen.requestedTimeToleranceAfter = .zero
        let duration = min(seconds(asset), 15) // cap GIFs at 15 s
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
