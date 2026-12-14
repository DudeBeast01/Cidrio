// A stand-in for Cider's local API, built from what is publicly documented:
//   REST   /api/v1/playback/*   (+ /api/v1/amapi/run-v3)
//   Socket "API:Playback" events: nowPlayingItemDidChange / playbackStateDidChange / playbackTimeDidChange
// Usage: node server.js [--port 10767] [--token SECRET]
const http = require('http');
const { Server } = require('socket.io');

function arg(name, fallback) {
  const i = process.argv.indexOf(`--${name}`);
  return i > -1 ? process.argv[i + 1] : fallback;
}

const PORT = Number(arg('port', 10767));
const TOKEN = arg('token', '');

const art = (bg) => ({
  url: 'https://example.invalid/art/{w}x{h}bb.jpg',
  bgColor: bg,
  textColor1: 'ffffff',
  textColor2: 'e6d9ff',
  textColor3: 'c9b8ff',
  textColor4: 'b399ff',
});

const song = (id, name, artist, album, ms, bg) => ({
  id,
  type: 'songs',
  href: `/v1/catalog/us/songs/${id}`,
  attributes: {
    name,
    artistName: artist,
    albumName: album,
    durationInMillis: ms,
    hasLyrics: true,
    artwork: art(bg),
    playParams: { id, kind: 'song' },
  },
});

const library = [
  song('1001', 'Patch Cable', 'The Operators', 'Switchboard', 214000, '2b1a66'),
  song('1002', 'Glass Hours', 'Liquid Static', 'Refraction', 187000, '7a2bd8'),
  song('1003', 'Late Night Relay', 'The Operators', 'Switchboard', 241000, 'c2306b'),
  song('1004', 'Night Signal', 'Halcyon Wire', 'Collector', 199000, '1c5f8a'),
];

const state = {
  index: 0,
  playing: true,
  position: 12,
  volume: 0.6,
  shuffle: 0,
  repeat: 0,
  favorite: false,
};

// Shaped like Apple's syllable-timed TTML: two singers, background vocals,
// and a long gap that should turn into the three-dot interlude.
const ttml = `<tt xmlns:ttm="http://www.w3.org/ns/ttml#metadata" xmlns:itunes="http://music.apple.com/lyric-ttml-internal"><head><metadata><ttm:agent type="person" xml:id="v1"/><ttm:agent type="person" xml:id="v2"/></metadata></head><body><div>
<p begin="0:08.000" end="0:12.000" ttm:agent="v1"><span begin="0:08.000" end="0:08.500">Plug</span> <span begin="0:08.500" end="0:09.200">me</span> <span begin="0:09.200" end="0:10.000">in</span> <span begin="0:10.000" end="0:10.600">and</span> <span begin="0:10.600" end="0:11.200">light</span><span begin="0:11.200" end="0:11.700">en</span> <span begin="0:11.700" end="0:12.000">up</span></p>
<p begin="0:12.500" end="0:16.500" ttm:agent="v2"><span begin="0:12.500" end="0:13.300">Every</span> <span begin="0:13.300" end="0:14.000">wire</span> <span begin="0:14.000" end="0:14.800">is</span> <span begin="0:14.800" end="0:16.500">singing</span><span ttm:role="x-bg"><span begin="0:15.200" end="0:15.800">(oh</span> <span begin="0:15.800" end="0:16.500">yeah)</span></span></p>
<p begin="0:17.000" end="0:21.000" ttm:agent="v1">Line-synced lines work too</p>
<p begin="0:34.000" end="0:38.000" ttm:agent="v1"><span begin="0:34.000" end="0:35.000">After</span> <span begin="0:35.000" end="0:35.800">the</span> <span begin="0:35.800" end="0:38.000">break</span></p>
</div></body></tt>`;

const recent = Array.from({ length: 60 }, (_, i) => {
  const id = `l.${1000 + i}`;
  const hex = (n) => (n % 256).toString(16).padStart(2, '0');
  return {
    id,
    type: 'library-albums',
    href: `/v1/me/library/albums/${id}`,
    attributes: {
      name: `Recently Added ${i + 1}`,
      artistName: i % 2 ? 'Liquid Static' : 'The Operators',
      artwork: art(`${hex(i * 37)}${hex(i * 61 + 40)}${hex(i * 83 + 90)}`),
      playParams: { id, kind: 'album', isLibrary: true },
    },
  };
});

const current = () => library[state.index];
const info = () => ({
  status: 'ok',
  info: {
    ...current().attributes,
    currentPlaybackTime: state.position,
    inFavorites: state.favorite ? 1 : 0,
    inLibrary: false,
  },
});

function authorised(req) {
  return !TOKEN || req.headers['apptoken'] === TOKEN;
}

function amapi(path) {
  if (path.startsWith('/v1/me/storefront')) return { data: [{ id: 'us', type: 'storefronts' }] };
  if (path.includes('/lyrics')) {
    return { data: [{ id: 'l', type: 'lyrics', attributes: { ttml } }] };
  }
  if (path.includes('/search')) {
    return { results: { songs: { data: library }, albums: { data: [] }, artists: { data: [] }, playlists: { data: [] } } };
  }
  if (path.includes('/charts')) {
    return {
      results: {
        songs: [{ chart: 'most-played', name: 'Top Songs', data: library }],
        albums: [{ chart: 'most-played', name: 'Top Albums', data: library }],
      },
    };
  }
  if (path.includes('/stations')) {
    return {
      data: [{
        id: 'ra.1',
        type: 'stations',
        attributes: { name: 'Mock Radio', artwork: art('c2306b'), playParams: { id: 'ra.1', kind: 'radioStation' } },
      }],
    };
  }
  if (path.startsWith('/v1/me/recommendations')) {
    return {
      data: [{
        id: 'rec1',
        type: 'personal-recommendation',
        attributes: { title: { stringForDisplay: 'Made for You' } },
        relationships: { contents: { data: [
          { id: 'pl.1', type: 'playlists', href: '/v1/catalog/us/playlists/pl.1', attributes: { name: 'Mock Mix', curatorName: 'Mock Cider', artwork: art('7a2bd8') } },
        ] } },
      }],
    };
  }
  if (path.startsWith('/v1/me/library/recently-added')) {
    const query = new URL(path, 'http://x').searchParams;
    const offset = Number(query.get('offset') || 0);
    const limit = Math.min(Number(query.get('limit') || 25), 25);
    const body = { data: recent.slice(offset, offset + limit) };
    // Like Apple, `next` doesn't repeat the limit.
    if (offset + limit < recent.length) body.next = `/v1/me/library/recently-added?offset=${offset + limit}`;
    return body;
  }
  return { data: library };
}

const server = http.createServer((req, res) => {
  const url = new URL(req.url, 'http://x');
  const send = (code, body) => {
    res.writeHead(code, { 'Content-Type': 'application/json' });
    res.end(body === undefined ? '' : JSON.stringify(body));
  };
  if (url.pathname.startsWith('/socket.io/')) return; // handled by socket.io
  if (!authorised(req)) return send(401, { status: 'error', message: 'Unauthorized' });

  let raw = '';
  req.on('data', (c) => (raw += c));
  req.on('end', () => {
    const body = raw ? JSON.parse(raw) : {};
    const p = url.pathname.replace('/api/v1/playback/', '');
    switch (true) {
      case p === 'active': return send(204);
      case p === 'now-playing': return send(200, info());
      case p === 'is-playing': return send(200, { status: 'ok', is_playing: state.playing });
      case p === 'queue': return send(200, library);
      case p === 'volume' && req.method === 'GET': return send(200, { status: 'ok', volume: state.volume });
      case p === 'volume': state.volume = body.volume; return send(200, { status: 'ok' });
      case p === 'shuffle-mode': return send(200, { status: 'ok', value: state.shuffle });
      case p === 'repeat-mode': return send(200, { status: 'ok', value: state.repeat });
      case p === 'toggle-shuffle': state.shuffle = state.shuffle ? 0 : 1; return send(200, { status: 'ok' });
      case p === 'toggle-repeat': state.repeat = (state.repeat + 2) % 3; return send(200, { status: 'ok' });
      case p === 'playpause': state.playing = !state.playing; emitState(); return send(200, { status: 'ok' });
      case p === 'play': state.playing = true; emitState(); return send(200, { status: 'ok' });
      case p === 'pause': state.playing = false; emitState(); return send(200, { status: 'ok' });
      case p === 'next': advance(1); return send(200, { status: 'ok' });
      case p === 'previous': advance(-1); return send(200, { status: 'ok' });
      case p === 'seek': state.position = body.position; return send(200, { status: 'ok' });
      case p === 'set-rating': state.favorite = body.rating === 1; return send(200, { status: 'ok' });
      case url.pathname === '/api/v1/amapi/run-v3': return send(200, { status: 'ok', data: amapi(body.path || '') });
      default: return send(200, { status: 'ok' });
    }
  });
});

const io = new Server(server, { allowEIO3: true, cors: { origin: '*' } });

function emit(type, data) {
  io.emit('API:Playback', { type, data });
}
function emitState() {
  emit('playbackStatus.playbackStateDidChange', {
    state: state.playing ? 'playing' : 'paused',
    attributes: current().attributes,
  });
}
function advance(step) {
  state.index = (state.index + step + library.length) % library.length;
  state.position = 0;
  emit('playbackStatus.nowPlayingItemDidChange', current().attributes);
}

io.on('connection', () => {
  emit('playbackStatus.nowPlayingItemDidChange', current().attributes);
  emitState();
});

setInterval(() => {
  if (!state.playing) return;
  state.position += 1;
  const dur = current().attributes.durationInMillis / 1000;
  if (state.position >= dur) return advance(1);
  emit('playbackStatus.playbackTimeDidChange', {
    currentPlaybackTime: state.position,
    currentPlaybackDuration: dur,
    isPlaying: true,
  });
}, 1000);

if (require.main === module) {
  server.listen(PORT, '0.0.0.0', () => {
    console.log(`Mock Cider listening on :${PORT}${TOKEN ? ' (token required)' : ''}`);
  });
}

module.exports = { server, io, amapi, recent };
