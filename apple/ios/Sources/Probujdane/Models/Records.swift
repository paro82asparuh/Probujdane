import Foundation

// MARK: - Беседи

/// Типовете беседи — същите номера като Android `MainActivity` константите.
enum BesediType: Int, CaseIterable, Identifiable, Hashable, Codable {
    case nedelni = 1
    case ook = 2
    case mok = 3
    case utrinni = 4
    case syborni = 5
    case mladejkiSyborni = 6
    case rilski = 7
    case poslednotoSlovo = 8
    case predSestrite = 9
    case predRykovoditelite = 10
    case izvynredni = 11
    case klasNaDobrodetelite = 12

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .nedelni: return "Неделни Беседи (Сила и Живот)"
        case .ook: return "Общ окултен клас"
        case .mok: return "Младежки окултен клас (Специален Окултен Клас)"
        case .utrinni: return "Утринни Слова"
        case .syborni: return "Съборни Беседи"
        case .mladejkiSyborni: return "Младежки събори"
        case .rilski: return "Рилски беседи"
        case .poslednotoSlovo: return "Последното слово"
        case .predSestrite: return "Беседи пред сестрите"
        case .predRykovoditelite: return "Беседи пред ръководителите"
        case .izvynredni: return "Извънредни беседи"
        case .klasNaDobrodetelite: return "Клас на Добродетелите"
        }
    }

    /// Стойността в колоните `Type_1..Type_4` на `besedi_sqlite.db`
    /// (точно както `BesediListActivity.setBesediTypeCyrillic()`; пази и оригиналната
    /// правописна особеност „Утрини“).
    var dbType: String {
        switch self {
        case .nedelni: return "Неделни беседи"
        case .ook: return "Общ Окултен клас"
        case .mok: return "Младежки окултен клас"
        case .utrinni: return "Утрини Слова"
        case .syborni: return "Съборни беседи"
        case .mladejkiSyborni: return "Младежки събори"
        case .rilski: return "Рилски беседи"
        case .poslednotoSlovo: return "Последното Слово"
        case .predSestrite: return "Беседи пред сестрите"
        case .predRykovoditelite: return "Беседи пред ръководителите"
        case .izvynredni: return "Извънредни беседи"
        case .klasNaDobrodetelite: return "Клас на Добродетелите"
        }
    }

    /// Първите пет типа са в главното меню на „Беседи“, останалите — в „Други беседи“.
    static var mainMenu: [BesediType] { [.nedelni, .ook, .mok, .utrinni, .syborni] }
    static var otherMenu: [BesediType] { [.mladejkiSyborni, .rilski, .poslednotoSlovo, .predSestrite, .predRykovoditelite, .izvynredni, .klasNaDobrodetelite] }
}

/// Тематична поредица (цикъл) беседи — напр. „Великата майка“ (1917).
struct BesediCycle: Identifiable, Hashable {
    let title: String
    let detail: String
    let ids: [Int]

    var id: String { title }

    static let all: [BesediCycle] = [
        BesediCycle(title: "Великата майка",
                    detail: "7 беседи · 1917 · пред сестрите",
                    ids: [151, 153, 156, 159, 161, 167, 172])
    ]
}

struct BesedaSummary: Identifiable, Hashable {
    let link: String
    let name: String
    let day: Int
    let month: Int
    let year: Int

    var id: String { "\(link)|\(year)-\(month)-\(day)" }

    var dateText: String {
        let m = (1...12).contains(month) ? Self.monthNames[month - 1] : "\(month)"
        return "\(day) \(m) \(year)"
    }

    static let monthNames = ["ян.", "фев.", "март", "апр.", "май", "юни", "юли", "авг.", "септ.", "окт.", "ноем.", "дек."]
}

/// Една секция от беседата: текст и/или картинка.
struct BesedaBlock: Identifiable, Hashable {
    let id: Int              // пореден номер на блока
    let textNumber: Int      // N в TextN / ImageN (Text1 → 1, след Image1 → Text2 и т.н.)
    let text: String
    let imageName: String    // оригинално име от ImageN (празно, ако няма)

    var hasImage: Bool { !imageName.isEmpty }

    /// Номер на колоната в `offsets(table1)` за този текст (Text1 → 14, Text2 → 16, …).
    var textColumn: Int { 12 + 2 * textNumber }
}

struct BesedaDetail {
    let link: String
    let variant: Int
    let name: String
    let location: String
    let day: Int
    let month: Int
    let year: Int
    /// Поредица/цикъл (Type_1..Type_4 в базата, напр. „Неделни беседи“).
    let series: String
    let blocks: [BesedaBlock]

    var dateText: String { "\(day) \(BesedaSummary.monthNames[max(0, min(11, month - 1))]) \(year)" }
    var plainText: String { blocks.map(\.text).joined(separator: "\n\n") }
}

/// Маркер от търсене: в коя колона и кои байтове в UTF-8.
struct TextMatch: Hashable, Comparable {
    let column: Int
    let byteOffset: Int
    let byteLength: Int

    static func < (a: TextMatch, b: TextMatch) -> Bool {
        (a.column, a.byteOffset) < (b.column, b.byteOffset)
    }
}

/// Резултат от търсене — един ред от FTS заявката.
struct SearchHit: Identifiable {
    let id: String
    let columns: [String: String]
    let offsetsRaw: String
    let matches: [TextMatch]

    func string(_ column: String) -> String { columns[column] ?? "" }
}

// MARK: - Музика

enum PlayType: Int, CaseIterable, Codable {
    case vocal = 1
    case instrumental = 2
    case vocalOnly = 3

    var title: String {
        switch self {
        case .vocal: return "Вокал"
        case .instrumental: return "Инструментал"
        case .vocalOnly: return "Само вокал"
        }
    }
}

struct Song: Identifiable, Hashable {
    let id: Int
    let title: String
    let text: String
    let type: String            // "Songs" или "Panevrtimia"
    let vocalFile: String
    let instrumentalFile: String
    /// Dropbox линкове за сваляне на песента при поискване (както в Android).
    var vocalLink: String = ""
    var instrumentalLink: String = ""
    var playType: PlayType = .vocal

    var isPanevritmia: Bool { type.caseInsensitiveCompare("Panevrtimia") == .orderedSame }
    var hasVocal: Bool { !vocalFile.isEmpty }
    var hasInstrumental: Bool { !instrumentalFile.isEmpty }

    /// Файлът, който реално се пуска според режима.
    var currentFileName: String {
        switch playType {
        case .instrumental: return instrumentalFile
        case .vocal, .vocalOnly: return vocalFile
        }
    }

    /// Линкът за сваляне на файла, който реално се пуска според режима.
    var currentLink: String {
        switch playType {
        case .instrumental: return instrumentalLink
        case .vocal, .vocalOnly: return vocalLink
        }
    }

    /// Относителна папка в архива.
    var folder: String { isPanevritmia ? "Panevritmia" : "Pesni" }
}

struct Playlist: Identifiable, Hashable {
    let id: Int
    let name: String
    var songs: [Int]
    var playTypes: [PlayType]

    var isEmpty: Bool { songs.isEmpty }
}

// MARK: - Книги

struct SimpleTextItem: Identifiable, Hashable {
    let id: Int
    let title: String
    let text: String
}

struct NaukaChapter: Identifiable, Hashable {
    let id: Int
    let level: Int
    let title: String
    let content: String
    let indentation: String
}

struct ZavetLine: Identifiable, Hashable {
    let id: Int
    let chapter: String
    let level: Int
    let colorName: String
    let left: String
    let center: String
    let right: String
    let centerBold: Bool
}

struct ZavetColor {
    let background: String
    let foreground: String

    static func resolve(_ name: String) -> ZavetColor {
        switch name.lowercased() {
        case "red": return .init(background: "#FE5050", foreground: "#0000C0")
        case "pink": return .init(background: "#FFAED7", foreground: "#0000C0")
        case "orange": return .init(background: "#FF7F00", foreground: "#0000C0")
        case "yellow": return .init(background: "#FFFF82", foreground: "#0000C0")
        case "green": return .init(background: "#6CED6C", foreground: "#0000C0")
        case "blue": return .init(background: "#63B1FF", foreground: "#0000C0")
        case "purple": return .init(background: "#785CB4", foreground: "#FFFFCC")
        case "amethyst": return .init(background: "#D1B3FF", foreground: "#0000C0")
        case "white", "bright", "diamant": return .init(background: "#FFFFFF", foreground: "#0000C0")
        default: return .init(background: "#FFFFFF", foreground: "#0000C0")
        }
    }
}
