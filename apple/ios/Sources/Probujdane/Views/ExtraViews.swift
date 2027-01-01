import SwiftUI
import PDFKit
import CoreImage
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// „Библиотека“ — допълнителните колекции от BeinsaBG архива
/// (Свещени думи на Учителя, стар правопис, Библия, Псалми…).
struct ExtraLibraryView: View {
    @EnvironmentObject private var env: AppEnvironment

    @State private var collections: [ExtraStore.Collection] = []
    @State private var loading = true

    var body: some View {
        Group {
            if loading {
                ProgressView("Зареждане…")
            } else if collections.isEmpty {
                ContentUnavailableView("Няма допълнителни книги", systemImage: "books.vertical",
                                       description: Text("Архивът с допълнителни колекции не е намерен."))
            } else {
                List {
                    ForEach(collections) { collection in
                        NavigationLink(value: Route.extraList(collection.id, collection.title)) {
                            HStack(spacing: 14) {
                                Image(systemName: "text.book.closed.fill")
                                    .font(.title2)
                                    .foregroundStyle(.tint)
                                    .frame(width: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(collection.title)
                                        .font(.headline)
                                    Text("\(collection.itemsCount) части")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Библиотека")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: env.extra != nil) { await load() }
    }

    private func load() async {
        guard let store = env.extra else {
            loading = false
            return
        }
        let loaded = await Task.detached(priority: .userInitiated) { store.collections() }.value
        // „Ноти към песните“ вече са в плейъра на песните (Текст / Ноти), не в Библиотеката.
        collections = loaded.filter { $0.id != "noti" && $0.id != "star_pravopis" }
        loading = false
    }
}

/// Списък с частите (главите) на една допълнителна колекция.
struct ExtraListView: View {
    @EnvironmentObject private var env: AppEnvironment
    let collection: String
    let title: String

    @State private var items: [ExtraStore.Item] = []
    @State private var loading = true
    @State private var query = ""

    var body: some View {
        Group {
            if collection == "bible_uchitelya" {
                BibleTOCView()
            } else if loading {
                ProgressView("Зареждане…")
            } else if items.isEmpty {
                ContentUnavailableView("Няма съдържание", systemImage: "book.closed",
                                       description: Text("Тази колекция е празна."))
            } else {
                List {
                    ForEach(filtered) { item in
                        NavigationLink(value: Route.extraItem(item.id)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.body)
                                if !item.subtitle.isEmpty {
                                    Text(item.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
                .listStyle(.plain)
                .searchable(text: $query, prompt: "Търсене в \(title.lowercased())")
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: env.extra != nil) { await load() }
    }

    private var filtered: [ExtraStore.Item] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    private func load() async {
        guard let store = env.extra else {
            loading = false
            return
        }
        let coll = collection
        let loaded = await Task.detached(priority: .userInitiated) { store.items(collection: coll) }.value
        items = loaded
        loading = false
    }
}

/// Четец на част от допълнителна колекция (заглавни + текст).
struct ExtraReaderView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var settings: AppSettings

    let itemID: Int

    @State private var viewID: Int?
    @State private var item: ExtraStore.Item?
    @State private var texts: [ExtraStore.TextBlock] = []
    @State private var pdfURL: URL?
    @State private var pageImage: PlatformImage?
    @State private var loading = true
    @State private var noteTarget: NoteTarget?
    @State private var prevItem: Int?
    @State private var nextItem: Int?
    @State private var chromeVisible = true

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
                    } else {
                        if let pdfURL {
                            NotesPDFPanel(url: pdfURL)
                                .frame(height: 580)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        if let pageImage {
                            PageImageView(image: pageImage)
                                .frame(maxWidth: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        if texts.allSatisfy({ $0.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
                           pdfURL == nil, pageImage == nil {
                            Text("Няма текст.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(Array(texts.enumerated()), id: \.offset) { _, block in
                            let body = block.body.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !body.isEmpty {
                                Text(body)
                                    .font(.system(size: CGFloat(settings.textSize), design: .serif))
                                    .lineSpacing(CGFloat(settings.textSize) * 0.32)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                                    .onTapGesture { toggleChrome() }
                            }
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .readerScrollMarker(space: "extraScroll")
            }
        }
        }
        .coordinateSpace(name: "extraScroll")
        .readerScrollTracking(visible: $chromeVisible)
        .readerChrome(visible: chromeVisible)
        .navigationTitle(item?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        #if os(iOS)
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) { pageNav }
            ToolbarItemGroup(placement: .topBarTrailing) { tocButton }
        }
        #else
        .toolbar {
            ToolbarItemGroup(placement: .navigation) { pageNav }
            ToolbarItemGroup(placement: .primaryAction) { tocButton }
        }
        #endif
        .userActionsToolbar(kind: UserStore.Kind.extra, ref: "\(activeID)",
                            title: item?.title ?? "",
                            subtitle: "Библиотека", noteTarget: $noteTarget)
        .sheet(item: $noteTarget) { NoteEditorView(target: $0) }
        .task(id: [activeID, env.extra == nil ? 0 : 1]) { await load() }
    }

    private var bookContent: some View {
        BookPagedView(paras: bookParas, onTap: { toggleChrome() })
            .navigationTitle(item?.title ?? "")
            .navigationBarTitleDisplayMode(.inline)
    }

    private var bookParas: [BookPara] {
        var out: [BookPara] = []
        var i = 0
        if let title = item?.title, !title.isEmpty {
            out.append(BookPara(id: i, text: title, kind: .title, serif: false)); i += 1
        }
        for block in texts {
            let body = block.body.trimmingCharacters(in: .whitespacesAndNewlines)
            if !body.isEmpty { out.append(BookPara(id: i, text: body, kind: .body, serif: true)); i += 1 }
        }
        return out
    }

    private var activeID: Int { viewID ?? itemID }

    /// Едно докосване по текста: скрива/показва контролите.
    private func toggleChrome() {
        withAnimation(.easeOut(duration: 0.18)) { chromeVisible.toggle() }
    }

    @ViewBuilder
    private var pageNav: some View {
        if let prevItem {
            Button {
                viewID = prevItem
            } label: {
                Image(systemName: "chevron.left")
            }
            .accessibilityLabel("Предишна страница")
        }
        if let nextItem {
            Button {
                viewID = nextItem
            } label: {
                Image(systemName: "chevron.right")
            }
            .accessibilityLabel("Следваща страница")
        }
    }

    @ViewBuilder
    private var tocButton: some View {
        if item?.collection == "bible_uchitelya" {
            NavigationLink(value: Route.extraList("bible_uchitelya", "Библията на Учителя")) {
                Image(systemName: "list.bullet")
            }
            .accessibilityLabel("Съдържание")
        }
    }

    private func load() async {
        guard let store = env.extra else {
            loading = false
            return
        }
        loading = true
        item = nil
        texts = []
        pdfURL = nil
        pageImage = nil
        let id = activeID
        let loaded = await Task.detached(priority: .userInitiated) { () -> (ExtraStore.Item?, [ExtraStore.TextBlock], [ExtraStore.MediaItem]) in
            (store.item(id: id), store.texts(itemID: id), store.media(itemID: id))
        }.value
        item = loaded.0
        texts = loaded.1
        if let it = item, it.collection == "bible_uchitelya", let page = Int(it.sourceID) {
            prevItem = page > 1 ? store.biblePageItemID(page: page - 1) : nil
            nextItem = store.biblePageItemID(page: page + 1)
        } else {
            prevItem = nil
            nextItem = nil
        }
        if let pdf = loaded.2.first(where: { $0.path.lowercased().hasSuffix(".pdf") }) {
            let url = env.data.extraMediaURL(path: pdf.path)
            if FileManager.default.fileExists(atPath: url.path) { pdfURL = url }
        }
        if let img = loaded.2.first(where: { ["jpg", "jpeg", "png"].contains(($0.path as NSString).pathExtension.lowercased()) }) {
            let url = env.data.extraMediaURL(path: img.path)
            if FileManager.default.fileExists(atPath: url.path) {
                let path = url.path
                pageImage = await Task.detached(priority: .userInitiated) { loadPlatformImage(path) }.value
            }
        }
        loading = false
    }
}


#if os(iOS)
typealias PlatformImage = UIImage
func loadPlatformImage(_ path: String) -> PlatformImage? { UIImage(contentsOfFile: path) }
#else
typealias PlatformImage = NSImage
func loadPlatformImage(_ path: String) -> PlatformImage? { NSImage(contentsOfFile: path) }
#endif

/// Картинка от колекция или беседа. В нощен режим цветовете се обръщат
/// (сканираните страници са с бял фон — иначе заслепяват).
struct PageImageView: View {
    let image: PlatformImage
    @Environment(\.colorScheme) private var scheme

    private var base: Image {
        #if os(iOS)
        Image(uiImage: image)
        #else
        Image(nsImage: image)
        #endif
    }

    var body: some View {
        if scheme == .dark {
            base.resizable().scaledToFit().colorInvert()
        } else {
            base.resizable().scaledToFit()
        }
    }
}

/// PDF изглед за нотите (PDFKit). В нощен режим страниците се рендират като
/// инвертирани картинки — PDFKit няма вградена инверсия.
struct ExtraPDFView: View {
    let url: URL
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if scheme == .dark {
            InvertedPDFPagesView(url: url)
        } else {
            RawPDFView(url: url)
        }
    }
}

#if os(iOS)
private struct RawPDFView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document?.documentURL != url {
            view.document = PDFDocument(url: url)
        }
    }
}
#else
private struct RawPDFView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        if view.document?.documentURL != url {
            view.document = PDFDocument(url: url)
        }
    }
}
#endif

/// Страниците на PDF като инвертирани изображения (за нощен режим).
struct InvertedPDFPagesView: View {
    let url: URL
    @State private var pages: [PlatformImage]?

    var body: some View {
        Group {
            if let pages, !pages.isEmpty {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(Array(pages.enumerated()), id: \.offset) { _, img in
                            PageImageView(image: img)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.vertical, 4)
                }
            } else if pages == nil {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Text("PDF не може да се отвори")
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: url) {
            let u = url
            pages = await Task.detached(priority: .userInitiated) { invertedPDFPages(u) }.value
        }
    }
}

/// Споделен CIContext за инверсията.
private let invertCIContext = CIContext()

/// Инвертира цвета на изображение (бяло → черно).
func invertedCGImage(_ cg: CGImage) -> CGImage? {
    guard let filter = CIFilter(name: "CIColorInvert") else { return nil }
    filter.setValue(CIImage(cgImage: cg), forKey: kCIInputImageKey)
    guard let out = filter.outputImage else { return nil }
    return invertCIContext.createCGImage(out, from: out.extent)
}

/// Рендерира всички страници на PDF и връща инвертирани изображения.
func invertedPDFPages(_ url: URL) -> [PlatformImage] {
    guard let doc = PDFDocument(url: url) else { return [] }
    var out: [PlatformImage] = []
    for i in 0..<doc.pageCount {
        guard let page = doc.page(at: i) else { continue }
        if let img = invertedPDFPage(page) { out.append(img) }
    }
    return out
}

#if os(iOS)
private func invertedPDFPage(_ page: PDFPage) -> PlatformImage? {
    let box = page.bounds(for: .mediaBox)
    guard box.width > 0, box.height > 0 else { return nil }
    let scale: CGFloat = 2
    let size = CGSize(width: box.width * scale, height: box.height * scale)
    let format = UIGraphicsImageRendererFormat.default()
    format.scale = 1
    format.opaque = true
    let img = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
        UIColor.white.setFill()
        ctx.fill(CGRect(origin: .zero, size: size))
        let cg = ctx.cgContext
        cg.translateBy(x: 0, y: size.height)
        cg.scaleBy(x: scale, y: -scale)
        page.draw(with: .mediaBox, to: cg)
    }
    guard let cg = img.cgImage, let inv = invertedCGImage(cg) else { return img }
    return UIImage(cgImage: inv)
}
#else
private func invertedPDFPage(_ page: PDFPage) -> PlatformImage? {
    let box = page.bounds(for: .mediaBox)
    guard box.width > 0, box.height > 0 else { return nil }
    let scale: CGFloat = 2
    let w = Int(box.width * scale), h = Int(box.height * scale)
    guard w > 0, h > 0,
          let cg = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    cg.setFillColor(CGColor(gray: 1, alpha: 1))
    cg.fill(CGRect(x: 0, y: 0, width: w, height: h))
    cg.scaleBy(x: scale, y: scale)
    page.draw(with: .mediaBox, to: cg)
    guard let base = cg.makeImage() else { return nil }
    let outCG = invertedCGImage(base) ?? base
    return NSImage(cgImage: outCG, size: NSSize(width: box.width, height: box.height))
}
#endif

/// Панел с PDF нотите: PDF + бутони за цял екран и печат.
struct NotesPDFPanel: View {
    let url: URL
    @State private var fullscreen = false

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 16) {
                Spacer()
                Button {
                    fullscreen = true
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                }
                .accessibilityLabel("Ноти на цял екран")
                Button {
                    printPDF(url)
                } label: {
                    Image(systemName: "printer")
                }
                .accessibilityLabel("Печат на нотите")
            }
            .font(.title3)
            .padding(.horizontal, 6)
            .padding(.top, 4)

            ExtraPDFView(url: url)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .pdfFullscreen(isPresented: $fullscreen, url: url)
    }
}

/// Нотите на цял екран.
struct FullscreenPDFView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ExtraPDFView(url: url)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("Ноти")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Затвори") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            printPDF(url)
                        } label: {
                            Image(systemName: "printer")
                        }
                        .accessibilityLabel("Печат")
                    }
                }
        }
    }
}

extension View {
    @ViewBuilder
    func pdfFullscreen(isPresented: Binding<Bool>, url: URL) -> some View {
        #if os(iOS)
        self.fullScreenCover(isPresented: isPresented) { FullscreenPDFView(url: url) }
        #else
        self.sheet(isPresented: isPresented) {
            FullscreenPDFView(url: url)
                .frame(minWidth: 760, minHeight: 900)
        }
        #endif
    }
}

#if os(iOS)
func printPDF(_ url: URL) {
    guard let data = try? Data(contentsOf: url) else { return }
    let info = UIPrintInfo(dictionary: nil)
    info.outputType = .general
    info.jobName = "Ноти"
    let controller = UIPrintInteractionController.shared
    controller.printInfo = info
    controller.printingItem = data
    controller.present(animated: true)
}
#else
func printPDF(_ url: URL) {
    guard let doc = PDFDocument(url: url) else { return }
    let info = NSPrintInfo.shared
    info.horizontalPagination = .fit
    info.verticalPagination = .automatic
    if let op = doc.printOperation(for: info, scalingMode: .pageScaleToFit, autoRotate: true) {
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        op.run()
    }
}
#endif
