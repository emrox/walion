import SwiftUI
import SwiftData

@main
struct WalionApp: App {
    @State private var player = RadioPlayer()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(player)
        }
        .modelContainer(for: Channel.self)
    }
}

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(RadioPlayer.self) private var player
    @Query(filter: #Predicate<Channel> { $0.lastPlayedAt != nil },
           sort: [SortDescriptor(\Channel.lastPlayedAt, order: .reverse)])
    private var recentlyPlayed: [Channel]

    var body: some View {
        NavigationStack {
            List {
                NavigationLink {
                    ChannelListView()
                } label: {
                    Label("Radio Channels", systemImage: "radio")
                }
                if !recentlyPlayed.isEmpty {
                    Section("Recently Played") {
                        ForEach(recentlyPlayed.prefix(3)) { channel in
                            ChannelRow(channel: channel)
                        }
                    }
                }
            }
            .navigationTitle("Walion")
        }
        .safeAreaInset(edge: .bottom) { NowPlayingBar() }
        .task {
            // Unit tests run inside the app and stub the network; this would race them for it.
            guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
            await Channel.refreshAllIfNewVersion(in: context)
        }
        // Lives here, not in a list view, so lock-screen next/previous counts too.
        .onChange(of: player.playing) {
            guard let id = player.playing?.id else { return }
            Channel.markPlayed(stationID: id, in: context)
            Task { await RadioBrowser.countPlay(stationID: id) }
        }
    }
}
