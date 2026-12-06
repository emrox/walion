import SwiftUI
import SwiftData

struct ChannelListView: View {
    @Environment(\.modelContext) private var context
    @Environment(RadioPlayer.self) private var player
    @Query(sort: [SortDescriptor(\Channel.position), SortDescriptor(\Channel.addedAt)])
    private var channels: [Channel]
    @State private var isSearching = false

    var body: some View {
        List {
            ForEach(channels) { channel in
                ChannelRow(channel: channel)
                    #if os(macOS)
                    // iOS: swipe to delete instead; a context menu would take the long press
                    // that starts dragging a row.
                    .contextMenu {
                        Button("Remove", systemImage: "trash", role: .destructive) {
                            context.delete(channel)
                        }
                    }
                    #endif
            }
            .onDelete { offsets in
                offsets.map { channels[$0] }.forEach(context.delete)
            }
            .onMove { from, to in
                Self.move(channels, from: from, to: to)
                try? context.save()
            }
        }
        .overlay {
            if channels.isEmpty {
                ContentUnavailableView(
                    "No Channels",
                    systemImage: "radio",
                    description: Text("Tap + to search for radio stations.")
                )
            }
        }
        .navigationTitle("Radio Channels")
        .toolbar {
            Button("Add Channel", systemImage: "plus") { isSearching = true }
        }
        .sheet(isPresented: $isSearching) {
            ChannelSearchView()
        }
        .onChange(of: channels, initial: true) {
            player.channels = channels.compactMap(RadioPlayer.Station.init)
        }
    }
}

extension ChannelListView {
    /// A drag in the list: renumbers `channels` (given in list order) so the moved rows land at `destination`.
    static func move(_ channels: [Channel], from source: IndexSet, to destination: Int) {
        var reordered = channels
        reordered.move(fromOffsets: source, toOffset: destination)
        for (index, channel) in reordered.enumerated() {
            channel.position = index
        }
    }
}

/// A saved channel; tap to play.
struct ChannelRow: View {
    @Environment(RadioPlayer.self) private var player
    let channel: Channel

    var body: some View {
        Button {
            player.play(channel)
        } label: {
            HStack {
                StationRow(name: channel.name, favicon: channel.faviconURL, logo: channel.logoData,
                           languages: channel.languageCodes, codec: channel.codec, bitrate: channel.bitrate,
                           country: channel.country)
                Spacer()
                if player.isPlaying && player.current?.id == channel.stationID {
                    if player.isLoading {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "speaker.wave.2.fill").foregroundStyle(.tint)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Not `.task`: scrolling away must not cancel a download that's already under way.
        .onAppear { Task { await channel.refreshLogoIfNeeded() } }
    }
}

struct StationRow: View {
    let name: String
    let favicon: String
    var logo: Data? = nil
    let languages: String
    let codec: String
    let bitrate: Int
    let country: String

    var body: some View {
        HStack {
            StationLogo(data: logo, url: .stationLogo(favicon))

            VStack(alignment: .leading) {
                Text(name).lineLimit(1)
                HStack(spacing: 4) {
                    ForEach(Self.tags(languages: languages, codec: codec, bitrate: bitrate), id: \.text) { tag in
                        Self.capsule(tag.symbol, tag.text).fixedSize()
                    }
                    if !country.isEmpty {
                        Self.capsule("mappin", country)  // gets what's left, cut with "…"
                    }
                }
                .imageScale(.small)
                .foregroundStyle(.secondary)
            }
        }
    }

    private static func capsule(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(text).lineLimit(1)
        }
        .font(.caption2.weight(.medium))
        .padding(.horizontal, 5)
        .padding(.vertical, 1)
        .overlay(Capsule().stroke(.secondary.opacity(0.6), lineWidth: 0.5))
    }

    /// Tags before the country, for example "DE/EN" and "MP3 128 kbps". Unknown values are left out.
    static func tags(languages: String, codec: String, bitrate: Int) -> [(symbol: String, text: String)] {
        let languages = languages.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces).uppercased() }
            .joined(separator: "/")
        let format = [codec == "UNKNOWN" ? "" : codec, bitrate > 0 ? "\(bitrate) kbps" : ""]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return [("globe", languages), ("waveform", format)].filter { !$0.text.isEmpty }
    }
}
