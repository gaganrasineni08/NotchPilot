import SwiftUI
import AppKit

// The Tools tab: glass keys that light up, a calculator line above them and the colours you picked beside them.

struct ToolsView: View {
    @ObservedObject var t = ToolsStore.shared
    @ObservedObject var sound = SoundStore.shared
    @ObservedObject var qr = QRStore.shared
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var c = NotchController.shared

    var body: some View {
        HStack(spacing: 18) {
            VStack(spacing: 12) {
                QuickCalcBar()
                deck
            }
            .stagger(0)
            if c.bodySize.width > 860 || qr.image != nil { side.frame(width: 206).stagger(1) }
        }
    }

    private var deck: some View {
        VStack(spacing: 11) {
            HStack(spacing: 10) {
                KeyCap(icon: "cup.and.saucer.fill", title: "Keep Awake", colors: [Color(hex: "#FFB457"), Color(hex: "#F06A00")],
                       subtitle: t.keepAwake ? (t.keepAwakeUntil.map { "Until \($0.formatted(date: .omitted, time: .shortened))" } ?? "On") : "Off", on: t.keepAwake) { t.setKeepAwake(!t.keepAwake) }
                    .contextMenu {
                        Button("For 30 minutes") { t.setKeepAwake(true, minutes: 30) }
                        Button("For 1 hour") { t.setKeepAwake(true, minutes: 60) }
                        Button("For 2 hours") { t.setKeepAwake(true, minutes: 120) }
                        Button("Until turned off") { t.setKeepAwake(true) }
                    }
                KeyCap(icon: sound.micMuted ? "mic.slash.fill" : "mic.fill", title: "Microphone", colors: [Color(hex: "#FF7A7A"), Color(hex: "#E5263A")],
                       subtitle: sound.hasMic ? (sound.micMuted ? "Muted" : "On") : "None found", on: sound.micMuted) { sound.toggleMic() }
                KeyCap(icon: "camera.viewfinder", title: "Screenshot", colors: [Color(hex: "#5BE3FF"), Color(hex: "#0C8BD9")], subtitle: "Area or window") { t.screenshot() }
                KeyCap(icon: "eyedropper.full", title: "Pick Colour", colors: [Color(hex: "#FF8AD8"), Color(hex: "#B02BFF")], subtitle: "Anywhere on screen") { t.pickColor() }
                KeyCap(icon: "qrcode", title: "QR Code", colors: [Color(hex: "#E8ECF5"), Color(hex: "#8A93A8")], subtitle: "From the clipboard") { clipboardQR() }
            }
            HStack(spacing: 10) {
                KeyCap(icon: "speaker.wave.2.bubble.fill", title: "Speak", colors: Module.text.tint, subtitle: "Read the clipboard") { TextToolStore.shared.speakClipboard() }
                KeyCap(icon: "circle.lefthalf.filled", title: "Dark Mode", colors: [Color(hex: "#A8A5FF"), Color(hex: "#5A4DF0")], subtitle: "Switch the Mac") { t.toggleDarkMode() }
                KeyCap(icon: "menubar.dock.rectangle", title: "Desktop", colors: [Color(hex: "#5EF2B5"), Color(hex: "#0EA56A")],
                       subtitle: t.desktopIconsHidden ? "Icons hidden" : "Hide the icons", on: t.desktopIconsHidden) { t.toggleDesktopIcons() }
                KeyCap(icon: "moon.zzz.fill", title: "Screen Off", colors: [Color(hex: "#7F9CFF"), Color(hex: "#3350D8")], subtitle: "Keeps working") { t.sleepDisplay() }
                KeyCap(icon: "lock.fill", title: "Lock", colors: [Color(hex: "#FF9F7A"), Color(hex: "#E0502E")], subtitle: "Lock the Mac") { t.lock() }
            }
        }
        .padding(12)
        .glassPanel(22)
    }

    /// QR code when there is one, otherwise the colours picked so far.
    @ViewBuilder var side: some View {
        if let img = qr.image {
            VStack(spacing: 9) {
                Image(nsImage: img).interpolation(.none).resizable().aspectRatio(contentMode: .fit)
                    .padding(9).background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .white.opacity(0.35), radius: 16)
                    .frame(maxHeight: .infinity)
                HStack(spacing: 8) {
                    RoundButton(icon: "doc.on.doc.fill", size: 30) { qr.copy() }.help("Copy the picture")
                    RoundButton(icon: "tray.and.arrow.down.fill", size: 30) { qr.saveToTray() }.help("Save to the Tray")
                    RoundButton(icon: "xmark", size: 30) { withAnimation(.spring(response: 0.35)) { qr.clear() } }.help("Close")
                }
            }
            .help(qr.text)
            .transition(.scale(scale: 0.8).combined(with: .opacity))
        } else {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text("Picked colours").font(.system(size: 13, weight: .bold))
                    Spacer()
                    if !t.colors.isEmpty { IconButton(icon: "trash", help: "Forget them", size: 10) { withAnimation { t.colors = [] } } }
                }
                .frame(height: 20)
                if t.colors.isEmpty {
                    Text("Pick any colour on screen. Its code is copied for you, and the last twelve hang here as paint chips.")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 9) { ForEach(t.colors, id: \.self) { PaintChip(hex: $0) } }.padding(.vertical, 2)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func clipboardQR() {
        let s = board.string(forType: .string) ?? ""
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
            if !qr.make(s) { t.status = s.isEmpty ? "Copy a link or some text first." : "That's too long for a QR code." } else { t.status = "" }
        }
    }
}

/// Paint-shop sample: the colour, and its code on a white strip.
private struct PaintChip: View {
    var hex: String
    @Local private var hover = false

    var body: some View {
        VStack(spacing: 0) {
            Color(hex: hex)
            Text(hex.dropFirst()).font(.system(size: 9, weight: .heavy, design: .monospaced)).foregroundStyle(.black.opacity(0.75))
                .frame(maxWidth: .infinity).frame(height: 16).background(.white)
        }
        .frame(height: 68).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .shadow(color: .black.opacity(0.5), radius: 4, y: 3)
        .rotationEffect(.degrees(hover ? -4 : 0)).scaleEffect(hover ? 1.08 : 1)
        .onHover { hover = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.55), value: hover)
        .onTapGesture {
            ToolsStore.shared.copy(hex)
            NotchController.shared.showFlash(Flash(icon: "doc.on.doc.fill", text: hex, color: Color(hex: hex)))
        }
        .help("\(hex): click to copy")
    }
}

/// One line that answers sums, unit conversions and currency as you type, on a pocket calculator's display.
struct QuickCalcBar: View {
    @ObservedObject var fx = RatesStore.shared
    @ObservedObject var t = ToolsStore.shared
    @Local private var query = ""
    @Local private var copied = false
    private let ink = Color.white

    var body: some View {
        let answer = QuickCalc.evaluate(query, rates: fx.rates)
        HStack(spacing: 12) {
            TextField("", text: $query, prompt: Text(t.status.isEmpty ? "20% of 899   72 f to c   100 usd to inr" : "").foregroundColor(ink.opacity(0.38)))
                .textFieldStyle(.plain).font(.system(size: 16, weight: .bold, design: .monospaced)).foregroundStyle(ink)
                .onSubmit { copy(answer) }
            if !t.status.isEmpty {
                // The display also carries messages from the keys below it.
                Text(t.status).font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(ink)
                    .multilineTextAlignment(.trailing).lineLimit(2).minimumScaleFactor(0.75)
                    .layoutPriority(1).transition(.opacity)
            } else if let answer {
                if answer.needsRates {
                    Text(fx.failed ? "Couldn't get rates" : "Getting rates…").font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(ink.opacity(0.6))
                } else {
                    Button { copy(answer) } label: {
                        HStack(spacing: 8) {
                            Text("= \(answer.text)").font(.system(size: 22, weight: .black, design: .monospaced)).contentTransition(.numericText())
                            Image(systemName: copied ? "checkmark" : "doc.on.doc").font(.system(size: 11, weight: .black)).contentTransition(.symbolEffect(.replace)).opacity(0.7)
                        }
                        .foregroundStyle(ink).fixedSize()
                    }
                    .buttonStyle(PressStyle()).help("Copy the answer (Return)")
                }
            } else {
                Text("CALC  CONVERT  FX").font(.system(size: 9.5, weight: .black, design: .monospaced)).foregroundStyle(ink.opacity(0.35))
            }
        }
        .padding(.horizontal, 17)
        .frame(height: 42)
        .glassPanel(21)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: answer)
        .animation(.easeOut(duration: 0.2), value: t.status)
        .onChange(of: query) { _, q in
            copied = false
            if !t.status.isEmpty { t.status = "" }
            if QuickCalc.evaluate(q)?.needsRates == true { fx.loadIfNeeded() }
        }
    }

    private func copy(_ a: QuickCalc.Answer?) {
        guard let a, !a.needsRates else { return }
        // Just the number, without grouping commas, so it pastes cleanly into a sheet.
        ToolsStore.shared.copy(a.text.replacingOccurrences(of: ",", with: "").split(separator: " ").first.map(String.init) ?? a.text)
        copied = true
        haptic()
    }
}

/// A key with travel. Its light burns low, brighter under the pointer, and stays on while the tool is active.
struct KeyCap: View {
    var icon: String
    var title: String
    var colors: [Color]
    var subtitle: String
    var on = false
    var action: () -> Void
    @Local private var hover = false

    var body: some View {
        Button { haptic(); action() } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Image(systemName: icon).font(.system(size: 16, weight: .bold)).foregroundStyle(on ? .white : colors[0]).shadow(color: colors[0].opacity(on ? 1 : 0.8), radius: on ? 7 : 5)
                        .contentTransition(.symbolEffect(.replace))
                    Spacer(minLength: 0)
                    Circle().fill(on ? .white : .black.opacity(0.5)).frame(width: 5.5, height: 5.5).shadow(color: on ? .white : .clear, radius: 5)
                }
                .frame(height: 18)
                Spacer(minLength: 0)
                Text(title).font(.system(size: 12, weight: .heavy)).lineLimit(1).fixedSize()
                Text(subtitle).font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(on ? 0.9 : 0.5)).lineLimit(1).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .buttonStyle(KeyStyle(colors: colors, on: on, hover: hover))
        .onHover { hover = $0 }
        .accessibilityLabel(title).accessibilityValue(subtitle)
    }
}

private struct KeyStyle: ButtonStyle {
    var colors: [Color]
    var on: Bool
    var hover: Bool

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed, shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return configuration.label
            .background {
                ZStack {
                    shape.fill(LinearGradient(colors: [.white.opacity(hover ? 0.26 : 0.18), .white.opacity(0.07)], startPoint: .top, endPoint: .bottom))
                    shape.fill(LinearGradient(colors: [colors[0], colors[1]], startPoint: .top, endPoint: .bottom)).opacity(on ? 0.92 : 0)
                    shape.fill(RadialGradient(colors: [.white.opacity(0.14), .clear], center: .top, startRadius: 0, endRadius: 80))
                }
            }
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .scaleEffect(down ? 0.96 : 1)
            .background {
                ZStack {
                    shape.fill(colors[0]).blur(radius: on ? 11 : 8).opacity(on ? 0.9 : (hover ? 0.4 : 0.12))
                }
            }
            .animation(.spring(response: 0.16, dampingFraction: 0.7), value: down)
            .animation(.easeOut(duration: 0.2), value: hover)
            .animation(.easeOut(duration: 0.25), value: on)
    }
}

