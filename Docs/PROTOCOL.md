# Cider protocol notes

What Jackdaw relies on, and how sure we are. "Verified" means checked against
the real library or multiple independent public sources; "assumed" means it
should be confirmed against a real Cider.

## Transport

| Item | Status |
|---|---|
| REST base `http://<host>:10767/api/v1/playback/…` | Verified (public Cider docs and third-party clients) |
| Auth header `apptoken: <token>` when Cider has auth on | Verified (public docs) |
| `GET /active` answers 204 when Cider is up; 401/403 when a token is needed | Assumed (used for discovery) |
| Cider API only binds loopback in some versions; bridges republish on `10768` | Reported by a third-party client, not confirmed |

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

New and Radio use `/v1/catalog/{storefront}/new-releases`, `/v1/catalog/{storefront}/charts`
(`ChartsParser`) and `/v1/catalog/{storefront}/stations`. **Assumed:** these catalog
paths pass through `run-v3`; if one isn't available the tab just shows its empty state.

## Pairing: what is NOT known

- The payload inside Cider's pairing QR code isn't publicly documented. Jackdaw's
  `PairingPayloadParser` accepts JSON, URLs and `host[:port]` and rejects
  anything else.
- Whether Cider offers an in-app "Allow this device" request flow, and its
  endpoint, wasn't found. Jackdaw uses a manually created token instead.
