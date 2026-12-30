import CayCore
import Foundation
import Testing

@Suite struct LayoutTests {
    let notch = IslandLayout(Cutout(width: 185, height: 32, isReal: true))
    let floating = IslandLayout(.floating(menuBar: 30))
    let stages: [Stage] = [.idle, .compact(.music, second: nil), .compact(.music, second: .timer), .compact(.timer, second: .music),
                           .expanded(.music), .expanded(.timer), .shortcuts, .notice]

    @Test func everyStageFitsTheLargestWindow() {
        for layout in [notch, floating] {
            for stage in stages {
                #expect(layout.window(stage).width <= layout.largest.width && layout.window(stage).height <= layout.largest.height)
                #expect(layout.size(stage).width >= layout.cutout.width && layout.size(stage).height >= layout.cutout.height)
                #expect(layout.cornerRadius(stage) <= layout.size(stage).height / 2)
            }
        }
    }

    @Test func idleHidesBehindARealNotch() {
        #expect(notch.size(.idle) == CGSize(width: 185, height: 32) && notch.cutout.gap == 0)
        // Content below a notch needs less space above it.
        #expect(notch.size(.expanded(.music)).height == 32 + 172 && floating.size(.expanded(.music)).height == 182)
    }

    @Test func pillFitsOddMenuBars() {
        #expect(Cutout.floating(menuBar: 0).height == 22 && Cutout.floating(menuBar: 60).height == 30)
    }
}

@Suite struct CountdownTests {
    let start = Date(timeIntervalSince1970: 1000)

    @Test func pausingStopsTheClock() {
        var timer = Countdown(seconds: 60, now: start)
        timer.togglePause(now: start + 20)
        #expect(timer.isPaused && timer.left(at: start + 500) == 40)
        timer.togglePause(now: start + 500)
        #expect(timer.left(at: start + 510) == 30 && timer.fraction(at: start + 510) == 0.5)
        #expect(!timer.isDone(at: start + 539) && timer.isDone(at: start + 540) && timer.left(at: start + 900) == 0)
    }

    @Test func clockText() {
        #expect(Clock.text(245.9) == "4:05" && Clock.text(3723) == "1:02:03" && Clock.text(0) == "0:00")
        #expect(Clock.text(59.2, roundUp: true) == "1:00")
        #expect(Clock.text(.nan) == "0:00" && Clock.text(-5) == "0:00")
    }
}

@Suite struct PlayerTests {
    @Test func readsSpotifysAnnouncement() {
        let info: [String: Any] = ["Player State": "Playing", "Name": "Panorama", "Artist": "PB", "Album": "X", "Duration": 167_000, "Playback Position": 84.5]
        #expect(Player.spotify.track(from: info) == Track(title: "Panorama", artist: "PB", album: "X", length: 167, position: 84.5))
    }

    @Test func readsMusicsAnnouncement() {
        let track = Player.music.track(from: ["Player State": "Paused", "Name": "A", "Total Time": 60_000])
        #expect(track?.isPlaying == false && track?.length == 60 && track?.artist == "")
        #expect(Player.music.track(from: ["Player State": "Stopped", "Name": "A"]) == nil && Player.music.track(from: [:]) == nil)
    }

    @Test func readsStatusWithCommasAndCodes() {
        let line = { (state: String) in [state, "Song, \"live\"", "Björk", "", "167,5", "84,25", "https://i.scdn.co/image/a"].joined(separator: "\u{1F}") + "\n" }
        let track = Player.track(fromStatus: line("playing"))
        #expect(track?.title == "Song, \"live\"" && track?.length == 167.5 && track?.position == 84.25 && track?.isPlaying == true)
        #expect(track?.artworkURL?.host() == "i.scdn.co")
        #expect(Player.track(fromStatus: line("«constant ****kPSP»"))?.isPlaying == true)
        #expect(Player.track(fromStatus: line("paused"))?.isPlaying == false)
        #expect(Player.track(fromStatus: line("stopped")) == nil && Player.track(fromStatus: "") == nil)
    }

    @Test func seekingNeverSendsABrokenScript() {
        #expect(Player.spotify.script(.seek(61.7)).contains("player position to 61\n"))
        #expect(Player.spotify.script(.seek(.nan)).contains("player position to 0\n"))
    }

    @Test func decodesArtwork() {
        #expect(Player.data(fromHex: "«data tdtaFFd80A»\n") == Data([0xFF, 0xD8, 0x0A]))
        #expect(Player.data(fromHex: "«data tdtaFFD»") == nil && Player.data(fromHex: "missing value") == nil && Player.data(fromHex: "«data tdtaZZ»") == nil)
    }
}

@Suite struct NowPlayingFeedTests {
    let web = #"{"type":"data","diff":false,"payload":{"title":"Song","artist":"A","playing":true,"bundleIdentifier":"com.apple.WebKit.GPU","parentApplicationBundleIdentifier":"com.apple.Safari","durationMicros":200000000,"elapsedTimeMicros":50000000,"timestampEpochMicros":1000000000,"artworkData":"/9g="}}"#

    @Test func readsAWebsiteAndLaterChanges() {
        var feed = NowPlayingFeed()
        #expect(feed.item == nil)
        _ = feed.read(Data(web.utf8))
        #expect(feed.item == .init(track: Track(title: "Song", artist: "A", length: 200, position: 50), measured: Date(timeIntervalSince1970: 1000),
                                   app: "com.apple.Safari", artwork: Data([0xFF, 0xD8])))
        _ = feed.read(Data(#"{"type":"data","diff":true,"payload":{"playing":false,"artworkData":null}}"#.utf8))
        #expect(feed.item?.track.title == "Song" && feed.item?.track.isPlaying == false && feed.item?.artwork == nil)
        _ = feed.read(Data(#"{"type":"data","diff":false,"payload":{}}"#.utf8))
        #expect(feed.item == nil)
    }

    @Test func ignoresNoise() {
        var feed = NowPlayingFeed()
        _ = feed.read(Data(web.utf8))
        let results = [feed.read(Data("oops".utf8)), feed.read(Data())]
        #expect(results == [false, false] && feed.item != nil)
    }

    @Test func commands() {
        #expect(Player.Command.playPause.adapterArguments == ["send", "2"] && Player.Command.seek(1.5).adapterArguments == ["seek", "1500000"])
        #expect(Player.Command.seek(.nan).adapterArguments == ["seek", "0"])
    }
}
