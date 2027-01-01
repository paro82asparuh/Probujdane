import SwiftUI

/// Отместване на съдържанието в ScrollView — за скриване/показване на контролите
/// при четене (скрол надолу ги скрива, скрол нагоре ги показва).
struct ReaderScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

extension View {
    /// Маркер, който записва отместването на съдържанието в `ReaderScrollOffsetKey`.
    func readerScrollMarker(space: String) -> some View {
        background(
            GeometryReader { geo in
                Color.clear.preference(key: ReaderScrollOffsetKey.self,
                                       value: geo.frame(in: .named(space)).minY)
            }
        )
    }

    /// Скрива/показва навигационната лента (и таб бара на iOS).
    /// В режим „Книга“ на iOS таб барът е винаги скрит (като в iBooks), а горната
    /// лента се скрива/показва според `visible`.
    func readerChrome(visible: Bool) -> some View {
        modifier(ReaderChromeModifier(visible: visible))
    }
}

private struct ReaderChromeModifier: ViewModifier {
    let visible: Bool
    @EnvironmentObject private var settings: AppSettings

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if settings.readingMode == .book {
            content
                .toolbar(.hidden, for: .tabBar)
                .toolbar(visible ? .visible : .hidden, for: .navigationBar)
        } else {
            content
                .toolbar(visible ? .visible : .hidden, for: .navigationBar)
                .toolbar(visible ? .visible : .hidden, for: .tabBar)
        }
        #else
        content.toolbar(visible ? .visible : .hidden, for: .windowToolbar)
        #endif
    }
}

/// Скрол надолу скрива контролите, скрол нагоре ги показва.
struct ReaderScrollTracker: ViewModifier {
    @Binding var visible: Bool
    @State private var lastY: CGFloat?

    func body(content: Content) -> some View {
        content.onPreferenceChange(ReaderScrollOffsetKey.self) { y in
            defer { lastY = y }
            guard let last = lastY else { return }
            let delta = y - last
            if delta < -24, visible {
                withAnimation(.easeOut(duration: 0.18)) { visible = false }
            } else if delta > 24, !visible {
                withAnimation(.easeOut(duration: 0.18)) { visible = true }
            }
        }
    }
}

extension View {
    /// Проследява скрола и управлява видимостта на контролите.
    func readerScrollTracking(visible: Binding<Bool>) -> some View {
        modifier(ReaderScrollTracker(visible: visible))
    }
}
