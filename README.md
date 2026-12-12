# Jackdaw

<img src="Branding/icon-1024.png" width="128" align="right" alt="Jackdaw app icon">

A native iPhone remote for [Cider](https://cider.sh). It finds Cider on your Wi-Fi (or pairs by QR code / address), then shows what's playing in an Apple Music-style interface built on iOS 26 Liquid Glass.

> **Jackdaw is a working name.** Rename it freely: see [Renaming](#renaming).
> Jackdaw is an independent project. It is not affiliated with or endorsed by Cider, the Cider Collective or Apple.

## What it does

- **Find Cider automatically.** Scans your Wi-Fi subnet for Cider's API, or add a computer by address, pasted link or QR code. Several computers can be saved; tokens are kept in the Keychain.
- **Now Playing.** Artwork with an ambient colour background drawn from the album's own palette, scrubber, volume, shuffle, repeat, favourites.
- **Lyrics.** Time-synced, word-by-word highlighting when the song has it. Tap a line to seek.
- **Queue.** See what's next, drag to reorder, swipe to remove.
- **Browse.** Home (recently played, recommendations, recently added), New (new releases and charts), Radio (stations), Library (pinned albums, recently added, playlists, artists, albums, songs, each with search and sorting), and catalog Search, all through Cider's own Apple Music sign-in. Long-press for Play Next / Play Later.
- **Shortcuts.** Play/Pause, Next and Previous actions for Siri and the Shortcuts app.
- **Real Liquid Glass.** Tab bar with a mini player, a devices button at the top left of each main screen, and glass controls and buttons using the iOS 26 APIs.

Not done yet: Live Activities, Control Center controls and lock-screen controls (these need a widget extension and background strategy; see Roadmap).

## Status: read this first

The Swift code was written without access to a Swift compiler or a real Cider instance, so **it has not been built or run yet.** What *has* been checked:

- The Socket.IO framing the app relies on was verified against the real `socket.io` server library (`Tools/mock-cider`, `npm test`), for Engine.IO v3 and v4.
- Unit tests for the parsers, models, lyrics and discovery logic exist (`swift test`) but haven't run yet.

Expect a first round of compile fixes when CI builds it. After that, the first test against real Cider is likely to turn up protocol details that differ from the public docs. [`Docs/PROTOCOL.md`](Docs/PROTOCOL.md) lists exactly which parts are verified and which are assumptions.

## Building ($0)

Everything here is free: Swift, Xcode on GitHub's runners, XcodeGen, and sideloading.

1. **Let GitHub build it.** Push to `main` or run the **iOS** workflow manually. It runs the tests and uploads `Jackdaw-unsigned.ipa`.
   *Heads-up:* GitHub bills macOS minutes at 10x on **private** repos, so the free 2,000 minutes is roughly 200 macOS minutes a month (a handful of builds). On a **public** repo these runners are free.
2. **Install the .ipa** with a free tool that signs with your own Apple ID, such as [AltStore](https://altstore.io), [SideStore](https://sidestore.io) or [Sideloadly](https://sideloadly.io). Free Apple IDs expire apps after 7 days; they need re-signing.
3. **Or build locally** on a Mac with Xcode 26: `brew install xcodegen && xcodegen generate && open Jackdaw.xcodeproj`.

Requires iOS 26 (Liquid Glass).

## Try it without Cider

```sh
cd Tools/mock-cider && npm install && npm start      # add `-- --token secret` to test auth
```

Then add your computer's address in the app. The mock implements the REST and Socket.IO surface the app uses.

## Pairing Cider

1. In Cider, make sure the remote/RPC API is enabled.
2. If Cider uses an access token, create one under **Settings → Connectivity → Manage External Application Access**, then paste it in Jackdaw (Devices → +).
3. Open **Devices**. Jackdaw scans automatically; tap your computer. The first scan triggers iOS's Local Network permission prompt: allow it.

If Cider only listens on its own computer (loopback), nothing on your phone can reach it; use a forwarder that republishes it on your LAN (Jackdaw also probes port `10768` for such bridges).

## Project layout

| Path | What's in it |
|---|---|
| `Sources/JackdawKit` | Protocol client, Socket.IO, discovery, pairing, lyrics. Foundation only, unit tested. |
| `App` | SwiftUI app: stores, screens, design system, Shortcuts. |
| `Branding` | Icon and mark (SVG sources + `make-icons.sh`). |
| `Tools/mock-cider` | Fake Cider for development and the wire test. |
| `project.yml` | XcodeGen spec. |

## Renaming

Change `name`, `CFBundleDisplayName` and `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml`, the display strings in `App/`, and the "Jackdaw" mentions in the docs. The in-app text says "Jackdaw" in only a few places (permission prompts, README). Package/module names (`JackdawKit`) are internal and can stay.

## Roadmap

Live Activity and Control Center controls (widget extension), lock-screen controls, WAN access through a tunnel, an iPad layout, and mDNS discovery if Cider ever advertises itself.

## Legal

Licensed under the [Apache License 2.0](LICENSE). See [`NOTICE`](NOTICE) for attributions and trademark notes. No code from Cider Remote or Squirkle Connect (both CC BY-NC-SA 4.0) is used; Jackdaw was written from the public API behaviour only.
