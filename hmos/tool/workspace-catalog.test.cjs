'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const root = path.resolve(__dirname, '../entry/src/main/ets/model');

function harness(handle) {
  const calls = [], modules = new Map();
  let token = 0;
  function load(name) {
    if (name === '@kit.ArkTS') return { util: { generateRandomUUID: () => 'scan-' + (++token) } };
    if (name === 'libmorrow.so') return { default: { async request(wire) {
      const command = JSON.parse(wire);
      calls.push({ command, wire });
      return JSON.stringify(await handle(command));
    } } };
    const module = name.replace(/^\.\//, '');
    if (modules.has(module)) return modules.get(module);
    const exports = {}, file = path.join(root, module + '.ets');
    modules.set(module, exports);
    const compiled = ts.transpileModule(fs.readFileSync(file, 'utf8'), {
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
    }).outputText;
    vm.runInNewContext(compiled, { exports, require: load }, { filename: file });
    return exports;
  }
  const { workbench } = load('Workbench');
  return { workbench, calls, catalog: load('WorkspaceCatalog') };
}
const ok = (cards = [], workspace) => ({ ok: true, error: '', cards, workspace, effect: 'not_committed' });
const card = (id, revision = '1', source = 'aabb') => ({ id, revision, source });
const page = (query, rows, done) => ok(rows, { kind: 'page', ...query, done });
const plain = value => JSON.parse(JSON.stringify(value));

test('normal Workbench open collects more than 256 ordered cards through one serialized read', async () => {
  const cards = Array.from({length: 320}, (_, index) => card('card-' + String(index).padStart(3, '0')));
  let entered, release;
  const paused = new Promise(resolve => { entered = resolve; });
  const resume = new Promise(resolve => { release = resolve; });
  const h = harness(async command => {
    if (command.action === 'workspace_open') return ok();
    if (command.action === 'workspace_page') {
      const begin = command.workspace.index * 32;
      if (begin === 32) { entered(); await resume; }
      return page(command.workspace, cards.slice(begin, begin + 32), begin + 32 >= cards.length);
    }
    assert.equal(command.action, 'favorite');
    return ok([card(command.id,'2')], { kind: 'delta' });
  });

  const opening = h.workbench.send('{"action":"open","path":"hmos-development.sqlite"}');
  await paused;
  const original = '{ "action":"favorite", "id":"card-319", "flag":true }';
  const mutation = h.workbench.send(original);
  assert.deepEqual(h.calls.map(call => call.command.action), ['workspace_open','workspace_page','workspace_page']);
  release();
  assert.deepEqual(plain((await opening).cards), cards);
  assert.equal((await mutation).workspace.kind, 'delta');
  assert.equal(h.calls.at(-1).wire, original);
  assert.equal(h.calls.filter(call => call.command.action === 'workspace_page').length, 10);
});

test('a broken page is cancelled with its own token and a fresh read never exposes the partial array', async () => {
  let damaged = true;
  const h = harness(command => {
    if (command.action === 'workspace_open' || command.action === 'workspace_cancel') return ok();
    assert.equal(command.action, 'workspace_page');
    const request = command.workspace;
    if (damaged && request.index === 0) return page(request, [card('partial')], false);
    if (damaged) return page({...request, token: 'obsolete'}, [card('wrong')], true);
    return page(request, [card('fresh')], true);
  });
  await assert.rejects(h.workbench.send('{"action":"open","path":"hmos-development.sqlite"}'), /分页回执/);
  const failed = h.calls.slice(1).map(call => call.command);
  assert.deepEqual(failed.map(command => command.workspace.token), ['scan-1','scan-1','scan-1']);
  assert.equal(failed.at(-1).action, 'workspace_cancel');
  damaged = false;
  assert.deepEqual(plain((await h.workbench.send('{"action":"list"}')).cards), [card('fresh')]);
  assert.equal(h.calls.at(-1).command.workspace.token, 'scan-2');
});

test('single-card reads use the selected ID only, while delta merging keeps Rust ID order and newer rows', async () => {
  const h = harness(command => {
    if (command.action === 'workspace_open') return ok();
    if (command.action === 'workspace_page') return page(command.workspace, [], true);
    assert.deepEqual(command, {action:'workspace_card', id:'🧪'});
    return ok([card('🧪','3','cafe')], { kind: 'delta' });
  });
  await h.workbench.send('{"action":"open","path":"hmos-development.sqlite"}');
  const changed = (await h.workbench.send('{"action":"list","id":"🧪"}')).cards[0];
  const rows = [card('bare'), card('\uE000')];
  const merged = h.catalog.mergeWorkspaceCard(rows, changed);
  assert.deepEqual(plain(merged.map(row => row.id)), ['bare','\uE000','🧪']);
  assert.equal(merged[1], rows[1]);
  assert.equal(h.catalog.mergeWorkspaceCard(merged, card('🧪','2')), merged);
  assert.throws(() => h.catalog.mergeWorkspaceCard(merged, card('🧪','3','ffff')), /同一修订/);
});
