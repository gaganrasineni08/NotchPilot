#if DEBUG
import AppKit
import Combine
import CoreImage
import ScreenCaptureKit
import AVFoundation
import PDFKit

/// Debug builds only: a picture of one of NotchPilot's own windows, for checking layouts.
/// Uses the "current process" content list, which can only ever see this app's windows and needs no screen-recording permission.
enum DebugShot {
    @MainActor static func png(_ window: NSWindow?, clear: Bool = false) async -> Data? {
        guard let window, window.isVisible else { return nil }
        guard #available(macOS 14.4, *) else { return nil }
        let id = CGWindowID(window.windowNumber)
        do {
            let content = try await SCShareableContent.currentProcess
            guard let w = content.windows.first(where: { $0.windowID == id }) else { return nil }
            let filter = SCContentFilter(desktopIndependentWindow: w)
            let config = SCStreamConfiguration()
            let scale = window.backingScaleFactor
            config.width = Int(window.frame.width * scale)
            config.height = Int(window.frame.height * scale)
            config.showsCursor = false
            config.ignoreShadowsSingleWindow = true
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            return clear ? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) : flatten(image)
        } catch {
            NSLog("DebugShot: \(error)")
            return nil
        }
    }

    fileprivate static var wall: NSWindow?

    /// Lays the picture $TMPDIR/NotchPilotWall.png under all other windows, so that glass has something to bend. Nothing takes it away.
    @MainActor static func hang(_ on: Bool) {
        wall?.orderOut(nil)
        wall = nil
        guard on, let screen = NotchController.shared.panel?.screen, let img = NSImage(contentsOf: FileManager.default.temporaryDirectory.appendingPathComponent("NotchPilotWall.png")) else { return }
        let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        w.ignoresMouseEvents = true
        let v = NSImageView(frame: NSRect(origin: .zero, size: screen.frame.size))
        v.imageScaling = .scaleAxesIndependently
        v.image = img
        w.contentView = v
        w.setFrame(screen.frame, display: true)
        w.orderFrontRegardless()
        wall = w
    }

    /// The island on that picture, mixed by the window server itself. Only this app's own two windows are in it.
    @MainActor static func onWall() async -> Data? {
        guard #available(macOS 14.4, *), let panel = NotchController.shared.panel, let wall, let screen = panel.screen else { return nil }
        do {
            let content = try await SCShareableContent.currentProcess
            let ids = [CGWindowID(panel.windowNumber), CGWindowID(wall.windowNumber)]
            let mine = content.windows.filter { ids.contains($0.windowID) }
            guard let display = content.displays.first(where: { $0.displayID == screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }) else { NSLog("no display"); return nil }
            let config = SCStreamConfiguration()
            let f = panel.frame
            config.sourceRect = CGRect(x: f.minX - screen.frame.minX, y: screen.frame.maxY - f.maxY, width: f.width, height: f.height)
            config.width = Int(f.width * screen.backingScaleFactor)
            config.height = Int(f.height * screen.backingScaleFactor)
            config.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: display, including: mine), configuration: config)
            return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        } catch { NSLog("DebugShot: \(error)"); return nil }
    }

    /// Puts the see-through window on a mid-grey wallpaper so glass and shadows can be judged.
    private static func flatten(_ image: CGImage) -> Data? {
        let r = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        guard let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(CGColor(red: 0.45, green: 0.5, blue: 0.58, alpha: 1))
        ctx.fill(r)
        ctx.draw(image, in: r)
        guard let out = ctx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: out).representation(using: .png, properties: [:])
    }
}

/// Debug builds only: films one of the app's own windows, to check the animations and make the README clip.
final class DebugMovie: NSObject, SCStreamOutput {
    private let dir: URL
    private let ci = CIContext()
    private let work = DispatchQueue(label: "notchpilot.movie", qos: .userInitiated)
    private var first: Double?
    private var count = 0

    init(_ dir: URL) { self.dir = dir }

    @MainActor static func record(_ window: NSWindow?, seconds: Double) async -> String {
        guard let window else { return "no window" }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("NotchPilotMovie", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        do {
            guard #available(macOS 14.4, *) else { return "needs macOS 14.4" }
            let content = try await SCShareableContent.currentProcess
            guard let w = content.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) }) else { return "window not found" }
            let config = SCStreamConfiguration()
            var filter = SCContentFilter(desktopIndependentWindow: w)
            // With a picture hung up, film the island on top of it, real glass included.
            if let wall = DebugShot.wall, let screen = window.screen, let behind = content.windows.first(where: { $0.windowID == CGWindowID(wall.windowNumber) }),
               let display = content.displays.first(where: { $0.displayID == screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }) {
                filter = SCContentFilter(display: display, including: [w, behind])
                config.sourceRect = CGRect(x: window.frame.minX - screen.frame.minX, y: screen.frame.maxY - window.frame.maxY, width: window.frame.width, height: window.frame.height)
            }
            config.width = Int(window.frame.width * 1.5)
            config.height = Int(window.frame.height * 1.5)
            config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
            config.pixelFormat = kCVPixelFormatType_32BGRA
            config.showsCursor = false
            config.ignoreShadowsSingleWindow = true
            config.backgroundColor = .clear
            config.queueDepth = 8
            let movie = DebugMovie(dir)
            let stream = SCStream(filter: filter, configuration: config, delegate: nil)
            try stream.addStreamOutput(movie, type: .screen, sampleHandlerQueue: movie.work)
            try await stream.startCapture()
            try await Task.sleep(for: .seconds(seconds))
            try await stream.stopCapture()
            return movie.work.sync { "\(movie.count) frames in \(dir.path)" }
        } catch { return "\(error)" }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, let px = sb.imageBuffer else { return }
        let t = sb.presentationTimeStamp.seconds
        if first == nil { first = t }
        let image = CIImage(cvPixelBuffer: px)
        guard let cg = ci.createCGImage(image, from: image.extent) else { return }
        count += 1
        let url = dir.appendingPathComponent(String(format: "%06d.tiff", Int((t - first!) * 1000)))
        try? NSBitmapImageRep(cgImage: cg).tiffRepresentation?.write(to: url)
    }
}

/// Debug builds only: plays back drags with a made-up pointer and checks what the island does at every step.
@MainActor enum DragCheck {
    static func run() async -> String {
        let c = NotchController.shared
        guard c.fakePointer == nil else { return "already running" }
        let f = c.screen.frame
        var log: [String] = []
        var failed = 0
        func say(_ ok: Bool, _ what: String) {
            if !ok { failed += 1 }
            log.append("\(ok ? "ok  " : "FAIL") \(what)  [open=\(c.isExpanded) shelf=\(c.dropMode) hint=\(c.dragHint)]")
        }
        func p(_ dx: CGFloat, _ down: CGFloat) -> CGPoint { CGPoint(x: f.midX + dx, y: f.maxY - down) }
        func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }

        let wasPinned = c.pinned, tab = c.selected
        c.pinned = false
        c.collapse()
        c.selected = .home
        c.fakePointer = .init(at: p(0, 600), drag: c.dragCount)
        await wait(0.9)

        c.fakePointer?.at = p(0, 6); await wait(0.7)
        say(c.isExpanded && !c.dropMode, "pointer on the notch opens it")
        c.fakePointer?.at = p(-300, 600); await wait(1.3)
        say(!c.isExpanded, "leaving closes it")

        c.fakePointer?.down = true; await wait(0.25)
        c.fakePointer?.drag += 1; await wait(0.35)
        say(c.dragHint && !c.isExpanded, "picking up a file far away lights up the closed notch")
        c.fakePointer?.at = p(180, 90); await wait(0.6)
        say(c.dropMode && c.isExpanded, "bringing the file near opens the shelf")
        c.fakePointer?.at = p(-250, 640); await wait(1.2)
        say(c.dropMode && c.isExpanded, "carrying it off for a second does not close it")
        c.fakePointer?.at = p(0, 120); await wait(0.4)
        say(c.dropMode && c.isExpanded, "coming back finds it still open")
        c.fakePointer?.at = p(-250, 640); await wait(2.6)
        say(!c.dropMode && !c.isExpanded && c.dragHint, "staying away folds it back to the glowing notch")
        c.fakePointer?.at = p(60, 60); await wait(0.7)
        say(c.dropMode && c.isExpanded, "coming near again reopens it")
        c.fakePointer?.down = false; await wait(0.9)
        say(!c.dropMode && c.isExpanded, "letting go without a drop puts the shelf away")
        c.fakePointer?.at = p(-300, 640); await wait(1.4)
        say(!c.isExpanded && !c.dragHint, "and leaving closes it")

        c.expand(.tray); await wait(0.6)
        c.fakePointer?.at = p(0, 120); await wait(0.3)
        c.fakePointer?.at = p(-300, 640); await wait(1.4)
        say(c.isExpanded, "the Tray waits while you go and fetch a file")
        c.fakePointer?.down = true; await wait(0.2)
        c.fakePointer?.drag += 1; await wait(2.4)
        say(c.isExpanded, "and stays open for as long as you are dragging")
        c.fakePointer?.at = p(0, 120); await wait(0.5)
        say(c.dropMode && c.isExpanded, "the shelf takes over when the file arrives")
        c.fakePointer?.down = false; await wait(0.6)
        c.fakePointer?.at = p(-300, 640); await wait(2.9)
        say(!c.isExpanded, "closed again")

        c.fakePointer?.types = [.string]
        c.fakePointer?.down = true; await wait(0.2)
        c.fakePointer?.drag += 1; await wait(0.3)
        c.fakePointer?.at = p(120, 90); await wait(0.5)
        say(!c.isExpanded && !c.dragHint, "dragged text passing by is left alone")
        c.fakePointer?.at = p(0, 10); await wait(0.6)
        say(c.dropMode && c.dropKind == .text, "text brought right to the notch opens the text shelf")
        c.fakePointer?.down = false; await wait(0.6)
        c.fakePointer?.at = p(-300, 640); await wait(2.9)

        c.expand(.tray); await wait(0.6)
        c.fakePointer?.types = [.fileURL]
        c.fakePointer?.at = p(-200, 130); await wait(0.3)
        c.fakePointer?.down = true; await wait(0.2)
        c.fakePointer?.drag += 1; await wait(0.3)
        say(!c.dropMode && c.isExpanded, "dragging out of the Tray does not open the shelf")
        c.fakePointer?.at = p(-400, 640); await wait(2.6)
        say(c.isExpanded, "and the island waits until that file is dropped")
        c.fakePointer?.down = false; await wait(2.9)
        say(!c.isExpanded, "then closes")

        c.fakePointer = nil
        c.selected = tab
        c.pinned = wasPinned
        log.append(failed == 0 ? "all \(log.count) checks passed" : "\(failed) FAILED")
        return log.joined(separator: "\n") + "\n"
    }
}

/// Debug builds only: clicks, drags and typing sent straight to one of the app's own windows. The real pointer never moves.
/// /input/<island|settings|welcome>/<tap x y | drag x y x2 y2 | scroll x y dx dy | type text | key code [mods] | menu letter | rest>, points from the top left.
@MainActor enum DebugInput {
    static func run(_ path: String) async -> String {
        let parts = path.split(separator: "/").dropFirst().map { String($0).removingPercentEncoding ?? String($0) }
        guard parts.count >= 2 else { return "what?" }
        let window: NSWindow? = parts[0] == "settings" ? SettingsWindow.shared.window : (parts[0] == "welcome" ? WelcomeWindow.shared.window : NotchController.shared.panel)
        guard let w = window else { return "no window" }
        let n = parts.dropFirst(2).compactMap(Double.init)
        func at(_ i: Int) -> NSPoint { NSPoint(x: n[i], y: w.frame.height - n[i + 1]) }
        func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
        func mouse(_ t: NSEvent.EventType, _ p: NSPoint, clicks: Int = 1) {
            guard let e = NSEvent.mouseEvent(with: t, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
                                             context: nil, eventNumber: 0, clickCount: clicks, pressure: t == .leftMouseUp ? 0 : 1) else { return }
            w.sendEvent(e)
        }
        switch parts[1] {
        case "tap" where n.count >= 2:
            mouse(.leftMouseDown, at(0)); await pause(60); mouse(.leftMouseUp, at(0))
        case "hold" where n.count >= 3:
            mouse(.leftMouseDown, at(0)); await pause(Int(n[2])); mouse(.leftMouseUp, at(0))
        case "drag" where n.count >= 4:
            let a = at(0), b = at(2)
            mouse(.leftMouseDown, a); await pause(60)
            for i in 1...20 {
                let k = CGFloat(i) / 20
                mouse(.leftMouseDragged, NSPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k)); await pause(16)
            }
            await pause(40); mouse(.leftMouseUp, b)
        case "scroll" where n.count >= 4:
            // An event without a window reports its place on the screen, so the wanted place in the window is given as that.
            let main = NSScreen.screens.first?.frame.height ?? 0, p = at(0)
            for _ in 0..<8 {
                guard let cg = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(n[3] / 8), wheel2: Int32(n[2] / 8), wheel3: 0) else { break }
                cg.location = CGPoint(x: p.x, y: main - p.y)
                if let e = NSEvent(cgEvent: cg) { w.sendEvent(e) }
                await pause(16)
            }
        case "type":
            guard let t = w.firstResponder as? NSTextView else { return "nothing to type into: \(String(describing: w.firstResponder))" }
            t.insertText(parts.dropFirst(2).joined(separator: "/"), replacementRange: t.selectedRange())
        case "key" where !n.isEmpty:
            let named: [Int: String] = [36: "\r", 48: "\t", 49: " ", 53: "\u{1B}", 123: "\u{F702}", 124: "\u{F703}", 125: "\u{F701}", 126: "\u{F700}"]
            let chars = parts.count > 3 ? parts[3] : (named[Int(n[0])] ?? "")
            guard let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
                                           characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: UInt16(n[0])) else { return "no event" }
            w.sendEvent(e)
        case "menu" where parts.count > 2:
            guard let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
                                           characters: parts[2], charactersIgnoringModifiers: parts[2], isARepeat: false, keyCode: 0) else { return "no event" }
            NSApp.sendEvent(e)
        case "what" where n.count >= 2:
            // Which view would get a click here, and what holds it.
            var v = w.contentView?.superview?.hitTest(at(0)), out: [String] = []
            while let x = v, out.count < 7 { out.append("\(type(of: x)) \(Int(x.frame.width))x\(Int(x.frame.height))"); v = x.superview }
            if let sv = w.contentView?.superview?.hitTest(at(0)) as? NSScrollView {
                func tree(_ v: NSView, _ d: Int) -> String { String(repeating: "  ", count: d) + "\(type(of: v)) frame \(v.frame) bounds \(v.bounds) hidden \(v.isHidden)\n" + (d < 4 ? v.subviews.map { tree($0, d + 1) }.joined() : "") }
                return out.joined(separator: " < ") + "\ninsets \(sv.contentInsets)\n" + tree(sv, 0)
            }
            return out.joined(separator: " < ") + "\n"
        case "rest":
            w.makeFirstResponder(nil); w.orderOut(nil); w.orderFrontRegardless()
        default: return "what?"
        }
        await pause(30)
        let c = NotchController.shared, t = w.firstResponder as? NSTextView
        defer { Demo.notes = [] }
        return "tab \(c.selected.rawValue), open \(c.isExpanded), key \(w.isKeyWindow), " + (t.map { "text “\($0.string.prefix(60))” selected \($0.selectedRange())" } ?? "no text field")
            + (Demo.notes.isEmpty ? "" : ", " + Demo.notes.joined(separator: ", ")) + "\n"
    }
}

/// Debug builds only: makes one file of every kind, runs each through every format on offer and opens the results.
@MainActor enum ConvertCheck {
    static func run() async -> String {
        guard Demo.on else { return "only in demo mode" }
        let c = ConverterStore.shared, fm = FileManager.default, dir = Demo.dir.appendingPathComponent("convert", isDirectory: true)
        try? fm.removeItem(at: dir)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var log: [String] = [], failed = 0
        func say(_ ok: Bool, _ what: String) { if !ok { failed += 1 }; log.append("\(ok ? "ok  " : "FAIL") \(what)") }
        func file(_ n: String) -> URL { dir.appendingPathComponent(n) }
        func props(_ u: URL) -> (Int, Int, Int, String) {
            guard let s = CGImageSourceCreateWithURL(u as CFURL, nil), let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any] else { return (0, 0, 0, "-") }
            return (p[kCGImagePropertyPixelWidth] as? Int ?? 0, p[kCGImagePropertyPixelHeight] as? Int ?? 0, p[kCGImagePropertyOrientation] as? Int ?? 1, CGImageSourceGetType(s) as String? ?? "-")
        }
        func pixel(_ u: URL, _ x: Int, _ y: Int) -> [UInt8] {
            guard let s = CGImageSourceCreateWithURL(u as CFURL, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil) else { return [] }
            var px = [UInt8](repeating: 0, count: 4)
            let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            ctx?.draw(i, in: CGRect(x: -x, y: y + 1 - i.height, width: i.width, height: i.height))
            return px
        }

        // Pictures: one half see-through, one stored sideways
        let ctx = CGContext(data: nil, width: 640, height: 400, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); ctx.fill(CGRect(x: 320, y: 0, width: 320, height: 400))
        let half = ctx.makeImage()!
        for (name, type, turn) in [("half.png", "public.png", 1), ("sideways.heic", "public.heic", 6), ("flat.jpg", "public.jpeg", 1), ("old.gif", "com.compuserve.gif", 1), ("scan.tiff", "public.tiff", 1)] {
            if let d = CGImageDestinationCreateWithURL(file(name) as CFURL, type as CFString, 1, nil) {
                CGImageDestinationAddImage(d, half, [kCGImagePropertyOrientation: turn] as CFDictionary); CGImageDestinationFinalize(d)
            }
        }
        // Words
        let long = (1...140).map { "Line \($0): the quick brown fox jumps over the lazy dog." }.joined(separator: "\n")
        try? long.write(to: file("long.txt"), atomically: true, encoding: .utf8)
        try? "# Title\n\nSome **bold** words, ünïcode and a [link](https://example.com).".write(to: file("notes.md"), atomically: true, encoding: .utf8)
        try? "<html><head><style>p{color:red}</style><script>alert(1)</script></head><body><h1>Hello</h1><p>A page with a picture <img src='https://example.invalid/x.png'> &amp; more ü</p></body></html>".write(to: file("page.html"), atomically: true, encoding: .utf8)
        try? "name,score\nAna,10\nBen,12\n".write(to: file("table.csv"), atomically: true, encoding: .utf8)
        try? NSAttributedString(string: "Rich text here", attributes: [.font: NSFont.boldSystemFont(ofSize: 14)]).data(from: NSRange(location: 0, length: 14), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]).write(to: file("letter.rtf"))
        // A second of sound and a second and a half of film, silent and with sound
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!, sound = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 66_150)!
        sound.frameLength = 66_150
        for i in 0..<66_150 { sound.floatChannelData![0][i] = Float(sin(Double(i) / 44_100 * 440 * 2 * .pi)) * 0.2 }
        do { let f = try AVAudioFile(forWriting: file("tone.wav"), settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16]); try f.write(from: sound) } catch { say(false, "making a sound: \(error)") }
        await film(file("silent.mov"), half)
        await mix(file("silent.mov"), file("tone.wav"), file("clip.mov"))

        func run(_ name: String, _ t: ConvertTarget) async -> URL? {
            c.load(file(name))
            c.convert(t)
            let end = Date().addingTimeInterval(20)
            while c.busy, Date() < end { try? await Task.sleep(for: .milliseconds(40)) }
            return c.lastOutput
        }
        for name in ["half.png", "sideways.heic", "flat.jpg", "old.gif", "scan.tiff"] {
            for t in ConverterStore.targets(for: file(name)) {
                guard let o = await run(name, t) else { say(false, "\(name) → \(t.rawValue): \(c.message)"); continue }
                if t == .pdf {
                    let d = PDFDocument(url: o), b = d?.page(at: 0)?.bounds(for: .mediaBox) ?? .zero
                    say(d?.pageCount == 1 && (name == "sideways.heic" ? b.height > b.width : b.width > b.height), "\(name) → PDF, \(Int(b.width))x\(Int(b.height))")
                } else {
                    let p = props(o), want = name == "sideways.heic" ? (400, 640) : (640, 400)
                    say(p.0 == want.0 && p.1 == want.1 && p.2 == 1 && p.3.hasSuffix(t == .jpg ? "jpeg" : t.rawValue.lowercased()), "\(name) → \(t.rawValue), \(p.0)x\(p.1) \(p.3)")
                    if name == "half.png", t == .jpg { let x = pixel(o, 40, 200); say(x.first ?? 0 > 250 && x[1] > 250, "see-through becomes white in JPG \(x)") }
                    if name == "half.png", t == .png { say(pixel(o, 40, 200).last == 0, "and stays see-through in PNG") }
                }
            }
        }
        for (name, word) in [("long.txt", "Line 140"), ("notes.md", "bold"), ("page.html", "picture"), ("table.csv", "Ben,12"), ("letter.rtf", "Rich text")] {
            for t in ConverterStore.targets(for: file(name)) {
                guard let o = await run(name, t) else { say(false, "\(name) → \(t.rawValue): \(c.message)"); continue }
                let d = t == .pdf ? PDFDocument(url: o) : nil, text = t == .pdf ? d?.string ?? "" : (try? String(contentsOf: o, encoding: .utf8)) ?? ""
                say(text.contains(word) && !text.contains("alert(1)"), "\(name) → \(t.rawValue)\(d.map { ", \($0.pageCount) pages" } ?? "")")
                if name == "long.txt", t == .pdf { try? fm.copyItem(at: o, to: file("book.pdf")) }
            }
        }
        for t in ConverterStore.targets(for: file("book.pdf")) {
            guard let o = await run("book.pdf", t) else { say(false, "book.pdf → \(t.rawValue): \(c.message)"); continue }
            if t == .txt { say((try? String(contentsOf: o, encoding: .utf8))?.contains("Line 77") == true, "book.pdf → TXT") }
            else { let n = (try? fm.contentsOfDirectory(atPath: o.path)) ?? []; say(n.count == PDFDocument(url: file("book.pdf"))?.pageCount && props(o.appendingPathComponent(n[0])).0 > 1000, "book.pdf → \(t.rawValue), \(n.count) pictures, \(props(o.appendingPathComponent(n.first ?? "")).0) wide") }
        }
        for (name, targets) in [("tone.wav", [ConvertTarget.m4a]), ("clip.mov", [.mp4, .mov, .m4a, .gif])] {
            for t in targets {
                guard let o = await run(name, t) else { say(false, "\(name) → \(t.rawValue): \(c.message)"); continue }
                if t == .gif { let n = CGImageSourceCreateWithURL(o as CFURL, nil).map(CGImageSourceGetCount) ?? 0; say(n >= 14, "\(name) → GIF, \(n) pictures"); continue }
                let a = AVURLAsset(url: o), sec = (try? await a.load(.duration))?.seconds ?? 0, v = (try? await a.loadTracks(withMediaType: .video))?.count ?? 0, s = (try? await a.loadTracks(withMediaType: .audio))?.count ?? 0
                say(sec > 1.3 && s == 1 && v == (t == .m4a ? 0 : 1), "\(name) → \(t.rawValue), \(String(format: "%.1f", sec)) s, \(v) film and \(s) sound track")
            }
        }
        let none = await run("silent.mov", .m4a)
        say(none == nil && c.message == "This video has no sound", "a silent film says so: \(c.message)")
        try? "x".write(to: file("thing.xyz"), atomically: true, encoding: .utf8)
        c.load(file("thing.xyz")); say(c.targets.isEmpty && !c.message.isEmpty, "unknown files say so: \(c.message)")
        let again = await run("flat.jpg", .png); say(again?.lastPathComponent == "flat converted 1.png", "never writes over an earlier result: \(again?.lastPathComponent ?? "-")")
        return log.joined(separator: "\n") + "\n" + (failed == 0 ? "all \(log.count) checks passed" : "\(failed) of \(log.count) FAILED") + "\n"
    }

    private static func film(_ to: URL, _ picture: CGImage) async {
        guard let w = try? AVAssetWriter(outputURL: to, fileType: .mov) else { return }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 200])
        let feed = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 320, kCVPixelBufferHeightKey as String: 200])
        w.add(input); w.startWriting(); w.startSession(atSourceTime: .zero)
        for i in 0..<36 {
            while !input.isReadyForMoreMediaData { try? await Task.sleep(for: .milliseconds(5)) }
            var pb: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, feed.pixelBufferPool!, &pb)
            guard let pb else { continue }
            CVPixelBufferLockBaseAddress(pb, [])
            let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: 320, height: 200, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pb), space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            ctx?.setFillColor(.white); ctx?.fill(CGRect(x: 0, y: 0, width: 320, height: 200)); ctx?.draw(picture, in: CGRect(x: i * 4, y: 40, width: 160, height: 100))
            CVPixelBufferUnlockBaseAddress(pb, [])
            feed.append(pb, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 24))
        }
        input.markAsFinished()
        await w.finishWriting()
    }

    private static func mix(_ film: URL, _ sound: URL, _ to: URL) async {
        let m = AVMutableComposition(), f = AVURLAsset(url: film), s = AVURLAsset(url: sound), len = CMTime(seconds: 1.5, preferredTimescale: 600)
        guard let v = try? await f.loadTracks(withMediaType: .video).first, let a = try? await s.loadTracks(withMediaType: .audio).first else { return }
        try? m.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)?.insertTimeRange(CMTimeRange(start: .zero, duration: len), of: v, at: .zero)
        try? m.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)?.insertTimeRange(CMTimeRange(start: .zero, duration: len), of: a, at: .zero)
        guard let e = AVAssetExportSession(asset: m, presetName: AVAssetExportPresetHighestQuality) else { return }
        e.outputURL = to; e.outputFileType = .mov
        await e.export()
    }
}

/// Counts redraws of the island for a second, and the changes that caused them.
@MainActor
enum DebugRate {
    static func run() async -> String {
        var counts: [String: Int] = [:], bag: [AnyCancellable] = []
        func watch<O: ObservableObject>(_ o: O) {
            let name = String(describing: O.self)
            o.objectWillChange.sink { _ in counts[name, default: 0] += 1 }.store(in: &bag)
        }
        watch(NotchController.shared); watch(AppSettings.shared); watch(MusicStore.shared); watch(AgentStore.shared); watch(PomodoroStore.shared)
        watch(TimerStore.shared); watch(TextToolStore.shared); watch(CalendarStore.shared); watch(ConverterStore.shared); watch(SoundStore.shared)
        watch(ToolsStore.shared); watch(StatsStore.shared); watch(BatteryStore.shared); watch(WeatherStore.shared)
        watch(TrayStore.shared); watch(ClipboardStore.shared); watch(TodoStore.shared)
        let before = NotchHostingView.layouts
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        bag = []
        return "\(NotchHostingView.layouts - before)  \(counts.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))\n"
    }
}
#endif
