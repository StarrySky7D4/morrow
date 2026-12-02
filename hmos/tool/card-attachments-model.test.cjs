const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const { test } = require('node:test');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

function load(name, dependencies = {}) {
  const fileName = path.resolve(__dirname, '../entry/src/main/ets/model', name + '.ets');
  const source = fs.readFileSync(fileName, 'utf8');
  const { outputText } = ts.transpileModule(source, {
    fileName, compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
  });
  const exports = {};
  vm.runInNewContext(outputText, { exports, require(id) {
    assert.ok(Object.hasOwn(dependencies, id), 'Unexpected dependency ' + id);
    return dependencies[id];
  }});
  return exports;
}

const model = load('CardAttachments', { './VerifiedImages': load('VerifiedImages') });
const { uiText } = load('UiStrings');
const asset = (kind, name, bytes = '3') => ({ id: name, kind, name, byte_length: bytes, sha256: '1'.repeat(64) });
const card = (id, assets, overrides = {}) => ({ id, revision: '1', favorite: true, deleted: false, assets, ...overrides });
const plain = value => JSON.parse(JSON.stringify(value));

test('localized attachment label preserves the actual first filename and substitutes each placeholder once', () => {
  const assets = [asset('file', '汇总 {count} $& 🧪.txt'), asset('image', 'cover.png')];
  assert.equal(model.cardAttachmentLabel(assets, uiText('附件 {count} · {name}', 'ja')), 'ファイル 2 件 · 汇总 {count} $& 🧪.txt');
  assert.equal(model.cardAttachmentLabel(assets, uiText('{count} 个附件 · {name}', 'en')), '2 attachments · 汇总 {count} $& 🧪.txt');
  assert.equal(model.cardAttachmentLabel([], '{count} 个附件 · {name}'), '');
});

test('cover prefers the first image or GIF in saved order after skipping nonvisual assets', () => {
  const file = asset('file', 'notes.txt');
  const gif = asset('gif', 'first.gif');
  const png = asset('image', 'second.png');
  assert.equal(model.firstCardImage([file, gif, png]), gif);
  assert.equal(model.firstCardImage([png, gif]), png);
  assert.equal(model.firstCardImage([file, asset('video', 'clip.mp4')]), undefined);
});

test('visible favorites plan only affordable exact requests and skip a source that became stale', () => {
  const cards = [
    card('hidden', [asset('gif', 'hidden.gif')], { favorite: false }),
    card('trash', [asset('gif', 'trash.gif')], { deleted: true }),
    card('stale', [asset('image', 'stale.png', '9')]),
    card('too-large', [asset('image', 'first.png', '11'), asset('image', 'later.png', '1')]),
    card('first', [asset('file', 'first.txt'), asset('gif', 'cover.gif', '6')], { revision: '7' }),
    card('ambiguous-size', [asset('gif', 'bad.gif', '01')]),
    card('exceeds-remainder', [asset('gif', 'excess.gif', '5')]),
    card('fits-remainder', [asset('image', 'small.png', '4')]),
  ];
  const calls = [];
  const targets = model.cardCoverTargets(cards, 10, (image, owner) => {
    calls.push([owner.id, image.id]);
    if (owner.id === 'stale') throw new Error('source changed');
    return owner.id + ':' + owner.revision + ':' + image.id;
  });
  assert.deepEqual(calls, [['stale', 'stale.png'], ['first', 'cover.gif'], ['fits-remainder', 'small.png']]);
  assert.deepEqual(plain(targets), [
    { id: '["first","7"]', name: 'cover.gif', request: 'first:7:cover.gif', byte_length: '6', sha256: '1'.repeat(64) },
    { id: '["fits-remainder","1"]', name: 'small.png', request: 'fits-remainder:1:small.png', byte_length: '4', sha256: '1'.repeat(64) },
  ]);
});
