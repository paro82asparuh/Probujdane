import SwiftUI

/// „Завета на цветните лъчи на светлината“ — съдържание (глави от Level 1).
struct ZavetView: View {
    @EnvironmentObject private var env: AppEnvironment

    @State private var lines: [ZavetLine] = []
    @State private var loading = true

    private var chapters: [ZavetLine] {
        lines.filter { $0.id >= 7 && $0.level <= 1 }
    }

    var body: some View {
        Group {
            if loading {
                ProgressView("Зареждане…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if lines.isEmpty {
                ContentUnavailableView("Няма данни", systemImage: "book.closed",
                                       description: Text("Заветът не е намерен."))
            } else {
                List {
                    ForEach(chapters) { chapter in
                        NavigationLink {
                            ZavetReaderView(startID: chapter.id)
                        } label: {
                            ZavetChapterRow(chapter: chapter)
                        }
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 10))
                        .listRowBackground(Color(hex: ZavetColor.resolve(chapter.colorName).background))
                        .listRowSeparator(.hidden)
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Завета на цветните лъчи")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        guard let books = env.books else {
            loading = false
            return
        }
        let loaded = await Task.detached(priority: .userInitiated) { books.zavetLines() }.value
        lines = loaded
        loading = false
    }
}

struct ZavetChapterRow: View {
    let chapter: ZavetLine

    var body: some View {
        let colors = ZavetColor.resolve(chapter.colorName)
        Text(chapter.center)
            .font(.headline.weight(chapter.centerBold ? .bold : .regular))
            .foregroundStyle(Color(hex: colors.foreground))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 12)
            .background(Color(hex: colors.background))
    }
}

/// Четец на Завета: от началото на главата до следващата глава.
struct ZavetReaderView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var settings: AppSettings

    let startID: Int

    @State private var lines: [ZavetLine] = []
    @State private var loading = true

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if loading {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                } else {
                    ForEach(section) { line in
                        ZavetLineRow(line: line)
                    }
                }
            }
        }
        .navigationTitle(section.first.map { $0.center.replacingOccurrences(of: "\n", with: " ") } ?? "Завета")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private var section: [ZavetLine] {
        guard let startIndex = lines.firstIndex(where: { $0.id == startID }) else { return lines }
        var result: [ZavetLine] = []
        for line in lines[startIndex...] {
            if line.id != startID && line.id >= 7 && line.level <= 1 { break }
            result.append(line)
        }
        return result
    }

    private func load() async {
        guard let books = env.books else {
            loading = false
            return
        }
        let loaded = await Task.detached(priority: .userInitiated) { books.zavetLines() }.value
        lines = loaded
        loading = false
    }
}

struct ZavetLineRow: View {
    @EnvironmentObject private var settings: AppSettings

    let line: ZavetLine

    var body: some View {
        let colors = ZavetColor.resolve(line.colorName)
        let foreground = Color(hex: colors.foreground)
        let size = CGFloat(settings.textSize)

        HStack(alignment: .top, spacing: 8) {
            Text(line.left)
                .font(.system(size: max(10, size - 4)))
                .foregroundStyle(foreground)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(line.center)
                .font(.system(size: size, weight: line.centerBold ? .bold : .regular))
                .foregroundStyle(foreground)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, alignment: .center)

            Text(line.right)
                .font(.system(size: max(10, size - 4)))
                .foregroundStyle(foreground)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, line.level <= 1 ? 14 : 8)
        .frame(maxWidth: .infinity)
        .background(Color(hex: colors.background))
    }
}

extension Color {
    /// `#RRGGBB` → Color.
    init(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
