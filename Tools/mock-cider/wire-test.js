// Checks the exact frames Cidrio's Swift Socket.IO client relies on against
// the real socket.io server library. Prints the frames it saw so they can be
// used as fixtures.
const assert = require('assert');
const WebSocket = require('ws');
const { server, amapi, recent } = require('./server');

function session(eio) {
  return new Promise((resolve, reject) => {
    const frames = [];
    const ws = new WebSocket(`ws://127.0.0.1:${server.address().port}/socket.io/?EIO=${eio}&transport=websocket`);
    const timer = setTimeout(() => reject(new Error(`EIO=${eio}: timed out; saw ${JSON.stringify(frames)}`)), 6000);
    let sentConnect = false;
    ws.on('message', (data) => {
      const text = data.toString();
      frames.push(text);
      if (text.startsWith('0') && eio === 4 && !sentConnect) {
        sentConnect = true;
        ws.send('40');
      }
      if (text.startsWith('2')) ws.send('3'); // v4: answer the server's ping
      if (text.startsWith('42') && frames.some((f) => f.startsWith('40'))) {
        clearTimeout(timer);
        ws.close();
        resolve(frames);
      }
    });
    ws.on('error', reject);
  });
}

(async () => {
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  try {
    for (const eio of [4, 3]) {
      const frames = await session(eio);
      console.log(`\nEIO=${eio} frames:`);
      frames.slice(0, 5).forEach((f) => console.log('  ', f.length > 150 ? f.slice(0, 150) + '…' : f));

      assert(frames[0].startsWith('0{'), 'first frame is the Engine.IO open packet');
      const open = JSON.parse(frames[0].slice(1));
      assert(open.sid && open.pingInterval, 'open packet has sid and pingInterval');
      assert(frames.some((f) => /^40(\{.*\})?$/.test(f)), 'a "40" connected packet arrives');
      const ev = frames.find((f) => f.startsWith('42'));
      const [name, payload] = JSON.parse(ev.slice(2));
      assert.strictEqual(name, 'API:Playback');
      assert(payload.type.startsWith('playbackStatus.'), 'payload has a playbackStatus type');
    }

    // Recently Added paging: follows `next` until it runs out, and sees every album once.
    let path = '/v1/me/library/recently-added?limit=25';
    const ids = [];
    for (let pages = 0; path && pages < 10; pages++) {
      const page = amapi(path);
      ids.push(...page.data.map((a) => a.id));
      path = page.next;
    }
    assert.strictEqual(ids.length, recent.length, 'paging reaches every album');
    assert.strictEqual(new Set(ids).size, recent.length, 'no album repeats');
    console.log(`\npaging: ${ids.length} albums over 3 pages`);

    console.log('\nwire test OK');
  } catch (e) {
    console.error(e);
    process.exitCode = 1;
  } finally {
    server.close();
    process.exit();
  }
})();
