import SwiftUI
import SwiftData

struct ChannelSearchView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var channels: [Channel]
    @State private var query = ""
    @State private var results: [SearchResult] = []
    @State private var isLoading = false
    @State private var failure: String?

    var body: some View {
        let saved = Set(channels.map(\.stationID))
        NavigationStack {
            List {
                Section {
                    ForEach(results) { result in
                        row(result, isSaved: saved.contains(result.id))
                    }
                } header: {
                    if term.isEmpty && !results.isEmpty { Text("Most Played") }
                }
            }
            .opacity(isLoading ? 0.4 : 1)  // old results stay visible but dimmed while searching
            .animation(.default, value: isLoading)
            .overlay { placeholder }
            .searchable(text: $query, prompt: "Station name")
            .task(id: term) { await search() }
            .navigationTitle("Add Channel")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 520)
        #endif
    }

    private var term: String { query.trimmingCharacters(in: .whitespaces) }

    private func row(_ result: SearchResult, isSaved: Bool) -> some View {
        Button {
            let channel = Channel(result, position: Channel.nextPosition(after: channels))
            context.insert(channel)
            Task { await channel.refreshLogoIfNeeded() }
        } label: {
            HStack {
                StationRow(name: result.name, favicon: result.favicon, detail: detail(result))
                Spacer()
                Image(systemName: isSaved ? "checkmark.circle.fill" : "plus.circle")
                    .foregroundStyle(.tint)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isSaved)
    }

    @ViewBuilder private var placeholder: some View {
        if isLoading {
            ProgressView()
        } else if let failure {
            ContentUnavailableView(term.isEmpty ? "Couldn't Load Stations" : "Search Failed", systemImage: "wifi.exclamationmark", description: Text(failure))
        } else if results.isEmpty {
            ContentUnavailableView.search(text: query)
        }
    }

    private func detail(_ result: SearchResult) -> String {
        let format = result.bitrate > 0 ? "\(result.codec) \(result.bitrate) kbps" : result.codec
        return [result.country, format].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Debounced: `.task(id:)` cancels the previous run on every keystroke,
    /// so the API is only asked once typing pauses for half a second.
    /// An empty search lists the most played stations, without waiting.
    private func search() async {
        isLoading = true
        do {
            if !term.isEmpty { try await Task.sleep(for: .milliseconds(500)) }
            let found = try await RadioBrowser.search(name: term)
            guard !Task.isCancelled else { return }
            results = found
            failure = nil
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            failure = error.localizedDescription
        }
        isLoading = false
    }
}
