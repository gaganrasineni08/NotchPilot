import SwiftUI
import AppKit

// The Calendar tab is an airport departures board: your next events rattle into place on split flaps,
// with the time, the gate (Meet, Zoom…) and how long you have left.

private let flapAmber = Color(hex: "#FFC933")
private let flapInk = Color(hex: "#FFF6E0")

struct CalendarView: View {
    @ObservedObject var cal = CalendarStore.shared
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var c = NotchController.shared

    var body: some View {
        HStack(spacing: 12) {
            FlipDate(showMonth: c.bodySize.width <= 860).frame(width: 164).stagger(0)
            if c.bodySize.width > 860 { MonthGrid().padding(12).modifier(BoardPlate()).frame(width: 232).stagger(1) }
            board.stagger(2)
        }
        .onDisappear { if cal.monthOffset != 0 { cal.monthOffset = 0 } }
    }

    @ViewBuilder private var board: some View {
        VStack(spacing: 9) {
            if cal.access == nil {
                VStack(spacing: 7) {
                    Text("CHECK-IN IS OPEN").font(.system(size: 19, weight: .black, design: .monospaced)).foregroundStyle(flapAmber)
                    Text("Your next events appear here, with a Join button for video calls.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                    PillButton(title: "Show my calendar", icon: "airplane.departure", color: flapAmber) { cal.start(ask: true) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if cal.access == false {
                VStack(spacing: 7) {
                    Text("GATE CLOSED").font(.system(size: 19, weight: .black, design: .monospaced)).foregroundStyle(flapAmber)
                    Text("Calendar access is off. Switch it on under Privacy & Security → Calendars.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                    PillButton(title: "Open System Settings", icon: "gearshape.fill", color: flapAmber) {
                        openOutside(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                TimelineView(.everyMinute) { ctx in DepartureBoard(events: Array(cal.events.prefix(5)), now: ctx.date) }
                QuickAdd()
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .modifier(BoardPlate())
    }
}

/// The pane of glass the flaps sit in.
struct BoardPlate: ViewModifier {
    func body(content: Content) -> some View { content.frame(maxWidth: .infinity, maxHeight: .infinity).glassPanel(18) }
}

// MARK: - Big flip date

struct FlipDate: View {
    var showMonth = true

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            let d = ctx.date, day = String(format: "%02d", Calendar.current.component(.day, from: d))
            VStack(spacing: 8) {
                Text(d.formatted(.dateTime.weekday(.wide)).uppercased()).font(.system(size: 14, weight: .heavy)).tracking(2.4).foregroundStyle(flapAmber)
                HStack(spacing: 5) { ForEach(Array(day.enumerated()), id: \.offset) { i, ch in BigFlap(text: String(ch), delay: 0.15 + Double(i) * 0.12) } }
                VStack(spacing: 1) {
                    Text(showMonth ? d.formatted(.dateTime.month(.wide).year()).uppercased() : "WEEK \(Calendar.current.component(.weekOfYear, from: d))").font(.system(size: 11.5, weight: .heavy)).tracking(1.2)
                    Text(Self.left(d)).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
                }
                .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    static func left(_ d: Date) -> String {
        let c = Calendar.current
        guard let year = c.dateInterval(of: .year, for: d) else { return "" }
        let n = (c.dateComponents([.day], from: c.startOfDay(for: d), to: year.end).day ?? 1) - 1
        return n == 0 ? "last day of the year" : n == 1 ? "1 day left" : "\(n) days left"
    }
}

/// One large flap that falls open when the tab appears.
struct BigFlap: View {
    var text: String
    var delay: Double
    var size = CGSize(width: 76, height: 112)
    @Local private var open = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size.width * 0.12, style: .continuous)
        let card = Text(text).font(.system(size: size.height * 0.93, weight: .black).width(.condensed)).foregroundStyle(flapInk)
            .frame(width: size.width, height: size.height)
            .background(LinearGradient(stops: [.init(color: .white.opacity(0.28), location: 0), .init(color: .white.opacity(0.14), location: 0.49),
                                               .init(color: .white.opacity(0.07), location: 0.5), .init(color: .white.opacity(0.17), location: 1)], startPoint: .top, endPoint: .bottom))
            .clipShape(shape)
        ZStack {
            card.mask(alignment: .bottom) { Rectangle().frame(height: size.height / 2) }
            card.mask(alignment: .top) { Rectangle().frame(height: size.height / 2) }
                .rotation3DEffect(.degrees(open ? 0 : 88), axis: (x: 1, y: 0, z: 0), anchor: .center, perspective: 0.4)
            Rectangle().fill(Color.black.opacity(0.4)).frame(height: 1.5)
            HStack { Capsule().fill(.white.opacity(0.5)).frame(width: 3, height: 13); Spacer(); Capsule().fill(.white.opacity(0.5)).frame(width: 3, height: 13) }.padding(.horizontal, -1)
        }
        .frame(width: size.width, height: size.height)
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .onAppear { withAnimation(.interpolatingSpring(stiffness: 120, damping: 9).delay(delay)) { open = true } }
        .onChange(of: text) { _, _ in
            open = false
            withAnimation(.interpolatingSpring(stiffness: 120, damping: 9)) { open = true }
        }
    }
}

// MARK: - Board

struct DepartureBoard: View {
    var events: [MeetingEvent]
    var now: Date
    @Local private var progress = 0.0

    struct Line { var text: String; var colors: [Color] }

    /// Cells per column. Times need two more where the clock says AM and PM.
    private static let ampm = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") ?? false
    private static let timeCells = ampm ? 7 : 5, gateCells = 6, statusCells = 9

    var body: some View {
        GeometryReader { g in
            let cell: CGFloat = 13.2, gaps: CGFloat = 3 * 9 + 13
            let title = max(Int((g.size.width - gaps) / cell) - Self.timeCells - Self.gateCells - Self.statusCells, 8)
            let rowHeight = (g.size.height - 17) / 5
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    head("TIME", 13, Self.timeCells, cell); head("EVENT", 9, title, cell); head("GATE", 9, Self.gateCells, cell); head("STATUS", 9, Self.statusCells, cell)
                }
                .frame(height: 17, alignment: .top)
                FlapCells(progress: progress, rows: rows(title), columns: [Self.timeCells, title, Self.gateCells, Self.statusCells], dots: events.map(\.color), cell: cell)
                    .overlay {
                        VStack(spacing: 0) {
                            ForEach(0..<5, id: \.self) { i in
                                Color.clear.contentShape(Rectangle()).frame(height: rowHeight)
                                    .onTapGesture { if i < events.count { open(events[i]) } }
                                    .help(i < events.count ? tip(events[i]) : "")
                            }
                        }
                    }
            }
        }
        .onAppear { rattle() }
        .onChange(of: events.map(\.id)) { _, _ in rattle() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(events.map { "\($0.title), \(QuickDate.short($0.start))" }.joined(separator: ". "))
    }

    private func rattle() {
        progress = 0
        withAnimation(.linear(duration: 1.7).delay(0.1)) { progress = 1 }
    }

    private func head(_ t: String, _ before: CGFloat, _ cells: Int, _ cell: CGFloat) -> some View {
        Text(t).font(.system(size: 9, weight: .heavy)).tracking(1.5).foregroundStyle(.white.opacity(0.45))
            .frame(width: CGFloat(cells) * cell, alignment: .leading).padding(.leading, before)
    }

    private func rows(_ title: Int) -> [[Line]] {
        (0..<5).map { i in
            guard i < events.count else {
                let note = events.isEmpty && i == 1 ? "NOTHING SCHEDULED" : (events.isEmpty && i == 2 ? "ENJOY YOUR WEEK" : "")
                return [Line(text: "", colors: [flapAmber]), Line(text: note, colors: [flapInk]), Line(text: "", colors: [flapInk]), Line(text: "", colors: [flapInk])]
            }
            let e = events[i], st = status(e)
            var t = e.allDay ? "ALLDAY" : e.start.formatted(date: .omitted, time: .shortened).uppercased().replacingOccurrences(of: "\u{202F}", with: "").replacingOccurrences(of: " ", with: "")
            if t.count < Self.timeCells { t = String(repeating: " ", count: Self.timeCells - t.count) + t }
            return [Line(text: t, colors: [flapAmber]), Line(text: e.title.uppercased(), colors: [flapInk]),
                    Line(text: (e.service ?? (e.link == nil ? "" : "CALL")).uppercased(), colors: [Color(hex: "#7FD4FF")]), Line(text: st.0, colors: [st.1])]
        }
    }

    private func status(_ e: MeetingEvent) -> (String, Color) {
        let m = Int((e.start.timeIntervalSince(now) / 60).rounded(.up)), green = Color(hex: "#5BF08A")
        if e.allDay { return (Calendar.current.isDateInToday(e.start) ? "TODAY" : e.start.formatted(.dateTime.weekday(.abbreviated).day()).uppercased(), flapInk) }
        if m <= 0 { return (e.link == nil ? "NOW" : "BOARDING", green) }
        if m < 60 { return ("IN \(m) MIN", m <= 15 ? Color(hex: "#FF7A5C") : green) }
        if Calendar.current.isDateInToday(e.start) { return ("IN \(m / 60)H \(m % 60)M", flapInk) }
        if Calendar.current.isDateInTomorrow(e.start) { return ("TOMORROW", flapInk) }
        return (e.start.formatted(.dateTime.weekday(.abbreviated).day()).uppercased(), flapInk.opacity(0.75))
    }

    private func open(_ e: MeetingEvent) {
        if let l = e.link { openOutside(l); return }
        if let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") { launchApp(u) }
    }

    private func tip(_ e: MeetingEvent) -> String {
        "\(e.title), \(QuickDate.short(e.start))\(e.link == nil ? ". Click to open Calendar" : ". Click to join \(e.service ?? "the call")")"
    }
}

/// All the flaps in one drawing. While `progress` runs from 0 to 1 the letters flick through and lock in, left to right.
struct FlapCells: View, Animatable {
    var progress: Double
    var rows: [[DepartureBoard.Line]]
    var columns: [Int]
    var dots: [Color]
    var cell: CGFloat
    var animatableData: Double { get { progress } set { progress = newValue } }

    private static let wheel = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")

    var body: some View {
        Canvas { g, size in
            let h = size.height / CGFloat(max(rows.count, 1)), flap = CGSize(width: cell - 1.4, height: min(h - 3.5, 23)), total = columns.reduce(0, +)
            var glyphs: [String: GraphicsContext.ResolvedText] = [:]
            let top = Gradient(colors: [.white.opacity(0.17), .white.opacity(0.1)]), low = Color.white.opacity(0.055), beat = Int(progress * 34)
            for (r, row) in rows.enumerated() {
                let y = CGFloat(r) * h + (h - flap.height) / 2
                if r < dots.count {
                    let dot = Path(ellipseIn: CGRect(x: 1, y: y + flap.height / 2 - 3, width: 6, height: 6))
                    var glow = g
                    glow.addFilter(.shadow(color: dots[r], radius: 4))
                    glow.fill(dot, with: .color(dots[r]))
                }
                var x: CGFloat = 13, index = 0
                for (ci, line) in row.enumerated() {
                    let chars = Array(line.text.count > columns[ci] ? String(line.text.prefix(columns[ci] - 1)) + "." : line.text)
                    for k in 0..<columns[ci] {
                        let box = CGRect(x: x, y: y, width: flap.width, height: flap.height)
                        g.fill(Path(roundedRect: box, cornerRadius: 2.2), with: .linearGradient(top, startPoint: CGPoint(x: 0, y: box.minY), endPoint: CGPoint(x: 0, y: box.midY)))
                        g.fill(Path(CGRect(x: box.minX, y: box.midY, width: box.width, height: box.height / 2 - 1)), with: .color(low))
                        let locked = progress >= 0.12 + 0.8 * (Double(index) / Double(total) * 0.72 + Double(r) / Double(rows.count) * 0.28)
                        var ch: Character = k < chars.count ? chars[k] : " "
                        if !locked { ch = Self.wheel[abs((beat &* 7) &+ index &* 13 &+ r &* 5) % Self.wheel.count] }
                        if ch != " " {
                            let color = line.colors[0], key = "\(ch)\(ci)\(r)\(locked)"
                            let t: GraphicsContext.ResolvedText
                            if let hit = glyphs[key] { t = hit } else {
                                t = g.resolve(Text(String(ch)).font(.system(size: 14.5, weight: .bold, design: .monospaced)).foregroundColor(color.opacity(locked ? 1 : 0.45)))
                                glyphs[key] = t
                            }
                            g.draw(t, at: CGPoint(x: box.midX, y: box.midY), anchor: .center)
                        }
                        g.fill(Path(CGRect(x: box.minX, y: box.midY - 0.5, width: box.width, height: 1)), with: .color(.black.opacity(0.35)))
                        x += cell
                        index += 1
                    }
                    x += 9
                }
            }
        }
    }
}

// MARK: - Month

struct MonthGrid: View {
    @ObservedObject var cal = CalendarStore.shared

    private var month: Date {
        let c = Calendar.current
        let start = c.date(from: c.dateComponents([.year, .month], from: Date()))!
        return c.date(byAdding: .month, value: cal.monthOffset, to: start)!
    }

    private var days: [Date?] {
        let c = Calendar.current
        let count = c.range(of: .day, in: .month, for: month)!.count
        let lead = (c.component(.weekday, from: month) - c.firstWeekday + 7) % 7
        return Array(repeating: nil, count: lead) + (0..<count).map { c.date(byAdding: .day, value: $0, to: month) }
    }

    var body: some View {
        let all = days
        let rows = (all.count + 6) / 7
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
        let first = Calendar.current.firstWeekday - 1
        VStack(spacing: 4) {
            HStack(spacing: 2) {
                Text(month.formatted(.dateTime.month(cal.monthOffset == 0 ? .wide : .abbreviated).year()).uppercased()).font(.system(size: 11.5, weight: .heavy)).tracking(0.8).contentTransition(.numericText())
                Spacer()
                if cal.monthOffset != 0 { Chip(title: "Today", height: 18) { withAnimation { cal.monthOffset = 0 } } }
                IconButton(icon: "chevron.left", size: 9) { withAnimation { cal.monthOffset -= 1 } }.frame(height: 18)
                IconButton(icon: "chevron.right", size: 9) { withAnimation { cal.monthOffset += 1 } }.frame(height: 18)
            }
            .frame(height: 18)
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(symbols[(i + first) % 7]).font(.system(size: 9, weight: .heavy)).foregroundStyle(flapAmber.opacity(0.7)).frame(maxWidth: .infinity)
                }
            }
            VStack(spacing: 0) {
                ForEach(0..<rows, id: \.self) { r in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { k in
                            let i = r * 7 + k
                            cell(i < all.count ? all[i] : nil).frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private func cell(_ d: Date?) -> some View {
        if let d {
            let c = Calendar.current, today = c.isDateInToday(d)
            Text(d.formatted(.dateTime.day())).font(.system(size: 11.5, weight: today ? .black : .semibold, design: .monospaced))
                .foregroundStyle(today ? .black : flapInk.opacity(d < c.startOfDay(for: Date()) ? 0.32 : 0.92))
                .frame(width: 24, height: 19)
                .background(today ? AnyShapeStyle(LinearGradient(colors: [Color(hex: "#FFDD6B"), Color(hex: "#FFB300")], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(.clear),
                            in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(alignment: .bottom) { Circle().fill(cal.hasEvents(on: d) && !today ? flapAmber : .clear).frame(width: 3.5, height: 3.5).offset(y: 1.5) }
        } else {
            Color.clear
        }
    }
}

/// Type an event the way you'd say it.
struct QuickAdd: View {
    @ObservedObject var cal = CalendarStore.shared
    @Local private var text = ""

    var body: some View {
        let hit = QuickDate.parse(text)
        HStack(spacing: 8) {
            Image(systemName: "airplane.departure").font(.system(size: 12, weight: .bold)).foregroundStyle(flapAmber)
            TextField("Schedule something:  Dentist Friday 4pm", text: $text).textFieldStyle(.plain).font(.system(size: 12.5, weight: .medium)).onSubmit(add)
            if let hit {
                Text(QuickDate.short(hit.date).uppercased()).font(.system(size: 10.5, weight: .heavy, design: .monospaced)).foregroundStyle(.black)
                    .padding(.horizontal, 8).frame(height: 20).background(flapAmber, in: RoundedRectangle(cornerRadius: 4))
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else if !text.isEmpty {
                Text("Say when, like “tomorrow 9am”").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.45))
            }
        }
        .padding(.horizontal, 11).frame(height: 30)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: hit?.date)
    }

    private func add() {
        guard let hit = QuickDate.parse(text) else { return }
        let problem = cal.quickAdd(hit)
        if problem == nil { text = "" }
        onMain {
            NotchController.shared.showFlash(Flash(icon: problem == nil ? "calendar.badge.checkmark" : "exclamationmark.triangle.fill",
                                                   text: problem ?? "Added for \(QuickDate.short(hit.date))",
                                                   color: problem == nil ? .green : .orange, wide: true), seconds: 3)
        }
    }
}

/// A terminal at night: dark steel under warm ceiling lights.
