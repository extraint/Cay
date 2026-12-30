import AppKit
import CayCore
import Foundation
import Testing
@testable import Cay

/// Stands in for Spotify.
final class FakePlayer: @unchecked Sendable {
    var scripts: [String] = []
    var status = ["playing", "Song", "Artist", "Album", "200", "50", ""].joined(separator: "\u{1F}")
    var isAllowed = true
    @Sendable func run(_ source: String) async throws -> String {
        scripts.append(source)
        if !isAllowed { throw Script.Failure.notAllowed }
        return source.contains("current track") ? status : ""
    }
}

@MainActor @Suite(.serialized) struct IslandTests {
    let fake = FakePlayer()
    let island: Island
    init() { island = Island(defaults: UserDefaults(suiteName: "cay-\(UUID())")!, music: MusicCenter(run: fake.run)) }

    private let playing: [String: Any] = ["Player State": "Playing", "Name": "Song", "Artist": "Artist", "Album": "Album", "Duration": 200_000]

    private func eventually(_ check: () -> Bool) async -> Bool {
        for _ in 0..<200 {
            if check() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return false
    }

    @Test func musicComesAndGoes() async {
        #expect(island.stage == .idle)
        island.expand()
        #expect(island.stage == .shortcuts)
        island.collapse()
        island.music.announce(.spotify, playing)
        #expect(island.stage == .compact(.music, second: nil))
        #expect(await eventually { island.music.track?.position == 50 })
        island.expand()
        #expect(island.stage == .expanded(.music))
        island.music.announce(.spotify, ["Player State": "Stopped"])
        island.collapse()
        #expect(island.stage == .idle)
    }

    @Test func buttonsControlTheRightPlayer() async {
        island.music.announce(.spotify, playing)
        island.music.send(.playPause)
        #expect(island.music.track?.isPlaying == false)
        #expect(await eventually { fake.scripts.contains { $0.contains("com.spotify.client") && $0.contains("playpause") } })
    }

    @Test func followsAWebsite() async {
        let line = { (more: String) in Data(#"{"type":"data","diff":false,"payload":{"title":"Web Song","artist":"A","bundleIdentifier":"com.google.Chrome.helper","parentApplicationBundleIdentifier":"com.google.Chrome","durationMicros":90000000\#(more)}}"#.utf8) }
        island.music.read(line(#","playing":true"#))
        #expect(island.stage == .compact(.music, second: nil) && island.music.app == "com.google.Chrome")
        island.music.send(.playPause)
        #expect(island.music.track?.isPlaying == false && fake.scripts.isEmpty)
        island.music.read(Data(#"{"type":"data","diff":false,"payload":{}}"#.utf8))
        #expect(island.stage == .idle)
    }

    @Test func noticesComeAndGo() async {
        let notice = Notice(app: "Discord", title: "Ana", body: "hi")
        island.show(notice)
        #expect(island.stage == .idle)
        island.showsNotices = true
        island.noticeSeconds = 0.2
        var opened = false
        island.show(notice) { opened = true }
        #expect(island.stage == .notice && island.noticeApps == ["Discord": true])
        island.holdNotice(true)
        island.show(notice) { opened = true }
        #expect(island.moreNotices == 1)
        #expect(await eventually { island.stage == .idle })
        island.show(notice) { opened = true }
        island.openNotice()
        #expect(opened && island.stage == .idle)
        island.setShows("Discord", false)
        island.show(notice)
        #expect(island.stage == .idle)
    }

    @Test func previewLeavesThePlayersAlone() async throws {
        island.preview(seconds: 0.3)
        #expect(island.stage == .expanded(.music))
        island.music.send(.playPause)
        #expect(island.music.track?.isPlaying == false)
        #expect(await eventually { island.stage == .idle })
        #expect(fake.scripts.isEmpty)
    }

    @Test func aPausedPlayerDoesNotInterrupt() {
        island.music.announce(.spotify, playing)
        island.music.announce(.music, ["Player State": "Paused", "Name": "Other"])
        #expect(island.music.player == .spotify)
    }

    @Test func refusedPermissionIsShown() async {
        fake.isAllowed = false
        island.music.announce(.spotify, playing)
        #expect(await eventually { island.music.isBlocked })
        #expect(island.stage == .compact(.music, second: nil))
    }

    @Test func twoActivitiesShareTheIsland() {
        island.music.announce(.spotify, playing)
        island.startTimer(60)
        #expect(island.stage == .compact(.music, second: .timer))
        island.expand(.timer)
        #expect(island.stage == .expanded(.timer))
        island.hide(.timer)
        #expect(island.stage == .compact(.music, second: nil))
    }

    @Test func hiddenMusicReturnsAfterItEnds() async {
        island.music.announce(.spotify, playing)
        island.hide(.music)
        #expect(island.stage == .idle)
        island.music.announce(.spotify, playing.merging(["Name": "Next"]) { $1 })
        #expect(island.stage == .idle)
        island.music.clear()
        #expect(await eventually { island.hidden.isEmpty })
        island.music.announce(.spotify, playing)
        #expect(island.stage == .compact(.music, second: nil))
    }

    @Test func timerRingsAndStops() async {
        island.startTimer(0.3)
        #expect(island.stage == .compact(.timer, second: nil))
        #expect(await eventually { island.isRinging })
        #expect(island.stage == .expanded(.timer))
        island.stopTimer()
        #expect(island.stage == .idle)
    }

    @Test func pausedTimerDoesNotRing() async throws {
        island.startTimer(0.3)
        island.pauseTimer()
        try await Task.sleep(for: .milliseconds(600))
        #expect(!island.isRinging && island.timer?.isPaused == true)
        island.pauseTimer()
        #expect(await eventually { island.isRinging })
        island.stopTimer()
    }

    @Test func menuStartsTimersAndChangesTheLook() throws {
        let host = IslandHost(rootView: .init(IslandView().environment(island)))
        host.island = island
        let menu = host.makeMenu()
        (menu.item(withTitle: "Look")?.submenu?.item(withTitle: "Siri") as? ActionItem)?.choose()
        #expect(island.look == .siri)
        (menu.item(withTitle: "Start Timer")?.submenu?.item(withTitle: "5 Minutes") as? ActionItem)?.choose()
        #expect(island.timerLength == 300)
        #expect(host.makeMenu().item(withTitle: "Hide") != nil)
        island.stopTimer()
    }

    @Test func windowFollowsTheIsland() async throws {
        let window = IslandWindow(island) {}
        #expect(await eventually { window.frame.width == island.layout.window(.idle).width })
        island.expand()
        #expect(await eventually { window.frame.size == island.layout.window(.shortcuts) })
        island.collapse()
        #expect(await eventually { window.frame.size == island.layout.window(.idle) })
        window.close()
    }

    @Test func musicScriptsAreValid() throws {
        // Compiles against the real Music app without running anything.
        for script in [Player.music.statusScript, Player.musicArtworkScript, Player.music.script(.playPause), Player.music.script(.next),
                       Player.music.script(.previous), Player.music.script(.seek(5))] {
            let compile = Process()
            compile.executableURL = URL(filePath: "/usr/bin/osacompile")
            compile.arguments = ["-o", FileManager.default.temporaryDirectory.appending(path: "\(UUID()).scpt").path, "-e", script]
            try compile.run()
            compile.waitUntilExit()
            #expect(compile.terminationStatus == 0, "\(script)")
        }
    }
}
