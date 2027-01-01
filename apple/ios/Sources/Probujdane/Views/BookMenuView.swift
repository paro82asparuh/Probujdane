import SwiftUI

/// Меню „Книги и библиотека“: Науката, Завета + допълнителните колекции.
struct BookMenuView: View {
    @EnvironmentObject private var env: AppEnvironment
    @State private var collections: [ExtraStore.Collection] = []

    var body: some View {
        List {
            Section {
                NavigationLink(value: Route.nauka) {
                    HStack(spacing: 14) {
                        Image(systemName: "graduationcap.fill")
                            .font(.title2)
                            .foregroundStyle(.tint)
                            .frame(width: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Науката и възпитанието")
                                .font(.headline)
                            Text("Книга на Учителя")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 6)
                }

                NavigationLink(value: Route.zavet) {
                    HStack(spacing: 14) {
                        Image(systemName: "rainbow")
                            .font(.title2)
                            .foregroundStyle(.tint)
                            .frame(width: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Завета на цветните лъчи")
                                .font(.headline)
                            Text("на светлината")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 6)
                }
            } header: {
                Text("Книги на Учителя")
            }

            if !collections.isEmpty {
                Section {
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
                } header: {
                    Text("Библиотека")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Книги и библиотека")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: env.extra != nil) {
            let all = env.extra?.collections() ?? []
            collections = all.filter { $0.id != "noti" && $0.id != "star_pravopis" }
        }
    }
}
