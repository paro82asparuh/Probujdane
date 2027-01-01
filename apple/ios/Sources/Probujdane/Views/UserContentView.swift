import SwiftUI

/// Сърце за любими (за toolbar / редове).
struct FavoriteButton: View {
    let kind: String
    let ref: String
    let title: String
    var subtitle: String = ""

    @EnvironmentObject private var user: UserStore

    var body: some View {
        let on = user.isFavorite(kind: kind, ref: ref)
        Button {
            user.toggleFavorite(kind: kind, ref: ref, title: title, subtitle: subtitle)
        } label: {
            Image(systemName: on ? "heart.fill" : "heart")
                .foregroundStyle(on ? Color.red : Color.primary)
        }
        .accessibilityLabel(on ? "Премахни от любими" : "Добави в любими")
    }
}

/// Бутон за бележка към текущия елемент.
struct NoteButton: View {
    let target: NoteTarget
    @Binding var activeTarget: NoteTarget?

    @EnvironmentObject private var user: UserStore

    var body: some View {
        let has = !user.notes(kind: target.kind, ref: target.ref).isEmpty
        Button {
            activeTarget = target
        } label: {
            Image(systemName: has ? "note.text" : "square.and.pencil")
        }
        .accessibilityLabel(has ? "Отвори бележката" : "Добави бележка")
    }
}

/// Меню „Любими“ — всички маркирани беседи, песни, книги и молитви.
struct FavoritesView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var user: UserStore

    @State private var showPlayer = false

    var body: some View {
        Group {
            if user.favorites.isEmpty {
                ContentUnavailableView("Няма любими", systemImage: "heart",
                                       description: Text("Натисни сърцето при беседа, песен или книга, за да я добавиш тук."))
            } else {
                List {
                    ForEach(UserStore.Kind.titles, id: \.id) { group in
                        let items = user.favorites.filter { $0.kind == group.id }
                        if !items.isEmpty {
                            Section {
                                ForEach(items) { fav in
                                    row(fav)
                                }
                            } header: {
                                Text(group.title)
                            }
                        }
                    }
                    if !user.highlights.isEmpty {
                        Section {
                            ForEach(user.highlights) { h in
                                highlightRow(h)
                            }
                        } header: {
                            Text("Отметки")
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Любими")
        .navigationBarTitleDisplayMode(.inline)
        .songPlayerCover(isPresented: $showPlayer)
    }

    @ViewBuilder
    private func row(_ fav: UserStore.Favorite) -> some View {
        switch fav.kind {
        case UserStore.Kind.beseda:
            if let summary = UserStore.besedaSummary(from: fav.ref, title: fav.title) {
                NavigationLink(value: Route.beseda(summary, "")) {
                    favLabel(fav)
                }
                .swipeActions { removeButton(fav) }
            } else {
                favLabel(fav)
            }
        case UserStore.Kind.song:
            Button {
                if let id = Int(fav.ref), let song = env.music?.song(id: id) {
                    env.player.play(song: song)
                    showPlayer = true
                }
            } label: {
                favLabel(fav, icon: "play.circle.fill")
            }
            .buttonStyle(.plain)
            .swipeActions { removeButton(fav) }
        case UserStore.Kind.extra:
            if let id = Int(fav.ref) {
                NavigationLink(value: Route.extraItem(id)) {
                    favLabel(fav)
                }
                .swipeActions { removeButton(fav) }
            } else {
                favLabel(fav)
            }
        case UserStore.Kind.simple:
            let parts = fav.ref.split(separator: "|")
            if parts.count == 2, let src = SimpleSource(rawValue: String(parts[0])), let id = Int(parts[1]) {
                NavigationLink(value: Route.simpleItem(src, id)) {
                    favLabel(fav)
                }
                .swipeActions { removeButton(fav) }
            } else {
                favLabel(fav)
            }
        default:
            favLabel(fav)
        }
    }

    private func favLabel(_ fav: UserStore.Favorite, icon: String? = nil) -> some View {
        HStack(spacing: 12) {
            if let icon {
                Image(systemName: icon)
                    .foregroundStyle(.tint)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(fav.title)
                    .font(.body)
                if !fav.subtitle.isEmpty {
                    Text(fav.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func highlightRow(_ h: UserStore.Highlight) -> some View {
        switch h.kind {
        case UserStore.Kind.beseda:
            if let summary = UserStore.besedaSummary(from: h.ref, title: h.title) {
                NavigationLink(value: Route.beseda(summary, "")) { highlightLabel(h) }
                    .swipeActions { deleteH(h) }
            } else { highlightLabel(h) }
        case UserStore.Kind.extra:
            if let id = Int(h.ref) {
                NavigationLink(value: Route.extraItem(id)) { highlightLabel(h) }
                    .swipeActions { deleteH(h) }
            } else { highlightLabel(h) }
        case UserStore.Kind.simple:
            let parts = h.ref.split(separator: "|")
            if parts.count == 2, let src = SimpleSource(rawValue: String(parts[0])), let id = Int(parts[1]) {
                NavigationLink(value: Route.simpleItem(src, id)) { highlightLabel(h) }
                    .swipeActions { deleteH(h) }
            } else { highlightLabel(h) }
        default:
            highlightLabel(h)
        }
    }

    private func highlightLabel(_ h: UserStore.Highlight) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3)
                .fill(HighlightColors.color(h.color))
                .frame(width: 6, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(h.title)
                    .font(.body)
                Text("„" + h.text.replacingOccurrences(of: "\n", with: " ") + "“")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }

    private func deleteH(_ h: UserStore.Highlight) -> some View {
        Button(role: .destructive) {
            user.deleteHighlight(id: h.id)
        } label: {
            Label("Изтрий", systemImage: "trash")
        }
    }

    private func removeButton(_ fav: UserStore.Favorite) -> some View {
        Button(role: .destructive) {
            user.removeFavorite(kind: fav.kind, ref: fav.ref)
        } label: {
            Label("Премахни", systemImage: "heart.slash")
        }
    }
}

/// Меню „Бележки“ — всички бележки на потребителя.
struct NotesListView: View {
    @EnvironmentObject private var user: UserStore

    var body: some View {
        Group {
            if user.notes.isEmpty {
                ContentUnavailableView("Няма бележки", systemImage: "note.text",
                                       description: Text("Отвори беседа, песен или книга и натисни иконата за бележка."))
            } else {
                List {
                    let marked = user.highlights.filter { !$0.note.isEmpty }
                    if !marked.isEmpty {
                        Section {
                            ForEach(marked) { h in
                                NavigationLink(value: routeFor(h)) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(h.title).font(.body)
                                        Text(h.note).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                    }
                                    .padding(.vertical, 2)
                                }
                                .swipeActions {
                                    Button(role: .destructive) {
                                        user.deleteHighlight(id: h.id)
                                    } label: { Label("Изтрий", systemImage: "trash") }
                                }
                            }
                        } header: {
                            Text("Маркери с бележка")
                        }
                    }
                    ForEach(user.notes) { note in
                        NavigationLink(value: Route.noteEditor(UserStore.noteTarget(for: note))) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(note.title.isEmpty ? "Бележка" : note.title)
                                    .font(.body)
                                Text(note.body.replacingOccurrences(of: "\n", with: " "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            .padding(.vertical, 2)
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                user.deleteNote(id: note.id)
                            } label: {
                                Label("Изтрий", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Бележки")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func routeFor(_ h: UserStore.Highlight) -> Route {
        switch h.kind {
        case UserStore.Kind.beseda:
            if let summary = UserStore.besedaSummary(from: h.ref, title: h.title) {
                return .beseda(summary, "")
            }
        case UserStore.Kind.extra:
            if let id = Int(h.ref) { return .extraItem(id) }
        case UserStore.Kind.simple:
            let parts = h.ref.split(separator: "|")
            if parts.count == 2, let src = SimpleSource(rawValue: String(parts[0])), let id = Int(parts[1]) {
                return .simpleItem(src, id)
            }
        default:
            break
        }
        if let summary = UserStore.besedaSummary(from: h.ref, title: h.title) {
            return .beseda(summary, "")
        }
        return .notesList
    }
}

/// Редактор на бележка за конкретен елемент (беседа, песен, книга…).
struct NoteEditorView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var user: UserStore
    @Environment(\.dismiss) private var dismiss

    let target: NoteTarget

    @State private var noteText = ""
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 10) {
                Text(target.title)
                    .font(.headline)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                TextEditor(text: $noteText)
                    .font(.body)
                    .padding(.horizontal, 12)
                    .overlay(alignment: .topLeading) {
                        if noteText.isEmpty {
                            Text("Напиши бележка…")
                                .foregroundStyle(.tertiary)
                                .padding(.top, 8)
                                .padding(.leading, 17)
                                .allowsHitTesting(false)
                        }
                    }
            }
            .navigationTitle("Бележка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Затвори") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Запази") {
                        user.saveNote(kind: target.kind, ref: target.ref, title: target.title, body: noteText)
                        dismiss()
                    }
                }
            }
        }
        .task {
            guard !loaded else { return }
            noteText = user.notes(kind: target.kind, ref: target.ref).first?.body ?? ""
            loaded = true
        }
    }
}


/// Добавя бутоните „Любими“ и „Бележка“ към toolbar (правилен placement за iOS/macOS).
struct UserActionsToolbarModifier: ViewModifier {
    let kind: String
    let ref: String
    let title: String
    let subtitle: String
    @Binding var noteTarget: NoteTarget?

    func body(content: Content) -> some View {
        content.toolbar {
            #if os(iOS)
            ToolbarItemGroup(placement: .topBarTrailing) { items }
            #else
            ToolbarItemGroup(placement: .primaryAction) { items }
            #endif
        }
    }

    @ViewBuilder
    private var items: some View {
        FavoriteButton(kind: kind, ref: ref, title: title, subtitle: subtitle)
        NoteButton(target: NoteTarget(kind: kind, ref: ref, title: title), activeTarget: $noteTarget)
    }
}

extension View {
    func userActionsToolbar(kind: String, ref: String, title: String,
                           subtitle: String = "",
                           noteTarget: Binding<NoteTarget?>) -> some View {
        modifier(UserActionsToolbarModifier(kind: kind, ref: ref, title: title,
                                            subtitle: subtitle, noteTarget: noteTarget))
    }
}
