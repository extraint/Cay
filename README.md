# Cay

A free Dynamic Island for any Mac with macOS 27, with or without a notch. It does what Apple's island on the new MacBook Pro does, and shows your notifications too.

- **Now Playing** from any app or website, such as Spotify, Apple Music and YouTube: artwork, progress, pause and skip
- **Notifications** from Messages, Discord and any other app that shows pop-ups. Turn them on in Cay's settings. This needs the Accessibility permission, because Cay reads the pop-ups off the screen. Nothing is saved or sent anywhere
- **Timers**, next to the music when both are running
- **Search and Siri** when nothing is happening
- **Three looks**: Normal (black), Liquid Glass and Siri

Click the island to open it. Swipe sideways on it to hide it. Control-click it for timers, looks, settings and Quit.

Apple's island also answers calls and accepts AirDrop. macOS doesn't let other apps do that.

## Install

Open `Cay.dmg` and drag Cay to Applications. It isn't signed with a paid Apple certificate, so macOS blocks the first
launch. Go to System Settings › Privacy & Security and click **Open Anyway**.

macOS 27.3 also shows music and timers in the menu bar. To avoid seeing them twice, turn them off in
System Settings › Menu Bar › Live Activities.

## Credits

Cay sees what is playing with [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) by Jonas van den Berg (BSD 3-Clause).

## Build

Needs Xcode 27. `./build.sh run` builds and opens the app, `./build.sh dmg` makes the installer, `swift test` runs the tests.

| Folder | What's in it |
| --- | --- |
| `Sources/CayCore` | Sizes, countdown, talking to the players. No Apple frameworks, so its tests run anywhere |
| `Sources/Cay` | The app |
| `ThirdParty` | The now-playing helper |
| `Support` | Icon, colours, Info.plist |
