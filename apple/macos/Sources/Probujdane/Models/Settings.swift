import Foundation
import Combine

/// Начин на четене: „Превъртане“ (както досега) или „Книга“ — страница по страница,
/// като в iBooks.
enum ReadingMode: String, CaseIterable, Identifiable {
    case scroll
    case book

    var id: String { rawValue }
    var title: String {
        switch self {
        case .scroll: return "Превъртане"
        case .book: return "Книга"
        }
    }
}

/// Настройки (UserDefaults) — същия ключ като Android SharedPreferences.
@MainActor
final class AppSettings: ObservableObject {

    static let textSizeKey = "bg.uzunov.probujdane.textsize"
    static let defaultTextSize = 14
    static let textSizes: [Int] = [8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30]

    @Published var textSize: Int {
        didSet {
            guard textSize != oldValue else { return }
            UserDefaults.standard.set(String(textSize), forKey: Self.textSizeKey)
        }
    }

    static let readingModeKey = "bg.uzunov.probujdane.readingmode"
    static let twoPageKey = "bg.uzunov.probujdane.twopage"

    /// „Превъртане“ или „Книга“.
    @Published var readingMode: ReadingMode {
        didSet {
            guard readingMode != oldValue else { return }
            UserDefaults.standard.set(readingMode.rawValue, forKey: Self.readingModeKey)
        }
    }

    /// В режим „Книга“ на iPad/Mac: две страници една до друга.
    @Published var twoPage: Bool {
        didSet {
            guard twoPage != oldValue else { return }
            UserDefaults.standard.set(twoPage, forKey: Self.twoPageKey)
        }
    }

    // Стари ключове (преди 25.12.2026) — миграция
    static let oldTextSizeKey = "com.grigorov.asparuh.probujdane.textsize"
    static let oldVariantKey = "com.grigorov.asparuh.probujdane.preferredVariant"

    /// Последно използван вариант за беседа (не е в Android, но е удобно).
    @Published var preferredVariant: Int {
        didSet { UserDefaults.standard.set(preferredVariant, forKey: "bg.uzunov.probujdane.preferredVariant") }
    }

    init() {
        // миграция от старите ключове
        if UserDefaults.standard.string(forKey: Self.textSizeKey) == nil,
           let old = UserDefaults.standard.string(forKey: Self.oldTextSizeKey) {
            UserDefaults.standard.set(old, forKey: Self.textSizeKey)
            UserDefaults.standard.removeObject(forKey: Self.oldTextSizeKey)
        }
        let stored = UserDefaults.standard.string(forKey: Self.textSizeKey)
        let parsed = stored.flatMap { Int($0) } ?? Self.defaultTextSize
        textSize = Self.textSizes.contains(parsed) ? parsed : Self.defaultTextSize
        var variant = UserDefaults.standard.integer(forKey: "bg.uzunov.probujdane.preferredVariant")
        if variant == 0 { variant = UserDefaults.standard.integer(forKey: Self.oldVariantKey) }
        if variant != 0 { UserDefaults.standard.set(variant, forKey: "bg.uzunov.probujdane.preferredVariant") }
        preferredVariant = variant == 2 ? 2 : 1
        readingMode = ReadingMode(rawValue: UserDefaults.standard.string(forKey: Self.readingModeKey) ?? "scroll") ?? .scroll
        twoPage = UserDefaults.standard.bool(forKey: Self.twoPageKey)
    }

    /// Презарежда настройките от UserDefaults (след възстановяване на резервно копие).
    func reloadFromDefaults() {
        let d = UserDefaults.standard
        let parsed = Int(d.string(forKey: Self.textSizeKey) ?? "") ?? Self.defaultTextSize
        let ts = Self.textSizes.contains(parsed) ? parsed : Self.defaultTextSize
        if ts != textSize { textSize = ts }
        let rm = ReadingMode(rawValue: d.string(forKey: Self.readingModeKey) ?? "scroll") ?? .scroll
        if rm != readingMode { readingMode = rm }
        let tp = d.bool(forKey: Self.twoPageKey)
        if tp != twoPage { twoPage = tp }
        let v = d.integer(forKey: "bg.uzunov.probujdane.preferredVariant")
        let pv = v == 2 ? 2 : 1
        if pv != preferredVariant { preferredVariant = pv }
    }
}
