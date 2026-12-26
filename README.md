
> [!CAUTION]
> Always be cautious when sideloading apps onto your phone.
> By installing this app or its fork/s, you accept the risk you are taking. The developer will not be held accountable for anything that happens inside the app
<img width="1280" height="320" alt="Cidrio: an iPhone remote for Cider" src="Branding/banner.png" />

# Cidrio Remote

<picture align="right">
  <source media="(prefers-color-scheme: dark)" srcset="App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-Dark.png">
  <img src="App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="128" align="right" alt="Cidrio app icon">
</picture>

A native iPhone remote for [Cider](https://cider.sh). It finds Cider on your Wi-Fi (or pairs by QR code or address) and gives you Apple Music's layout on iOS 26 with Liquid Glass, so moving between the two feels familiar. The app is called **Cidrio** on your Home Screen.

> Cidrio Remote is an independent project. It is not affiliated with or endorsed by Cider, the Cider Collective or Apple. See [`NOTICE`](NOTICE) for attributions.

> [!NOTE]
> This app is vibe coded with Claude by Anthropic, or in other terms, this app was created by Claude by Anthropic

## What it does

- **Connect.** Cidrio finds Cider on your Wi-Fi: tap your computer under *Find on Network* and press Allow on the computer. You can also scan a QR code or type an address. **My Computers** lists the computers you've saved, each with its system icon and an on or off light; tap one to connect, swipe to edit or delete. Access tokens are kept in the Keychain.
- **Home, New and Radio.** Top Picks, Recently Played and your recommendations, new releases and charts, and radio stations, all from Apple Music through Cider.
- **Library.** Your **Apple Music pins** at the top (read from your account, in Apple's order), plus anything you pin in Cidrio; then Playlists, Artists, Albums and Songs (with Play and Shuffle), and **Recently Added** that keeps loading as you scroll.
- **Search** the Apple Music catalog, as a tab in the bottom bar.
- **Now Playing.** A full-screen player that opens out of the mini player (swipe the mini player sideways to skip), a backdrop that takes the colours of the artwork, a slim scrubber with a Lossless or Dolby Atmos badge, volume, favourite, queue, a sleep timer, Share Song and Pin Song.
- **Lyrics like Apple Music.** Word-by-word highlighting, a lift on long held notes, dots through instrumental breaks, tap a line to jump to it, and a text size you can change in Settings.
- **Fast.** Pages are saved on your phone and open instantly, then refresh behind the scenes. Every tab and the first albums are loaded as soon as you connect.
- **Lock Screen and Home Screen.** The system's Now Playing card with its own controls and scrubber, and a Home Screen widget in small and medium sizes.
- **Siri and Shortcuts.** Say "What's playing on Cidrio", "Play music on Cidrio", "Ask the DJ on Cidrio", or use play/pause, skip, queue, shuffle, favourite and volume. Siri asks what you want when a request needs it.
- **Siri AI (iOS 27, Apple Intelligence).** "Play something chill on Cidrio" or "Play Blinding Lights on Cidrio".
- **AI DJ in Cider (test).** The [Cidrio DJ plugin](cider-plugin/README.md) adds the DJ to Cider and shares its marks with your iPhone.
- **AI DJ.** Tap the sparkles button and ask for music; Cidrio finds the picks in Apple Music and plays or queues them. It is free on iPhones with Apple Intelligence. For Claude, ChatGPT or Gemini you add your own API key (billed by that service, apart from any chat subscription); it stays in the Keychain and only your request text is sent.
- **Themes and app icons.** Cidrio, Christmas (limited time), Beach and 2099, with matching app icons plus Graphite and Sunset.
- **Shortcuts.** Play/Pause, Next and Previous for Siri and the Shortcuts app.

Cidrio needs a computer running [Cider](https://cider.sh) on the same network, with Cider's remote API turned on.

## Status

Cidrio is built by GitHub Actions and installed on the author's iPhone, and it is a young project: expect rough edges. The Socket.IO and paging logic is checked against a mock server (`Tools/mock-cider`, `npm test`) and the parsers have unit tests (`swift test`), but the look and feel are best judged on a device. [`Docs/PROTOCOL.md`](Docs/PROTOCOL.md) lists which parts of Cider's API are verified and which are assumptions.

Apple Music's Library pins aren't part of Apple's documented API. Cidrio reads them with the same request Apple's web player makes, so they could stop appearing if Apple changes it. Pinning and unpinning an Apple Music pin has to be done in Apple Music; pins made in Cidrio stay on your phone.

The interface follows Apple Music's layout and behaviour with standard iOS components. It cannot be pixel-identical, and it does not use Apple's icon, logo or other assets.

## Install

Cidrio is free and open source, and builds on GitHub's runners at no cost.

1. **Build it.** Open the **Actions** tab, choose **Build**, then **Run workflow**. It runs the tests and uploads `Cidrio-unsigned.ipa` (it also runs on pushes to `main`). The workflow uses GitHub's Xcode 27 runner image (`xcode-27`).
2. **Install the .ipa** with a free tool that signs with your own Apple ID, such as [AltStore](https://altstore.io), [SideStore](https://sidestore.io) or [Sideloadly](https://sideloadly.io). Apps signed with a free Apple ID expire after 7 days and need re-signing.
3. **Or build locally** on a Mac with Xcode 26 or later: `brew install xcodegen && xcodegen generate && open CidrioRemote.xcodeproj`.

Requires iOS 26 or later (Liquid Glass).

## Try it without Cider

```sh
cd Tools/mock-cider && npm install && npm start      # add `-- --token secret` to test auth
```

Then add your computer's address in the app. The mock implements the REST and Socket.IO surface the app uses, including word-timed lyrics with a duet, background vocals and an instrumental break, and 60 recently added albums to scroll through.

## Pairing Cider

1. In Cider, make sure the remote/RPC API is enabled.
2. If Cider uses an access token, create one under **Settings → Connectivity → Manage External Application Access**, then paste it in Cidrio (computer button at the top left → +).
3. Open the computer list. Cidrio scans automatically; tap your computer. The first scan triggers iOS's Local Network permission prompt: allow it.

If Cider only listens on its own computer (loopback), nothing on your phone can reach it; use a forwarder that republishes it on your LAN (Cidrio also probes port `10768` for such bridges).

## Project layout

| Path | What's in it |
|---|---|
| `Sources/CidrioKit` | Protocol client, Socket.IO, discovery, pairing, lyrics. Foundation only, unit tested. |
| `App` | SwiftUI app: stores, screens, design system, Shortcuts. |
| `Branding` | Light and dark icon sources and `make-icons.sh`. |
| `Tools/mock-cider` | Fake Cider for development and the wire test. |
| `project.yml` | XcodeGen spec. |

## Renaming

Change `name`, the target name, `CFBundleDisplayName` and `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml`, the scheme and file names in `.github/workflows/build.yml`, and the display strings in `App/`.

## Roadmap

Control Center controls, WAN access through a tunnel, an iPad layout, and mDNS discovery if Cider ever advertises itself.

## Legal

Licensed under the [Apache License 2.0](LICENSE). See [`NOTICE`](NOTICE) for attributions and trademark notes. No code from Cider Remote or Squirkle Connect (both CC BY-NC-SA 4.0) is used; Cidrio was written from the public API behaviour only.
