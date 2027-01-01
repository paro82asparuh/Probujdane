import SwiftUI

@main
struct ProbujdaneApp: App {
    @StateObject private var env = AppEnvironment()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(env)
                .environmentObject(env.data)
                .environmentObject(env.settings)
                .environmentObject(env.playlists)
                .environmentObject(env.user)
                .environmentObject(env.player)
                .environmentObject(env.musicDownloads)
        }
    }
}
