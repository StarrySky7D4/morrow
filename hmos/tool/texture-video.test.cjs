'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const { load, settle, deferred, fixture: musicFixture, identity } = require('./music-playback-test-harness.cjs');

const { TextureVideo } = load(path.resolve(__dirname, '../entry/src/main/ets/model/TextureVideo.ets'));
const source = token => ({ token, uri: 'file://local/' + token, kind: 'video', byteLength: 32 });

function fixture(options = {}) {
  const calls = [];
  const players = [];
  const video = new TextureVideo({
    create(item, surface, events) {
      let playing = false;
      const player = {
        events,
        async open() {
          calls.push(['open', item.token, surface]);
          await options.open?.(item.token);
          events.size(320, 180);
        },
        cancelOpen() { options.cancelOpen?.(item.token); },
        hasAudio: () => options.hasAudio ?? true,
        isPlaying: () => playing,
        async setVolume(value) { calls.push(['volume', value]); await options.volume?.(value); },
        async play() { calls.push('play'); playing = true; events.frame(); },
        async pause() { calls.push('pause'); playing = false; },
        async release() { calls.push('release'); await options.release?.(); playing = false; }
      };
      players.push(player);
      return player;
    },
    async beforeSound() { calls.push('handoff'); await options.beforeSound?.(); },
    changed() {}
  });
  function attach(token) { video.use(source(token)); video.setSurface(token, 'surface-' + token); }
  video.setPlaying(true);
  attach(1);
  return { video, calls, players, attach };
}

test('first video play waits for native mute and unmute waits for the music pause', async () => {
  const muted = deferred(), quiet = deferred();
  const { video, calls } = fixture({ volume: value => value === 0 ? muted.promise : undefined, beforeSound: () => quiet.promise });
  await settle();
  assert.deepEqual(calls, [['open', 1, 'surface-1'], ['volume', 0]]);
  muted.resolve();
  await settle();
  assert.equal(video.view().frame, true);
  assert.equal(video.view().audible, false);
  video.setSound(true);
  await settle();
  assert.equal(video.blocksAudio(), true);
  assert.deepEqual(calls.slice(-2), ['play', 'handoff']);
  quiet.resolve();
  await settle();
  assert.deepEqual(calls.at(-1), ['volume', 1]);
  assert.equal(video.view().audible, true);
});

test('a rejected music pause keeps the video playing muted and frees the music gate', async () => {
  const { video, calls } = fixture({ beforeSound() { throw Error('Music is still playing'); } });
  await settle();
  video.setSound(true);
  await settle();
  assert.equal(video.view().soundError, true);
  assert.equal(video.view().sound, false);
  assert.equal(video.view().frame, true);
  assert.equal(video.blocksAudio(), false);
  assert.ok(!calls.some(call => Array.isArray(call) && call[0] === 'volume' && call[1] === 1));
});

test('background and foreground mute then pause, and acquire the audio handoff again', async () => {
  let pendingMute;
  const { video, calls } = fixture({ volume: value => value === 0 ? pendingMute?.promise : undefined });
  await settle();
  video.setSound(true);
  await settle();
  pendingMute = deferred();
  video.setPlaying(false);
  await settle();
  assert.equal(video.blocksAudio(), true);
  assert.deepEqual(calls.at(-1), ['volume', 0]);
  pendingMute.resolve();
  await settle();
  assert.equal(video.blocksAudio(), false);
  assert.equal(video.view().frame, true);
  assert.equal(video.view().audible, false);
  assert.equal(calls.at(-1), 'pause');
  video.setPlaying(true);
  await settle();
  assert.deepEqual(calls.slice(-3), ['handoff', ['volume', 1], 'play']);
});

test('obsolete callbacks cannot restore a retired video and audio stays gated if release fails', async () => {
  let releaseFails = true;
  const { video, calls, attach, players } = fixture({ release() { if (releaseFails) { throw Error('Release failed'); } } });
  await settle();
  video.setSound(true);
  await settle();
  const retired = players[0];
  attach(2);
  await settle();
  assert.equal(video.view().failed, true);
  assert.equal(video.view().frame, false);
  assert.equal(video.blocksAudio(), true);
  assert.equal(players.length, 1);
  releaseFails = false;
  video.retry();
  await settle();
  retired.events.frame();
  retired.events.size(180, 320);
  retired.events.failed();
  video.clearSurface(1, 'surface-1');
  await settle();
  assert.equal(video.view().failed, false);
  assert.equal(video.view().token, 2);
  assert.equal(video.view().aspectRatio, 16 / 9);
  assert.equal(video.view().frame, true);
  assert.equal(video.blocksAudio(), false);
  assert.deepEqual(calls.slice(-4), ['release', ['open', 2, 'surface-2'], ['volume', 0], 'play']);
});

test('a video without an audio track plays without owning the audio gate', async () => {
  const { video, calls } = fixture({ hasAudio: false });
  await settle();
  video.setSound(true);
  await settle();
  assert.deepEqual(calls, [['open', 1, 'surface-1'], 'play']);
  assert.equal(video.view().hasAudio, false);
  assert.equal(video.blocksAudio(), false);
});

test('replacing an opening network video cancels the old prepare and admits only the current surface', async () => {
  const pending = deferred(), cancelled = [];
  const { video, calls, attach } = fixture({
    open: token => token === 1 ? pending.promise : undefined,
    cancelOpen(token) { cancelled.push(token); pending.reject(Error('Opening cancelled')); }
  });
  await settle();
  attach(2);
  await settle();
  assert.deepEqual(cancelled, [1]);
  assert.deepEqual(calls, [['open', 1, 'surface-1'], 'release', ['open', 2, 'surface-2'], ['volume', 0], 'play']);
  assert.equal(video.view().failed, false);
  assert.equal(video.view().token, 2);
});

test('music rechecks the handoff at the actual queued play command', async () => {
  const f = musicFixture();
  f.hooks.canStartAudio = () => false;
  await f.model.select(identity(), true);
  await settle();
  assert.equal(f.model.view().phase, 'prepared');
  assert.ok(!f.players[0].calls.includes('play'));
  f.hooks.canStartAudio = () => true;
  await f.model.play();
  assert.equal(f.model.view().phase, 'playing');
  await f.model.dispose();
});
