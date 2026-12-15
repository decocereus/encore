# Encore

A menu bar player for YouTube Music on macOS. The compact player keeps the cover, track title, seek bar and playback controls together. Click the cover or title for Now Playing, or the chevron for Library.

<details>
<summary>Earlier interface (before Quiet)</summary>

<p>
  <img src="docs/pill.png" width="300" alt="The compact pill under the menu bar: the current song, volume, and previous, pause and next buttons">
</p>
<p>
  <img src="docs/now-playing.png" width="300" alt="The expanded drawer with album art, scrubber, playback controls and tabs">
  <img src="docs/search.png" width="300" alt="Library search with song results and a mini now-playing header">
</p>

</details>

Encore is an unofficial client. It isn't affiliated with or endorsed by Google or YouTube.

## What it does

- **Play from the menu bar.** Click the speaker to adjust volume, then the checkmark to bring back the title. Hover over the seek bar to see the time. Option-click the menu bar icon to play or pause without opening anything. Media keys, AirPods controls and Control Center work too.
- **Like and save from the pill.** The heart likes the song. The save button shows how many of your playlists already have it, and opens a menu with checkmarks to add or remove it, start a new playlist, or dislike the song.
- **Expand when you want more.** Now Playing shows the large cover. Up Next and Library keep the compact player above the list. Library's search field filters your playlists and searches YouTube Music at once.
- **Manage your playlists.** Create, rename, change privacy and delete playlists. Every song row has like, save and remove on hover and the same options on right-click. Removing a song gives you a few seconds to undo. Hover a playlist to play it without opening it.
- **Keys.** In Now Playing and Up Next, Space plays or pauses, L likes and D dislikes. In the drawer, ⌘N starts a new playlist and Esc collapses the player.
- **Sign in once, inside the panel.** Google's sign-in page opens in the drawer itself. Approve on your phone or use your password, and Encore stays signed in.
- **Lower the music while you dictate.** When a dictation app such as [Hex](https://github.com/kitlangton/Hex) opens the microphone, Encore fades the music down, then brings it back when you stop talking. You choose which apps trigger this, and how quiet the music gets, in Settings.
- **Several accounts.** Each Encore account keeps its own Google sign-in. Switch between them from the account menu.

## Requirements

- macOS 26 or later (Encore uses Liquid Glass)
- Xcode 26 or later to build

## Install

Download the latest `Encore-<version>.dmg` from [Releases](https://github.com/decocereus/encore/releases), open it, and drag Encore into Applications. The app is signed with a Developer ID and notarized by Apple, so it opens without Gatekeeper warnings.

Encore updates itself with [Sparkle](https://sparkle-project.org). It checks GitHub for a new release once a day, and Settings → About has the update options and a Check for Updates button.

## Build

```sh
./build.sh            # builds build/Encore.app
./build.sh --install  # also copies it to /Applications
open build/Encore.app
```

### Release

`release.sh` builds a universal (Apple silicon and Intel) app, signs it with the Developer ID certificate and hardened runtime, packs it into `build/Encore-<version>.dmg`, notarizes it and staples the ticket. It also writes `build/appcast.xml`, the Sparkle feed that tells installed copies about the new version, signed with Encore's update key.

```sh
./release.sh                  # signed, notarized DMG and appcast
./release.sh --publish        # also pushes and creates GitHub release v<version>
./release.sh --skip-notarize  # signed only, to test the pipeline
```

To ship a new version, raise both `CFBundleShortVersionString` (shown to people) and `CFBundleVersion` (Sparkle compares this one) in `Info.plist`, commit, and run `./release.sh --publish`. The release uploads the DMG and `appcast.xml`. Installed copies read the feed from `releases/latest/download/appcast.xml`, so the newest release is always the one they see.

The release Mac needs two things in its keychain:

- **Notarization credentials** in the profile `encore-notary`. With an App Store Connect API key: `xcrun notarytool store-credentials encore-notary --key AuthKey_<id>.p8 --key-id <id> --issuer <issuer-uuid>`.
- **The Sparkle signing key** under the account `encore`. Back it up with `.build/artifacts/sparkle/Sparkle/bin/generate_keys --account encore -x encore-sparkle.key` and keep the file somewhere safe. Without it, installed copies reject every future update.

`build.sh` uses `xcrun swift` so it builds with Xcode's toolchain even if another Swift (for example from swiftly) comes first on your `PATH`.

## How it works

YouTube Music's own web player runs in a hidden `WKWebView`, which handles your account, Premium and streaming. An injected script (`Sources/Encore/Bridge.swift`) reports playback state to Swift and exposes commands. The SwiftUI interface draws everything you see. Search, the library and playlists use the InnerTube JSON API from inside the page, signed with the page's own session.

### Sign-in

**Sign In with Google** shows Google's own sign-in page inside the drawer. It writes into that Encore account's isolated `WKWebsiteDataStore`, the same one the player uses, so the player is signed in as soon as Google returns to YouTube Music. Google keeps that session fresh by itself.

macOS only lets apps that Apple approves as web browsers use passkeys for google.com, so Encore hides passkey support from the page. Google then offers its other methods, such as a prompt on your phone or your password.

### Dictation ducking

Encore checks the system's audio process list (`kAudioHardwarePropertyProcessObjectList`) four times a second to see which apps have their microphone input running. When one of your trigger apps does, Encore scales the player's volume down with a short fade. It holds for 0.6 seconds after the mic closes, so pauses between phrases don't pump the music, then fades back. Your YouTube Music volume setting is never changed.

## License

MIT. See [LICENSE](LICENSE).
