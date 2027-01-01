import SwiftUI

/// Търсене в беседите, молитвите, формулите и песните (FTS4) с маркирани попадения.
struct SearchView: View {
    @EnvironmentObject private var env: AppEnvironment

    @State private var query = ""
    @State private var mode: BesediStore.SearchMode = .everyWord
    @State private var source: BesediStore.SearchSource = .everywhere
    @State private var groups: [SearchGroup] = []
    @State private var hits: [SearchHit] = []
    @State private var searching = false
    @State private var didSearch = false

    init(initialQuery: String = "") {
        _query = State(initialValue: initialQuery)
    }

    var body: some View {
        VStack(spacing: 0) {
            filters
            Divider()
            content
        }
        .navigationTitle("Търсене в Словото")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Дума или фраза…")
        .onSubmit(of: .search) {
            Task { await performSearch() }
        }
        .onChange(of: mode) { _, _ in
            guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            Task { await performSearch() }
        }
        .onChange(of: source) { _, _ in
            guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            Task { await performSearch() }
        }
        .task {
            if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                await performSearch()
            }
        }
        .onChange(of: query) { _, newValue in
            let q = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if q.isEmpty {
                hits = []
                didSearch = false
                return
            }
            Task {
                try? await Task.sleep(nanoseconds: 550_000_000)
                if query.trimmingCharacters(in: .whitespacesAndNewlines) == q {
                    await performSearch()
                }
            }
        }
    }

    private var filters: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(BesediStore.SearchMode.allCases) { m in
                    Button {
                        mode = m
                    } label: {
                        if mode == m {
                            Label(m.title, systemImage: "checkmark")
                        } else {
                            Text(m.title)
                        }
                    }
                }
            } label: {
                Label(mode.title, systemImage: "slider.horizontal.3")
                    .font(.subheadline)
            }

            Menu {
                ForEach(availableSources) { s in
                    Button {
                        source = s
                    } label: {
                        if source == s {
                            Label(s.title, systemImage: "checkmark")
                        } else {
                            Text(s.title)
                        }
                    }
                }
            } label: {
                Label(source.title, systemImage: "books.vertical")
                    .font(.subheadline)
            }

            Spacer()

            if searching {
                ProgressView().controlSize(.small)
            } else if didSearch {
                Text("\(hits.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var availableSources: [BesediStore.SearchSource] {
        var result: [BesediStore.SearchSource] = [.everywhere, .allBesedi, .molitvi, .formuli, .music]
        if env.extra != nil { result.append(.extra) }
        return result
    }

    @ViewBuilder
    private var content: some View {
        if env.besedi == nil {
            ContentUnavailableView("Няма данни", systemImage: "tray",
                                   description: Text("Базата не е отворена."))
        } else if query.trimmingCharacters(in: .whitespaces).isEmpty {
            ContentUnavailableView {
                Label("Търсене в Словото", systemImage: "magnifyingglass")
            } description: {
                Text("Въведете дума или фраза. Изберете режим (всяка дума, точна фраза, думи в близост, цялото слово) и източник.")
            }
        } else if didSearch && hits.isEmpty && !searching {
            ContentUnavailableView.search(text: query)
        } else {
            List {
                if source == .everywhere {
                    ForEach(groups) { g in
                        Section(g.title) {
                            ForEach(g.hits) { hit in
                                row(for: hit, source: g.source)
                            }
                        }
                    }
                } else {
                    ForEach(hits) { hit in
                        row(for: hit, source: source)
                    }
                }
            }
            .listStyle(.plain)
        }
    }

    @ViewBuilder
    private func row(for hit: SearchHit, source: BesediStore.SearchSource) -> some View {
        switch source {
        case .everywhere:
            BesediHitRow(hit: hit)
        case .allBesedi:
            if let summary = summary(from: hit) {
                NavigationLink(value: Route.beseda(summary, query.trimmingCharacters(in: .whitespacesAndNewlines))) {
                    BesediHitRow(hit: hit)
                }
            } else {
                BesediHitRow(hit: hit)
            }
        case .molitvi, .formuli:
            let simple: SimpleSource = (source == .molitvi) ? .molitvi : .formuli
            let id = Int(hit.string("ID")) ?? 0
            NavigationLink(value: Route.simpleItem(simple, id)) {
                SimpleHitRow(hit: hit)
            }
        case .music:
            MusicHitRow(hit: hit)
        case .extra:
            let id = Int(hit.string("ID")) ?? 0
            NavigationLink(value: Route.extraItem(id)) {
                SimpleHitRow(hit: hit)
            }
        case .beseda:
            BesediHitRow(hit: hit)
        }
    }

    private func summary(from hit: SearchHit) -> BesedaSummary? {
        let link = hit.string("Link")
        guard !link.isEmpty else { return nil }
        return BesedaSummary(
            link: link,
            name: hit.string("Name"),
            day: Int(hit.string("Day_of_Month")) ?? 0,
            month: Int(hit.string("Month_")) ?? 0,
            year: Int(hit.string("Year_")) ?? 0
        )
    }

    private func performSearch() async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        let m = mode
        let s = source
        searching = true
        // Вземаме store-овете на MainActor и ги подаваме на фоновия task (без достъп до
        // @MainActor свойства на AppEnvironment отвътре в detached closure).
        let env = self.env
        let besediStore = env.besedi
        let booksStore = env.books
        let musicStore = env.music
        let extraStore = env.extra
        let hasExtra = extraStore != nil
        let result = await Task.detached(priority: .userInitiated) { () -> (all: [SearchHit], groups: [SearchGroup]) in
            func one(_ src: BesediStore.SearchSource) -> [SearchHit] {
                switch src {
                case .allBesedi, .beseda:
                    return besediStore?.search(query: q, mode: m) ?? []
                case .molitvi:
                    return booksStore?.searchMolitvi(query: q, mode: m) ?? []
                case .formuli:
                    return booksStore?.searchFormuli(query: q, mode: m) ?? []
                case .music:
                    return musicStore?.search(query: q, mode: m) ?? []
                case .extra:
                    return extraStore?.searchHits(query: q, mode: m) ?? []
                case .everywhere:
                    return []
                }
            }
            if s == .everywhere {
                var srcs: [BesediStore.SearchSource] = [.allBesedi, .molitvi, .formuli, .music]
                if hasExtra { srcs.append(.extra) }
                var gs: [SearchGroup] = []
                var all: [SearchHit] = []
                for src in srcs {
                    let r = one(src)
                    if !r.isEmpty { gs.append(SearchGroup(source: src, hits: r)) }
                    all.append(contentsOf: r)
                }
                return (all, gs)
            }
            let r = one(s)
            return (r, [SearchGroup(source: s, hits: r)])
        }.value
        hits = result.all
        groups = result.groups
        searching = false
        didSearch = true
    }
}

// MARK: - Редове

struct BesediHitRow: View {
    let hit: SearchHit

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(nameText)
                .font(.headline)
            if !dateText.isEmpty {
                Text(dateText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let snippet {
                Text(snippet)
                    .font(.subheadline)
                    .lineLimit(6)
            }
        }
        .padding(.vertical, 4)
    }

    private var nameText: AttributedString {
        let name = hit.string("Name")
        if hit.matches.contains(where: { $0.column == 6 }) {
            return TextMarkup.attributed(text: name, matches: hit.matches, column: 6)
        }
        return AttributedString(name)
    }

    private var dateText: String {
        let d = Int(hit.string("Day_of_Month")) ?? 0
        let m = Int(hit.string("Month_")) ?? 0
        let y = Int(hit.string("Year_")) ?? 0
        if y == 0 { return "" }
        if m >= 1 && m <= 12 && d > 0 {
            return "\(d) \(BesedaSummary.monthNames[m - 1]) \(y)"
        }
        return "\(y)"
    }

    private var snippet: AttributedString? {
        guard let match = hit.matches.first(where: { $0.column >= 14 && $0.column % 2 == 0 }) else {
            return nil
        }
        let columnName = BesediStore.columnName(forOffsetColumn: match.column)
        let text = hit.string(columnName)
        guard !text.isEmpty else { return nil }
        return TextMarkup.snippet(text: text, matches: hit.matches, column: match.column)
    }
}

struct SimpleHitRow: View {
    let hit: SearchHit

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(titleText)
                .font(.headline)
            Text(TextMarkup.snippet(text: hit.string("Text"), matches: hit.matches, column: 2))
                .font(.subheadline)
                .lineLimit(5)
        }
        .padding(.vertical, 4)
    }

    private var titleText: AttributedString {
        let title = hit.string("Title")
        if hit.matches.contains(where: { $0.column == 1 }) {
            return TextMarkup.attributed(text: title, matches: hit.matches, column: 1)
        }
        return AttributedString(title)
    }
}

struct MusicHitRow: View {
    let hit: SearchHit
    @EnvironmentObject private var env: AppEnvironment

    @State private var showPlayer = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(titleText)
                    .font(.headline)
                Spacer()
                Button {
                    play()
                } label: {
                    Image(systemName: "play.circle.fill")
                        .font(.title2)
                }
                .buttonStyle(.plain)
            }
            Text(TextMarkup.snippet(text: hit.string("Text"), matches: hit.matches, column: 2))
                .font(.subheadline)
                .lineLimit(5)
        }
        .padding(.vertical, 4)
        .songPlayerCover(isPresented: $showPlayer)
    }

    private var titleText: AttributedString {
        let title = hit.string("Title")
        if hit.matches.contains(where: { $0.column == 1 }) {
            return TextMarkup.attributed(text: title, matches: hit.matches, column: 1)
        }
        return AttributedString(title)
    }

    private func play() {
        guard let id = Int(hit.string("ID")), let song = env.music?.song(id: id) else { return }
        env.player.play(song: song)
        showPlayer = true
    }
}


/// Група резултати от един източник (за режима „Навсякъде“).
struct SearchGroup: Identifiable {
    let source: BesediStore.SearchSource
    let hits: [SearchHit]
    var id: String { source.rawValue }
    var title: String {
        switch source {
        case .allBesedi: return "Беседи (\(hits.count))"
        case .molitvi: return "Молитви (\(hits.count))"
        case .formuli: return "Формули (\(hits.count))"
        case .music: return "Музика (\(hits.count))"
        case .extra: return "Книги и архиви (\(hits.count))"
        default: return source.title
        }
    }
}
