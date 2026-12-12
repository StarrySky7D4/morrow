'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const models = new Map();
for (const name of ['EditorDraft', 'Attachments', 'Markdown', 'DraftImageReferences']) {
  const fileName = path.resolve(__dirname, '../entry/src/main/ets/model/' + name + '.ets');
  const code = ts.transpileModule(fs.readFileSync(fileName, 'utf8'), {
    fileName, reportDiagnostics: true,
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
  });
  assert.deepEqual(code.diagnostics.filter(d => d.category === ts.DiagnosticCategory.Error), []);
  const exports = {};
  vm.runInNewContext(code.outputText, { exports, require(id) {
    assert.ok(models.has(id), 'unexpected dependency ' + id);
    return models.get(id);
  } }, { filename: fileName });
  models.set('./' + name, exports);
}
const { StoredAsset, TextValue } = models.get('./EditorDraft');
const { storedAssetView } = models.get('./Attachments');
const { MarkdownAttachment, resolveMarkdownImage } = models.get('./Markdown');
const { draftImageLink, rebindDraftImages } = models.get('./DraftImageReferences');

const location = 'C:\\旧稿 100%\\旅行🚆\\图#1.png';
const href = 'attachment:' + encodeURIComponent(location);
const local = 'asset-draft-import-' + 'c'.repeat(64);
const published = 'attachment:' + local;
function pin(id = local, name = '本地图片.png', aliases = [location]) {
  const value = new StoredAsset();
  Object.assign(value.selection, { origin: 2, asset_id: id, aliases: Object.freeze(aliases) });
  Object.freeze(value.selection);
  return Object.freeze(Object.assign(value, { display_name: name, pin_id: 'pin-' + id,
    byte_length: '1024', sha256: 'd'.repeat(64) }));
}
function value(text, base = -1, extent = base) {
  return Object.freeze(Object.assign(new TextValue(), {
    text, selection_base: base, selection_extent: extent, affinity: 1, directional: true
  }));
}
function span(text, url, from = 0) {
  const start = text.indexOf(url, from);
  assert.ok(start >= 0);
  return Object.freeze({ start, end: start + url.length, href: url });
}
function resolve(url, pins) {
  return resolveMarkdownImage(url, pins.map(item => Object.assign(new MarkdownAttachment(),
    storedAssetView(item), { aliases: item.selection.aliases })));
}

test('a percent-encoded Windows location resolves through an explicit pin and publishes only its local ID', () => {
  const pins = Object.freeze([pin()]);
  const result = resolve(href, pins);
  assert.equal(result.kind, 'attachment');
  assert.equal(result.attachment_id, local);
  assert.equal(result.matched_alias, true);
  const before = value('![行程](' + href + ')');
  const after = rebindDraftImages(before, pins, [span(before.text, href)]);
  assert.equal(after.text, '![行程](' + published + ')');
  assert.equal(after.selection_base, -1);
  assert.equal(after.selection_extent, -1);
  assert.equal(before.text, '![行程](' + href + ')');
  assert.equal(resolve(published, [pin(local, '本地图片.png', [])]).matched_alias, false);
});

test('current image names and IDs outrank multiple older aliases regardless of row order', () => {
  const id = 'still-here', name = 'today.gif';
  const exact = pin(id, name, []);
  const aliases = [pin('a', 'a.png', [id, name]), pin('b', 'b.gif', [id, name])];
  for (const pins of [[...aliases, exact], [exact, ...aliases]]) {
    for (const target of [id, name]) {
      const url = 'attachment:' + target, result = resolve(url, pins);
      assert.equal(result.attachment_id, id);
      assert.equal(result.matched_alias, false);
      const input = value('![](' + url + ')');
      assert.deepEqual(rebindDraftImages(input, pins, [span(input.text, url)]), input);
    }
  }
});

test('ambiguous image aliases abort the entire rebind without leaving a partial text edit', () => {
  const pins = [pin(), pin('other', 'other.gif'), pin('single', 'single.jpg', ['unique'])];
  assert.equal(resolve(href, pins).kind, 'ambiguous');
  const text = '![ok](attachment:unique) ![ambiguous](' + href + ')';
  const input = value(text, text.length, 2);
  assert.throws(() => rebindDraftImages(input, pins, [span(text, 'attachment:unique'), span(text, href)]),
    /DraftImageAmbiguous/);
  assert.deepEqual(input, value(text, text.length, 2));
});

test('missing, unrelated, non-image and basename-only pins cannot authorize a Windows path', () => {
  const text = '![missing](' + href + ')';
  for (const pins of [[], [pin('doc', 'x.pdf')], [pin('vid', 'x.mp4')], [pin('a', '图#1.png', [])],
    [pin('b', '图#1.png', [location.replace('旧稿', '新稿')])]]) {
    assert.equal(resolve(href, pins).kind, 'not_imported');
    assert.deepEqual(rebindDraftImages(value(text), pins, [span(text, href)]), value(text));
  }
  assert.equal(resolve(href, [pin('doc', 'x.pdf'), pin('gif', 'trip.GIF')]).attachment_id, 'gif');
});

test('only the supplied image destination changes among identical code, label, link and prose occurrences', () => {
  const syntax = '![' + href + '](' + href + ')';
  const prefix = '🚆 ' + href + '\n~~~md\n' + syntax + '\n~~~\n[普通链接](' + href + ')\n';
  const text = prefix + syntax + '\n' + href;
  const dest = span(text, href, prefix.length + 2 + href.length);
  const before = value(text, text.length, dest.start);
  const after = rebindDraftImages(before, [pin()], Object.freeze([dest]));
  const expected = prefix + '![' + href + '](' + published + ')\n' + href;
  assert.equal(after.text, expected);
  assert.equal(after.selection_base, expected.length);
  assert.equal(after.selection_extent, dest.start);
  assert.deepEqual(rebindDraftImages(before, [pin()], []), before);
});

test('UTF-16 offsets preserve reversed selection through both shrinking and growing replacements', () => {
  const pins = [pin('x'), pin(local, 'trip.gif', ['a'])];
  const text = '📸![](' + href + ')🚆![](attachment:a)🌸';
  const expected = '📸![](attachment:x)🚆![](' + published + ')🌸';
  const first = span(text, href), second = span(text, 'attachment:a');
  const newFirst = span(expected, 'attachment:x'), newSecond = span(expected, published);
  for (const [base, extent, newBase, newExtent] of [
    [text.length, 2, expected.length, 2],
    [second.end, first.start, newSecond.end, newFirst.start],
    [second.start, first.end, newSecond.start, newFirst.end],
    [second.start + 1, first.start + 4, newSecond.end, newFirst.end]
  ]) {
    const before = value(text, base, extent);
    const after = rebindDraftImages(before, pins, [first, second]);
    assert.notEqual(after, before);
    assert.deepEqual(after, value(expected, newBase, newExtent));
    assert.deepEqual(before, value(text, base, extent));
  }
});

test('stale, malformed, overlapping and unordered native spans cannot redirect a draft edit', () => {
  const text = 'attachment:outerattachment:inner ' + href;
  const outer = span(text, 'attachment:outerattachment:inner'), inner = span(text, 'attachment:inner');
  const real = span(text, href);
  const input = value(text);
  for (const spans of [null, [null], [real, real], [outer, inner], [real, outer],
    [{ ...real, start: -1 }], [{ ...real, end: text.length + 1 }], [{ ...real, start: real.start + .5 }],
    [{ ...real, end: real.start }], [{ ...real, href: published }], [{ ...real, start: real.start + 1 }],
    [span(text, 'inner')]]) {
    assert.throws(() => rebindDraftImages(input, [pin()], spans), /DraftImageSnapshot/);
  }
  for (const patch of [{ composing_start: 0 }, { composing_end: 3 }, { composing_start: 0, composing_end: 3 }]) {
    assert.throws(() => rebindDraftImages({ ...input, ...patch }, [pin()], [real]), /DraftImageSnapshot/);
  }
});

test('insertion and migration encode the same verified ID including Markdown delimiters', () => {
  const id = '图 🚆(1) 20%/#?\\';
  const target = 'attachment:%E5%9B%BE%20%F0%9F%9A%86%281%29%2020%25%2F%23%3F%5C';
  const pins = [pin(id)];
  assert.equal(draftImageLink(id, pins.map(storedAssetView), '图片'), '![图片](' + target + ')');
  const text = '![图片](' + href + ')';
  assert.equal(rebindDraftImages(value(text), pins, [span(text, href)]).text, '![图片](' + target + ')');
  assert.equal(resolve(target, [pin(id, 'picture.png', [])]).attachment_id, id);
});

test('inserted IDs must identify the intended local image without relying on aliases or conflicting names', () => {
  const pins = [pin('first', 'collision.png', []), pin('collision.png', 'second.png'), pin('data', 'x.txt', [])];
  for (const id of ['', 'unavailable', 'collision.png', 'data', location]) {
    assert.throws(() => draftImageLink(id, pins.map(storedAssetView), '图'), /DraftImageIdentity/);
  }
  assert.throws(() => rebindDraftImages(value(href), pins, [span(href, href)]), /DraftImageIdentity/);
});
