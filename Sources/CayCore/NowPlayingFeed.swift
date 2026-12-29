import Foundation

/// Puts together what macOS says is playing, from the lines the bundled adapter prints. Each line holds only what changed.
public struct NowPlayingFeed {
    public struct Item: Equatable {
        public var track: Track
        /// When `track.position` was right.
        public var measured: Date
        /// The app the sound comes from: the browser for a website.
        public var app: String
        public var artwork: Data?

        public init(track: Track, measured: Date, app: String, artwork: Data?) {
            self.track = track
            self.measured = measured
            self.app = app
            self.artwork = artwork
        }
    }

    private var state: [String: Any] = [:]
    public init() {}

    /// Returns false for lines that aren't news.
    public mutating func read(_ line: Data) -> Bool {
        guard let message = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any], message["type"] as? String == "data",
              let news = message["payload"] as? [String: Any] else { return false }
        if message["diff"] as? Bool != true { state = [:] }
        for (key, value) in news { state[key] = value is NSNull ? nil : value }
        return true
    }

    /// Nil when nothing is loaded.
    public var item: Item? {
        guard let title = state["title"] as? String, !title.isEmpty, let app = state["bundleIdentifier"] as? String else { return nil }
        let number = { (key: String) in (self.state[key] as? NSNumber)?.doubleValue }
        let seconds = { (key: String) in max(0, (number(key) ?? 0) / 1_000_000) }
        let track = Track(title: title, artist: state["artist"] as? String ?? "", album: state["album"] as? String ?? "",
                          length: seconds("durationMicros"), position: seconds("elapsedTimeMicros"), isPlaying: state["playing"] as? Bool ?? false)
        let artwork = (state["artworkData"] as? String).flatMap { Data(base64Encoded: $0, options: .ignoreUnknownCharacters) }
        // Browsers play through a helper that belongs to them.
        return Item(track: track, measured: number("timestampEpochMicros").map { Date(timeIntervalSince1970: $0 / 1_000_000) } ?? Date(),
                    app: state["parentApplicationBundleIdentifier"] as? String ?? app, artwork: artwork)
    }
}

extension Player.Command {
    /// The adapter's words for it.
    public var adapterArguments: [String] {
        switch self {
        case .playPause: ["send", "2"]
        case .next: ["send", "4"]
        case .previous: ["send", "5"]
        case .seek(let seconds): ["seek", String(Int(seconds.clamped(0, 359_999) * 1_000_000))]
        }
    }
}
