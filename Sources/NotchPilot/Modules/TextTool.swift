import SwiftUI
import AppKit
import AVFoundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Paste text → read it aloud, transform it, or rewrite it with the on-device model.
final class TextToolStore: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    static let shared = TextToolStore()

    @Published var text: String = UserDefaults.standard.string(forKey: "textToolText") ?? "" {
        didSet { UserDefaults.standard.set(text, forKey: "textToolText") }
    }
    @Published var speaking = false
    @Published var paused = false
    @Published var progress: Double = 0
    @Published var currentWord = ""
    @Published var aiBusy = false
    @Published var message = ""
    private var history: [String] = []
    private let synth = AVSpeechSynthesizer()
    private var spokenText = ""

    override init() {
        super.init()
        synth.delegate = self
    }

    // MARK: stats

    var words: Int { text.split { $0.isWhitespace || $0.isNewline }.count }
    var characters: Int { text.count }
    var lines: Int { text.isEmpty ? 0 : text.components(separatedBy: .newlines).count }
    var readingTime: String {
        let mins = Double(words) / 230
        return mins < 1 ? "\(max(Int(mins * 60), words > 0 ? 1 : 0))s read" : "\(Int(mins.rounded())) min read"
    }

    // MARK: editing helpers

    func set(_ new: String, note: String) {
        guard new != text else { return }
        history.append(text)
        if history.count > 30 { history.removeFirst() }
        text = new
        message = note
    }

    func undo() {
        guard let last = history.popLast() else { return }
        text = last
        message = "Undone"
    }

    var canUndo: Bool { !history.isEmpty }

    func paste() {
        if let s = NSPasteboard.general.string(forType: .string) { set(s, note: "Pasted \(s.count) characters") }
    }

    func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        message = "Copied"
        onMain { NotchController.shared.showFlash(Flash(icon: "doc.on.doc.fill", text: "Copied", color: .green), seconds: 1.4) }
    }

    func saveToTray() {
        let name = "Text \(Date().formatted(.dateTime.year().month().day().hour().minute())).txt"
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: ".")
        let url = Storage.dir.appendingPathComponent(name)
        try? text.write(to: url, atomically: true, encoding: .utf8)
        TrayStore.shared.add([url])
        message = "Saved to Tray as \(name)"
    }

    // MARK: speech

    static var voices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().sorted {
            ($0.quality.rawValue, $0.language, $0.name) > ($1.quality.rawValue, $1.language, $1.name)
        }
    }

    func speak(_ override: String? = nil) {
        let s = (override ?? text).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { message = "Nothing to read"; return }
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: s)
        let st = AppSettings.shared
        u.rate = Float(AVSpeechUtteranceMinimumSpeechRate + (AVSpeechUtteranceMaximumSpeechRate - AVSpeechUtteranceMinimumSpeechRate) * Float(st.speechRate))
        if let v = AVSpeechSynthesisVoice(identifier: st.speechVoice) { u.voice = v }
        else { u.voice = AVSpeechSynthesisVoice(language: Locale.current.identifier.replacingOccurrences(of: "_", with: "-")) }
        spokenText = s
        synth.speak(u)
    }

    func speakClipboard() {
        guard let s = NSPasteboard.general.string(forType: .string) else { return }
        speak(s)
    }

    func togglePause() {
        if paused { synth.continueSpeaking() } else { synth.pauseSpeaking(at: .word) }
        paused.toggle()
    }

    func stop() { synth.stopSpeaking(at: .immediate) }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.speaking = true; self.paused = false; self.progress = 0 }
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, willSpeakRangeOfSpeechString r: NSRange, utterance: AVSpeechUtterance) {
        let total = (utterance.speechString as NSString).length
        let word = (utterance.speechString as NSString).substring(with: r)
        DispatchQueue.main.async {
            self.progress = total > 0 ? Double(r.location + r.length) / Double(total) : 0
            self.currentWord = word
        }
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.speaking = false; self.paused = false; self.progress = 1; self.currentWord = "" }
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.speaking = false; self.paused = false; self.currentWord = "" }
    }

    // MARK: transforms

    enum Transform: String, CaseIterable, Identifiable {
        case upper = "UPPERCASE", lower = "lowercase", title = "Title Case", sentence = "Sentence case"
        case trim = "Trim spaces", oneLine = "Join lines", sortLines = "Sort lines", dedupe = "Remove duplicate lines"
        case reverse = "Reverse lines", slug = "make-a-slug", b64enc = "Base64 encode", b64dec = "Base64 decode"
        case urlenc = "URL encode", urldec = "URL decode", json = "Pretty JSON", stripMd = "Strip Markdown"
        var id: String { rawValue }
    }

    func apply(_ t: Transform) {
        let s = text
        let lines = s.components(separatedBy: .newlines)
        var out: String?
        switch t {
        case .upper: out = s.uppercased()
        case .lower: out = s.lowercased()
        case .title: out = s.capitalized
        case .sentence:
            out = s.lowercased().components(separatedBy: ". ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: ". ")
        case .trim:
            out = lines.map { $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression) }
                .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        case .oneLine: out = lines.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
        case .sortLines: out = lines.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }.joined(separator: "\n")
        case .dedupe:
            var seen = Set<String>()
            out = lines.filter { seen.insert($0).inserted }.joined(separator: "\n")
        case .reverse: out = lines.reversed().joined(separator: "\n")
        case .slug:
            out = s.lowercased().folding(options: .diacriticInsensitive, locale: nil)
                .replacingOccurrences(of: #"[^a-z0-9]+"#, with: "-", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        case .b64enc: out = Data(s.utf8).base64EncodedString()
        case .b64dec: out = Data(base64Encoded: s.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { String(data: $0, encoding: .utf8) }
        case .urlenc: out = s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)
        case .urldec: out = s.removingPercentEncoding
        case .json:
            if let d = s.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d),
               let p = try? JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) {
                out = String(data: p, encoding: .utf8)
            }
        case .stripMd:
            out = (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
                .map { String($0.characters) }?
                .replacingOccurrences(of: #"(?m)^#{1,6}\s*"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"(?m)^\s*[-*+]\s+"#, with: "• ", options: .regularExpression)
        }
        if let out { set(out, note: t.rawValue) } else { message = "Couldn't apply \(t.rawValue)" }
    }

    // MARK: on-device AI (Apple Intelligence)

    enum AIAction: String, CaseIterable, Identifiable {
        case summarize = "Summarize", fix = "Fix spelling & grammar", shorter = "Make shorter", longer = "Expand"
        case formal = "Make professional", friendly = "Make friendly", bullets = "Turn into bullet points"
        case english = "Translate to English", explain = "Explain simply", reply = "Draft a reply"
        var id: String { rawValue }
        var prompt: String {
            switch self {
            case .summarize: return "Summarize the text in a few sentences."
            case .fix: return "Fix the spelling, grammar and punctuation. Keep the meaning and tone."
            case .shorter: return "Rewrite the text to be about half as long."
            case .longer: return "Expand the text with more detail while keeping its tone."
            case .formal: return "Rewrite the text in a clear, professional tone."
            case .friendly: return "Rewrite the text in a warm, friendly tone."
            case .bullets: return "Turn the text into concise bullet points."
            case .english: return "Translate the text to English."
            case .explain: return "Explain the text in simple words a student would understand."
            case .reply: return "Write a short, polite reply to this message."
            }
        }
    }

    var aiAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    func runAI(_ action: AIAction) {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { message = "Paste some text first"; return }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            guard SystemLanguageModel.default.isAvailable else {
                message = "Apple Intelligence isn't turned on for this Mac"; return
            }
            aiBusy = true
            message = "\(action.rawValue)…"
            Task {
                do {
                    let session = LanguageModelSession(instructions: "You are a precise writing assistant. Reply with only the resulting text, with no preamble or quotes.")
                    let r = try await session.respond(to: "\(action.prompt)\n\nText:\n\(input)")
                    let out = r.content.trimmingCharacters(in: .whitespacesAndNewlines)
                    DispatchQueue.main.async {
                        self.aiBusy = false
                        self.set(out, note: action.rawValue)
                    }
                } catch {
                    DispatchQueue.main.async {
                        self.aiBusy = false
                        self.message = "AI failed: \(error.localizedDescription)"
                    }
                }
            }
            return
        }
        #endif
        message = "On-device AI needs macOS 26 with Apple Intelligence"
    }
}

struct TextToolView: View {
    @ObservedObject var t = TextToolStore.shared
    @ObservedObject var s = AppSettings.shared

    var body: some View {
        HStack(spacing: 14) {
            VStack(spacing: 6) {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $t.text)
                        .font(.system(size: 13))
                        .scrollContentBackground(.hidden)
                        .padding(8)
                    if t.text.isEmpty {
                        Text("Paste or type text here…").font(.system(size: 13)).foregroundStyle(.white.opacity(0.35))
                            .padding(.horizontal, 13).padding(.vertical, 8).allowsHitTesting(false)
                    }
                }
                .background(Color.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.08)))
                HStack(spacing: 12) {
                    Label("\(t.words) words", systemImage: "textformat")
                    Text("\(t.characters) chars")
                    Text("\(t.lines) lines")
                    Text(t.readingTime)
                    Spacer()
                    if t.aiBusy { ProgressView().controlSize(.mini) }
                    Text(t.message).lineLimit(1).foregroundStyle(s.accent)
                }
                .font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white.opacity(0.5))
            }

            VStack(alignment: .leading, spacing: 9) {
                // Read aloud: button, or pause/stop + progress while speaking
                HStack(spacing: 8) {
                    if t.speaking {
                        RoundButton(icon: t.paused ? "play.fill" : "pause.fill", size: 30, tint: s.accent.opacity(0.25), fg: s.accent) { t.togglePause() }
                        RoundButton(icon: "stop.fill", size: 30) { t.stop() }
                        VStack(alignment: .leading, spacing: 2) {
                            ProgressView(value: t.progress).tint(s.accent)
                            Text(t.currentWord).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                        }
                    } else {
                        PillButton(title: "Read Aloud", icon: "speaker.wave.2.fill", color: s.accent) { t.speak() }
                        Spacer(minLength: 0)
                    }
                }
                .frame(height: 30)
                HStack(spacing: 6) {
                    Image(systemName: "tortoise.fill").font(.system(size: 9))
                    Slider(value: $s.speechRate, in: 0.25...0.75).controlSize(.mini)
                    Image(systemName: "hare.fill").font(.system(size: 9))
                }
                .foregroundStyle(.white.opacity(0.5))
                Menu {
                    Button("System default") { s.speechVoice = "" }
                    Divider()
                    ForEach(TextToolStore.voices.prefix(60), id: \.identifier) { v in
                        Button("\(v.name) · \(v.language)\(v.quality == .premium ? " ★★" : v.quality == .enhanced ? " ★" : "")") {
                            s.speechVoice = v.identifier
                        }
                    }
                } label: {
                    Label(AVSpeechSynthesisVoice(identifier: s.speechVoice)?.name ?? "Default voice", systemImage: "person.wave.2.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .menuStyle(.borderlessButton).fixedSize()

                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Menu {
                        ForEach(TextToolStore.AIAction.allCases) { a in Button(a.rawValue) { t.runAI(a) } }
                    } label: { Label("AI", systemImage: "apple.intelligence") }
                        .menuStyle(.borderlessButton).fixedSize()
                        .help(t.aiAvailable ? "Rewrite on-device with Apple Intelligence" : "Needs Apple Intelligence")
                    Menu {
                        ForEach(TextToolStore.Transform.allCases) { tr in Button(tr.rawValue) { t.apply(tr) } }
                    } label: { Label("Transform", systemImage: "textformat.alt") }
                        .menuStyle(.borderlessButton).fixedSize()
                }
                .font(.system(size: 11.5, weight: .semibold))
                HStack(spacing: 2) {
                    IconButton(icon: "doc.on.clipboard", help: "Paste") { t.paste() }
                    IconButton(icon: "doc.on.doc", help: "Copy") { t.copy() }
                    IconButton(icon: "arrow.uturn.backward", help: "Undo") { t.undo() }.disabled(!t.canUndo)
                    IconButton(icon: "tray.and.arrow.down", help: "Save to Tray as .txt") { t.saveToTray() }
                    IconButton(icon: "trash", help: "Clear") { t.set("", note: "Cleared") }
                }
            }
            .frame(width: 230)
        }
    }
}
