import SwiftUI
import AppKit

/// Четец на една беседа: текст + картинки, варианти, локално търсене с маркери.
struct BesedaView: View {
    let summary: BesedaSummary
    let initialQuery: String

    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var user: UserStore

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
    @State private var chromeVisible = true
    @FocusState private var searchFocused: Bool

    @State private var targetBlockID: Int? = nil
    @State private var scrollToken = 0
    @State private var noteTarget: NoteTarget?
    @State private var starID: String?
    @State private var showingStar = false
    @State private var starText: String?
    @State private var versionChooser = false
    @State private var highlightTarget: HighlightTarget?
    @State private var audioTracks: [BesedaAudio] = []

    init(summary: BesedaSummary, initialQuery: String = "") {
        self.summary = summary
        self.initialQuery = initialQuery
        _localQuery = State(initialValue: initialQuery)
        _showSearch = State(initialValue: !initialQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var body: some View {
        Group {
            if settings.readingMode == .book && !showingStar {
                bookContent
            } else {
                scrollContent
            }
        }
        .task { await loadInitial() }
        .sheet(item: $noteTarget) { NoteEditorView(target: $0) }
        .confirmationDialog("Коя версия да отворя?", isPresented: $versionChooser, titleVisibility: .visible) {
            if variants.count > 1 {
                ForEach(variants, id: \.self) { v in
                    Button(v == 1 ? "Нова редакция (вариант 1)" : "Вариант \(v)") {
                        showingStar = false
                        variant = v
                    }
                }
            } else {
                Button("Нова редакция") { showingStar = false }
            }
            if starID != nil {
                Button("Стар правопис") {
                    showingStar = true
                    loadStarText()
                }
            }
            Button("Отказ", role: .cancel) {}
        }
    }

    /// „Превъртане“ — както досега.
    private var scrollContent: some View {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        Color.clear.frame(height: 0).id("top")

                        if chromeVisible {
                            header
                        }

                        if chromeVisible && showSearch && !showingStar {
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
                        } else if showingStar {
                            if let starText, !starText.isEmpty {
                                Text(starText)
                                    .font(.system(size: CGFloat(settings.textSize), design: .serif))
                                    .lineSpacing(CGFloat(settings.textSize) * 0.32)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                            } else {
                                HStack {
                                    Spacer()
                                    ProgressView("Зареждане…")
                                    Spacer()
                                }
                                .padding(.top, 40)
                            }
                        } else if let detail {
                            ForEach(detail.blocks) { block in
                                blockView(block)
                                    .id("block-\(block.id)")
                            }
                            if let closing = closingLine {
                                Text(closing)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .padding(.top, 8)
                                    .padding(.bottom, sourceURL == nil ? 12 : 4)
                            }
                            if let src = sourceURL {
                                Link(destination: src) {
                                    Label("Оригинал в beinsa.bg", systemImage: "safari")
                                        .font(.footnote)
                                }
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.bottom, 12)
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 40)
                    .readerScrollMarker(space: "besedaScroll")
                }
                .coordinateSpace(name: "besedaScroll")
                .readerScrollTracking(visible: $chromeVisible)
                .readerChrome(visible: chromeVisible)
                .navigationTitle(summary.name)
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        FavoriteButton(kind: UserStore.Kind.beseda, ref: UserStore.besedaRef(summary), title: summary.name, subtitle: summary.dateText)
                        NoteButton(target: NoteTarget(kind: UserStore.Kind.beseda, ref: UserStore.besedaRef(summary), title: summary.name), activeTarget: $noteTarget)
                        if !showingStar {
                            Button {
                                withAnimation {
                                    showSearch.toggle()
                                    chromeVisible = true
                                }
                                if showSearch {
                                    targetBlockID = nil
                                    scrollToken &+= 1
                                    if !localQuery.isEmpty {
                                        Task { await runLocalSearch(scrollToFirst: true) }
                                    }
                                }
                            } label: {
                                Image(systemName: showSearch ? "magnifyingglass.circle.fill" : "magnifyingglass")
                            }
                            .accessibilityLabel("Търсене в беседата")
                        }

                        if !audioTracks.isEmpty {
                            Button {
                                startAudio(audioTracks[0])
                            } label: {
                                Image(systemName: "cloud")
                            }
                            .accessibilityLabel("Слушай (SoundCloud)")
                        }

                        if let url = URL(string: summary.link), summary.link.hasPrefix("http") {
                            Link(destination: url) {
                                Image(systemName: "safari")
                            }
                            .accessibilityLabel("Отвори линка в браузър")
                        }
                    }
                }
                .onChange(of: showSearch) { _, on in
                    guard on else {
                        searchFocused = false
                        return
                    }
                    // изчаква лентата да се появи, после вдига клавиатурата
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        if showSearch { searchFocused = true }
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
    }

    /// „Книга“ — страница по страница (и по две при включена настройка).
    private var bookContent: some View {
        BookPagedView(paras: bookParas, onTap: { toggleChrome() })
            .readerChrome(visible: chromeVisible)
            .navigationTitle(summary.name)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    FavoriteButton(kind: UserStore.Kind.beseda, ref: UserStore.besedaRef(summary), title: summary.name, subtitle: summary.dateText)
                    NoteButton(target: NoteTarget(kind: UserStore.Kind.beseda, ref: UserStore.besedaRef(summary), title: summary.name), activeTarget: $noteTarget)
                }
            }
    }

    /// Абзаците за режим „Книга“: заглавие, място и дата, текстови блокове,
    /// картини и заключителен ред къде и кога е изнесена беседата.
    private var bookParas: [BookPara] {
        var out: [BookPara] = []
        var i = 0
        out.append(BookPara(id: i, text: summary.name, kind: .title, serif: true)); i += 1
        let place = placeText
        let date = summary.dateText
        let series = seriesText
        let parts = [series, place, date].filter { !$0.isEmpty }
        if !parts.isEmpty {
            // Под заглавието: „Неделни беседи · София · 29 март 1914“.
            out.append(BookPara(id: i, text: parts.joined(separator: " · "), kind: .caption, serif: false)); i += 1
        }
        if let detail {
            for b in detail.blocks {
                if b.hasImage {
                    out.append(BookPara(id: i, imageURL: pictureURL(for: b.imageName))); i += 1
                }
                let t = b.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty {
                    out.append(BookPara(id: i, text: t, kind: .body, serif: true)); i += 1
                }
            }
        }
        if let closing = closingLine {
            out.append(BookPara(id: i, text: closing, kind: .caption, serif: false)); i += 1
        }
        if let src = sourceURL {
            out.append(BookPara(id: i, text: "Оригинал: \(src.absoluteString)", kind: .caption, serif: false)); i += 1
        }
        return out
    }

    /// Мястото на изнасяне (от базата, колона `Location`), ако го има.
    private var placeText: String {
        (detail?.location ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Поредицата на беседата (Type_1..Type_4 от базата, напр. „Неделни беседи“).
    private var seriesText: String {
        (detail?.series ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Линк към оригинала (колона `Link` в базата), ако е валиден URL.
    private var sourceURL: URL? {
        guard let raw = detail?.link.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty, let url = URL(string: raw), let scheme = url.scheme,
              scheme.hasPrefix("http") else { return nil }
        return url
    }

    /// Заключителният ред на беседата: „Изнесена в София, 29 март 1914 г.“
    /// (без място: „Изнесена на 29 март 1914 г.“). Ползва вече форматираната дата.
    private var closingLine: String? {
        guard detail != nil else { return nil }
        let date = summary.dateText.trimmingCharacters(in: .whitespacesAndNewlines)
        let place = placeText
        guard !date.isEmpty || !place.isEmpty else { return nil }
        if place.isEmpty { return "Изнесена на \(date) г." }
        if date.isEmpty { return "Изнесена в \(place)." }
        return "Изнесена в \(place), \(date) г."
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

            if !seriesText.isEmpty {
                Text(seriesText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            #if os(iOS)
            if !audioTracks.isEmpty {
                playAudioButton("Слушай записа (SoundCloud)")
            }
            #else
            macActionRow
            #endif

            if variants.count > 1 {
                Picker("Вариант", selection: $variant) {
                    ForEach(variants, id: \.self) { v in
                        Text("Вариант \(v)").tag(v)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: variant) { _, newValue in
                    settings.preferredVariant = newValue
                    showingStar = false
                    guard detail?.variant != newValue else { return }
                    Task { await loadDetail(changeVariant: true) }
                }
            }

            if starID != nil {
                Picker("Версия", selection: $showingStar) {
                    Text("Нова редакция").tag(false)
                    Text("Стар правопис").tag(true)
                }
                .pickerStyle(.segmented)
                .onChange(of: showingStar) { _, isStar in
                    if isStar { loadStarText() }
                }
            }
        }
        .padding(.top, 6)
    }

    #if os(macOS)
    /// На macOS лентата с инструменти се скрива зад табовете на прозореца —
    /// затова действията са и като видими бутони в самото съдържание.
    private var macActionRow: some View {
        HStack(spacing: 10) {
            FavoriteButton(kind: UserStore.Kind.beseda, ref: UserStore.besedaRef(summary),
                           title: summary.name, subtitle: summary.dateText)
            NoteButton(target: NoteTarget(kind: UserStore.Kind.beseda, ref: UserStore.besedaRef(summary),
                                          title: summary.name),
                       activeTarget: $noteTarget)
            if !showingStar {
                Button {
                    withAnimation {
                        showSearch.toggle()
                        chromeVisible = true
                    }
                    if showSearch {
                        targetBlockID = nil
                        scrollToken &+= 1
                        if !localQuery.isEmpty {
                            Task { await runLocalSearch(scrollToFirst: true) }
                        }
                    }
                } label: {
                    Label("Търсене", systemImage: showSearch ? "magnifyingglass.circle.fill" : "magnifyingglass")
                }
            }
            if !audioTracks.isEmpty {
                playAudioButton("Слушай (SoundCloud)")
            }
            if let url = URL(string: summary.link), summary.link.hasPrefix("http") {
                Link(destination: url) {
                    Label("Линк", systemImage: "safari")
                }
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }
    #endif

    // MARK: - Локално търсене

    private var searchBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Търсене в беседата", text: $localQuery)
                    .focused($searchFocused)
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
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .onChange(of: localQuery) { _, _ in
            // Автоматично търсене с кратка пауза при писане.
            Task {
                try? await Task.sleep(nanoseconds: 450_000_000)
                let q = localQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                // Ако междувременно е въведено друго — тази заявка е остаряла.
                if q.isEmpty {
                    matches = []
                } else if q == localQuery.trimmingCharacters(in: .whitespacesAndNewlines) {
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
                    .onTapGesture { toggleChrome() }
            }
            let text = block.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                Text(attributedText(for: block))
                    .font(.system(size: CGFloat(settings.textSize), design: .serif))
                    .lineSpacing(CGFloat(settings.textSize) * 0.32)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .onTapGesture { toggleChrome() }
                    .contextMenu {
                        Menu {
                            ForEach(HighlightColors.names, id: \.self) { name in
                                Button {
                                    highlightTarget = HighlightTarget(kind: UserStore.Kind.beseda, ref: besedaRef,
                                                                      title: summary.name, block: block.textNumber,
                                                                      text: block.text, colorName: name)
                                } label: {
                                    Label(HighlightColors.title(name), systemImage: "circle.fill")
                                }
                            }
                        } label: {
                            Label("Маркирай с цвят", systemImage: "highlighter")
                        }
                        Button {
                            highlightTarget = HighlightTarget(kind: UserStore.Kind.beseda, ref: besedaRef,
                                                              title: summary.name, block: block.textNumber,
                                                              text: block.text, wantsNote: true)
                        } label: {
                            Label("Маркирай и бележка…", systemImage: "square.and.pencil")
                        }
                        if let firstH = user.highlightsFor(kind: UserStore.Kind.beseda, ref: besedaRef, block: block.textNumber).first {
                            Button {
                                highlightTarget = HighlightTarget(kind: UserStore.Kind.beseda, ref: besedaRef,
                                                                  title: summary.name, block: block.textNumber,
                                                                  text: block.text, highlightID: firstH.id)
                            } label: {
                                Label("Редактирай маркера…", systemImage: "pencil")
                            }
                        }
                        Button {
                            copyToClipboard(block.text)
                        } label: {
                            Label("Копирай текста", systemImage: "doc.on.doc")
                        }
                    }
            }
        }
    }

    /// Едно докосване в средата на екрана: скрива/показва контролите.
    private func toggleChrome() {
        withAnimation(.easeOut(duration: 0.18)) { chromeVisible.toggle() }
    }

    private var besedaRef: String { UserStore.besedaRef(summary) }

    /// Пуска SoundCloud плейъра (глобалният, който може да се свива).
    private func startAudio(_ track: BesedaAudio) {
        env.soundcloud.play(track: track, title: summary.name)
    }

    @ViewBuilder
    private func playAudioButton(_ title: String) -> some View {
        if audioTracks.count > 1 {
            Menu {
                ForEach(audioTracks) { t in
                    Button(t.label.isEmpty ? t.url : t.label) { startAudio(t) }
                }
            } label: {
                Label(title, systemImage: "cloud.fill")
                    .font(.subheadline)
            }
        } else {
            Button {
                if let first = audioTracks.first { startAudio(first) }
            } label: {
                Label(title, systemImage: "cloud.fill")
                    .font(.subheadline)
            }
        }
    }

    private func attributedText(for block: BesedaBlock) -> AttributedString {
        var attr = matches.isEmpty
            ? AttributedString(block.text)
            : TextMarkup.attributed(text: block.text, matches: matches, column: block.textColumn)
        let hs = user.highlightsFor(kind: UserStore.Kind.beseda, ref: besedaRef, block: block.textNumber)
        for h in hs {
            applyHighlight(&attr, start: h.start, length: h.length, colorName: h.color)
        }
        return attr
    }

    private func pictureURL(for original: String) -> URL {
        let dir = env.data.picturesDirectory()
        let names = BesediStore.pictureFileNames(from: original)
        for name in names {
            let url = dir.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return dir.appendingPathComponent(names.first ?? original)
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
            let preferred = UserDefaults.standard.integer(forKey: "bg.uzunov.probujdane.preferredVariant")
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

        // SoundCloud записи за беседата (по id от линка beseda.php?id=N).
        if let bid = Self.besedaSiteID(from: summary.link), let extra = env.extra {
            let b = bid
            audioTracks = await Task.detached(priority: .utility) { extra.besedaAudio(besedaID: b) }.value
        }

        // Стар правопис като алтернативна версия на същата беседа.
        let ref = UserStore.besedaRef(summary)
        starID = env.extra?.starSourceID(forBesedaRef: ref)
        if starID != nil || variants.count > 1 {
            versionChooser = true
        }

        if !localQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            await runLocalSearch(scrollToFirst: true)
        }
    }

    /// Извлича id от линк като http://beinsa.bg/beseda.php?id=123.
    static func besedaSiteID(from link: String) -> Int? {
        guard let comps = URLComponents(string: link),
              let value = comps.queryItems?.first(where: { $0.name == "id" })?.value else { return nil }
        return Int(value)
    }

    private func loadStarText() {
        guard let id = starID, starText == nil else { return }
        starText = env.extra?.starText(sourceID: id)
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
    @State private var image: NSImage?
    @State private var failed = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            if let image {
                Group {
                    if scheme == .dark {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFit()
                            .colorInvert()
                    } else {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFit()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
            } else if failed {
                EmptyView()
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .separatorColor).opacity(0.25))
                    .frame(height: 160)
                    .overlay { ProgressView() }
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: fileURL) {
            let path = fileURL.path
            let loaded = await Task.detached(priority: .utility) { NSImage(contentsOfFile: path) }.value
            if let loaded {
                image = loaded
            } else {
                failed = true
            }
        }
    }
}
