# Cider protocol notes

What Cidrio Remote relies on, and how sure we are. "Verified" means checked against
the real library or multiple independent public sources; "assumed" means it
should be confirmed against a real Cider.

## Transport

| Item | Status |
|---|---|
| REST base `http://<host>:10767/api/v1/playback/…` | Verified (public Cider docs and third-party clients) |
| Auth header `apptoken: <token>` when Cider has auth on | Verified (public docs) |
| `GET /active` answers 204 when Cider is up; 401/403 when a token is needed | Assumed (used for discovery) |
| Cider API only binds loopback unless a remote has been paired in LAN mode (and Cider needs a restart after pairing) | Stated in Cider's 4.0.25 changelog; not tested here. See `CIDER-CONNECT.md` |
| Bridges republish the API on `10768` | Reported by a third-party client, not confirmed |

## Socket.IO live events

Connect to `ws://<host>:10767/socket.io/?EIO=4&transport=websocket`.

| Item | Status |
|---|---|
| Frames `0{…}` open, client `40`, server `40{sid}`, events `42[…]`, ping `2` / pong `3` | **Verified** against the real `socket.io` server (`Tools/mock-cider`, `npm test`), EIO 4 and 3 |
| Event `API:Playback` with `{type, data}` | Verified (public docs and clients) |
| Types `playbackStatus.nowPlayingItemDidChange`, `…playbackStateDidChange`, `…playbackTimeDidChange` | Verified (public docs and clients) |
| `playbackTimeDidChange.data.currentPlaybackTime` / `currentPlaybackDuration` | Verified |
| Live events need no token | Reported, not confirmed |

## Commands

`play`, `pause`, `playpause`, `stop`, `next`, `previous`, `seek {position}`,
`volume {volume}`, `toggle-shuffle`, `toggle-repeat`, `add-to-library`,
`set-rating {rating}`, `play-item {type,id}`, `play-item-href {href}`,
`play-next` / `play-later {type,id}`, `queue`, `queue/move-to-position`,
`queue/remove-by-index`, `queue/clear-queue`: names verified against public docs.

**Assumed:** queue indices are 1-based (`CiderClient.queueIndexBase`; flip to 0 in
one place if wrong), and the response shape of `shuffle-mode` / `repeat-mode`.

## Apple Music API passthrough

`POST /api/v1/amapi/run-v3 {"path": "/v1/…"}`. The response envelope has varied,
so `AMAPIDecoding` unwraps `{data:[…]}` and `{data:{data:[…]}}`. Used for
storefront, recently played, recommendations, library, search and lyrics
(`syllable-lyrics`, falling back to `lyrics`, TTML in `attributes.ttml`).

New and Radio use `/v1/catalog/{storefront}/charts` (`ChartsParser`),
`/v1/catalog/{storefront}/new-releases` and
`/v1/catalog/{storefront}/stations?filter[featured]=apple-music-live-radio`.
Apple documents the charts and live-radio requests; I could not find `new-releases`
in Apple's documentation, so treat that shelf as a guess that may come back empty
(the charts still fill New). **Assumed:** these catalog paths pass through `run-v3`;
if one isn't available the tab just shows its empty state.

**Paging.** Lists (`/v1/me/library/recently-added`, `/v1/me/library/<section>`) return
`next`, a path to request for the following page. Apple's `next` can drop the `limit`
that was asked for, so `AppleMusicService.page(path:)` puts it back. Recently Added is
requested 25 at a time, which is the API's maximum for that endpoint. The app keeps
asking while the end of the list is on screen and stops when `next` is missing.
Verified against the mock server only.

**Lyrics TTML.** Cidrio Remote reads the shape Apple documents for syllable-timed lyrics:
`<p begin end ttm:agent>` per line, `<span begin end>` per syllable (spans with no
space between them are one word), `ttm:role="x-bg"` for background vocals, and
`x-translation` / `x-roman` spans skipped. The second distinct `ttm:agent` is shown on
the right; agent `v1000` (everyone) stays on the left. Gaps of five seconds or more,
including a long intro, become an instrumental interlude. Checked against hand-written
TTML in that shape, not against a real response.

## Pairing: requesting access

Nearby computers that answer with 401/403 are paired the way Remote for Cider does it:
Cidrio sends `POST /api/v2/auth/request` with `{"app_name": "Cidrio Remote", "scopes": [...]}`,
Cider shows an Allow / Deny dialog on the computer, and the request stays open (up to
two minutes) until someone answers. Allow returns `{"data": {"token", "scopes"}}`; the
token is kept in the Keychain and sent as `apptoken`. Deny and timeout come back as
`AUTH_REQUEST_DENIED` and `AUTH_REQUEST_TIMEOUT`; 409 or 429 (with `Retry-After`) means a
dialog is already open or Cidrio must wait. Cidrio asks for `playback`, `queue`, `library`,
`audio` (crossfade, Automix, Atmos) and `account`. Tokens made before `audio` was added
need pairing again before the Audio screen works.

Cider closes a connection that is idle for 30 seconds, even with the dialog showing, so
the request goes over a raw TCP connection (`Network` framework) with an empty line sent
every 10 seconds, which HTTP allows and Cider ignores. `URLSession` cannot do this.

**Assumed, not run against a real Cider:** all of the above comes from that app's
published code and docs, written up independently. Which scope gates
`/api/v1/amapi/run-v3` is unknown; if browsing fails after pairing, add `audio` or check
the scopes Cider reports. Cider may bind only to the computer's loopback address, in
which case a port-forwarding helper on 10768 is needed (the scanner already tries it).

## Pairing: what is NOT known

- The payload inside Cider's pairing QR code isn't publicly documented. Cidrio Remote's
  `PairingPayloadParser` accepts JSON, URLs and `host[:port]` and rejects
  anything else.
- Whether Cider offers an in-app "Allow this device" request flow, and its
  endpoint, wasn't found. Cidrio Remote uses a manually created token instead.
