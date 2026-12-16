# Cider Connect: what is known

Checked on 16 December 2026. Plasma supports Cider Public API links as a separate,
read-only playback connection. It does not implement Cider's native account/device linking
or remote-control protocol. This file records what the public record says about that native
protocol, so nothing in Stages 1 to 3 gets invented.

Status words:

- **Confirmed**: Cider's own public repositories or changelogs say so. This means "Cider
  says so", not "I ran it". Nothing here has been tried against a real Cider Connect
  service.
- **Unknown**: not found in any source that could be read.

"UI text" means a string from Cider's translation file. It describes what the product does
for people. It is not a description of the protocol.

## Public playback API used by Plasma

The Public API link is separate from native Cider Connect. Plasma makes a GET request to the
HTTPS link supplied by the person using the app, then refreshes every 15 seconds. The response
may include `status`, `playback`, `track`, and `lastPlayed.track`. Plasma uses the current or
last-played track and the playback position, duration, timestamp, and rate. This path is
read-only: it does not expose browsing, queue data, or playback commands. The link is stored in
the Keychain and is not included in the source code.

## 1. Sign-in (Stage 1)

| Item | Status | Where |
|---|---|---|
| Cider opens its own Taproom sign-in window and gets a token back. A pasted token is refused: "This version of Cider can't take a pasted token. Use Sign in instead and Cider will open its own sign-in window." | Confirmed (UI text) | `taproom.token.useSignInWindow`, `taproom.token.missing` |
| A token is checked for its purpose: "Only a sign-in made for Cider is accepted as a Cider session. A Taproom token meant for something else gets a clear message instead." | Confirmed | Cider 4.0.40 changelog |
| A sign-in is tied to one PC: "A sign-in meant for another PC is refused before it is saved". Signing in through Taproom also replaces an old Microsoft Store licence saved on that PC: "the new license takes its place". | Confirmed | Cider 4.0.31 changelog |
| Cider Connect asks Taproom to check the sign-in when a device connects: "Cider Taproom checks your sign-in when a device connects. It receives your sign-in token, and Cider Connect reads only the parts it needs." | Confirmed (UI text) | `link.disclosure.details.services.taproom` |
| Sync is not available for Microsoft Store purchases yet, and a device can be told to "Sign in to Cider Taproom again to sync". | Confirmed (UI text) | `link.status.unsupported`, `link.status.signInAgain` |
| An older Connect dashboard (August 2024) signed in with Kinde, then sent `Authorization: Bearer <token>` to `https://api.connect.cider.sh`. The endpoints in it cover linked accounts only: `GET /users/me/linked-accounts`, `GET /linkaccount?service=…`, `DELETE /users/me/linked-accounts/<service>`. | Confirmed for that code. May not apply to Cider 4. | `connect.cider.sh` repo, `pages/dashboard.vue`, `nuxt.config.ts` |
| Whether Taproom lets a third-party app such as Plasma sign a user in: client registration, redirect address, scopes, token lifetime, refresh, logout | **Unknown** | nothing found |
| Taproom sign-in endpoints, requests and responses | **Unknown** | the Taproom API pages need JavaScript and could not be read |

## 2. Devices and remote control (Stage 2)

| Item | Status | Where |
|---|---|---|
| Devices are grouped by a one-way code made from how you sign in, so "a device signed in with email can't see one signed in with Discord". Other devices appear "when Cider is open on them and signed in the same way". | Confirmed (UI text) | `link.disclosure.details.audience.devices`, `link.devices.empty` |
| A device record holds a random id that copy of Cider made, a name, platform and Cider version, Apple Music country and explicit-content flag, a one-way code from its Apple Music sign-in, and when it last connected and was last seen. | Confirmed (UI text) | `link.disclosure.details.device.*` |
| "Cloudflare carries the connection." | Confirmed (UI text) | `link.disclosure.details.services.cloudflare` |
| At most 10 devices online: "You have 10 devices online. Close Cider on one of them to connect this one" | Confirmed (UI text) | `link.status.deviceLimit` |
| "A device you stop using drops off after a day, and its playback after 7 days." | Confirmed (UI text) | `link.disclosure.retention` |
| Controlling a device can fail as: offline, timeout ("didn't respond"), gone ("was removed from your devices"), can't be controlled right now, in a listening party, stale ("Playback changed on {device}. Try again"), stations unsupported, track unavailable. | Confirmed (UI text) | `link.remote.error.*` |
| How devices are listed, how that call is authenticated, the transport (WebSocket, HTTP or other), how a command is addressed to a device, how the device answers | **Unknown** | nothing found |

## 3. What is shared about playback (Stage 3)

| Item | Status | Where |
|---|---|---|
| Per device: position, whether it is playing, playback modes and volume. | Confirmed (UI text) | `link.disclosure.details.playback.position` |
| The song: title, artist, album and artwork, with the ids that identify it. | Confirmed (UI text) | `link.disclosure.details.playback.song` |
| The queue: "up to 100 songs back and 400 ahead, as ids without titles or artwork". A remote queue can be moved and edited. | Confirmed (UI text) | `link.disclosure.details.playback.queue`, `link.remoteQueue.*` |
| "Each update replaces the last, so no listening history is kept." | Confirmed (UI text) | `link.disclosure.details.playback.noHistory` |
| Update format and rate, and whether seek and volume can be sent | **Unknown** | nothing found |
| Whether browse data (Home, New, Radio, Library, Search, lyrics) can come through Cider Connect. Plasma gets it from the local API passthrough `/api/v1/amapi/run-v3`, and nothing above shows Cider Connect carrying it. | **Unknown** | nothing found |

## 4. Facts about Plasma's other two methods

- Cider calls QR and token pairing "Legacy pairing" and says: "This way of pairing is being
  retired in favour of Cider Connect." (`settings.connectivity.legacyPairing.desc`)
- Cider 4.0.25 changelog: "Cider's local API no longer listens on every interface by
  default. It binds to loopback unless you have actually paired a remote in LAN mode".
  The same release says: "Pairing a Cider Remote over LAN now explains what it does and
  that a restart is required."
- Cider Remote's WAN mode uses localtunnel (its README). The Cider 2.5.2 changelog lists a
  "Remote connection spec and tunneling API (docs pending)". That is a tunnel to the local
  API, not Cider Connect.
- Neither official remote app contains Taproom or Cider Connect code (iOS Cider Remote and
  Android Cider-Remote-RN were both searched), so there is no public client to follow. The
  iOS README says "Cider Remote currently doesn't support Cider 4.x".

## 5. Sources that did not help

- `taproom.cider.sh/docs/api`, `/auth` and `/client`: JavaScript only, nothing readable
  from the tools used here. The Taproom sitemap lists no `/docs` pages.
- `docs-api.cider.sh` is readable. It documents `api.cider.sh/v1` (MusicKit token, config,
  images, lyrics, animated artwork). It does not mention Taproom, accounts or Cider Connect.
- A 2023 community write-up claimed an older Cider Connect relay was built on Firebase
  Realtime Database. It could not be found again, it predates Cider 4, and nothing in Cider's
  own repositories backs it up. Do not build on it.

## 6. What future native Cider Connect sign-in needs before code is written

1. The text of the Taproom API pages that cover sign-in, copied from a browser.
2. Confirmation from the Cider team that third-party apps may sign in through Taproom, and
   how an app is registered. The evidence above shows Cider's own tokens are checked for
   purpose and tied to one PC, so copying a token out of Cider into Plasma is not a route.

## Read for this file

All public, shallow copies read on 16 December 2026:

- `ciderapp/translations` at 0f44549, `locales/en-GB.yml`
- `ciderapp/Cider-2` at 2bb156a, `changelogs/` (2.5.2, 3.0.0, 4.0.25, 4.0.30, 4.0.31, 4.0.32, 4.0.40)
- `ciderapp/connect.cider.sh` at 6b6044b
- `ciderapp/Cider-Remote` at 0b591cf and `ciderapp/Cider-Remote-RN` at 8ef100f
- `docs-api.cider.sh` overview and `api.cider.sh/v1` reference
