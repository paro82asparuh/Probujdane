import SwiftUI
import CoreText

#if os(iOS)
import UIKit
import AVFoundation
import MediaPlayer
private typealias BookFont = UIFont
private typealias BookColor = UIColor
#else
import AppKit
private typealias BookFont = NSFont
private typealias BookColor = NSColor
#endif

/// Абзац за режим „Книга“.
enum BookKind {
    case title
    case heading
    case body
    case centered
    case caption
}

struct BookPara: Identifiable {
    let id: Int
    var text: String = ""
    var kind: BookKind = .body
    var serif: Bool = true
    var imageURL: URL? = nil
    var hexForeground: String? = nil
    var bold: Bool = false
}

/// Една страница: или текст, или картинка.
struct BookPage: Identifiable {
    let id: Int
    let text: NSAttributedString?
    let imageURL: URL?
}

// MARK: - Шрифтове и цветове

private func bookFont(size: CGFloat, weight: Bool, serif: Bool) -> BookFont {
#if os(iOS)
    let base = UIFont.systemFont(ofSize: size, weight: weight ? .semibold : .regular)
    if serif, let d = base.fontDescriptor.withDesign(.serif) {
        return UIFont(descriptor: d, size: size)
    }
    return base
#else
    let base = NSFont.systemFont(ofSize: size, weight: weight ? .semibold : .regular)
    if serif, let d = base.fontDescriptor.withDesign(.serif), let f = NSFont(descriptor: d, size: size) {
        return f
    }
    return base
#endif
}

private func bookLabelColor() -> BookColor {
#if os(iOS)
    return .label
#else
    return .labelColor
#endif
}

private func bookSecondaryLabelColor() -> BookColor {
#if os(iOS)
    return .secondaryLabel
#else
    return .secondaryLabelColor
#endif
}

private func bookHexColor(_ hex: String) -> BookColor {
    var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    if cleaned.hasPrefix("#") { cleaned.removeFirst() }
    var v: UInt64 = 0
    Scanner(string: cleaned).scanHexInt64(&v)
    let r = CGFloat((v >> 16) & 0xFF) / 255.0
    let g = CGFloat((v >> 8) & 0xFF) / 255.0
    let b = CGFloat(v & 0xFF) / 255.0
#if os(iOS)
    return UIColor(red: r, green: g, blue: b, alpha: 1)
#else
    return NSColor(red: r, green: g, blue: b, alpha: 1)
#endif
}

// MARK: - Пагинация

/// Разделя абзаците на страници, които се събират в даден правоъгълник
/// (CoreText мери колко текст влиза на страница).
enum BookPaginator {

    static func pages(for paras: [BookPara], textSize: CGFloat, pageSize: CGSize) -> [BookPage] {
        guard pageSize.width > 40, pageSize.height > 40 else { return [] }
        var out: [BookPage] = []
        var run: [BookPara] = []

        func flush() {
            guard !run.isEmpty else { return }
            let attr = attributed(run, textSize: textSize)
            for sub in split(attr, pageSize: pageSize) {
                out.append(BookPage(id: out.count, text: sub, imageURL: nil))
            }
            run.removeAll()
        }

        for p in paras {
            if let url = p.imageURL {
                flush()
                out.append(BookPage(id: out.count, text: nil, imageURL: url))
            } else if p.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                continue
            } else {
                run.append(p)
            }
        }
        flush()
        return out
    }

    static func attributed(_ paras: [BookPara], textSize: CGFloat) -> NSAttributedString {
        let out = NSMutableAttributedString()
        for p in paras {
            // Страницата се мери и рисува и с CoreText (BookPageTextView) в един и същ
            // правоъгълник, затова отстъпите от NSParagraphStyle тук важат 1:1 и за
            // двете — измереното съвпада с нарисуваното.
            let style = NSMutableParagraphStyle()
            switch p.kind {
            case .title, .centered, .caption:
                style.alignment = .center
            default:
                style.alignment = .natural
            }
            // Междуредово отстояние и въздушна празнина между абзаците (заглавие/дата —
            // по-голяма, за да личи къде свършва заглавието и започва беседата).
            style.lineSpacing = textSize * 0.32
            switch p.kind {
            case .title, .heading, .caption:
                style.paragraphSpacing = textSize * 0.9
            default:
                style.paragraphSpacing = textSize * 0.55
            }
            let size: CGFloat
            let bold: Bool
            switch p.kind {
            case .title:
                size = textSize + 8
                bold = true
            case .heading:
                size = textSize + 3
                bold = true
            case .caption:
                size = max(10, textSize - 3)
                bold = false
            default:
                size = textSize
                bold = p.bold
            }
            let font = bookFont(size: size, weight: bold, serif: p.serif)
            let color: BookColor = p.hexForeground.map(bookHexColor)
                ?? (p.kind == .caption ? bookSecondaryLabelColor() : bookLabelColor())
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .paragraphStyle: style,
                .foregroundColor: color,
            ]
            out.append(NSAttributedString(string: p.text + "\n", attributes: attrs))
        }
        return out
    }

    static func split(_ attr: NSAttributedString, pageSize: CGSize) -> [NSAttributedString] {
        var result: [NSAttributedString] = []
        let total = attr.length
        guard total > 0 else { return [] }
        let framesetter = CTFramesetterCreateWithAttributedString(attr)
        let ns = attr.string as NSString
        // Височината е точно колкото страницата (минус 1 pt за закръгляне):
        // измереното с CoreText трябва да съвпада с нарисуваното от SwiftUI.
        let rect = CGRect(x: 0, y: 0, width: pageSize.width, height: max(1, pageSize.height - 1))
        let path = CGPath(rect: rect, transform: nil)
        var start = 0
        var guardCount = 0
        while start < total && guardCount < 4000 {
            guardCount += 1
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: start, length: 0), path, nil)
            let visible = CTFrameGetVisibleStringRange(frame)
            if visible.length <= 0 { break }
            var len = min(visible.length, total - start)
            // Нов ред в края на страницата: SwiftUI Text би го нарисувал като още един
            // празен ред и редът би излязъл извън страницата (отрязване с „…“).
            while len > 1 && (ns.character(at: start + len - 1) == 10 || ns.character(at: start + len - 1) == 13) {
                len -= 1
            }
            result.append(attr.attributedSubstring(from: NSRange(location: start, length: len)))
            start += min(visible.length, total - start)
        }
        return result
    }
}

// MARK: - Картинка в страница

private struct BookPageImage: View {
    let url: URL
    @Environment(\.colorScheme) private var scheme
    @State private var image: PlatformImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                Group {
                    if scheme == .dark {
#if os(iOS)
                        Image(uiImage: image).resizable().scaledToFit().colorInvert()
#else
                        Image(nsImage: image).resizable().scaledToFit().colorInvert()
#endif
                    } else {
#if os(iOS)
                        Image(uiImage: image).resizable().scaledToFit()
#else
                        Image(nsImage: image).resizable().scaledToFit()
#endif
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
            } else if !failed {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.secondary.opacity(0.12))
                    .overlay { ProgressView() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: url) {
            let path = url.path
#if os(iOS)
            let loaded = await Task.detached(priority: .utility) { UIImage(contentsOfFile: path) }.value
#else
            let loaded = await Task.detached(priority: .utility) { NSImage(contentsOfFile: path) }.value
#endif
            if let loaded { image = loaded } else { failed = true }
        }
    }
}

// MARK: - Въвеждане (скрол/стрелки на macOS, бутони за звука на iOS)

#if os(macOS)
/// Хваща скрол колелцето/тракпада (вкл. хоризонталния жест на Magic Mouse) и
/// стрелките на клавиатурата, докато четецът е на екран. Локални NSEvent монитори —
/// не се намесват в кликовете по бутоните и текста.
final class BookInputMonitor {
    /// +1 = следваща страница, -1 = предишна.
    var onTurn: ((Int) -> Void)?

    private var scrollToken: Any?
    private var keyToken: Any?
    private var accumX: CGFloat = 0
    private var accumY: CGFloat = 0
    private var lastEvent: TimeInterval = 0
    private var lastTurn: TimeInterval = 0
    private var consumed = false
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        scrollToken = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            self?.handleScroll(event)
            return event
        }
        keyToken = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handleKey(event) ? nil : event
        }
    }

    func stop() {
        guard started else { return }
        started = false
        if let t = scrollToken { NSEvent.removeMonitor(t) }
        if let t = keyToken { NSEvent.removeMonitor(t) }
        scrollToken = nil
        keyToken = nil
        accumX = 0
        accumY = 0
    }

    private func handleScroll(_ event: NSEvent) {
        // Инерцията след вдигане на пръстите не я броим за ново прелистване.
        if event.momentumPhase != [] { return }
        let now = Date().timeIntervalSince1970
        // Нов жест = нова пауза от поне 0.45 s между събитията.
        if now - lastEvent > 0.45 { accumX = 0; accumY = 0; consumed = false }
        lastEvent = now
        // Един жест прелиства най-много една страница.
        if consumed { return }
        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY
        if !event.hasPreciseScrollingDeltas {
            // Обикновено колелце: едно цъкане = един ред.
            if dy <= -1 { accumX = 0; accumY = 0; fire(1, fromScroll: true); return }
            if dy >= 1 { accumX = 0; accumY = 0; fire(-1, fromScroll: true); return }
            if dx <= -1 { accumX = 0; accumY = 0; fire(1, fromScroll: true); return }
            if dx >= 1 { accumX = 0; accumY = 0; fire(-1, fromScroll: true); return }
            return
        }
        accumX += dx
        accumY += dy
        // Жестът се определя по по-силната ос. Отрицателна делта = напред
        // (скрол надолу/надясно), положителна = назад (нагоре/наляво).
        let threshold: CGFloat = 24
        if abs(accumY) >= abs(accumX) {
            if accumY <= -threshold { accumX = 0; accumY = 0; fire(1, fromScroll: true) }
            else if accumY >= threshold { accumX = 0; accumY = 0; fire(-1, fromScroll: true) }
        } else {
            if accumX <= -threshold { accumX = 0; accumY = 0; fire(1, fromScroll: true) }
            else if accumX >= threshold { accumX = 0; accumY = 0; fire(-1, fromScroll: true) }
        }
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        // Не пипаме клавишите, докато се пише в текстово поле или е отворен лист.
        if event.window?.isSheet == true { return false }
        if event.window?.attachedSheet != nil { return false }
        if event.window?.firstResponder is NSTextView { return false }
        if !event.modifierFlags.intersection([.command, .option, .control]).isEmpty { return false }
        let delta: Int
        switch event.keyCode {
        case 123, 126: delta = -1   // лява / нагоре стрелка → предишна
        case 124, 125: delta = 1    // дясна / надолу стрелка → следваща
        case 49: delta = 1          // интервал → следваща
        case 116: delta = -1        // Page Up
        case 121: delta = 1         // Page Down
        default: return false
        }
        fire(delta)
        return true
    }

    private func fire(_ delta: Int, fromScroll: Bool = false) {
        let now = Date().timeIntervalSince1970
        guard now - lastTurn > 0.25 else { return }
        lastTurn = now
        if fromScroll { consumed = true }
        onTurn?(delta)
    }
}
#endif

#if os(iOS)
/// Превключва страниците с бутоните за силата на звука (като в iBooks:
/// НАМАЛЯНЕ = следваща страница, УВЕЛИЧЕНИЕ = предишна), но само когато не свири
/// музика или аудио беседа. Ползва скрит MPVolumeView + KVO на outputVolume и връща
/// обема обратно.
final class BookVolumePager {
    var onNext: (() -> Void)?
    var onPrev: (() -> Void)?
    /// Връща true, ако в момента свири музика/беседа — тогава бутоните регулират звука.
    var isPlaying: (() -> Bool)?

    private var volumeView: MPVolumeView?
    private var observation: NSKeyValueObservation?
    private var baseline: Float = -1
    private var ignoreUntil = Date.distantPast
    private var lastTurn = Date.distantPast
    private var started = false
    private var sessionActive = false

    func start() {
        guard !started else { return }
        started = true
        let session = AVAudioSession.sharedInstance()
        // Сесията трябва да е активна, за да идват KVO известия за силата на звука.
        // Ако в момента свири наша музика/беседа — не пипаме сесията.
        if !(isPlaying?() ?? false) {
            try? session.setActive(true)
            sessionActive = true
        }
        baseline = session.outputVolume
        let vv = MPVolumeView(frame: CGRect(x: -2000, y: -2000, width: 120, height: 40))
        vv.alpha = 0.01
        vv.isUserInteractionEnabled = false
        window?.addSubview(vv)
        vv.layoutIfNeeded()
        volumeView = vv
        observation = session.observe(\.outputVolume, options: [.new]) { [weak self] _, change in
            guard let new = change.newValue else { return }
            Task { @MainActor in self?.volumeChanged(to: new) }
        }
    }

    func stop() {
        guard started else { return }
        started = false
        observation?.invalidate()
        observation = nil
        volumeView?.removeFromSuperview()
        volumeView = nil
        if sessionActive, !(isPlaying?() ?? false) {
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        }
        sessionActive = false
        baseline = -1
    }

    @MainActor
    private func volumeChanged(to new: Float) {
        guard started else { return }
        // Свири музика/беседа — бутоните за звука си вършат работата.
        if isPlaying?() ?? false {
            baseline = new
            ignoreUntil = Date().addingTimeInterval(0.05)
            return
        }
        if Date() < ignoreUntil { return }
        guard baseline >= 0 else { baseline = new; return }
        if abs(new - baseline) < 0.001 { return }   // това е нашето връщане на обема
        let up = new > baseline
        // Връщаме обема до стойността преди натискането.
        ignoreUntil = Date().addingTimeInterval(0.2)
        setVolume(baseline)
        guard Date().timeIntervalSince(lastTurn) > 0.12 else { return }
        lastTurn = Date()
        // Обърнато (като в iBooks): увеличаване на звука = предишна, намаляване = следваща.
        if up { onPrev?() } else { onNext?() }
    }

    private func setVolume(_ value: Float) {
        guard let vv = volumeView, let slider = Self.findSlider(in: vv) else { return }
        slider.value = value
        slider.sendActions(for: .valueChanged)
    }

    private static func findSlider(in view: UIView) -> UISlider? {
        if let s = view as? UISlider { return s }
        for sub in view.subviews {
            if let s = findSlider(in: sub) { return s }
        }
        return nil
    }

    private var window: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first(where: { $0.isKeyWindow })
            ?? UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first
    }
}
#endif

// MARK: - Рисуване на страницата с CoreText

/// SwiftUI `Text` мери и рисува с малко по-високи редове и по-различен пренос на
/// думите от CoreText — затова страницата или се отрязва с „…“, или остава празно
/// място. Затова рисуваме страницата директно с CoreText в точно същия правоъгълник,
/// с който е измерена: измереното и нарисуваното съвпадат 1:1.
#if os(iOS)
private struct BookPageTextView: UIViewRepresentable {
    let attr: NSAttributedString

    func makeUIView(context: Context) -> BookCTView {
        let v = BookCTView()
        v.backgroundColor = .clear
        v.isOpaque = false
        v.contentMode = .redraw
        v.isUserInteractionEnabled = false
        v.attr = attr
        return v
    }

    func updateUIView(_ view: BookCTView, context: Context) {
        if view.attr !== attr { view.attr = attr }
    }

    final class BookCTView: UIView {
        var attr: NSAttributedString? { didSet { setNeedsDisplay() } }

        override func draw(_ rect: CGRect) {
            guard let ctx = UIGraphicsGetCurrentContext(), let attr else { return }
            // Динамичните цветове (.label) се разресоляват за текущата тема.
            let resolved = NSMutableAttributedString(attributedString: attr)
            let full = NSRange(location: 0, length: resolved.length)
            resolved.enumerateAttribute(.foregroundColor, in: full) { value, range, _ in
                if let c = value as? UIColor {
                    resolved.addAttribute(.foregroundColor, value: c.resolvedColor(with: traitCollection), range: range)
                }
            }
            ctx.saveGState()
            ctx.textMatrix = .identity
            // UIKit е с обърната надолу ос; CoreText рисува в стандартна (нагоре).
            ctx.translateBy(x: 0, y: bounds.height)
            ctx.scaleBy(x: 1, y: -1)
            let path = CGPath(rect: CGRect(x: 0, y: 0, width: bounds.width, height: max(1, bounds.height - 1)), transform: nil)
            let fs = CTFramesetterCreateWithAttributedString(resolved)
            let frame = CTFramesetterCreateFrame(fs, CFRange(location: 0, length: 0), path, nil)
            CTFrameDraw(frame, ctx)
            ctx.restoreGState()
        }
    }
}
#else
private struct BookPageTextView: NSViewRepresentable {
    let attr: NSAttributedString

    func makeNSView(context: Context) -> BookCTView {
        let v = BookCTView()
        v.attr = attr
        return v
    }

    func updateNSView(_ view: BookCTView, context: Context) {
        if view.attr !== attr { view.attr = attr }
    }

    final class BookCTView: NSView {
        var attr: NSAttributedString? { didSet { needsDisplay = true } }
        override var isOpaque: Bool { false }
        /// Кликовете отиват към SwiftUI (докосване в средата = скрий/покажи лентите).
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func draw(_ dirtyRect: NSRect) {
            guard let ctx = NSGraphicsContext.current?.cgContext, let attr else { return }
            let resolved = NSMutableAttributedString(attributedString: attr)
            let full = NSRange(location: 0, length: resolved.length)
            resolved.enumerateAttribute(.foregroundColor, in: full) { value, range, _ in
                if let c = value as? NSColor {
                    resolved.addAttribute(.foregroundColor, value: c.usingColorSpace(.deviceRGB) ?? c, range: range)
                }
            }
            let path = CGPath(rect: CGRect(x: 0, y: 0, width: bounds.width, height: max(1, bounds.height - 1)), transform: nil)
            let fs = CTFramesetterCreateWithAttributedString(resolved)
            let frame = CTFramesetterCreateFrame(fs, CFRange(location: 0, length: 0), path, nil)
            CTFrameDraw(frame, ctx)
        }
    }
}
#endif
// MARK: - Четец „страница по страница“

#if os(iOS)
/// Постоянни отстъпи за режим „Книга“: изчисляват се от прозореца, а не от safe area
/// на изгледа — така показването/скриването на навигационната лента НЕ мени
/// разположението и НЕ пре-пагинира текста.
private func bookFixedInsets() -> (top: CGFloat, bottom: CGFloat) {
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    let win = scene?.windows.first(where: { $0.isKeyWindow }) ?? scene?.windows.first
    let safeTop = win?.safeAreaInsets.top ?? 47
    let safeBottom = win?.safeAreaInsets.bottom ?? 34
    // отчет + навигационна лента
    return (safeTop + 44, safeBottom)
}

/// Истински page-curl (като в iBooks): UIPageViewController с `.pageCurl`.
/// На екран се показва една страница; при „Две страници една до друга“ (iPad)
/// BookPagedView ползва TabView (плъзгане), защото там curl-ът е с две лица.
struct BookPageCurlView: UIViewControllerRepresentable {
    let spreads: [[BookPage]]
    let contentSize: CGSize
    let margin: CGFloat
    let topPad: CGFloat
    /// Расте при всяко ново разпределение на страниците (размер/шрифт/съдържание).
    let revision: Int
    @Binding var pos: Int
    var onTap: (() -> Void)? = nil

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let options: [UIPageViewController.OptionsKey: Any] = [
            .spineLocation: NSNumber(value: UIPageViewController.SpineLocation.min.rawValue)
        ]
        let pvc = UIPageViewController(transitionStyle: .pageCurl,
                                       navigationOrientation: .horizontal,
                                       options: options)
        pvc.dataSource = context.coordinator
        pvc.delegate = context.coordinator
        pvc.view.backgroundColor = .clear
        pvc.view.isOpaque = false
        context.coordinator.pvc = pvc
        return pvc
    }

    func updateUIViewController(_ pvc: UIPageViewController, context: Context) {
        context.coordinator.parent = self
        context.coordinator.sync(in: pvc)
    }

    final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var parent: BookPageCurlView
        weak var pvc: UIPageViewController?
        private var controllers: [Int: BookPageCurlVC] = [:]
        private var lastRevision = -1
        private var lastLayout = ""
        private var lastPos = -1

        init(_ parent: BookPageCurlView) { self.parent = parent }

        private func controller(at index: Int) -> BookPageCurlVC? {
            guard parent.spreads.indices.contains(index), let page = parent.spreads[index].first else { return nil }
            if let c = controllers[index], c.page.id == page.id, c.revision == parent.revision { return c }
            let c = BookPageCurlVC(page: page,
                                   contentSize: parent.contentSize,
                                   margin: parent.margin,
                                   topPad: parent.topPad)
            c.pageIndex = index
            c.revision = parent.revision
            c.onTap = { [weak self] in self?.parent.onTap?() }
            controllers[index] = c
            return c
        }

        func sync(in pvc: UIPageViewController) {
            guard !parent.spreads.isEmpty else { return }
            let target = max(0, min(parent.pos, parent.spreads.count - 1))
            let layout = "\(Int(parent.contentSize.width))x\(Int(parent.contentSize.height))|\(Int(parent.margin))|\(Int(parent.topPad))"
            let current = pvc.viewControllers?.first as? BookPageCurlVC

            // Ново разпределение (друг размер/шрифт/съдържание) — пресъздай страниците
            // и застани на текущата позиция без анимация.
            if lastRevision != parent.revision || lastLayout != layout || current == nil {
                lastRevision = parent.revision
                lastLayout = layout
                controllers.removeAll()
                guard let c = controller(at: target) else { return }
                lastPos = target
                pvc.setViewControllers([c], direction: .forward, animated: false, completion: nil)
                return
            }
            // Програмно прелистване (стрелки, брояч, volume бутони) → curl анимация.
            if lastPos != target, let c = controller(at: target) {
                let dir: UIPageViewController.NavigationDirection = target > lastPos ? .forward : .reverse
                lastPos = target
                pvc.setViewControllers([c], direction: dir, animated: true, completion: nil)
            }
        }

        func pageViewController(_ pvc: UIPageViewController,
                                viewControllerBefore viewController: UIViewController) -> UIViewController? {
            guard let c = viewController as? BookPageCurlVC else { return nil }
            return controller(at: c.pageIndex - 1)
        }

        func pageViewController(_ pvc: UIPageViewController,
                                viewControllerAfter viewController: UIViewController) -> UIViewController? {
            guard let c = viewController as? BookPageCurlVC else { return nil }
            return controller(at: c.pageIndex + 1)
        }

        func pageViewController(_ pvc: UIPageViewController,
                                spineLocationFor orientation: UIInterfaceOrientation) -> UIPageViewController.SpineLocation {
            .min
        }

        func pageViewController(_ pvc: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController],
                                transitionCompleted completed: Bool) {
            guard completed, let c = pvc.viewControllers?.first as? BookPageCurlVC else { return }
            controllers[c.pageIndex] = c
            lastPos = c.pageIndex
            if parent.pos != c.pageIndex { parent.pos = c.pageIndex }
        }
    }
}

/// Една страница за curl четеца: CoreText изглед (или картинка) + докосване,
/// което скрива/показва лентите.
final class BookPageCurlVC: UIViewController {
    let page: BookPage
    var pageIndex = 0
    var revision = -1
    var onTap: (() -> Void)?

    private let contentSize: CGSize
    private let margin: CGFloat
    private let topPad: CGFloat
    private var textView: UIView?
    private var imageView: UIImageView?

    init(page: BookPage, contentSize: CGSize, margin: CGFloat, topPad: CGFloat) {
        self.page = page
        self.contentSize = contentSize
        self.margin = margin
        self.topPad = topPad
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.isOpaque = false

        if let attr = page.text {
            let v = BookPageTextView.BookCTView()
            v.backgroundColor = .clear
            v.isOpaque = false
            v.contentMode = .redraw
            v.isUserInteractionEnabled = false
            v.attr = attr
            view.addSubview(v)
            textView = v
        } else if let url = page.imageURL {
            let iv = UIImageView()
            iv.contentMode = .scaleAspectFit
            iv.clipsToBounds = true
            iv.layer.cornerRadius = 8
            view.addSubview(iv)
            imageView = iv
            let dark = traitCollection.userInterfaceStyle == .dark
            Task { @MainActor [weak iv] in
                let path = url.path
                let loaded = await Task.detached(priority: .utility) { UIImage(contentsOfFile: path) }.value
                guard let loaded else { return }
                iv?.image = dark ? Self.inverted(loaded) : loaded
            }
        }

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: BookPageCurlVC, _) in
            self.textView?.setNeedsDisplay()
        }

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let x = max(margin, (view.bounds.width - contentSize.width) / 2)
        let rect = CGRect(x: x, y: topPad, width: contentSize.width, height: contentSize.height)
        textView?.frame = rect
        imageView?.frame = rect
    }

    @objc private func handleTap() { onTap?() }

    /// Инверсия на картинка в тъмна тема (както в SwiftUI изгледа BookPageImage).
    private static func inverted(_ image: UIImage) -> UIImage {
        guard let ci = CIImage(image: image),
              let filter = CIFilter(name: "CIColorInvert") else { return image }
        filter.setValue(ci, forKey: kCIInputImageKey)
        guard let out = filter.outputImage,
              let cg = CIContext().createCGImage(out, from: ci.extent) else { return image }
        return UIImage(cgImage: cg)
    }
}
#endif

/// Показва [paras] като страници (като iBooks). На iPad/Mac при включена настройка
/// „Две страници една до друга“ показва по две страници.
struct BookPagedView: View {
    let paras: [BookPara]
    /// Извиква се при докосване/клик в средата (скрива/показва лентите).
    var onTap: (() -> Void)? = nil

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var scheme
#if os(iOS)
    @EnvironmentObject private var env: AppEnvironment
    @State private var volumePager = BookVolumePager()
#else
    @State private var inputMonitor = BookInputMonitor()
    // Анимация на отгръщане: страницата се върти 3D около левия ръб + сянка.
    @State private var flipPages: [BookPage]? = nil
    @State private var flipAngle: Double = 0
    @State private var flipPendingPos: Int? = nil
    @State private var flipToken = 0
#endif

    @State private var pages: [BookPage] = []
    @State private var spreads: [[BookPage]] = []
    @State private var pos = 0
    @State private var builtKey = ""
    @State private var building = false
    /// Расте при всяко преразпределяне — iOS curl четецът по него пресъздава страниците.
    @State private var revision = 0

    /// Горен отстъп на текста (около 16–20 pt), резерва за брояча долу (~24–28 pt)
    /// и страничен отстъп.
    private let topPad: CGFloat = 18
    private let bottomReserve: CGFloat = 26
    private let margin: CGFloat = 20

    var body: some View {
        GeometryReader { geo in
            let two = settings.twoPage && geo.size.width >= 680
            let gap: CGFloat = two ? 26 : 0
            let count = two ? 2 : 1
            let colW = max(120, (geo.size.width - margin * 2 - gap * CGFloat(count - 1)) / CGFloat(count))
            #if os(iOS)
            let ins = bookFixedInsets()
            let pageTop = ins.top + topPad
            let colH = max(100, geo.size.height - pageTop - ins.bottom - bottomReserve)
            let bottomPad = ins.bottom + 6
            #else
            let pageTop = topPad
            let colH = max(100, geo.size.height - topPad - bottomReserve)
            let bottomPad: CGFloat = 6
            #endif
            let key = "\(Int(colW))x\(Int(colH))|\(settings.textSize)|\(scheme == .dark ? "d" : "l")|\(paras.count)|\(paras.first?.id ?? 0)|\(paras.last?.id ?? 0)"

            ZStack {
                if pages.isEmpty {
                    ProgressView("Подготвяне на страниците…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
#if os(iOS)
                    if two {
                        TabView(selection: $pos) {
                            ForEach(Array(spreads.enumerated()), id: \.offset) { i, spread in
                                spreadRow(spread, gap: gap, colW: colW, colH: colH, topPad: pageTop)
                                    .tag(i)
                                    .contentShape(Rectangle())
                                    .onTapGesture { onTap?() }
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: .never))
                    } else {
                        BookPageCurlView(spreads: spreads,
                                         contentSize: CGSize(width: colW, height: colH),
                                         margin: margin,
                                         topPad: pageTop,
                                         revision: revision,
                                         pos: $pos,
                                         onTap: onTap)
                            .frame(width: geo.size.width, height: pageTop + colH)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    }
#else
                    ZStack {
                        if spreads.indices.contains(pos) {
                            spreadRow(spreads[pos], gap: gap, colW: colW, colH: colH, topPad: pageTop)
                                .overlay {
                                    // Лека сянка върху новата страница, докато старата се отгръща.
                                    if flipPages != nil {
                                        LinearGradient(colors: [Color.black.opacity(0.16 * flipProgress), .clear],
                                                       startPoint: .leading, endPoint: .center)
                                            .allowsHitTesting(false)
                                    }
                                }
                        }
                        if let fp = flipPages {
                            // Страницата трябва да е непрозрачна (хартия), иначе отдолу
                            // прозира следващата и се получава двойно изображение.
                            spreadRow(fp, gap: gap, colW: colW, colH: colH, topPad: pageTop, paper: true)
                                .overlay { flipShadow(colW: colW) }
                                .rotation3DEffect(.degrees(flipAngle),
                                                  axis: (x: 0, y: 1, z: 0),
                                                  anchor: .leading,
                                                  perspective: 0.45)
                                .allowsHitTesting(false)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if onTap != nil { onTap?() }
                    }
                    .overlay(alignment: .leading) { edgeButton(system: "chevron.left") { turn(-1) } }
                    .overlay(alignment: .trailing) { edgeButton(system: "chevron.right") { turn(1) } }
                    // ВАЖНО: без .focusable() — иначе в цял екран macOS рисува лилав
                    // focus ring през целия връх на страницата. Клавишите ги хваща
                    // BookInputMonitor (стрелки, интервал, Page Up/Down).
#endif
                }

                // Брояч на страниците долу (в рамките на bottomReserve)
                if !pages.isEmpty {
                    VStack {
                        Spacer()
                        HStack(spacing: 6) {
                            if pos > 0 {
                                Button { turn(-1) } label: { Image(systemName: "chevron.left") }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Предишна страница")
                            }
                            Text(pageCounter(two: two))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            if pos < spreads.count - 1 {
                                Button { turn(1) } label: { Image(systemName: "chevron.right") }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Следваща страница")
                            }
                        }
                        .padding(.bottom, bottomPad)
                    }
                    .allowsHitTesting(true)
                }
            }
            .task(id: key) { await rebuild(width: colW, height: colH, two: two) }
#if os(iOS)
            .toolbar(.hidden, for: .tabBar)
            .onAppear {
                volumePager.onNext = { turn(1) }
                volumePager.onPrev = { turn(-1) }
                volumePager.isPlaying = { env.player.isPlaying || env.soundcloud.current != nil }
                volumePager.start()
            }
            .onDisappear { volumePager.stop() }
#else
            .onAppear {
                inputMonitor.onTurn = { delta in turn(delta) }
                inputMonitor.start()
            }
            .onDisappear { inputMonitor.stop() }
#endif
        }
        // Фиксиран размер: лентите се показват върху текста и не го пре-пагинират.
        .ignoresSafeArea()
    }

    // MARK: - Съдържание

    /// Един ред (една или две страници) с отстъпи: горе `topPad`, отстрани `margin`.
    /// `paper: true` слага непрозрачен фон (цвят на хартията) — за отгръщащата се страница.
    private func spreadRow(_ pages: [BookPage], gap: CGFloat, colW: CGFloat, colH: CGFloat,
                           topPad: CGFloat, paper: Bool = false) -> some View {
        HStack(spacing: gap) {
            ForEach(pages) { p in
                pageView(p).frame(width: colW, height: colH)
            }
        }
#if os(macOS)
        .background(paper ? Color(nsColor: .windowBackgroundColor) : Color.clear)
#endif
        .padding(.horizontal, margin)
        .padding(.top, topPad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func pageView(_ p: BookPage) -> some View {
        Group {
            if let url = p.imageURL {
                BookPageImage(url: url)
            } else if let attr = p.text {
                BookPageTextView(attr: attr)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    private func edgeButton(system: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.title3)
                .padding(8)
                .background(.thinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .padding(6)
    }

    private func pageCounter(two: Bool) -> String {
        let total = pages.count
        guard total > 0 else { return "" }
        if two {
            let first = min(pos * 2 + 1, total)
            let second = min(pos * 2 + 2, total)
            return first == second ? "\(first) / \(total)" : "\(first)–\(second) / \(total)"
        }
        return "\(min(pos + 1, total)) / \(total)"
    }

    private func turn(_ delta: Int) {
        let next = pos + delta
        guard next >= 0, next < spreads.count else { return }
#if os(iOS)
        withAnimation(.easeInOut(duration: 0.2)) { pos = next }
#else
        startFlip(to: next, delta: delta)
#endif
    }

#if os(macOS)
    // MARK: - Анимация на отгръщане (macOS)

    /// 0…1 — докъде е стигнало отгръщането (за силата на сенките).
    private var flipProgress: Double { min(1, abs(flipAngle) / 88) }

    /// Градиентна сянка по отгръщащата се страница (по-тъмна към гръбчето).
    private func flipShadow(colW: CGFloat) -> some View {
        LinearGradient(colors: [Color.black.opacity(0.34), Color.black.opacity(0.10), .clear],
                       startPoint: .leading, endPoint: .trailing)
            .frame(width: colW)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(0.25 + 0.75 * flipProgress)
            .allowsHitTesting(false)
    }

    /// Отгръща страницата с 3D ротация около левия ръб (като в iBooks, ~0.4 s).
    /// Напред: текущата страница се отгръща наляво, под нея остава новата.
    /// Назад: предишната страница идва отляво и ляга върху текущата.
    private func startFlip(to next: Int, delta: Int) {
        // Предишно отгръщане още тече — довърши го веднага.
        if flipPages != nil { finishFlip(commit: true) }
        flipToken += 1
        let token = flipToken
        let startAngle: Double
        let endAngle: Double
        if delta > 0 {
            guard spreads.indices.contains(pos) else { return }
            flipPages = spreads[pos]
            flipPendingPos = nil
            startAngle = 0
            endAngle = -88
            pos = next              // новата страница е отдолу
        } else {
            guard spreads.indices.contains(next) else { return }
            flipPages = spreads[next]
            flipPendingPos = next   // позицията се сменя чак след анимацията
            startAngle = -88
            endAngle = 0
        }
        flipAngle = startAngle
        // Един кадър в началния ъгъл, после анимираме до крайния.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            guard token == flipToken else { return }
            withAnimation(.easeInOut(duration: 0.4)) { flipAngle = endAngle }
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 470_000_000)
            guard token == flipToken else { return }
            finishFlip(commit: true)
        }
    }

    private func finishFlip(commit: Bool) {
        if commit, let p = flipPendingPos { pos = p }
        flipPendingPos = nil
        flipPages = nil
        flipAngle = 0
        flipToken += 1
    }
#endif

    private func rebuild(width: CGFloat, height: CGFloat, two: Bool) async {
        let size = CGSize(width: width, height: height)
        let text = paras
        let ts = CGFloat(settings.textSize)
        building = true
        let made = await Task.detached(priority: .userInitiated) {
            BookPaginator.pages(for: text, textSize: ts, pageSize: size)
        }.value
        // Ако междувременно размерът/настройките са се променили, тази задача е
        // отменена — старото разпределение не трябва да презаписва новото.
        guard !Task.isCancelled else { return }
        pages = made
        var s: [[BookPage]] = []
        if two {
            var i = 0
            while i < made.count {
                if i + 1 < made.count { s.append([made[i], made[i + 1]]) } else { s.append([made[i]]) }
                i += 2
            }
        } else {
            s = made.map { [$0] }
        }
        spreads = s
        if pos >= s.count { pos = max(0, s.count - 1) }
#if os(macOS)
        flipPages = nil
        flipPendingPos = nil
        flipAngle = 0
        flipToken += 1
#endif
        revision += 1
        building = false
    }
}
