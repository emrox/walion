import Foundation
import SwiftData

/// A radio station the user saved to their channel list.
@Model
final class Channel {
    @Attribute(.unique) var stationID: String
    var name = ""
    var streamURL = ""
    var faviconURL = ""
    var country = ""
    var languageCodes = ""
    var codec = ""
    var bitrate = 0
    var addedAt = Date.now
    /// When this channel last started playing, for "Recently Played".
    var lastPlayedAt: Date?
    /// Place in the channel list; the user can drag to reorder. Ties sort by `addedAt`.
    var position = 0
    /// Cached station logo (PNG or JPEG, at most 512 px), see `refreshLogoIfNeeded()`.
    @Attribute(.externalStorage) var logoData: Data?
    var logoCheckedAt: Date?

    init(_ result: SearchResult, position: Int = 0) {
        self.position = position
        stationID = result.id
        update(from: result)
    }

    /// Takes the station's current details from radio-browser.
    func update(from result: SearchResult) {
        if faviconURL != result.favicon { logoCheckedAt = nil }  // new logo: download it when next shown
        name = result.name
        streamURL = result.urlResolved
        faviconURL = result.favicon
        country = result.country
        languageCodes = result.languagecodes
        codec = result.codec
        bitrate = result.bitrate
    }

    /// Once per app version, updates all saved channels from radio-browser: details that older
    /// versions didn't save (languages, codec, bitrate), and stations that moved their stream or
    /// changed their logo. Runs again on the next launch if it fails.
    @MainActor static func refreshAllIfNewVersion(in context: ModelContext, version: String = Bundle.main.appVersion,
                                                  defaults: UserDefaults = .standard) async {
        let key = "channelsRefreshedForVersion"
        guard defaults.string(forKey: key) != version else { return }
        let channels = (try? context.fetch(FetchDescriptor<Channel>())) ?? []
        if !channels.isEmpty {
            guard let results = try? await RadioBrowser.stations(ids: channels.map(\.stationID)) else { return }
            let byID = Dictionary(results.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for channel in channels {
                if let result = byID[channel.stationID] { channel.update(from: result) }
            }
            try? context.save()
        }
        defaults.set(version, forKey: key)
    }
}

extension Bundle {
    /// "0.1 (1)": changes with every release or build number.
    var appVersion: String {
        "\(infoDictionary?["CFBundleShortVersionString"] as? String ?? "") (\(infoDictionary?["CFBundleVersion"] as? String ?? ""))"
    }
}

extension Channel {
    /// Downloads the logo when there's none yet, and refreshes it once a week. A failed
    /// refresh keeps the old logo. Without any logo, retries after a day.
    /// Main actor: it changes the model, which the UI's context owns.
    @MainActor func refreshLogoIfNeeded() async {
        let maxAge: TimeInterval = logoData == nil ? 24 * 3600 : 7 * 24 * 3600
        if let logoCheckedAt, Date.now.timeIntervalSince(logoCheckedAt) < maxAge { return }
        guard let url = URL.stationLogo(faviconURL) else { return }
        logoCheckedAt = .now  // first, so a row shown twice doesn't download twice
        guard let thumbnail = await LogoImage.download(url) else { return }
        logoData = thumbnail
    }
}

extension Channel {
    /// Position for a newly added channel: after all others.
    static func nextPosition(after channels: [Channel]) -> Int {
        (channels.map(\.position).max() ?? -1) + 1
    }

    /// For "Recently Played". Saves right away: the app may be killed while playing.
    @MainActor static func markPlayed(stationID: String, in context: ModelContext) {
        let match = try? context.fetch(FetchDescriptor<Channel>(predicate: #Predicate { $0.stationID == stationID }))
        match?.first?.lastPlayedAt = .now
        try? context.save()
    }
}
