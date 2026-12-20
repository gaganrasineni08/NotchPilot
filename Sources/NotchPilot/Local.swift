import SwiftUI

/// Drop-in replacement for `@State`. The macOS 27 SDK implements `@State` as a macro, and
/// Command Line Tools ship no SwiftUI macro plugin, so we use a StateObject-backed box instead.
final class LocalBox<T>: ObservableObject {
    @Published var value: T
    init(_ v: T) { value = v }
}

@propertyWrapper
struct Local<T>: DynamicProperty {
    @StateObject private var box: LocalBox<T>
    init(wrappedValue: T) { _box = StateObject(wrappedValue: LocalBox(wrappedValue)) }
    var wrappedValue: T {
        get { box.value }
        nonmutating set { box.value = newValue }
    }
    var projectedValue: Binding<T> {
        Binding(get: { box.value }, set: { box.value = $0 })
    }
}

/// Runs UI work on the main actor from any context.
func onMain(_ block: @escaping @MainActor () -> Void) {
    if Thread.isMainThread {
        MainActor.assumeIsolated { block() }
    } else {
        DispatchQueue.main.async { MainActor.assumeIsolated { block() } }
    }
}
