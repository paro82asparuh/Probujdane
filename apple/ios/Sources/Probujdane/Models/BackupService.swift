import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Резервно копие на всички потребителски данни и настройки.
/// Формат: един JSON файл (съвместим по смисъл с Android/Linux копията):
/// manifest + настройки (UserDefaults с префикс `bg.uzunov.probujdane.`)
/// + потребителските бази (userdata_sqlite.db и playlists_sqlite.db) в base64.
struct BackupService {

    static let formatName = "probujdane-backup"
    static let formatVersion = 1
    static let settingsPrefix = "bg.uzunov.probujdane."

    enum BackupError: LocalizedError {
        case unreadable
        case notBackup
        case corrupted
        case newerVersion

        var errorDescription: String? {
            switch self {
            case .unreadable: return "Файлът не може да бъде прочетен."
            case .notBackup: return "Това не е резервно копие на „Пробуждане“."
            case .corrupted: return "Файлът е повреден."
            case .newerVersion: return "Копието е от по-нова версия на приложението."
            }
        }
    }

    struct Manifest: Codable {
        var format: String
        var formatVersion: Int
        var createdAt: String
        var app: String
        var favorites: Int
        var notes: Int
        var highlights: Int
        var playlists: Int
        var settings: Int
    }

    struct Payload: Codable {
        var manifest: Manifest
        var settings: [String: String]
        var userdata: String?
        var playlists: String?
    }

    /// „1.26 (30)“ — за manifest-а.
    static var appVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.10"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return build.isEmpty ? short : "\(short) (\(build))"
    }

    static func fileName(date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return "probujdane-backup-\(f.string(from: date))"
    }

    // MARK: - Създаване

    static func make(userDirectory: URL,
                     favorites: Int, notes: Int, highlights: Int, playlists: Int) throws -> Data {
        var settings: [String: String] = [:]
        for (key, value) in UserDefaults.standard.dictionaryRepresentation() where key.hasPrefix(settingsPrefix) {
            if let s = value as? String {
                settings[key] = s
            } else if let n = value as? NSNumber {
                settings[key] = n.stringValue
            } else if let b = value as? Bool {
                settings[key] = b ? "1" : "0"
            }
        }
        let ud = userDirectory.appendingPathComponent("userdata_sqlite.db")
        let pl = userDirectory.appendingPathComponent("playlists_sqlite.db")
        let userdata = (try? Data(contentsOf: ud))?.base64EncodedString()
        let playlistsData = (try? Data(contentsOf: pl))?.base64EncodedString()
        guard userdata != nil || playlistsData != nil else { throw BackupError.unreadable }

        let f = ISO8601DateFormatter()
        let manifest = Manifest(format: formatName,
                                formatVersion: formatVersion,
                                createdAt: f.string(from: Date()),
                                app: appVersion,
                                favorites: favorites,
                                notes: notes,
                                highlights: highlights,
                                playlists: playlists,
                                settings: settings.count)
        let payload = Payload(manifest: manifest,
                              settings: settings,
                              userdata: userdata,
                              playlists: playlistsData)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(payload)
    }

    // MARK: - Четене

    static func parse(_ data: Data) throws -> Payload {
        guard !data.isEmpty else { throw BackupError.corrupted }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data) else {
            throw BackupError.notBackup
        }
        guard payload.manifest.format == formatName else { throw BackupError.notBackup }
        guard payload.manifest.formatVersion <= formatVersion else { throw BackupError.newerVersion }
        return payload
    }

    /// Записва настройките от копието в UserDefaults.
    static func applySettings(_ settings: [String: String]) {
        let d = UserDefaults.standard
        for (key, value) in settings where key.hasPrefix(settingsPrefix) {
            d.set(value, forKey: key)
        }
    }
}

/// Документ за `fileExporter` (запазване в „Файлове“ / iCloud Drive / локално).
struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
