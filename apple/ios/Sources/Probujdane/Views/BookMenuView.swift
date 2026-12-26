import SwiftUI

/// Меню „Книги“: Науката и възпитанието + Завета на цветните лъчи.
struct BookMenuView: View {
    var body: some View {
        List {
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
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Книги")
        .navigationBarTitleDisplayMode(.inline)
    }
}
