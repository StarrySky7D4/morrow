'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const { load, deferred, settle } = require('./music-playback-test-harness.cjs');

const source = name => path.resolve(__dirname, '../entry/src/main/ets/model', name + '.ets');
const api = load(source('FontWorkbench'), { './EditorDraft': load(source('EditorDraft')) });
const imported = { family: '', asset: 'a'.repeat(64), name: 'Fixture.ttf' };
const defaults = { family: '', asset: '', name: '' };
const system = { ...defaults, family: 'Valid but not enumerated' };
const success = (choice, revision, receipt = '') => ({
  ok: true, error: '', receipt_revision: receipt, effect: receipt ? 'committed' : 'not_committed',
  font: { choice, revision }
});

function fixture(read = success(defaults, '0')) {
  const state = { calls: [], loaded: [], writes: [], reply: read, owns: true };
  const owns = () => state.owns;
  const model = new api.FontWorkbench({
    async send(raw) {
      state.calls.push(raw);
      const request = JSON.parse(raw);
      if (request.action === 'font_read') { return state.reply; }
      state.writes.push(raw);
      return state.onWrite ? state.onWrite(request.font) : success(request.font.choice, '1', '1');
    },
    async loadAsset(asset) {
      state.loaded.push(asset);
      if (state.onLoad) { await state.onLoad(); }
    },
    operation: () => 'owned-font-operation'
  });
  return { state, owns, model };
}

test('the imported label and family activate only after loader and exact durable receipt', async () => {
  const f = fixture(), loadGate = deferred(), saveGate = deferred();
  const views = [];
  const unbind = f.model.subscribe(() => views.push(f.model.view()));
  await f.model.restore(f.owns);
  f.state.onLoad = () => loadGate.promise;
  f.state.onWrite = () => saveGate.promise;
  const changing = f.model.change(async () => imported, f.owns);
  await settle();
  assert.deepEqual(f.state.loaded, [imported.asset]);
  assert.equal(f.state.writes.length, 0);
  assert.equal(f.model.view().family, '');
  loadGate.resolve();
  await settle();
  assert.equal(f.state.writes.length, 1);
  assert.equal(f.model.view().choice.name, '');
  assert.equal(f.model.view().busy, true);
  saveGate.resolve(success(imported, '1', '1'));
  await changing;
  assert.equal(f.model.view().choice.name, 'Fixture.ttf');
  assert.equal(f.model.view().family, 'MorrowFont_' + imported.asset);
  assert.equal(f.model.view().canChange, true);
  assert.ok(views.some(view => view.busy && view.family === ''));
  unbind();
});

test('reopening with a missing asset retains choice and shows fallback without writing', async () => {
  const f = fixture(success(imported, '7'));
  f.state.onLoad = async () => { throw new Error('missing or corrupt private file'); };
  await f.model.restore(f.owns);
  assert.equal(f.model.view().status, 'unavailable');
  assert.equal(f.model.view().family, '');
  assert.equal(f.model.view().choice.asset, imported.asset);
  assert.equal(f.model.view().choice.name, 'Fixture.ttf');
  assert.equal(f.state.writes.length, 0);
  f.state.onWrite = () => success(defaults, '8', '8');
  await f.model.change(async () => defaults, f.owns);
  assert.equal(f.model.view().status, 'ready');
  assert.equal(f.model.view().revision, '8');
});

test('missing acknowledgement blocks a second write and retries the exact source command', async () => {
  const f = fixture();
  await f.model.restore(f.owns);
  f.state.onWrite = async () => { throw new Error('transport acknowledgement lost'); };
  await f.model.change(async () => system, f.owns);
  assert.equal(f.model.view().status, 'unknown');
  assert.equal(f.model.view().family, '');
  assert.equal(f.model.view().canChange, false);
  await f.model.change(async () => defaults, f.owns);
  assert.equal(f.state.writes.length, 1);
  f.state.onWrite = () => success(system, '1', '1');
  await f.model.retry(f.owns);
  assert.deepEqual(f.state.writes, [f.state.writes[0], f.state.writes[0]]);
  assert.equal(f.model.view().family, system.family);
});

test('font setting change revoked while the platform loader waits never writes', async () => {
  const f = fixture();
  await f.model.restore(f.owns);
  const gate = deferred();
  f.state.onLoad = () => gate.promise;
  const change = f.model.change(async () => imported, f.owns);
  await settle();
  f.state.owns = false;
  gate.resolve();
  await change;
  assert.deepEqual(f.state.loaded, [imported.asset]);
  assert.equal(f.state.writes.length, 0);
  assert.equal(f.model.view().family, '');
  assert.equal(f.model.view().busy, false);
});

test('font save returned to a different foreground retains the original for explicit recovery', async () => {
  const f = fixture(), gate = deferred();
  await f.model.restore(f.owns);
  f.state.onWrite = () => gate.promise;
  const change = f.model.change(async () => system, f.owns);
  await settle();
  f.state.owns = false;
  gate.resolve(success(system, '1', '1'));
  await change;
  f.state.owns = true;
  assert.equal(f.model.view().status, 'unknown');
  assert.equal(f.model.view().family, '');
  await f.model.restore(f.owns);
  assert.equal(f.state.calls.length, 2);
  await f.model.retry(f.owns);
  assert.equal(f.state.writes[0], f.state.writes[1]);
  assert.equal(f.model.view().family, system.family);
});

test('a damaged native read is never treated as absent and a picker cancellation does not write', async () => {
  const f = fixture();
  f.state.reply = success(system, '0');
  await f.model.restore(f.owns);
  assert.equal(f.model.view().status, 'read-failed');
  await f.model.change(async () => defaults, f.owns);
  assert.equal(f.state.writes.length, 0);
  f.state.reply = success(defaults, '0');
  await f.model.restore(f.owns);
  await f.model.change(async () => undefined, f.owns);
  assert.equal(f.model.view().status, 'ready');
  assert.equal(f.state.writes.length, 0);
});

test('font choice uses UTF-8 budget and rejects surrogate replacement and ambiguous name sources', () => {
  assert.doesNotThrow(() => api.checkedFontChoice({ ...system, family: '界'.repeat(42) + 'Aa' }));
  assert.throws(() => api.checkedFontChoice({ ...system, family: '界'.repeat(43) }));
  assert.throws(() => api.checkedFontChoice({ ...system, family: '\ud800' }));
  assert.throws(() => api.checkedFontChoice({ ...imported, family: 'Conflicting family' }));
  assert.throws(() => api.checkedFontChoice({ ...imported, name: 'bad\u0085name' }));
});

// Exercise the real file picker/capture coordinator. Only the HarmonyOS file
// service, Rust FD calls and platform font parser are controlled here.
function fileFixture() {
  const filesDir = '/sandbox/files';
  const library = filesDir + '/hmos-font-assets';
  const stage = library + '/incoming-ABCDEF';
  const provider = 'file://docs/Fixtures/Font.ttf';
  const original = library + '/' + imported.asset + '.sfnt';
  const dirs = new Set([filesDir]);
  const digests = new Map([[provider, imported.asset]]);
  const calls = [], descriptors = new Map();
  const context = { filesDir };
  const notFound = () => Object.assign(new Error('Not found'), { code: 13900002 });
  const stat = name => {
    if (!dirs.has(name) && !digests.has(name)) { throw notFound(); }
    return { size: digests.has(name) ? 1200 : 0, isFile: () => digests.has(name),
      isSymbolicLink: () => false, isDirectory: () => dirs.has(name) };
  };
  const openMode = { READ_ONLY: 0, READ_WRITE: 2, CREATE: 64, NOFOLLOW: 131072, DIR: 65536 };
  let fd = 2;
  const io = {
    OpenMode: openMode,
    lstat: async name => stat(name),
    stat: async fd => stat(descriptors.get(fd)),
    mkdir: async name => dirs.add(name),
    mkdtemp: async () => { dirs.add(stage); return stage; },
    async open(name, mode) {
      if (mode & openMode.CREATE) { digests.set(name, ''); }
      stat(name);
      descriptors.set(++fd, name);
      calls.push(['open', name]);
      return { fd, name: name.split('/').pop() };
    },
    async close(file) { assert.ok(descriptors.delete(file.fd)); },
    async fsync(fd) { calls.push(['fsync', descriptors.get(fd)]); },
    async rename(from, to) {
      assert.equal(descriptors.size, 0, 'font copy must have both handles closed before archive');
      assert.equal(digests.has(to), false, 'existing originals never overwritten');
      digests.set(to, digests.get(from));
      digests.delete(from);
      calls.push(['archive', to]);
    },
    async listFile(dir) { return [...digests.keys()].filter(n => n.startsWith(dir + '/')).map(n => n.slice(dir.length + 1)); },
    async unlink(name) { digests.delete(name); },
    async rmdir(dir) { dirs.delete(dir); }
  };
  const fileReply = sha256 => JSON.stringify({ ok: true, error: '', byte_length: '1200', sha256 });
  const state = { selection: [provider], corruptCopy: false, choice: defaults, revision: '0', systemDescriptors: [] };
  const { FontFiles, readSystemFontFamilies } = load(source('FontFiles'), {
    './FontWorkbench': api,
    '@kit.AbilityKit': {},
    '@kit.BasicServicesKit': {},
    '@kit.ArkTS': { util: { generateRandomUUID: () => 'fixture-op' } },
    '@kit.ArkGraphics2D': { text: { async matchFontDescriptors(filter) {
      assert.equal(Object.keys(filter).length, 0);
      return state.systemDescriptors;
    }, FontCollection: { getGlobalInstance: () => ({
      async loadFontWithCheck(family, url, index) { calls.push(['load', family, url, index]); }
    }) } } },
    '@kit.CoreFileKit': { fileIo: io, picker: {
      DocumentSelectOptions: class {}, DocumentSelectMode: { FILE: 1 },
      DocumentViewPicker: class {
        async select(options) { calls.push(['pick', options]); return state.selection; }
      }
    } },
    'libmorrow.so': { default: { async prepareFile(source, dest, limit) {
      assert.equal(limit, 20 * 1024 * 1024);
      const hash = digests.get(descriptors.get(source));
      digests.set(descriptors.get(dest), state.corruptCopy ? 'b'.repeat(64) : hash);
      return fileReply(hash);
    }, async inspectFont(fd) { return fileReply(digests.get(descriptors.get(fd))); } } },
    './Workbench': { workbench: { async sendRaw(raw) {
      const request = JSON.parse(raw);
      if (request.action === 'font_read') { return JSON.stringify(success(state.choice, state.revision)); }
      calls.push(['save', request.font]);
      state.choice = request.font.choice;
      state.revision = '1';
      return JSON.stringify(success(state.choice, '1', '1'));
    } } }
  });
  const fonts = new FontFiles(filesDir);
  const owns = () => true;
  return { fonts, context, owns, state, original, digests, dirs, stage, descriptors, calls, readSystemFontFamilies };
}

test('the system chooser lists selectable families once across multiple styles', async () => {
  const f = fileFixture();
  f.state.systemDescriptors = [
    { fontFamily: 'Noto Serif', fullName: 'Noto Serif Regular' },
    { fontFamily: 'Noto Serif', fullName: 'Noto Serif Italic' },
    { fontFamily: '  A Serif  ' }, { fontFamily: 'HarmonyOS Sans' }, { fontFamily: 'a\u0000b' },
    { fontFamily: '字'.repeat(43) }, { fontFamily: ' ' }, { fullName: 'Family absent' }
  ];
  assert.deepEqual(Array.from(await f.readSystemFontFamilies()), ['HarmonyOS Sans', 'A Serif', 'Noto Serif']);
  assert.deepEqual(f.calls, []);
});

test('font import from the document picker archives verified bytes before applying', async () => {
  const f = fileFixture();
  await f.fonts.settings.restore(f.owns);
  const choose = () => f.fonts.pick(f.context, async () => true, f.owns);
  await f.fonts.settings.change(choose, f.owns);
  assert.deepEqual(f.calls.filter(([name]) => ['archive', 'load', 'save'].includes(name)).map(c => c[0]),
    ['archive', 'load', 'save']);
  assert.equal(f.calls.find(([name]) => name === 'pick')[1].maxSelectNumber, 1);
  assert.equal(f.calls.find(([name]) => name === 'load')[2], 'file://' + f.original);
  assert.equal(f.digests.get(f.original), imported.asset);
  assert.equal(f.descriptors.size, 0);
  assert.equal(f.dirs.has(f.stage), false);
  assert.equal(f.fonts.settings.view().family, 'MorrowFont_' + imported.asset);
  assert.equal(f.fonts.settings.view().choice.name, 'Font.ttf');
  await f.fonts.settings.change(choose, f.owns);
  assert.equal(f.calls.filter(([name]) => ['archive', 'load', 'save'].includes(name)).length, 3);
});

test('a mismatched copy or existing original cannot reach registration or overwrite the archive', async () => {
  for (const badOriginal of [false, true]) {
    const f = fileFixture();
    if (badOriginal) { f.digests.set(f.original, 'b'.repeat(64)); }
    else { f.state.corruptCopy = true; }
    await f.fonts.settings.restore(f.owns);
    await f.fonts.settings.change(() => f.fonts.pick(f.context, async () => true, f.owns), f.owns);
    assert.equal(f.fonts.settings.view().status, 'failed');
    assert.equal(f.digests.get(f.original), badOriginal ? 'b'.repeat(64) : undefined);
    assert.equal(f.descriptors.size, 0);
    assert.equal(f.dirs.has(f.stage), false);
    assert.equal(f.calls.filter(([name]) => ['archive', 'load', 'save'].includes(name)).length, 0);
  }
});

test('a picker result with a revoked foreground return is never opened', async () => {
  const f = fileFixture();
  await f.fonts.settings.restore(f.owns);
  await f.fonts.settings.change(() => f.fonts.pick(f.context, async () => false, f.owns), f.owns);
  assert.deepEqual(f.calls.map(c => c[0]), ['pick']);
  assert.equal(f.fonts.settings.view().status, 'ready');
});
