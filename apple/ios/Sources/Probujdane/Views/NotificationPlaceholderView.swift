import SwiftUI

/// Нотификациите — още не са пренесени от Android (фаза 4 от плана).
struct NotificationPlaceholderView: View {
    var body: some View {
        ContentUnavailableView {
            Label("Нотификации", systemImage: "bell.badge")
        } description: {
            Text("Известията от Android приложението още не са пренесени. Тук ще се показват ежедневни напомняния и нови беседи.")
        }
        .navigationTitle("Нотификации")
        .navigationBarTitleDisplayMode(.inline)
    }
}
