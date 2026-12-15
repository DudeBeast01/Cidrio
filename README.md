# Plasma Remote

<picture align="right">
  <source media="(prefers-color-scheme: dark)" srcset="App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-Dark.png">
  <img src="App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="128" align="right" alt="Plasma app icon">
</picture>

A native iPhone remote for [Cider](https://cider.sh). It finds Cider on your Wi-Fi (or pairs by QR code or address) and gives you Apple Music's layout on iOS 26 with Liquid Glass, so moving between the two feels familiar. The app is called **Plasma** on your Home Screen.

> Plasma Remote is an independent project. It is not affiliated with or endorsed by Cider, the Cider Collective or Apple. The name Plasma is also used by KDE's desktop; see [`NOTICE`](NOTICE).

## What it does

- **Find Cider automatically.** Scans your Wi-Fi subnet for Cider's API; tap a computer under Nearby and Cider shows an Allow prompt on that computer, then Plasma connects (or add one by address, pasted link or QR code). Several computers can be saved; tokens are kept in the Keychain. The computer button at the top left of each main screen opens the list.
- **Home.** Large "Top Picks" cards, then Recently Played and your recommendations, with See All pages.
- **New and Radio.** New releases and charts, and radio stations, from the Apple Music catalog through Cider.
- **Library.** Pinned albums (pin from the long-press menu), Playlists, Artists, Albums and Songs, then **Recently Added** as a two-column grid that keeps loading as you scroll, without a limit. Each category loads as you scroll and has search and sorting; searching or sorting loads the whole category first.
- **Albums, playlists and artists.** Apple Music's page layout: centred artwork, artist in the accent colour, Play and Shuffle, numbered tracks with a waveform on the playing song, and the song count and length at the foot.
- **Search** the Apple Music catalog through Cider's own sign-in, as a tab in the bottom bar.
- **Now Playing.** Artwork that shrinks when paused, ambient colour from the album's own palette, it opens out of the mini player's artwork, long titles scroll instead of ending in "…", a slim scrubber with a Lossless or Dolby Atmos badge, volume, favourite and a More menu, and lyrics and queue buttons along the bottom.
- **Lyrics like Apple Music.** Large bold lines, the current line lit word by word (syllable by syllable when the song is timed that way, with only long held notes lifting and glowing), the rest blurred by distance, background vocals smaller and dimmer, duets on opposite sides, three breathing dots through instrumental breaks, auto-scroll that steps aside while you scroll and returns a few seconds after you let go, and tap a line to jump there. Songs with line timing light up a line at a time, and songs without timing show plain text.
- **Queue.** "Playing Next" with drag handles to reorder, touch and hold to remove, and shuffle and repeat in the header.
- **Shortcuts.** Play/Pause, Next and Previous actions for Siri and the Shortcuts app.

Not done yet: Live Activities, Control Center and lock-screen controls (these need a widget extension; see Roadmap).

## Status: read this first

The Swift code was written without access to a Swift compiler or a real Cider instance, so **it has not been built or run.** What has been checked:

- The Socket.IO framing the app relies on, and Recently Added paging (`next` links that drop the limit, 60 albums over three pages), against the real `socket.io` library and a mock server (`Tools/mock-cider`, `npm test`).
- The lyrics parsing logic, using a line-by-line port of it to Python, against the same cases as the Swift tests and against sample TTML shaped like Apple's.
- Unit tests for the parsers, models, lyrics, paging and discovery logic exist (`swift test`) but have not run yet.

Expect a first round of compile fixes when CI builds it. After that, the first test against real Cider will likely turn up protocol details that differ from the public docs. [`Docs/PROTOCOL.md`](Docs/PROTOCOL.md) lists which parts are verified and which are assumptions. The look (spacing, blur, motion) is also untested on a device.

The interface follows Apple Music's layout and behaviour with standard iOS components. It cannot be pixel-identical, and it does not use Apple's icon, logo or other assets.

## Building ($0)

Everything here is free: Swift, Xcode on GitHub's runners, XcodeGen, and sideloading.

1. **Let GitHub build it.** Push to `main` or run the **Build** workflow manually. It runs the tests and uploads `Plasma-unsigned.ipa`.
   *Heads-up:* GitHub bills macOS minutes at 10x on **private** repos, so the free 2,000 minutes is roughly 200 macOS minutes a month (a handful of builds). On a **public** repo these runners are free.
2. **Install the .ipa** with a free tool that signs with your own Apple ID, such as [AltStore](https://altstore.io), [SideStore](https://sidestore.io) or [Sideloadly](https://sideloadly.io). Free Apple IDs expire apps after 7 days; they need re-signing.
3. **Or build locally** on a Mac with Xcode 26: `brew install xcodegen && xcodegen generate && open PlasmaRemote.xcodeproj`.

Requires iOS 26 (Liquid Glass).

## Try it without Cider

```sh
cd Tools/mock-cider && npm install && npm start      # add `-- --token secret` to test auth
```

Then add your computer's address in the app. The mock implements the REST and Socket.IO surface the app uses, including word-timed lyrics with a duet, background vocals and an instrumental break, and 60 recently added albums to scroll through.

## Pairing Cider

1. In Cider, make sure the remote/RPC API is enabled.
2. If Cider uses an access token, create one under **Settings → Connectivity → Manage External Application Access**, then paste it in Plasma (computer button at the top left → +).
3. Open the computer list. Plasma scans automatically; tap your computer. The first scan triggers iOS's Local Network permission prompt: allow it.

If Cider only listens on its own computer (loopback), nothing on your phone can reach it; use a forwarder that republishes it on your LAN (Plasma also probes port `10768` for such bridges).

## Project layout

| Path | What's in it |
|---|---|
| `Sources/PlasmaKit` | Protocol client, Socket.IO, discovery, pairing, lyrics. Foundation only, unit tested. |
| `App` | SwiftUI app: stores, screens, design system, Shortcuts. |
| `Branding` | Light and dark icon sources and `make-icons.sh`. |
| `Tools/mock-cider` | Fake Cider for development and the wire test. |
| `project.yml` | XcodeGen spec. |

## Renaming

Change `name`, the target name, `CFBundleDisplayName` and `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml`, the scheme and file names in `.github/workflows/build.yml`, and the display strings in `App/`. The GitHub repository is still called Project-Switchboard and can be renamed in its settings at any time.

## Roadmap

Live Activity and Control Center controls (widget extension), lock-screen controls, WAN access through a tunnel, an iPad layout, and mDNS discovery if Cider ever advertises itself.

## Legal

Licensed under the [Apache License 2.0](LICENSE). See [`NOTICE`](NOTICE) for attributions and trademark notes. No code from Cider Remote or Squirkle Connect (both CC BY-NC-SA 4.0) is used; Plasma Remote was written from the public API behaviour only.
