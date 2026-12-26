import SwiftUI

/// Списък с беседи от даден тип, групиран по години.
struct BesediListView: View {
    @EnvironmentObject private var env: AppEnvironment
    let type: BesediType

    @State private var items: [BesedaSummary] = []
    @State private var years: [Int] = []
    @State private var selectedYear: Int? = nil
    @State private var loading = true
    @State private var query = ""

    var body: some View {
        Group {
            if loading {
                ProgressView("Зареждане…")
            } else if env.besedi == nil {
                ContentUnavailableView("Няма данни", systemImage: "tray", description: Text("Базата с беседи не е отворена."))
            } else if items.isEmpty {
                ContentUnavailableView("Няма беседи", systemImage: "book", description: Text("За този тип няма намерени беседи."))
            } else {
                list
            }
        }
        .navigationTitle(type.title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Търсене в списъка")
        .task { await load() }
    }

    private var filtered: [BesedaSummary] {
        var result = items
        if let selectedYear {
            result = result.filter { $0.year == selectedYear }
        }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty {
            result = result.filter { $0.name.localizedCaseInsensitiveContains(q) }
        }
        return result
    }

    private var grouped: [(year: Int, rows: [BesedaSummary])] {
        let dict = Dictionary(grouping: filtered, by: { $0.year })
        return dict.keys.sorted(by: >).map { year in
            (year, (dict[year] ?? []).sorted { ($0.month, $0.day) < ($1.month, $1.day) })
        }
    }

    private var list: some View {
        List {
            if years.count > 1 {
                Section {
                    yearPicker
                }
            }
            ForEach(grouped, id: \.year) { group in
                Section {
                    ForEach(group.rows) { item in
                        NavigationLink(value: Route.beseda(item, "")) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                Text(item.dateText)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    Text(group.year > 0 ? "\(String(group.year)) г." : "Без година")
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if filtered.isEmpty {
                Text("Няма съвпадения")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var yearPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                yearChip(nil, label: "Всички")
                ForEach(years, id: \.self) { year in
                    yearChip(year, label: String(year))
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func yearChip(_ year: Int?, label: String) -> some View {
        let isOn = selectedYear == year
        return Button {
            selectedYear = year
        } label: {
            Text(label)
                .font(.subheadline.weight(isOn ? .semibold : .regular))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(.secondarySystemFill)),
                            in: Capsule())
                .foregroundStyle(isOn ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        guard let store = env.besedi else {
            loading = false
            return
        }
        let type = self.type
        let loaded = await Task.detached(priority: .userInitiated) { () -> ([BesedaSummary], [Int]) in
            (store.list(type: type), store.years(type: type))
        }.value
        items = loaded.0
        years = loaded.1.sorted(by: >)
        loading = false
    }
}
