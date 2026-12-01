'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { decodeAppearancePreferences, textureFromLink, snapshot, plain } = require('./appearance-preferences-test-harness.cjs');
const { harness, deferred, settle } = require('./index-appearance-test-harness.cjs');

test('media links use the decoded path name and keep the exact query and explicit kind', () => {
  assert.deepEqual(plain(textureFromLink(' https://sample.invalid/%E7%94%BB%E5%B8%83.gif?next=.mp4 ')),
    { name: '画布.gif', kind: 'gif', url: 'https://sample.invalid/%E7%94%BB%E5%B8%83.gif?next=.mp4' });
  assert.deepEqual(plain(textureFromLink('http://127.0.0.1:38439/play?token=a%2Bb%3D', 'video')),
    { name: 'play', kind: 'video', url: 'http://127.0.0.1:38439/play?token=a%2Bb%3D' });
  assert.equal(textureFromLink('https://sample.invalid').name, 'sample.invalid');
});

test('media links reject missing hosts, embedded credentials, broken addresses and other schemes', () => {
  for (const address of [
    'file:///storage/canvas.png', 'https://me:secret@sample.invalid/a.png', 'https://@sample.invalid/a.png',
    'https:///a.png', 'https://not a host/a.png', 'https://sample.invalid/a\nb.png',
    'https://sample.invalid/' + 'x'.repeat(2048), 'https://sample.invalid\\bad.png', 'ftp://sample.invalid/a.png'
  ]) {
    assert.throws(() => textureFromLink(address), /Invalid texture/);
  }
});

test('stored link identity distinguishes a URL from a verified private original', () => {
  const linked = textureFromLink('https://sample.invalid/test.mp4?k=1');
  const local = { name: 'test.mp4', kind: 'video', asset: 'a'.repeat(64), byteLength: 1024 };
  for (const source of [linked, local]) {
    const value = decodeAppearancePreferences(JSON.stringify(snapshot({ background: '纹理', texture: source })));
    assert.deepEqual(plain(value.texture), plain(source));
  }
  for (const patch of [{ name: 'other.mp4' }, { ...local }, { kind: 'audio' }, { url: 'file:///tmp/test.mp4' }]) {
    const raw = JSON.stringify(snapshot({ texture: { ...linked, ...patch } }));
    assert.throws(() => decodeAppearancePreferences(raw), /Invalid texture/);
  }
});

test('Index waits for the actual preference acknowledgement before projecting a remote URL', async () => {
  const pending = deferred();
  const h = harness({ raw: JSON.stringify(snapshot({ background: '纹理' })),
    async flush(_n, backend) { await pending.promise; backend.disk = backend.cache; },
    resolveTexture() { assert.fail('A media link must not open a local file'); } });
  await h.boot();
  h.page.settingsOpen = true;
  h.page.openTextureLink();
  assert.equal(h.page.textureLinkOpen, true);
  const link = textureFromLink('http://127.0.0.1:38439/cover.png');
  h.page.applyTextureLink(link);
  await settle();
  assert.equal(h.page.textureLinkOpen, true);
  assert.equal(h.page.studioClosing, 'texture');
  assert.equal(h.counts().puts, 0);
  h.page.finishStudioExit('texture');
  await settle();
  assert.equal(h.page.textureLinkOpen, false);
  assert.equal(h.page.textureCanvas, undefined);
  pending.resolve();
  await settle();
  assert.deepEqual(plain(h.page.appearanceView.current.texture), plain(link));
  assert.equal(h.page.textureCanvas.uri, link.url);
  assert.equal(h.page.textureCanvas.online, true);
  assert.equal(h.page.textureCanvas.byteLength, 0);
});

test('a texture choice waiting for the fade cannot apply after its route is replaced', async () => {
  const h = harness({ raw: JSON.stringify(snapshot({ background: '纹理' })) });
  await h.boot();
  h.page.settingsOpen = true;
  h.page.openTextureLink();
  h.page.applyTextureLink(textureFromLink('https://sample.invalid/test.mp4'));
  assert.equal(h.page.studioClosing, 'texture');
  h.page.revokeTextureRoute();
  h.page.openTextureLink();
  h.page.finishStudioExit('texture');
  await settle();
  assert.equal(h.page.textureLinkOpen, true);
  assert.equal(h.counts().puts, 0);
});

test('Index ignores a media link submitted after the settings route has gone away', async () => {
  const h = harness({ raw: JSON.stringify(snapshot({ background: '纹理' })) });
  await h.boot();
  h.page.settingsOpen = true;
  h.page.openTextureLink();
  h.page.settingsOpen = false;
  h.page.revokeTextureRoute();
  h.page.applyTextureLink(textureFromLink('https://sample.invalid/test.mp4'));
  await settle();
  assert.equal(h.counts().puts, 0);
  assert.equal(h.page.textureCanvas, undefined);
});
