import SwiftUI

/// Списък с беседи от даден тип, групиран по години (възходящ ред),
/// с филтри по година, месец и ден.
struct BesediListView: View {
    @EnvironmentObject private var env: AppEnvironment
    let type: BesediType
    /// Ако е зададено — показва само тези беседи (по id от линка beseda.php?id=N).
    var ids: [Int]? = nil
    var customTitle: String? = nil

    @State private var items: [BesedaSummary] = []
    @State private var years: [Int] = []
    @State private var selectedYear: Int? = nil
    @State private var selectedMonth: Int? = nil
    @State private var selectedDay: Int? = nil
    @State private var loading = true
    @State private var query = ""

    private static let monthNames = [
        "Януари", "Февруари", "Март", "Април", "Май", "Юни",
        "Юли", "Август", "Септември", "Октомври", "Ноември", "Декември"
    ]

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
        .navigationTitle(customTitle ?? type.title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Търсене в списъка")
        .task { await load() }
    }

    // MARK: - Филтриране

    private var filtered: [BesedaSummary] {
        var result = items
        if let selectedYear {
            result = result.filter { $0.year == selectedYear }
        }
        if let selectedMonth {
            result = result.filter { $0.month == selectedMonth }
        }
        if let selectedDay {
            result = result.filter { $0.day == selectedDay }
        }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty {
            result = result.filter { $0.name.localizedCaseInsensitiveContains(q) }
        }
        return result
    }

    /// Налични месеци за избраната година (или за всички).
    private var availableMonths: [Int] {
        let base = selectedYear.map { y in items.filter { $0.year == y } } ?? items
        return Array(Set(base.map(\.month))).filter { (1...12).contains($0) }.sorted()
    }

    /// Налични дни за избраните година/месец.
    private var availableDays: [Int] {
        var base = items
        if let selectedYear { base = base.filter { $0.year == selectedYear } }
        if let selectedMonth { base = base.filter { $0.month == selectedMonth } }
        return Array(Set(base.map(\.day))).filter { $0 > 0 }.sorted()
    }

    private var hasActiveFilter: Bool {
        selectedYear != nil || selectedMonth != nil || selectedDay != nil
    }

    /// Възходящ ред по година; вътре в годината — по месец и ден.
    private var grouped: [(year: Int, rows: [BesedaSummary])] {
        let dict = Dictionary(grouping: filtered, by: { $0.year })
        return dict.keys.sorted(by: <).map { year in
            (year, (dict[year] ?? []).sorted { ($0.month, $0.day) < ($1.month, $1.day) })
        }
    }

    // MARK: - Изгледи

    private var list: some View {
        List {
            Section {
                filterBar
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

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // Година
                Menu {
                    Button("Всички години") {
                        selectedYear = nil
                        selectedMonth = nil
                        selectedDay = nil
                    }
                    ForEach(years, id: \.self) { year in
                        Button {
                            selectedYear = year
                            if let m = selectedMonth, !availableMonths.contains(m) { selectedMonth = nil }
                            if let d = selectedDay, !availableDays.contains(d) { selectedDay = nil }
                        } label: {
                            Text(verbatim: "\(String(year)) г.")
                        }
                    }
                } label: {
                    chip(label: selectedYear.map { "\(String($0)) г." } ?? "Година",
                         systemImage: "calendar",
                         isOn: selectedYear != nil)
                }

                // Месец
                Menu {
                    Button("Всички месеци") {
                        selectedMonth = nil
                        selectedDay = nil
                    }
                    ForEach(availableMonths, id: \.self) { month in
                        Button {
                            selectedMonth = month
                            if let d = selectedDay, !availableDays.contains(d) { selectedDay = nil }
                        } label: {
                            Text(verbatim: Self.monthNames[month - 1])
                        }
                    }
                } label: {
                    chip(label: selectedMonth.map { Self.monthNames[$0 - 1] } ?? "Месец",
                         systemImage: "calendar.badge.clock",
                         isOn: selectedMonth != nil)
                }

                // Ден
                Menu {
                    Button("Всички дни") { selectedDay = nil }
                    ForEach(availableDays, id: \.self) { day in
                        Button {
                            selectedDay = day
                        } label: {
                            Text(verbatim: "\(String(day))")
                        }
                    }
                } label: {
                    chip(label: selectedDay.map { "\(String($0))" } ?? "Ден",
                         systemImage: "number",
                         isOn: selectedDay != nil)
                }

                if hasActiveFilter {
                    Button {
                        selectedYear = nil
                        selectedMonth = nil
                        selectedDay = nil
                    } label: {
                        Text("Изчисти")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .foregroundStyle(.tint)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func chip(label: String, systemImage: String, isOn: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.caption)
            Text(label)
                .font(.subheadline.weight(isOn ? .semibold : .regular))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(.secondarySystemFill)),
                    in: Capsule())
        .foregroundStyle(isOn ? Color.white : Color.primary)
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
        if let ids {
            let wanted = Set(ids.map { "id=\($0)" })
            items = loaded.0.filter { item in wanted.contains(where: { item.link.hasSuffix($0) }) }
            years = Array(Set(items.map { $0.year })).sorted()
        } else {
            items = loaded.0
            years = loaded.1.sorted()
        }
        loading = false
    }
}
