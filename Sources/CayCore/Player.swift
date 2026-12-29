import Foundation

public struct Track: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    public var length: TimeInterval
    public var position: TimeInterval
    public var isPlaying: Bool
    public var artworkURL: URL?

    public init(title: String, artist: String, album: String = "", length: TimeInterval = 0, position: TimeInterval = 0,
                isPlaying: Bool = true, artworkURL: URL? = nil) {
        self.title = title
        self.artist = artist
        self.album = album
        self.length = length
        self.position = position
        self.isPlaying = isPlaying
        self.artworkURL = artworkURL
    }

    public func isSameSong(as other: Track?) -> Bool {
        title == other?.title && artist == other?.artist && album == other?.album
    }
}

/// The music apps Cay can talk to. Both announce song changes and can be controlled with AppleScript.
public enum Player: String, CaseIterable, Sendable {
    case spotify, music

    public var bundleID: String { self == .spotify ? "com.spotify.client" : "com.apple.Music" }
    public var name: String { self == .spotify ? "Spotify" : "Music" }
    public var notification: String { self == .spotify ? "com.spotify.client.PlaybackStateChanged" : "com.apple.Music.playerInfo" }

    /// Reads the announcement. Nil when nothing is loaded any more.
    public func track(from info: [String: Any]) -> Track? {
        guard let state = info["Player State"] as? String, state != "Stopped",
              let title = info["Name"] as? String, !title.isEmpty else { return nil }
        let milliseconds = (info[self == .spotify ? "Duration" : "Total Time"] as? NSNumber)?.doubleValue ?? 0
        return Track(title: title, artist: info["Artist"] as? String ?? "", album: info["Album"] as? String ?? "",
                     length: milliseconds / 1000, position: (info["Playback Position"] as? NSNumber)?.doubleValue ?? 0,
                     isPlaying: state == "Playing")
    }

    // MARK: AppleScript

    private func tell(_ body: String) -> String { "tell application id \"\(bundleID)\"\n\(body)\nend tell" }

    public var statusScript: String {
        let length = self == .spotify ? "((duration of t) / 1000)" : "(duration of t)"
        let artwork = self == .spotify ? "(artwork url of t)" : "\"\""
        return tell("""
        set s to (character id 31)
        set t to current track
        return ((player state) as text) & s & (name of t) & s & (artist of t) & s & (album of t) & s & \(length) & s & (player position) & s & \(artwork)
        """)
    }

    /// Only needed for Music. Spotify gives a web address instead.
    public static let musicArtworkScript = Player.music.tell("return data of artwork 1 of current track")

    public enum Command: Equatable, Sendable { case playPause, next, previous, seek(TimeInterval) }

    public func script(_ command: Command) -> String {
        switch command {
        case .playPause: return tell("playpause")
        case .next: return tell("next track")
        case .previous: return tell("previous track")
        case .seek(let seconds): return tell("set player position to \(Int(seconds.clamped(0, 359_999)))")
        }
    }

    /// Reads the answer to `statusScript`.
    public static func track(fromStatus text: String) -> Track? {
        let parts = text.trimmingCharacters(in: .newlines).components(separatedBy: "\u{1F}")
        guard parts.count == 7, !parts[1].isEmpty else { return nil }
        // Where decimals use a comma, so does AppleScript.
        let number = { (text: String) in Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        // An app that isn't fully loaded answers with codes such as «constant ****kPSP».
        let isPlaying = parts[0] == "playing" || parts[0].contains("kPSP")
        guard parts[0] != "stopped", !parts[0].contains("kPSS") else { return nil }
        return Track(title: parts[1], artist: parts[2], album: parts[3], length: number(parts[4]), position: number(parts[5]),
                     isPlaying: isPlaying, artworkURL: URL(string: parts[6]))
    }

    /// Turns «data tdtaFFD8FF…» into bytes. The four letters after "data " name the type.
    public static func data(fromHex text: String) -> Data? {
        guard let start = text.range(of: "«data "), let end = text.range(of: "»"), start.upperBound < end.lowerBound else { return nil }
        let hex = Array(text[start.upperBound..<end.lowerBound].utf8.dropFirst(4))
        guard !hex.isEmpty, hex.count % 2 == 0 else { return nil }
        func digit(_ byte: UInt8) -> UInt8? {
            switch byte {
            case 48...57: return byte - 48
            case 65...70: return byte - 55
            case 97...102: return byte - 87
            default: return nil
            }
        }
        var bytes = Data(capacity: hex.count / 2)
        for index in stride(from: 0, to: hex.count, by: 2) {
            guard let high = digit(hex[index]), let low = digit(hex[index + 1]) else { return nil }
            bytes.append(high << 4 | low)
        }
        return bytes
    }
}
