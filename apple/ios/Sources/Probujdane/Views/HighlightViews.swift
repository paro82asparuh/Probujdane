import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Цел за маркиране: част от текстов блок.
struct HighlightTarget: Identifiable, Hashable {
    let kind: String
    let ref: String
    let title: String
    let block: Int
    let text: String
    var colorName: String = "yellow"
    var wantsNote: Bool = false
    /// Вече съществуващ маркер (за редакция на бележката/цвета).
    var highlightID: Int? = nil
    var id: String { "\(kind)|\(ref)|\(block)|\(highlightID ?? -1)" }
}

/// Цветове за маркерите.
enum HighlightColors {
    static let names = ["yellow", "green", "blue", "pink", "purple"]

    static func color(_ name: String) -> Color {
        switch name {
        case "green": return .green
        case "blue": return .blue
        case "pink": return .pink
        case "purple": return .purple
        default: return .yellow
        }
    }

    static func title(_ name: String) -> String {
        switch name {
        case "green": return "Зелен"
        case "blue": return "Син"
        case "pink": return "Розов"
        case "purple": return "Лилав"
        default: return "Жълт"
        }
    }
}

/// Маркира част от текста с цвят (и по избор бележка) — tap върху думите.
struct HighlightEditorView: View {
    @EnvironmentObject private var user: UserStore
    @Environment(\.dismiss) private var dismiss

    let target: HighlightTarget

    @State private var tokens: [Tok] = []
    @State private var anchor: Int?
    @State private var endpoint: Int?
    @State private var colorName = "yellow"
    @State private var note = ""
    @State private var saved = false

    private var existing: UserStore.Highlight? {
        guard let hid = target.highlightID else { return nil }
        return user.highlights.first(where: { $0.id == hid })
    }

    struct Tok: Identifiable, Hashable {
        let id: Int
        let text: String
        let lower: Int
        let upper: Int
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text(target.title)
                    .font(.headline)
                    .padding(.horizontal, 16)

                ScrollView {
                    FlowLayout(spacing: 4, lineSpacing: 6) {
                        ForEach(tokens) { tok in
                            Text(tok.text)
                                .font(.body)
                                .padding(.horizontal, 2)
                                .padding(.vertical, 1)
                                .background(isSelected(tok) ? HighlightColors.color(colorName).opacity(0.5) : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 4))
                                .contentShape(Rectangle())
                                .onTapGesture { tap(tok.id) }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }

                if let sel = selectionText {
                    Text("Избрано: „\(sel.prefix(160))“")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 16)
                }

                HStack(spacing: 14) {
                    ForEach(HighlightColors.names, id: \.self) { name in
                        Button {
                            colorName = name
                        } label: {
                            Circle()
                                .fill(HighlightColors.color(name).opacity(0.7))
                                .frame(width: 28, height: 28)
                                .overlay {
                                    if colorName == name {
                                        Image(systemName: "checkmark")
                                            .font(.caption.bold())
                                            .foregroundStyle(.primary)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(HighlightColors.title(name))
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)

                TextField("Бележка към маркера (по избор)", text: $note)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal, 16)
                    .accessibilityLabel("Бележка към маркера")

                Text("Докосни първата и последната дума на фрагмента, който искаш да отбележиш. Цветът и бележката се запазват заедно с отметката.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
            }
            .navigationTitle(existing == nil ? "Маркирай текст" : "Редакция на маркер")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Затвори") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Запази") { save() }
                        .disabled(selectionText == nil)
                }
            }
        }
        .task {
            buildTokens()
            if let ex = existing {
                colorName = ex.color
                note = ex.note
                selectExisting(ex)
            } else {
                colorName = target.colorName
            }
        }
    }

    private func buildTokens() {
        guard tokens.isEmpty else { return }
        let text = target.text as NSString
        let full = text as String
        var result: [Tok] = []
        var location = 0
        let pattern = try? NSRegularExpression(pattern: "\\S+")
        let range = NSRange(location: 0, length: text.length)
        pattern?.enumerateMatches(in: text as String, range: range) { match, _, _ in
            guard let m = match else { return }
            let word = text.substring(with: m.range)
            // Отстъп в Character (не UTF-16), за да съвпада с AttributedString индексите.
            let lower = String(full.prefix(m.range.location)).count
            let upper = lower + word.count
            result.append(Tok(id: result.count, text: word, lower: lower, upper: upper))
            location += 1
        }
        tokens = result
    }

    /// Маркира думите на вече съществуващ маркер.
    private func selectExisting(_ h: UserStore.Highlight) {
        guard !tokens.isEmpty else { return }
        let from = tokens.firstIndex(where: { $0.lower <= h.start && $0.upper > h.start }) ?? 0
        let endPos = h.start + h.length
        let to = tokens.lastIndex(where: { $0.lower < endPos }) ?? tokens.count - 1
        anchor = from
        endpoint = max(from, to)
    }

    private func tap(_ index: Int) {
        if anchor == nil {
            anchor = index
            endpoint = nil
        } else if endpoint != nil {
            anchor = index
            endpoint = nil
        } else {
            endpoint = index
        }
    }

    private var selectedRange: ClosedRange<Int>? {
        guard let anchor else { return nil }
        let end = endpoint ?? anchor
        return min(anchor, end)...max(anchor, end)
    }

    private func isSelected(_ tok: Tok) -> Bool {
        guard let r = selectedRange else { return false }
        return r.contains(tok.id)
    }

    private var selectionText: String? {
        guard let r = selectedRange, tokens.indices.contains(r.lowerBound), tokens.indices.contains(r.upperBound) else {
            return nil
        }
        let lower = tokens[r.lowerBound].lower
        let upper = tokens[r.upperBound].upper
        let full = target.text as NSString
        _ = full
        let chars = Array(target.text)
        guard lower >= 0, upper <= chars.count, lower < upper else { return nil }
        return String(chars[lower..<upper])
    }

    private func save() {
        guard let r = selectedRange, tokens.indices.contains(r.lowerBound), tokens.indices.contains(r.upperBound) else { return }
        let lower = tokens[r.lowerBound].lower
        let upper = tokens[r.upperBound].upper
        guard let sel = selectionText else { return }
        if let ex = existing {
            user.updateHighlight(id: ex.id, color: colorName, note: note)
        } else {
            user.addHighlight(kind: target.kind, ref: target.ref, title: target.title,
                              block: target.block, start: lower, length: upper - lower,
                              text: sel, color: colorName, note: note)
        }
        dismiss()
    }
}

/// Прост flow layout за думите (пренася на нов ред).
struct FlowLayout: Layout {
    var spacing: CGFloat = 4
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for sv in subviews {
            let size = sv.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for sv in subviews {
            let size = sv.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            sv.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Прилага маркер (цвят) върху диапазон в AttributedString.
func applyHighlight(_ attr: inout AttributedString, start: Int, length: Int, colorName: String) {
    let chars = attr.characters
    guard start >= 0, length > 0, start < chars.count else { return }
    let end = min(chars.count, start + length)
    let from = chars.index(chars.startIndex, offsetBy: start)
    let to = chars.index(chars.startIndex, offsetBy: end)
    guard from < to else { return }
    attr[from..<to].backgroundColor = HighlightColors.color(colorName).opacity(0.5)
}


/// Копира текст в системния клипборд.
func copyToClipboard(_ text: String) {
    #if os(iOS)
    UIPasteboard.general.string = text
    #else
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
    #endif
}
