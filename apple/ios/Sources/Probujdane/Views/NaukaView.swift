import SwiftUI

/// „Науката и възпитанието“ — съдържание (йерархия по `Chapter_Level`).
struct NaukaView: View {
    @EnvironmentObject private var env: AppEnvironment

    @State private var chapters: [NaukaChapter] = []
    @State private var loading = true

    var body: some View {
        Group {
            if loading {
                ProgressView("Зареждане…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if chapters.isEmpty {
                ContentUnavailableView("Няма данни", systemImage: "book.closed",
                                       description: Text("Книгата не е намерена."))
            } else {
                List {
                    ForEach(chapters) { chapter in
                        NavigationLink {
                            NaukaReaderView(startID: chapter.id)
                        } label: {
                            NaukaRow(chapter: chapter)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Науката и възпитанието")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        guard let books = env.books else {
            loading = false
            return
        }
        let loaded = await Task.detached(priority: .userInitiated) { books.naukaChapters() }.value
        chapters = loaded
        loading = false
    }
}

private struct NaukaRow: View {
    let chapter: NaukaChapter

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(chapter.title.replacingOccurrences(of: "\n", with: " "))
                .font(font(for: chapter.level))
                .foregroundStyle(color)
                .padding(.leading, CGFloat(max(0, chapter.level - 1)) * 10)
            if !chapter.content.isEmpty && chapter.level >= 4 {
                Text(chapter.content.replacingOccurrences(of: "\n", with: " "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .padding(.leading, CGFloat(max(0, chapter.level - 1)) * 10)
            }
        }
        .padding(.vertical, 3)
    }

    private var color: Color {
        switch chapter.level {
        case 1: return .primary
        case 2: return .accentColor
        default: return .primary
        }
    }

    private func font(for level: Int) -> Font {
        switch level {
        case 1: return .title2.bold()
        case 2: return .headline
        case 3: return .subheadline.weight(.semibold)
        default: return .body
        }
    }
}

/// Четец на „Науката и възпитанието“ от дадена глава до следващата от същото/по-високо ниво.
struct NaukaReaderView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var settings: AppSettings

    let startID: Int

    @State private var chapters: [NaukaChapter] = []
    @State private var loading = true
    @State private var chromeVisible = true

    var body: some View {
        Group {
        if settings.readingMode == .book {
            bookContent
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if loading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    } else {
                        ForEach(section) { chapter in
                            chapterView(chapter)
                        }
                    }
                }
                .padding(16)
                .readerScrollMarker(space: "naukaScroll")
            }
        }
        }
        .coordinateSpace(name: "naukaScroll")
        .readerScrollTracking(visible: $chromeVisible)
        .readerChrome(visible: chromeVisible)
        .navigationTitle(section.first?.title.components(separatedBy: "\n").first ?? "Науката")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private var bookContent: some View {
        BookPagedView(paras: bookParas, onTap: { toggleChrome() })
            .navigationTitle(section.first?.title.components(separatedBy: "\n").first ?? "Науката")
            .navigationBarTitleDisplayMode(.inline)
    }

    private var bookParas: [BookPara] {
        var out: [BookPara] = []
        var i = 0
        for ch in section {
            if !ch.title.isEmpty {
                out.append(BookPara(id: i, text: ch.title, kind: .heading, serif: false)); i += 1
            }
            if !ch.content.isEmpty {
                let centered = ch.indentation == "Center"
                out.append(BookPara(id: i, text: ch.content, kind: centered ? .centered : .body, serif: true)); i += 1
            }
        }
        return out
    }

    private var section: [NaukaChapter] {
        guard let startIndex = chapters.firstIndex(where: { $0.id == startID }) else { return chapters }
        let start = chapters[startIndex]
        var result: [NaukaChapter] = []
        for chapter in chapters[startIndex...] {
            if chapter.id != start.id && chapter.level <= start.level { break }
            result.append(chapter)
        }
        return result
    }

    @ViewBuilder
    private func chapterView(_ chapter: NaukaChapter) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !chapter.title.isEmpty {
                Text(chapter.title)
                    .font(titleFont(chapter))
                    .multilineTextAlignment(textAlignment(chapter))
                    .frame(maxWidth: .infinity, alignment: alignment(chapter))
            }
            if !chapter.content.isEmpty {
                Text(chapter.content)
                    .font(.system(size: CGFloat(settings.textSize)))
                    .multilineTextAlignment(textAlignment(chapter))
                    .frame(maxWidth: .infinity, alignment: alignment(chapter))
                    .textSelection(.enabled)
                    .onTapGesture { toggleChrome() }
            }
        }
    }

    /// Едно докосване по текста: скрива/показва контролите.
    private func toggleChrome() {
        withAnimation(.easeOut(duration: 0.18)) { chromeVisible.toggle() }
    }

    private func titleFont(_ chapter: NaukaChapter) -> Font {
        let size = CGFloat(settings.textSize)
        switch chapter.level {
        case 1: return .system(size: size + 8, weight: .bold)
        case 2: return .system(size: size + 4, weight: .bold)
        case 3: return .system(size: size + 2, weight: .semibold)
        default: return .system(size: size, weight: .semibold)
        }
    }

    private func textAlignment(_ chapter: NaukaChapter) -> TextAlignment {
        switch chapter.indentation {
        case "Center": return .center
        case "Right": return .trailing
        default: return .leading
        }
    }

    private func alignment(_ chapter: NaukaChapter) -> Alignment {
        switch chapter.indentation {
        case "Center": return .center
        case "Right": return .trailing
        default: return .leading
        }
    }

    private func load() async {
        guard let books = env.books else {
            loading = false
            return
        }
        let loaded = await Task.detached(priority: .userInitiated) { books.naukaChapters() }.value
        chapters = loaded
        loading = false
    }
}
