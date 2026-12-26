import SwiftUI
import UIKit

/// Четец на една беседа: текст + картинки, варианти, локално търсене с маркери.
struct BesedaView: View {
    let summary: BesedaSummary
    let initialQuery: String

    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var settings: AppSettings

    @State private var variants: [Int] = []
    @State private var variant: Int = 1
    @State private var detail: BesedaDetail?
    @State private var loading = true
    @State private var loadError: String?

    @State private var showSearch = false
    @State private var localQuery = ""
    @State private var matches: [TextMatch] = []
    @State private var matchIndex = 0
    @State private var searching = false

    @State private var targetBlockID: Int? = nil
    @State private var scrollToken = 0

    init(summary: BesedaSummary, initialQuery: String = "") {
        self.summary = summary
        self.initialQuery = initialQuery
        _localQuery = State(initialValue: initialQuery)
        _showSearch = State(initialValue: !initialQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    Color.clear.frame(height: 0).id("top")

                    header

                    if showSearch {
                        searchBar
                    }

                    if loading {
                        HStack {
                            Spacer()
                            ProgressView("Зареждане…")
                            Spacer()
                        }
                        .padding(.top, 40)
                    } else if let loadError {
                        ContentUnavailableView("Грешка", systemImage: "exclamationmark.triangle",
                                               description: Text(loadError))
                    } else if let detail {
                        ForEach(detail.blocks) { block in
                            blockView(block)
                                .id("block-\(block.id)")
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 40)
            }
            .navigationTitle(summary.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        withAnimation { showSearch.toggle() }
                        if showSearch && !localQuery.isEmpty {
                            Task { await runLocalSearch(scrollToFirst: true) }
                        }
                    } label: {
                        Image(systemName: showSearch ? "magnifyingglass.circle.fill" : "magnifyingglass")
                    }
                    .accessibilityLabel("Търсене в беседата")

                    if let url = URL(string: summary.link), summary.link.hasPrefix("http") {
                        Link(destination: url) {
                            Image(systemName: "safari")
                        }
                        .accessibilityLabel("Отвори линка в браузър")
                    }
                }
            }
            .onChange(of: scrollToken) { _, _ in
                let id: String
                if let targetBlockID {
                    id = "block-\(targetBlockID)"
                } else {
                    id = "top"
                }
                withAnimation {
                    proxy.scrollTo(id, anchor: .top)
                }
            }
        }
        .task { await loadInitial() }
    }

    // MARK: - Хедър

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(summary.name)
                .font(.title2.bold())
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                Image(systemName: "calendar")
                Text(summary.dateText)
                if let location = detail?.location, !location.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text("·")
                    Text(location)
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            if variants.count > 1 {
                Picker("Вариант", selection: $variant) {
                    ForEach(variants, id: \.self) { v in
                        Text("Вариант \(v)").tag(v)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: variant) { _, newValue in
                    settings.preferredVariant = newValue
                    guard detail?.variant != newValue else { return }
                    Task { await loadDetail(changeVariant: true) }
                }
            }
        }
        .padding(.top, 6)
    }

    // MARK: - Локално търсене

    private var searchBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Търсене в беседата", text: $localQuery)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit {
                        Task { await runLocalSearch(scrollToFirst: true) }
                    }
                if searching {
                    ProgressView().controlSize(.small)
                }
                if !localQuery.isEmpty {
                    Button {
                        localQuery = ""
                        matches = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            if !localQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                HStack(spacing: 12) {
                    if matches.isEmpty {
                        Text(searching ? "Търси…" : "Няма попадения")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(matchIndex + 1) от \(matches.count)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Button {
                            jump(delta: -1)
                        } label: {
                            Image(systemName: "chevron.up")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        Button {
                            jump(delta: 1)
                        } label: {
                            Image(systemName: "chevron.down")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        Spacer()
                    }
                }
            }
        }
        .padding(10)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        .onChange(of: localQuery) { _, _ in
            // Автоматично търсене с кратка пауза при писане.
            Task {
                try? await Task.sleep(nanoseconds: 450_000_000)
                let q = localQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                if q.isEmpty {
                    matches = []
                } else {
                    await runLocalSearch(scrollToFirst: true)
                }
            }
        }
    }

    private func jump(delta: Int) {
        guard !matches.isEmpty else { return }
        let next = (matchIndex + delta + matches.count) % matches.count
        matchIndex = next
        scrollToMatchBlock(next)
    }

    private func scrollToMatchBlock(_ index: Int) {
        guard matches.indices.contains(index) else { return }
        let match = matches[index]
        if let block = detail?.blocks.first(where: { $0.textColumn == match.column }) {
            targetBlockID = block.id
        } else {
            targetBlockID = nil // попадение в заглавието/името
        }
        scrollToken &+= 1
    }

    // MARK: - Блокове

    @ViewBuilder
    private func blockView(_ block: BesedaBlock) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if block.hasImage {
                BesedaPicture(fileURL: pictureURL(for: block.imageName))
            }
            let text = block.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                Text(attributedText(for: block))
                    .font(.system(size: CGFloat(settings.textSize), design: .serif))
                    .lineSpacing(CGFloat(settings.textSize) * 0.32)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
    }

    private func attributedText(for block: BesedaBlock) -> AttributedString {
        if matches.isEmpty {
            return AttributedString(block.text)
        }
        return TextMarkup.attributed(text: block.text, matches: matches, column: block.textColumn)
    }

    private func pictureURL(for original: String) -> URL {
        env.data.picturesDirectory()
            .appendingPathComponent(BesediStore.pictureFileName(from: original))
    }

    // MARK: - Зареждане

    private func loadInitial() async {
        loading = true
        loadError = nil
        guard let store = env.besedi else {
            loadError = "Базата с беседи не е отворена."
            loading = false
            return
        }
        let s = summary
        let result = await Task.detached(priority: .userInitiated) { () -> ([Int], BesedaDetail?) in
            let vars = store.variants(link: s.link, year: s.year, month: s.month, day: s.day)
            let preferred = UserDefaults.standard.integer(forKey: "com.grigorov.asparuh.probujdane.preferredVariant")
            let chosen = vars.contains(preferred) ? preferred : (vars.contains(1) ? 1 : (vars.first ?? 1))
            let detail = store.detail(link: s.link, year: s.year, month: s.month, day: s.day, variant: chosen)
            return (vars, detail)
        }.value

        variants = result.0.isEmpty ? [1] : result.0
        if let first = result.0.first, result.0.contains(settings.preferredVariant) {
            variant = settings.preferredVariant
        } else if result.0.contains(1) {
            variant = 1
        } else {
            variant = result.0.first ?? 1
        }
        detail = result.1
        loading = false

        if !localQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            await runLocalSearch(scrollToFirst: true)
        }
    }

    private func loadDetail(changeVariant: Bool) async {
        guard let store = env.besedi else { return }
        let s = summary
        let v = variant
        loading = true
        let loaded = await Task.detached(priority: .userInitiated) {
            store.detail(link: s.link, year: s.year, month: s.month, day: s.day, variant: v)
        }.value
        detail = loaded
        loading = false
        matches = []
        matchIndex = 0
        if !localQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            await runLocalSearch(scrollToFirst: true)
        }
    }

    private func runLocalSearch(scrollToFirst: Bool) async {
        let q = localQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, let store = env.besedi else {
            matches = []
            return
        }
        searching = true
        let s = summary
        let v = variant
        let found = await Task.detached(priority: .userInitiated) {
            store.search(inBeseda: s.link, year: s.year, month: s.month, day: s.day,
                         variant: v, query: q, mode: .everyWord)
        }.value
        matches = found
        searching = false
        matchIndex = 0
        if scrollToFirst {
            scrollToMatchBlock(0)
        }
    }
}

/// Картинка от `besedi_pictures/`, заредена асинхронно.
struct BesedaPicture: View {
    let fileURL: URL
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else if failed {
                EmptyView()
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(.secondarySystemFill))
                    .frame(height: 160)
                    .overlay { ProgressView() }
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: fileURL) {
            let path = fileURL.path
            let loaded = await Task.detached(priority: .utility) { UIImage(contentsOfFile: path) }.value
            if let loaded {
                image = loaded
            } else {
                failed = true
            }
        }
    }
}
