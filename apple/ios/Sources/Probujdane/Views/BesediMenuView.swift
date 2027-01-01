import SwiftUI

/// Меню с типовете беседи: главните 5 или „Други беседи“ (останалите 7).
struct BesediMenuView: View {
    let showOther: Bool

    var body: some View {
        List {
            Section("Основни") {
                ForEach(BesediType.mainMenu) { type in
                    NavigationLink(value: Route.besediList(type)) {
                        HStack(spacing: 12) {
                            Image(systemName: icon(for: type))
                                .foregroundStyle(.tint)
                                .frame(width: 28)
                            Text(type.title)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            if !showOther {
                Section("Поредици") {
                    ForEach(BesediCycle.all) { cycle in
                        NavigationLink(value: Route.besediCycle(cycle)) {
                            HStack(spacing: 12) {
                                Image(systemName: "text.book.closed.fill")
                                    .foregroundStyle(.tint)
                                    .frame(width: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(cycle.title)
                                    Text(cycle.detail)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
                Section("Други беседи") {
                    ForEach(BesediType.otherMenu) { type in
                        NavigationLink(value: Route.besediList(type)) {
                            HStack(spacing: 12) {
                                Image(systemName: icon(for: type))
                                    .foregroundStyle(.tint)
                                    .frame(width: 28)
                                Text(type.title)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
        }
        .navigationTitle(showOther ? "Други беседи" : "Беседи")
        .toolbar {
            if !showOther {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Route.besediOtherMenu) {
                        Label("Други беседи", systemImage: "ellipsis.circle")
                    }
                }
            }
        }
    }

    private func icon(for type: BesediType) -> String {
        switch type {
        case .nedelni: return "sun.max.fill"
        case .ook: return "graduationcap.fill"
        case .mok: return "person.3.fill"
        case .utrinni: return "sunrise.fill"
        case .syborni: return "person.3.sequence.fill"
        case .mladejkiSyborni: return "flag.fill"
        case .rilski: return "mountain.2.fill"
        case .poslednotoSlovo: return "text.quote"
        case .predSestrite: return "figure.stand.dress"
        case .predRykovoditelite: return "person.badge.shield.checkmark.fill"
        case .izvynredni: return "sparkles"
        case .klasNaDobrodetelite: return "star.fill"
        }
    }
}
