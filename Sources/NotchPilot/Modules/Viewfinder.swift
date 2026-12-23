import SwiftUI
import AppKit

// The Mirror tab: viewfinder in the middle, zoom and shutter on the left, and what to check before a call on the right. The ring light turns the whole island into a softbox, so it really lights your face.

struct CameraView: View {
    @ObservedObject var cam = CameraModel.shared
    @ObservedObject var cal = CalendarStore.shared
    @ObservedObject var snd = SoundStore.shared
    @ObservedObject var c = NotchController.shared
    @Local private var zoom: Double = 1
    @Local private var flash = false
    @Local private var focused = false

    private var light: Bool { cam.light }

    var body: some View {
        HStack(spacing: 16) {
            controls.stagger(0)
            finder.stagger(1)
            if c.bodySize.width > 860 { status.stagger(2) }
        }
        .animation(.easeInOut(duration: 0.35), value: light)
        .onAppear { cam.start() }
        .onDisappear { cam.stop(); cam.light = false }
    }

    // MARK: viewfinder

    private var finder: some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        return ZStack {
            Color.black
            if cam.denied || cam.noCamera { problem } else if Demo.on { SittingRoom().scaleEffect(zoom) } else {
                VStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Starting the camera").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.45))
                }
                CameraPreview(session: cam.session).scaleEffect(zoom)
            }
            if !cam.denied && !cam.noCamera { marks }
            Color.white.opacity(flash ? 1 : 0)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(light ? Color.black.opacity(0.12) : .white.opacity(0.16)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.4), lineWidth: 1))
        .frame(width: 352)
        .onTapGesture { focus() }
        .onAppear { focus() }
    }

    private var marks: some View {
        ZStack {
            Canvas { g, size in
                for k: CGFloat in [0.3333, 0.6667] {
                    g.fill(Path(CGRect(x: size.width * k, y: 0, width: 0.6, height: size.height)), with: .color(.white.opacity(0.22)))
                    g.fill(Path(CGRect(x: 0, y: size.height * k, width: size.width, height: 0.6)), with: .color(.white.opacity(0.22)))
                }
            }
            Brackets(length: 17).stroke(.white.opacity(0.95), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)).padding(13)
            Brackets(length: 9).stroke(focused ? Color(hex: "#5BF08A") : Color(hex: "#FFD84D"), lineWidth: 1.6).frame(width: focused ? 58 : 96, height: focused ? 58 : 96).opacity(focused ? 0.9 : 0)
            VStack {
                HStack {
                    HStack(spacing: 5) { Circle().fill(Color(hex: "#FF3B30")).frame(width: 7, height: 7); Text("MIRROR") }
                    Spacer()
                    Text(String(format: "%.1f×", zoom)).contentTransition(.numericText())
                }
                Spacer()
                HStack { Text("NOT RECORDED"); Spacer(); Text(Date(), style: .time) }.opacity(0.75)
            }
            .font(.system(size: 10, weight: .heavy, design: .monospaced)).shadow(color: .black, radius: 2).padding(22)
        }
        .allowsHitTesting(false)
    }

    private var problem: some View {
        VStack(spacing: 8) {
            Image(systemName: cam.denied ? "lock.fill" : "video.slash.fill").font(.system(size: 24)).foregroundStyle(Color(hex: "#FFD84D"))
            Text(cam.denied ? "NotchPilot may not use the camera" : "No camera found").font(.system(size: 13, weight: .bold))
            Text(cam.denied ? "Allow it under Privacy & Security → Camera." : "Connect one and open this tab again.").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
            if cam.denied {
                PillButton(title: "Open System Settings", icon: "gearshape.fill", color: .white) {
                    openOutside(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
                }
            }
        }
    }

    private func focus() {
        focused = false
        withAnimation(.spring(response: 0.45, dampingFraction: 0.55).delay(0.35)) { focused = true }
    }

    // MARK: dials

    private var controls: some View {
        VStack(alignment: .leading, spacing: 0) {
            engraved("ZOOM")
            ZoomWheel(value: $zoom, bright: light).frame(height: 50).padding(.top, 5)
            Spacer(minLength: 8)
            HStack(spacing: 18) {
                Button(action: takePhoto) {
                    ZStack {
                        Circle().strokeBorder(light ? Color.black.opacity(0.55) : .white.opacity(0.9), lineWidth: 3.5)
                        Circle().fill(RadialGradient(colors: [Color(hex: "#FF7A6B"), Color(hex: "#D81E1E")], center: .top, startRadius: 0, endRadius: 50)).padding(8)
                        Image(systemName: "camera.fill").font(.system(size: 19, weight: .bold)).foregroundStyle(.white).shadow(color: .black.opacity(0.4), radius: 1, y: 1)
                    }
                    .frame(width: 72, height: 72)
                }
                .buttonStyle(PressStyle()).help("Take a photo. It lands in your Tray")
                lamp
                VStack(alignment: .leading, spacing: 2) {
                    Text(light ? "Light is on" : "Ring light").font(.system(size: 13, weight: .bold))
                    Text(light ? "The whole notch glows" : "Turns the notch into a softbox").font(.system(size: 10.5, weight: .medium)).opacity(0.65).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Text("Only you can see this. The camera goes off when the notch closes.").font(.system(size: 10.5, weight: .medium)).opacity(0.6).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(light ? .black : .white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var lamp: some View {
        Button { cam.light.toggle() } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous).fill(.black.opacity(0.24)).overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.white.opacity(0.3), lineWidth: 1))
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(LinearGradient(colors: light ? [Color(hex: "#FFF3C4"), Color(hex: "#FFC53D")] : [.white.opacity(0.34), .white.opacity(0.12)], startPoint: .top, endPoint: .bottom))
                    .overlay { Image(systemName: "sun.max.fill").font(.system(size: 17, weight: .bold)).foregroundStyle(light ? Color(hex: "#8A5200") : .white.opacity(0.75)) }
                    .shadow(color: light ? Color(hex: "#FFD84D") : .clear, radius: 12)
                    .padding(5).rotation3DEffect(.degrees(light ? 16 : -16), axis: (x: 1, y: 0, z: 0))
            }
            .frame(width: 50, height: 72)
        }
        .buttonStyle(PressStyle()).help(light ? "Light off" : "Light on")
    }

    private func engraved(_ t: String) -> some View {
        Text(t).font(.system(size: 9.5, weight: .heavy)).tracking(2.4).opacity(0.6)
    }

    // MARK: status screen

    /// Everything worth checking in the last minute before a call.
    private var status: some View {
        let next = cal.events.first { $0.link != nil }
        return VStack(alignment: .leading, spacing: 9) {
            engraved("BEFORE THE CALL")
            VStack(spacing: 0) {
                line("Microphone", snd.micMuted ? "Muted" : "On", snd.micMuted ? "mic.slash.fill" : "mic.fill").contentShape(Rectangle()).onTapGesture { snd.toggleMic() }.help("Click to mute or unmute")
                line("Sound", snd.deviceName, SoundStore.symbol(for: snd.deviceName, bluetooth: false))
                line("Next call", next.map(\.title) ?? "None", "video.fill")
                if let next { line("Starts", QuickDate.short(next.start), "clock.fill") }
            }
            .padding(.horizontal, 13).padding(.vertical, 7)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(light ? Color.black.opacity(0.07) : .clear)
            .glassPanel(18)
            if let next, let link = next.link {
                Button { openOutside(link) } label: {
                    Label("Join \(next.service ?? "the call")", systemImage: "video.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(.black)
                        .frame(maxWidth: .infinity).frame(height: 34)
                        .background(LinearGradient(colors: [Color(hex: "#8DF7A9"), Color(hex: "#2BC75B")], startPoint: .top, endPoint: .bottom), in: Capsule())
                }
                .buttonStyle(PressStyle())
            }
        }
        .foregroundStyle(light ? .black : .white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func line(_ name: String, _ value: String, _ icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold)).frame(width: 18)
            Text(name).opacity(0.65)
            Spacer(minLength: 6)
            Text(value).lineLimit(1).truncationMode(.tail)
        }
        .font(.system(size: 12, weight: .bold)).frame(maxHeight: .infinity)
    }

    private func takePhoto() {
        flash = true
        withAnimation(.easeOut(duration: 0.5)) { flash = false }
        cam.snap { url in
            onMain {
                if let url {
                    TrayStore.shared.add([url])
                    NotchController.shared.showFlash(Flash(icon: "camera.fill", text: "Photo saved in your Tray", color: .green, wide: true), seconds: 3)
                } else {
                    NotchController.shared.showFlash(Flash(icon: "camera.fill", text: "Couldn't take a photo", color: .orange, wide: true), seconds: 3)
                }
            }
        }
    }
}

/// The four corners of a frame.
struct Brackets: Shape {
    var length: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        let corners: [(x: CGFloat, y: CGFloat, dx: CGFloat, dy: CGFloat)] = [(r.minX, r.minY, 1, 1), (r.maxX, r.minY, -1, 1), (r.maxX, r.maxY, -1, -1), (r.minX, r.maxY, 1, -1)]
        for c in corners {
            p.move(to: CGPoint(x: c.x + c.dx * length, y: c.y))
            p.addLine(to: CGPoint(x: c.x, y: c.y))
            p.addLine(to: CGPoint(x: c.x, y: c.y + c.dy * length))
        }
        return p
    }
}

/// A knurled lens ring with engraved numbers that rolls under your finger.
struct ZoomWheel: View {
    @Binding var value: Double
    var bright = false
    @Local private var from: Double? = nil
    private let perStep: CGFloat = 150

    var body: some View {
        Canvas { g, size in
            let mid = size.width / 2
            // Ridges sit closer together towards the edges, as they do on a round ring.
            for i in 0..<61 {
                let t = Double(i - 30) + (value * 12).truncatingRemainder(dividingBy: 1) * -1, a = t / 30 * .pi / 2
                guard abs(a) < .pi / 2 else { continue }
                let x = mid + CGFloat(sin(a)) * mid, shade = cos(a)
                g.fill(Path(CGRect(x: x - 1.6 * CGFloat(shade), y: 24, width: 3.2 * CGFloat(shade), height: size.height - 28)), with: .linearGradient(Gradient(colors: [Color.white.opacity(0.5 * shade), Color.white.opacity(0.12 * shade)]), startPoint: CGPoint(x: 0, y: 24), endPoint: CGPoint(x: 0, y: size.height)))
            }
            for i in 0...15 {
                let v = 1 + Double(i) * 0.1, x = mid + CGFloat(v - value) * perStep, k = 1 - abs(x - mid) / mid, major = i % 5 == 0
                guard k > 0 else { continue }
                g.fill(Path(CGRect(x: x - 0.6, y: major ? 13 : 16, width: 1.2, height: major ? 8 : 5)), with: .color(.white.opacity(0.8 * Double(k))))
                if major { g.draw(Text(String(format: "%.1f", v)).font(.system(size: 9.5, weight: .heavy)).foregroundColor(.white.opacity(Double(k))), at: CGPoint(x: x, y: 7)) }
            }
            g.fill(Path(CGRect(x: mid - 1, y: 12, width: 2, height: size.height - 14)), with: .color(Color(hex: "#FF5A3C")))
        }
        .padding(.horizontal, 6).padding(.vertical, 4)
        .background(.black.opacity(bright ? 0.6 : 0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.28), lineWidth: 1))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                if from == nil { from = value }
                let new = min(max(from! - Double(v.translation.width / perStep), 1), 2.5)
                if Int(new * 10) != Int(value * 10) { haptic() }
                value = new
            }
            .onEnded { _ in from = nil })
        .help("Drag to zoom")
        .accessibilityElement().accessibilityLabel("Zoom").accessibilityValue(String(format: "%.1f times", value))
        .accessibilityAdjustableAction { d in value = min(max(value + (d == .increment ? 0.1 : -0.1), 1), 2.5) }
    }
}

/// Only for the README pictures: nobody's real face, just someone drawn with a few shapes.
private struct SittingRoom: View {
    var body: some View {
        Canvas { g, size in
            let w = size.width, h = size.height
            func dot(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)) }
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [Color(hex: "#3B4F6B"), Color(hex: "#C98F6A")]), startPoint: .zero, endPoint: CGPoint(x: w, y: h)))
            let lights: [(x: CGFloat, y: CGFloat, r: CGFloat, c: String)] = [
                (0.1, 0.3, 26, "#FFD59A"), (0.22, 0.14, 16, "#FFE9C2"), (0.88, 0.26, 30, "#FFC37A"),
                (0.78, 0.1, 14, "#FFF0D0"), (0.94, 0.62, 20, "#FF9E6B"), (0.06, 0.66, 18, "#9FC3E8"),
            ]
            for l in lights { g.fill(dot(w * l.x, h * l.y, l.r, l.r), with: .color(Color(hex: l.c).opacity(0.4))) }
            let x = w * 0.5
            g.fill(dot(x, h * 1.18, w * 0.27, h * 0.42), with: .linearGradient(Gradient(colors: [Color(hex: "#5B6CFF"), Color(hex: "#3A3FA8")]), startPoint: CGPoint(x: x, y: h * 0.75), endPoint: CGPoint(x: x, y: h)))
            g.fill(dot(x, h * 0.41, w * 0.125, h * 0.27), with: .color(Color(hex: "#2B1B17")))
            g.fill(Path(roundedRect: CGRect(x: x - w * 0.04, y: h * 0.6, width: w * 0.08, height: h * 0.22), cornerRadius: 12), with: .color(Color(hex: "#C98A66")))
            g.fill(dot(x, h * 0.47, w * 0.098, h * 0.225), with: .linearGradient(Gradient(colors: [Color(hex: "#F0BA94"), Color(hex: "#D8996F")]), startPoint: CGPoint(x: x - 30, y: 0), endPoint: CGPoint(x: x + 40, y: h)))
            var fringe = Path()
            fringe.move(to: CGPoint(x: x - w * 0.105, y: h * 0.43))
            fringe.addQuadCurve(to: CGPoint(x: x + w * 0.105, y: h * 0.4), control: CGPoint(x: x - w * 0.02, y: h * 0.06))
            fringe.addQuadCurve(to: CGPoint(x: x - w * 0.105, y: h * 0.43), control: CGPoint(x: x + w * 0.02, y: h * 0.34))
            g.fill(fringe, with: .color(Color(hex: "#2B1B17")))
            for s in [CGFloat(-1), 1] { g.fill(dot(x + s * w * 0.037, h * 0.48, 3.1, 4.1), with: .color(Color(hex: "#2B1B17"))) }
            var smile = Path()
            smile.move(to: CGPoint(x: x - w * 0.034, y: h * 0.575))
            smile.addQuadCurve(to: CGPoint(x: x + w * 0.034, y: h * 0.575), control: CGPoint(x: x, y: h * 0.645))
            g.stroke(smile, with: .color(Color(hex: "#8E3B2E")), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
        }
    }
}

struct CameraScene: View {
    @ObservedObject var cam = CameraModel.shared

    var body: some View {
        ZStack {
            AuroraBackground(colors: ["#8FA3C8", "#5C74FF", "#C88FB5"].map { Color(hex: $0) }, intensity: 0.45)
            if cam.light {
                RadialGradient(colors: [.white, Color(hex: "#FFF6E6")], center: .center, startRadius: 100, endRadius: 600).transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: cam.light)
    }
}
