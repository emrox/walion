import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// A station logo: the cached copy when there is one, otherwise downloaded from `url`.
struct StationLogo: View {
    var data: Data?
    var url: URL?
    @State private var downloaded: Data?

    var body: some View {
        Group {
            if let image = (data ?? downloaded).flatMap(LogoImage.image) {
                image.resizable().scaledToFit()
            } else {
                Image(systemName: "radio").foregroundStyle(.secondary)
            }
        }
        .frame(width: 40, height: 40)
        .task(id: url) {
            downloaded = nil  // rows get reused for other stations
            guard data == nil, let url else { return }
            downloaded = await LogoImage.download(url)
        }
    }
}

extension URL {
    /// Many station logos are listed as plain http. Most of those hosts serve the same
    /// file over https, so that's tried first; `LogoImage.download` falls back to http.
    nonisolated static func stationLogo(_ string: String) -> URL? {
        guard var components = URLComponents(string: string), components.host != nil else { return nil }
        if components.scheme == "http" { components.scheme = "https" }
        return components.url
    }
}

/// Logo files as downloaded can be anything: 16 px favicons, multi-size .ico files,
/// 1500 px photos. The cache keeps one image of at most 512 px: sharp enough for the lock
/// screen, small and quick to draw in every row. PNG when it has transparency, else JPEG.
nonisolated enum LogoImage {
    /// Downloads a logo and returns its thumbnail. If the https address fails,
    /// tries plain http: not every logo host that `URL.stationLogo` upgraded has https.
    @concurrent static func download(_ url: URL) async -> Data? {
        var http = URLComponents(url: url, resolvingAgainstBaseURL: false)
        http?.scheme = "http"
        for candidate in [url, http?.url].compactMap(\.self) where !Task.isCancelled {
            if let (data, response) = try? await URLSession.shared.data(from: candidate),
               (response as? HTTPURLResponse)?.statusCode == 200,
               let thumbnail = thumbnail(from: data) {
                return thumbnail
            }
            if url.scheme == "http" { break }  // nothing else to try
        }
        return nil
    }

    static func thumbnail(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0 else { return nil }
        // .ico files hold several sizes; take the largest.
        let largest = (0..<CGImageSourceGetCount(source)).max { pixelWidth(source, $0) < pixelWidth(source, $1) } ?? 0
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 512,
        ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, largest, options) else { return nil }
        let opaque = [.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
        let output = NSMutableData()
        let type = opaque ? UTType.jpeg : UTType.png
        guard let destination = CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }

    static func image(_ data: Data) -> Image? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return Image(decorative: cgImage, scale: 1)
    }

    private static func pixelWidth(_ source: CGImageSource, _ index: Int) -> Int {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        return properties?[kCGImagePropertyPixelWidth] as? Int ?? 0
    }
}
