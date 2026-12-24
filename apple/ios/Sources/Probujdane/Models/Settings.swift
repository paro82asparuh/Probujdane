import Foundation
import Combine

/// Настройки (UserDefaults) — същия ключ като Android SharedPreferences.
@MainActor
final class AppSettings: ObservableObject {

    static let textSizeKey = "com.grigorov.asparuh.probujdane.textsize"
    static let defaultTextSize = 14
    static let textSizes: [Int] = [8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30]

    @Published var textSize: Int {
        didSet {
            guard textSize != oldValue else { return }
            UserDefaults.standard.set(String(textSize), forKey: Self.textSizeKey)
        }
    }

    /// Последно използван вариант за беседа (не е в Android, но е удобно).
    @Published var preferredVariant: Int {
        didSet { UserDefaults.standard.set(preferredVariant, forKey: "com.grigorov.asparuh.probujdane.preferredVariant") }
    }

    init() {
        let stored = UserDefaults.standard.string(forKey: Self.textSizeKey)
        let parsed = stored.flatMap { Int($0) } ?? Self.defaultTextSize
        textSize = Self.textSizes.contains(parsed) ? parsed : Self.defaultTextSize
        let variant = UserDefaults.standard.integer(forKey: "com.grigorov.asparuh.probujdane.preferredVariant")
        preferredVariant = variant == 2 ? 2 : 1
    }
}
