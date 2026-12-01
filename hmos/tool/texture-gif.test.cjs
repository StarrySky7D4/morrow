'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const { load, deferred, settle } = require('./music-playback-test-harness.cjs');
const { harness } = require('./index-appearance-test-harness.cjs');
const {
  snapshot, textureFromLink
} = require('./appearance-preferences-test-harness.cjs');

const model = path.resolve(__dirname, '../entry/src/main/ets/model/TextureGifFiles.ets');
function downloadFixture(options = {}) {
  const events = new Map(), network = deferred(), calls = [];
  const stage = '/cache/texture-gif-owned', file = { fd: 7 }, saved = stage + '/canvas.gif';
  const request = {
    on(type, callback) { events.set(type, callback); },
    requestInStream(url, config) { calls.push(['get', url, config.maxLimit]); return network.promise; },
    destroy() { calls.push('destroy'); }
  };
  const fs = {
    OpenMode: { CREATE: 1, WRITE_ONLY: 2, READ_ONLY: 4, NOFOLLOW: 8 },
    async mkdtemp(prefix) { calls.push(['temp', prefix]); return stage; },
    async open(name) { assert.equal(name, saved); calls.push('open'); return file; },
    async close(exact) { assert.equal(exact, file); calls.push('close'); },
    writeSync(fd, chunk, config) {
      assert.equal(fd, file.fd);
      calls.push(['write', config.offset, config.length]);
      return chunk.byteLength;
    },
    async unlink(name) { assert.equal(name, saved); calls.push('unlink'); },
    async rmdir(name) { assert.equal(name, stage); calls.push('rmdir'); }
  };
  const api = load(model, {
    '@kit.CoreFileKit': { fileIo: fs, fileUri: { getUriFromPath: name => 'file://app' + name } },
    '@kit.NetworkKit': { http: { createHttp: () => request, RequestMethod: { GET: 'GET' }, ResponseCode: { OK: 200 } } },
    '@kit.ImageKit': { image: {
      PropertyKey: { GIF_LOOP_COUNT: 'GIFLoopCount' },
      createImageSource(fd) {
        assert.equal(fd, file.fd);
        return {
          async getImageInfo() { return { mimeType: options.mime ?? 'image/gif', size: { width: 120, height: 200 } }; },
          async getFrameCount() { return 2; },
          async getDelayTimeList() { return [90, 460]; },
          async getImageProperty() { if (options.loops === undefined) throw Error('absent'); return options.loops; },
          async createPixelMap(options) {
            calls.push(['decode', options.index, options.desiredSize.width, options.desiredSize.height]);
            return { index: options.index };
          },
          async release() { calls.push('image-release'); }
        };
      }
    } }
  });
  return {
    download: new api.TextureGifDownload(), frames: new api.TextureGifFrames(), saved,
    network, chunk: value => events.get('dataReceive')(value), end: () => events.get('dataEnd')(), calls
  };
}

test('online GIF publishes after the entire HTTP body and retains the file until disposal', async () => {
  const f = downloadFixture();
  const pending = f.download.open('https://sample.invalid/canvas.gif', '/cache');
  let ready = false;
  pending.then(() => { ready = true; });
  await settle();
  f.chunk(new ArrayBuffer(3));
  f.network.resolve(200);
  await settle();
  assert.equal(ready, false);
  f.chunk(new ArrayBuffer(5));
  f.end();
  assert.equal(await pending, 'file://app/cache/texture-gif-owned/canvas.gif');
  assert.deepEqual(f.calls.slice(-4), [['write', 0, 3], ['write', 3, 5], 'destroy', 'close']);
  await f.download.dispose();
  assert.deepEqual(f.calls.slice(-2), ['unlink', 'rmdir']);
});

test('replacing a loading network GIF tears down its exact request and ignores late data', async () => {
  const f = downloadFixture();
  const rejected = assert.rejects(f.download.open('https://sample.invalid/canvas.gif', '/cache'), /closed/);
  await settle();
  f.chunk(new ArrayBuffer(1));
  await f.download.dispose();
  await rejected;
  f.chunk(new ArrayBuffer(2));
  f.network.resolve(200);
  f.end();
  await settle();
  assert.deepEqual(f.calls.slice(-5), [['write', 0, 1], 'destroy', 'close', 'unlink', 'rmdir']);
});

test('native GIF source preserves loop metadata and releases the decoder and descriptor', async () => {
  for (const [loops, count] of [['0', -1], ['3', 3], [undefined, 1]]) {
    const f = downloadFixture({ loops });
    await f.frames.open(f.saved, { width: 60, height: 100 });
    assert.equal(f.frames.iterations, count);
    assert.equal(f.frames.frameCount, 2);
    assert.deepEqual(f.frames.delays, [90, 460]);
    assert.equal((await f.frames.frame(1)).index, 1);
    await f.frames.close();
    assert.deepEqual(f.calls.slice(-3), [['decode', 1, 60, 100], 'image-release', 'close']);
  }
  const f = downloadFixture({ mime: 'image/png' });
  await assert.rejects(f.frames.open(f.saved, { width: 60, height: 100 }), /not a GIF/);
  await f.frames.close();
  assert.deepEqual(f.calls.slice(-2), ['image-release', 'close']);
});

test('confirmed texture motion pauses with the system setting and foreground without rewriting the preference', async () => {
  const h = harness({ raw: JSON.stringify(snapshot({
    background: '纹理', texture: textureFromLink('https://sample.invalid/canvas.gif'), mediaPlaying: true
  })), reduceMotion: true });
  await h.boot();
  assert.equal(h.page.textureShouldPlay(), false);
  h.reduceMotion(false);
  assert.equal(h.page.textureShouldPlay(), true);
  h.foreground(false);
  assert.equal(h.page.textureShouldPlay(), false);
  h.foreground(true);
  assert.equal(h.page.textureShouldPlay(), true);
  h.reduceMotion(true);
  assert.equal(h.page.textureShouldPlay(), false);
  assert.equal(h.page.appearanceView.current.mediaPlaying, true);
  assert.equal(h.counts().puts, 0);
  h.close();
  h.reduceMotion(false);
  assert.equal(h.page.textureMotionReduced, true);
});
