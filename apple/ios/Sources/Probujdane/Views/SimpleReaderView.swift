import SwiftUI

/// Списък с молитви или формули.
struct SimpleReaderView: View {
    @EnvironmentObject private var env: AppEnvironment

    let source: SimpleSource

    @State private var items: [SimpleTextItem] = []
    @State private var loading = true
    @State private var query = ""

    var body: some View {
        Group {
            if loading {
                ProgressView("Зареждане…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if items.isEmpty {
                ContentUnavailableView("Няма данни", systemImage: source.icon,
                                       description: Text("\(source.title) не са намерени."))
            } else {
                List {
                    ForEach(filtered) { item in
                        NavigationLink(value: Route.simpleItem(source, item.id)) {
                            VStack(alignment: .leading, spacing: 2) {
                                if item.title.isEmpty {
                                    // Формулите често са без заглавие — показваме първия ред от текста.
                                    Text(firstLine(item.text))
                                        .font(.body)
                                        .lineLimit(3)
                                } else {
                                    Text(item.title)
                                        .font(.body)
                                    if !item.text.isEmpty {
                                        Text(item.text.replacingOccurrences(of: "\n", with: " "))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
                .listStyle(.plain)
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic),
                            prompt: "Търсене в \(source.title.lowercased())")
            }
        }
        .navigationTitle(source.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func firstLine(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = trimmed.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: true)
        return lines.first.map(String.init) ?? trimmed
    }

    private var filtered: [SimpleTextItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter {
            $0.title.localizedCaseInsensitiveContains(q) || $0.text.localizedCaseInsensitiveContains(q)
        }
    }

    private func load() async {
        guard let books = env.books else {
            loading = false
            return
        }
        let src = source
        let loaded = await Task.detached(priority: .userInitiated) { () -> [SimpleTextItem] in
            switch src {
            case .molitvi: return books.molitvi()
            case .formuli: return books.formuli()
            }
        }.value
        items = loaded
        loading = false
    }
}

/// Една молитва или формула — текст с избрания размер на шрифта.
struct SimpleItemView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var settings: AppSettings

    let source: SimpleSource
    let itemID: Int

    @State private var item: SimpleTextItem?
    @State private var loading = true
    @State private var noteTarget: NoteTarget?
    @State private var chromeVisible = true

    /// Едно докосване по текста: скрива/показва контролите.
    private func toggleChrome() {
        withAnimation(.easeOut(duration: 0.18)) { chromeVisible.toggle() }
    }

    var body: some View {
        Group {
        if settings.readingMode == .book {
            bookContent
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if loading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    } else if let item {
                        if !item.title.isEmpty {
                            Text(item.title)
                                .font(.title3.bold())
                                .frame(maxWidth: .infinity, alignment: .center)
                                .multilineTextAlignment(.center)
                        }
                        Text(item.text)
                            .font(.system(size: CGFloat(settings.textSize)))
                            .textSelection(.enabled)
                            .onTapGesture { toggleChrome() }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        ContentUnavailableView("Няма данни", systemImage: source.icon)
                    }
                }
                .padding(16)
                .readerScrollMarker(space: "readerScroll")
            }
        }
        }
        .coordinateSpace(name: "readerScroll")
        .readerScrollTracking(visible: $chromeVisible)
        .readerChrome(visible: chromeVisible)
        .navigationTitle(item?.title ?? source.title)
        .navigationBarTitleDisplayMode(.inline)
        .userActionsToolbar(kind: UserStore.Kind.simple,
                            ref: UserStore.simpleRef(source, id: itemID),
                            title: item?.title.isEmpty == false ? (item?.title ?? source.title) : source.title,
                            subtitle: source.title,
                            noteTarget: $noteTarget)
        .sheet(item: $noteTarget) { NoteEditorView(target: $0) }
        .task { await load() }
    }

    private var bookContent: some View {
        BookPagedView(paras: bookParas, onTap: { toggleChrome() })
            .navigationTitle(item?.title ?? source.title)
            .navigationBarTitleDisplayMode(.inline)
            .userActionsToolbar(kind: UserStore.Kind.simple,
                                ref: UserStore.simpleRef(source, id: itemID),
                                title: item?.title.isEmpty == false ? (item?.title ?? source.title) : source.title,
                                subtitle: source.title,
                                noteTarget: $noteTarget)
    }

    private var bookParas: [BookPara] {
        var out: [BookPara] = []
        var i = 0
        if let item {
            if !item.title.isEmpty {
                out.append(BookPara(id: i, text: item.title, kind: .title, serif: false)); i += 1
            }
            let t = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { out.append(BookPara(id: i, text: t, kind: .body, serif: false)); i += 1 }
        }
        return out
    }

    private func load() async {
        guard let books = env.books else {
            loading = false
            return
        }
        let src = source
        let id = itemID
        let loaded = await Task.detached(priority: .userInitiated) { () -> SimpleTextItem? in
            switch src {
            case .molitvi: return books.molitva(id: id)
            case .formuli: return books.formula(id: id)
            }
        }.value
        item = loaded
        loading = false
    }
}
