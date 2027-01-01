import SwiftUI

/// Главно меню — същите входове като Android `MainActivity`.
struct HomeView: View {
    @EnvironmentObject private var env: AppEnvironment

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Образът на Учителя — както в Android главното меню (`beinsadouno`).
                Image("BeinsaDouno")
                    .resizable()
                    .aspectRatio(300.0 / 182.0, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Образът на Учителя Беинса Дуно")

                content
                    .padding(.horizontal, 16)
                    .padding(.top, 18)
            }
        }
        .navigationTitle("Пробуждане")
        .navigationBarTitleDisplayMode(.large)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 18) {
                header

                LazyVGrid(columns: columns, spacing: 14) {
                    NavigationLink(value: Route.besediMenu) {
                        HomeTile(title: "Беседи", subtitle: "Словата на Учителя", icon: "book.fill")
                    }
                    .buttonStyle(.plain)

                    NavigationLink(value: Route.bookMenu) {
                        HomeTile(title: "Книги", subtitle: "Книги, библиотека, архиви", icon: "books.vertical.fill")
                    }
                    .buttonStyle(.plain)

                    NavigationLink(value: Route.simpleReader(.molitvi)) {
                        HomeTile(title: "Молитви", subtitle: "Молитви и формули", icon: "hands.and.sparkles.fill")
                    }
                    .buttonStyle(.plain)

                    NavigationLink(value: Route.simpleReader(.formuli)) {
                        HomeTile(title: "Формули", subtitle: "Духовни формули", icon: "sparkles")
                    }
                    .buttonStyle(.plain)

                    NavigationLink(value: Route.favorites) {
                        HomeTile(title: "Любими", subtitle: "Беседи, песни, книги", icon: "heart.fill")
                    }
                    .buttonStyle(.plain)

                    NavigationLink(value: Route.notesList) {
                        HomeTile(title: "Бележки", subtitle: "Твоите записки", icon: "note.text")
                    }
                    .buttonStyle(.plain)

                }

                Text("Музика, търсене и настройки са в долните раздели.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
        }
        .padding(.bottom, 16)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Словото, което буди душите")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let date = Self.todayText {
                Text(date)
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private static var todayText: String? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "bg_BG")
        f.dateStyle = .full
        return f.string(from: Date())
    }
}

struct HomeTile: View {
    let title: String
    let subtitle: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.tint)
            Spacer(minLength: 4)
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}
