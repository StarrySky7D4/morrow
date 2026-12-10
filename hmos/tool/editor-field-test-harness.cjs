'use strict';
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const assert = require('node:assert/strict');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const KeyType = { Down: 0, Up: 1 };
const KeyCode = {
  KEYCODE_DPAD_UP: 2012, KEYCODE_DPAD_DOWN: 2013, KEYCODE_DPAD_LEFT: 2014, KEYCODE_DPAD_RIGHT: 2015,
  KEYCODE_MOVE_HOME: 2081, KEYCODE_MOVE_END: 2082, KEYCODE_NUMPAD_1: 2104, KEYCODE_NUMPAD_2: 2105,
  KEYCODE_NUMPAD_4: 2107, KEYCODE_NUMPAD_6: 2109, KEYCODE_NUMPAD_7: 2110, KEYCODE_NUMPAD_8: 2111
};
const modules = new Map();
function load(name) {
  if (modules.has(name)) return modules.get(name);
  const exports = {}; modules.set(name, exports);
  const source = path.resolve(__dirname, '../entry/src/main/ets/model/' + name + '.ets');
  const compiled = ts.transpileModule(fs.readFileSync(source, 'utf8'), { fileName: source, reportDiagnostics: true,
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } });
  assert.equal((compiled.diagnostics || []).filter(x => x.category === ts.DiagnosticCategory.Error).length, 0);
  vm.runInNewContext(compiled.outputText, { exports, require: name => {
    if (name === '@kit.ArkTS') return { url: { URL: { parseURL: address => new URL(address) } } };
    if (name === '@kit.InputKit') return { KeyCode };
    if (name === 'libmorrow.so') return { default: { editorSelectionBoundary: selectionBoundary } };
    return load(name.replace(/^\.\//, ''));
  }, KeyType, setTimeout, clearTimeout, encodeURIComponent });
  return exports;
}
const policyModule = load('EditorFieldPolicy');
const segmenter = new Intl.Segmenter('und', { granularity: 'grapheme' });
function selectionBoundary(text, offset, forward, word) {
  const segmentation = word ? new Intl.Segmenter('und', { granularity: 'word' }) : segmenter;
  const stops = [0, ...Array.from(segmentation.segment(text), part => part.index + part.segment.length)];
  return forward ? stops.find(stop => stop > offset) ?? text.length : stops.findLast(stop => stop < offset) ?? 0;
}
// Synthetic worker contract for actual ETS policy/race tests. Unicode16 native
// segmentation itself is qualified by separate Rust/real Flutter fixtures.
function response(field, text) {
  const limit = policyModule.editorFieldLimit(field), count = [...segmenter.segment(text)].length;
  return { ok: count <= limit, error: count <= limit ? '' : 'EditorFieldGraphemeLimit', field,
    grapheme_count: count, utf16_length: text.length, utf8_length: Buffer.byteLength(text), limit, unicode_version: '16.0.0' };
}
function deferred() { let resolve, reject; const promise = new Promise((a, b) => { resolve = a; reject = b; }); return { promise, resolve, reject }; }
function createPolicy(options = {}) {
  const requests = [], owner = { current: true };
  const policy = new policyModule.EditorFieldPolicy(async encoded => {
    const request = JSON.parse(encoded); requests.push(request);
    if (options.wait) await options.wait(request, requests.length);
    if (options.send) return options.send(request, requests.length);
    const result = response(request.field, request.text);
    if (options.mutate) options.mutate(result, request);
    return JSON.stringify(result);
  });
  return { policy, requests, owner, owned: () => owner.current };
}
module.exports = { load, response, createPolicy, deferred, KeyType, KeyCode, ...policyModule };
