import Foundation
import SwiftUI

/// Маркиране на попадения от FTS търсене (байтови отмествания в UTF-8) върху текст.
enum TextMarkup {

    /// Връща индекса в текста за байтово отместване, подравнен надолу/нагоре към граница
    /// на Character. Вторият елемент е реалното байтово отместване на този индекс.
    static func charIndex(forByteOffset target: Int, in text: String, roundedDown: Bool) -> (index: String.Index, byte: Int) {
        if target <= 0 { return (text.startIndex, 0) }
        var bytes = 0
        var idx = text.startIndex
        while idx < text.endIndex {
            let next = text.index(after: idx)
            let len = text[idx..<next].utf8.count
            if bytes + len > target {
                return roundedDown ? (idx, bytes) : (next, bytes + len)
            }
            bytes += len
            idx = next
        }
        return (text.endIndex, bytes)
    }

    static func matches(in matches: [TextMatch], column: Int?) -> [TextMatch] {
        guard let column else { return matches }
        return matches.filter { $0.column == column }
    }

    /// Диапазони в текста за всички попадения (може с ограничение по колона).
    static func ranges(in text: String, matches: [TextMatch], column: Int? = nil) -> [Range<String.Index>] {
        let selected = self.matches(in: matches, column: column)
            .filter { $0.byteOffset >= 0 && $0.byteLength > 0 }
            .sorted()
        var result: [Range<String.Index>] = []
        for m in selected {
            let s = charIndex(forByteOffset: m.byteOffset, in: text, roundedDown: true)
            let e = charIndex(forByteOffset: m.byteOffset + m.byteLength, in: text, roundedDown: false)
            guard s.index < e.index else { continue }
            result.append(s.index..<e.index)
        }
        // Сливане на застъпващи се диапазони.
        var merged: [Range<String.Index>] = []
        for r in result {
            if let last = merged.last, r.lowerBound <= last.upperBound {
                merged[merged.count - 1] = last.lowerBound..<max(last.upperBound, r.upperBound)
            } else {
                merged.append(r)
            }
        }
        return merged
    }

    /// Текст с маркирани попадения (жълт фон, червен текст).
    static func attributed(text: String, matches: [TextMatch], column: Int? = nil) -> AttributedString {
        let ranges = ranges(in: text, matches: matches, column: column)
        guard !ranges.isEmpty else { return AttributedString(text) }

        var result = AttributedString()
        var cursor = text.startIndex
        for r in ranges {
            if cursor < r.lowerBound {
                result += AttributedString(String(text[cursor..<r.lowerBound]))
            }
            var hi = AttributedString(String(text[r]))
            hi.backgroundColor = Color.yellow
            hi.foregroundColor = Color.red
            result += hi
            cursor = r.upperBound
        }
        if cursor < text.endIndex {
            result += AttributedString(String(text[cursor...]))
        }
        return result
    }

    /// По-кратък откъс около първото попадение в колоната, с маркирани попадения.
    static func snippet(text: String, matches: [TextMatch], column: Int, before: Int = 140, after: Int = 280) -> AttributedString {
        let columnMatches = Self.matches(in: matches, column: column).filter { $0.byteOffset >= 0 }
        let totalBytes = text.utf8.count
        guard let first = columnMatches.min(by: { $0.byteOffset < $1.byteOffset }) else {
            return AttributedString(String(text.prefix(380)))
        }
        let wantedStart = max(0, first.byteOffset - before)
        let wantedEnd = min(totalBytes, first.byteOffset + max(first.byteLength, 1) + after)
        let start = charIndex(forByteOffset: wantedStart, in: text, roundedDown: true)
        let end = charIndex(forByteOffset: wantedEnd, in: text, roundedDown: false)
        guard start.index < end.index else { return AttributedString(String(text.prefix(380))) }

        let sub = String(text[start.index..<end.index])
        let base = start.byte
        let relative = columnMatches.compactMap { m -> TextMatch? in
            let off = m.byteOffset - base
            guard off + m.byteLength > 0, off < sub.utf8.count else { return nil }
            return TextMatch(column: 0, byteOffset: max(0, off), byteLength: m.byteLength)
        }
        var result = AttributedString()
        if start.byte > 0 { result += AttributedString("…") }
        result += attributed(text: sub, matches: relative, column: nil)
        if end.byte < totalBytes { result += AttributedString("…") }
        return result
    }
}
