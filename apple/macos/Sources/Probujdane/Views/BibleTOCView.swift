import SwiftUI

/// Съдържание на „Библията на Учителя“: Стар и Нов завет → книги → страница.
struct BibleTOCView: View {
    @EnvironmentObject private var env: AppEnvironment
    @State private var books: [ExtraStore.BibleBook] = []
    @State private var loading = true

    var body: some View {
        Group {
            if loading {
                ProgressView("Зареждане…")
            } else if books.isEmpty {
                ContentUnavailableView("Няма съдържание", systemImage: "book.closed",
                                       description: Text("Съдържанието на Библията не е налично."))
            } else {
                List {
                    ForEach(sections, id: \.title) { section in
                        Section {
                            ForEach(section.books) { book in
                                if book.itemID > 0 {
                                    NavigationLink(value: Route.extraItem(book.itemID)) {
                                        row(book)
                                    }
                                } else {
                                    row(book)
                                }
                            }
                        } header: {
                            Text(section.title)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .task { await load() }
    }

    private var sections: [(title: String, books: [ExtraStore.BibleBook])] {
        var order: [String] = []
        var map: [String: [ExtraStore.BibleBook]] = [:]
        for b in books {
            if map[b.section] == nil { order.append(b.section) }
            map[b.section, default: []].append(b)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    private func row(_ book: ExtraStore.BibleBook) -> some View {
        HStack {
            Text(book.title)
            Spacer()
            Text("стр. \(book.page)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private func load() async {
        guard let store = env.extra else { loading = false; return }
        let loaded = await Task.detached(priority: .userInitiated) { store.bibleTOC() }.value
        books = loaded
        loading = false
    }
}
