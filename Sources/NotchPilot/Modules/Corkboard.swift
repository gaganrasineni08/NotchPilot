import SwiftUI
import AppKit

// The To-dos tab is a wall of coloured glass notes. Tick one off and it falls away.

enum NoteStyle {
    static let colors = ["#FFC22E", "#FF5C8D", "#3FB4FF", "#45CF6A", "#FF9040", "#9B6BFF"].map { Color(hex: $0) }
    static func font(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight, design: .rounded) }
}

struct TodosView: View {
    @ObservedObject var store = TodoStore.shared
    @Local private var draft = ""

    private var done: Int { store.items.filter(\.done).count }

    /// Open items first, the ones with a time in time order, finished ones last.
    private var sorted: [Todo] {
        store.items.enumerated().sorted { a, b in
            if a.element.done != b.element.done { return !a.element.done }
            let x = a.element.due ?? .distantFuture, y = b.element.due ?? .distantFuture
            return x == y ? a.offset < b.offset : x < y
        }.map(\.element)
    }

    var body: some View {
        HStack(spacing: 20) {
            pad.frame(width: 244).stagger(0)
            if store.items.isEmpty { empty.stagger(1) } else { wall.stagger(1) }
        }
    }

    // MARK: where new notes are written

    private var pad: some View {
        let hit = QuickDate.parse(draft), ink = Color.white
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("New note").font(NoteStyle.font(16))
                Spacer()
                if !store.items.isEmpty { Text("\(store.items.count - done) to go").font(NoteStyle.font(13)).opacity(0.85).contentTransition(.numericText()) }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14).frame(height: 35)
            .background(LinearGradient(colors: [Color(hex: "#FF6A5A").opacity(0.75), Color(hex: "#FF6A5A").opacity(0.45)], startPoint: .top, endPoint: .bottom))
            VStack(alignment: .leading, spacing: 0) {
                TextField("", text: $draft, prompt: Text("Call Mom at 5pm").foregroundColor(ink.opacity(0.35)))
                    .textFieldStyle(.plain).font(NoteStyle.font(18)).foregroundStyle(ink)
                    .onSubmit(add)
                    .frame(height: 32).padding(.top, 7)
                Group {
                    if let hit { Label(QuickDate.short(hit.date), systemImage: "bell.fill").foregroundStyle(Color(hex: "#FFD24D")) }
                    else { Text("Add a time and I'll remind you").foregroundStyle(ink.opacity(0.5)) }
                }
                .font(NoteStyle.font(13)).frame(height: 28)
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    slip("Add", "plus", Color(hex: "#FF6A5A").opacity(0.8), .white, add).disabled(draft.isEmpty).opacity(draft.isEmpty ? 0.45 : 1)
                    if done > 0 { slip("Clear \(done)", "checkmark", ink.opacity(0.12), ink) { withAnimation(.spring(response: 0.45)) { store.clearDone() } }.help("Take the finished notes down") }
                }
                .padding(.bottom, 12)
            }
            .padding(.horizontal, 14)
        }
        .glassPanel(20)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: hit?.date)
    }

    private func slip(_ title: String, _ icon: String, _ fill: Color, _ fg: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.system(size: 11.5, weight: .bold)).foregroundStyle(fg).lineLimit(1).fixedSize()
                .padding(.horizontal, 10).frame(height: 27).background(fill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(PressStyle())
    }

    private func add() {
        guard !draft.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.65)) { store.add(draft) }
        draft = ""
    }

    // MARK: notes

    private var wall: some View {
        GeometryReader { g in
            let n = sorted.count, rows = n > 4 ? 2 : 1, columns = (n + rows - 1) / rows
            let gap: CGFloat = 14, room = (g.size.width - gap * CGFloat(max(columns - 1, 0)) - 12) / CGFloat(max(columns, 1))
            let size = CGSize(width: min(max(room, 132), rows == 1 ? 196 : 186), height: rows == 1 ? 158 : 88)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: Array(repeating: GridItem(.fixed(size.height), spacing: 13), count: rows), spacing: gap) {
                    ForEach(sorted) { t in
                        StickyNote(todo: t, size: size)
                            .transition(.asymmetric(insertion: .scale(scale: 1.7).combined(with: .opacity), removal: .offset(y: 150).combined(with: .opacity)))
                    }
                }
                .padding(.horizontal, 6)
                .frame(minHeight: g.size.height)
                .animation(.spring(response: 0.5, dampingFraction: 0.74), value: sorted)
            }
            .scrollClipDisabled()
        }
    }

    private var empty: some View {
        HStack(spacing: 34) {
            ZStack {
                blank(3).rotationEffect(.degrees(-11)).offset(x: -26, y: 6)
                blank(1).rotationEffect(.degrees(8)).offset(x: 24, y: 2)
                blank(0).overlay { Text("All clear!").font(NoteStyle.font(22, .heavy)) }.rotationEffect(.degrees(-3))
            }
            .frame(width: 210)
            VStack(alignment: .leading, spacing: 3) {
                Text("Nothing to do").font(NoteStyle.font(24))
                Text("Write a note and press Return.\nPut a time in it and you'll be reminded.").font(NoteStyle.font(14)).opacity(0.8)
            }
            .shadow(color: .black.opacity(0.4), radius: 3, y: 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func blank(_ i: Int) -> some View { NotePane(color: NoteStyle.colors[i], radius: 20).frame(width: 136, height: 132) }
}

/// A small pane of coloured glass.
struct NotePane: View {
    var color: Color
    var radius: CGFloat = 16
    var bright = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(LinearGradient(colors: [color.opacity(bright ? 0.8 : 0.62), color.opacity(bright ? 0.52 : 0.34)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.1), .white.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
    }
}

struct StickyNote: View {
    var todo: Todo
    var size: CGSize
    @ObservedObject var store = TodoStore.shared
    @Local private var hover = false
    @Local private var peel = false

    // Same note, same colour, every time.
    private var color: Color { NoteStyle.colors[Int(todo.id.uuid.0) % NoteStyle.colors.count] }

    var body: some View {
        sheet
            .overlay(alignment: .topTrailing) {
                if hover {
                    IconButton(icon: "xmark", help: "Throw it away", size: 9, color: .white.opacity(0.8)) { withAnimation(.spring(response: 0.45)) { store.remove(todo) } }.padding(2)
                }
            }
            .scaleEffect(hover ? 1.06 : 1)
            .rotation3DEffect(.degrees(peel ? -75 : 0), axis: (x: 1, y: 0.2, z: 0), anchor: .top, perspective: 0.6)
            .offset(y: peel ? 46 : 0).opacity(peel ? 0 : 1)
            .contentShape(Rectangle())
            .onTapGesture(perform: tick)
            .onHover { hover = $0 }
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: hover)
            .zIndex(hover ? 1 : 0)
            .help(todo.text)
            .accessibilityElement(children: .ignore).accessibilityLabel(todo.text).accessibilityAddTraits(todo.done ? [.isButton, .isSelected] : .isButton)
    }

    private var sheet: some View {
        let small = size.height < 120, text: CGFloat = small ? (todo.text.count > 34 ? 12 : 14) : (todo.text.count > 50 ? 15 : 19)
        return VStack(alignment: .leading, spacing: 0) {
            Text(todo.text).font(NoteStyle.font(text)).strikethrough(todo.done, color: .white.opacity(0.6)).lineLimit(small ? 2 : 4)
                .foregroundStyle(.white.opacity(todo.done ? 0.6 : 1)).shadow(color: .black.opacity(0.25), radius: 2, y: 1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            if let due = todo.due, !todo.done {
                Label(todo.overdue ? "Overdue, \(QuickDate.short(due))" : QuickDate.short(due), systemImage: todo.overdue ? "exclamationmark.circle.fill" : "bell.fill").minimumScaleFactor(0.75)
                    .font(.system(size: 10, weight: .heavy)).lineLimit(1)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7).frame(height: 18)
                    .background(todo.overdue ? Color(hex: "#E5322D") : .black.opacity(0.22), in: Capsule())
            }
        }
        .padding(.horizontal, 12).padding(.top, 9).padding(.bottom, 9)
        .frame(width: size.width, height: size.height)
        .background { NotePane(color: color, bright: hover).saturation(todo.done ? 0.4 : 1).opacity(todo.done ? 0.65 : 1) }
        .overlay(alignment: .bottomTrailing) {
            if todo.done { Image(systemName: "checkmark.circle.fill").font(.system(size: 22, weight: .bold)).foregroundStyle(.white.opacity(0.9)).padding(9) }
        }
    }

    private func tick() {
        haptic()
        withAnimation(.easeIn(duration: 0.24)) { peel = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
            store.toggle(todo)
            withAnimation(.spring(response: 0.5, dampingFraction: 0.65)) { peel = false }
        }
    }
}
