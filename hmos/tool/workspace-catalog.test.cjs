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
    vm.runInNewContext(compiled, { exports, require: load, setTimeout, clearTimeout }, { filename: file });
    return exports;
  }
  const { workbench } = load('Workbench');
  return { workbench, calls, catalog: load('WorkspaceCatalog'), load };
}
const ok = (cards = [], workspace) => ({ ok: true, error: '', cards, workspace, effect: 'not_committed' });
const card = (id, revision = '1', source = 'aabb') => ({ id, revision, source });
const page = (query, rows, done) => ok(rows, { kind: 'page', ...query, done });
const plain = value => JSON.parse(JSON.stringify(value));

// Keep the Index query, coordinator and serialized Workbench queue together.
// Only the native reply and delivery into the UI are controlled here.
const { member } = require('./index-appearance-test-harness.cjs');
const queryPage = ts.transpileModule('export class QueryPage {\n' + [
  member('queries', true), member('workspaceConditionsChanged'), member('setBuiltinWritable')
].join('\n') + '\n}', { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText;
const tick = () => new Promise(resolve => setTimeout(resolve, 5));
async function openSearch(t, handle) {
  const scope = 'library-abc123', states = [], exports = {};
  const h = harness(command => {
    if (command.action === 'workspace_open') return { ...ok(), library_scope: scope };
    if (command.action === 'workspace_page') return page(command.workspace, [], true);
    return handle(command);
  });
  await h.workbench.send('{"action":"open","path":"hmos-development.sqlite"}');
  h.calls.length = 0;
  let operation = 0;
  vm.runInNewContext(queryPage, { exports, ...h.load('Workbench'), ...h.load('QueryCoordinator'),
    util: { generateRandomUUID: () => String(++operation) } });
  const view = Object.assign(new exports.QueryPage(), {
    ready: true, builtinWritable: false, contentGeneration: 1, libraryScope: scope, searchComposing: false,
    section: '实验', filter: '文件', search: '实验记录.pdf', sort: '标题',
    acceptWorkspaceQuery: state => states.push(plain(state))
  });
  t.after(() => view.queries.dispose());
  return { ...h, view, states, last: () => states.at(-1), operations: () => operation };
}

test('read-only Index searches the entire workspace without captures and reports native limits and scope changes', async t => {
  const ids = Array.from({ length: 10000 }, (_, n) => 'card-' + n);
  let result = { ...ok(), ids };
  const h = await openSearch(t, () => result);
  h.view.workspaceConditionsChanged(); await tick();
  const cmd = h.calls[0].command;
  assert.equal(cmd.action, 'query');
  assert.equal(cmd.operation, '');
  assert.ok(!Object.hasOwn(cmd, 'query_scope'));
  assert.deepEqual([cmd.section, cmd.filter, cmd.text, cmd.sort], ['实验室', '文件', '实验记录.pdf', '标题排序']);
  assert.deepEqual(h.last().ids, ids);
  result = { ok: false, error: 'DevelopmentCardLimit', ids: ['partial'] };
  h.view.sort = '收藏优先'; h.view.workspaceConditionsChanged(); await tick();
  assert.equal(h.last().phase, 'failed');
  assert.match(h.last().error, /DevelopmentCardLimit/);
  assert.deepEqual(h.last().ids, []);
  result = { ...ok(), ids: ['retry'] };
  h.view.queries.retry(); await tick();
  assert.deepEqual(h.last().ids, ['retry']);
  h.view.libraryScope = 'library-other1'; h.view.workspaceConditionsChanged(); await tick();
  assert.match(h.last().error, /PluginFileLibraryChanged/);
  assert.deepEqual(h.calls.map(c => c.command.action), ['query', 'query', 'query']);
  assert.equal(h.operations(), 0);
});

test('permission changes retire results and operations while writable queries still require matching receipts', async t => {
  let release;
  const pending = new Promise(resolve => { release = resolve; });
  const h = await openSearch(t, cmd => {
    if (cmd.action === 'query') return pending;
    const operation = cmd.operation === 'query-1' ? cmd.operation : 'wrong';
    return { ...ok(), ids: ['captured'], query: { operation } };
  });
  h.view.setBuiltinWritable(true); await tick();
  assert.equal(h.calls[0].command.query_scope, h.view.libraryScope);
  assert.deepEqual(h.last().ids, ['captured']);
  h.view.setBuiltinWritable(false); await tick();
  assert.deepEqual(h.last().ids, []);
  h.view.setBuiltinWritable(true);
  release({ ...ok(), ids: ['obsolete'] }); await tick();
  assert.deepEqual(h.calls.map(c => c.command.action), ['workspace_query', 'query', 'workspace_query']);
  assert.equal(h.calls[2].command.operation, 'query-2');
  assert.ok(!h.states.some(s => s.ids.includes('obsolete')));
  assert.match(h.last().error, /WorkspaceQueryReplyMismatch/);
});

test('revocation prevents a queued capture from reaching the native owner', async t => {
  let release;
  const pending = new Promise(resolve => { release = resolve; });
  const h = await openSearch(t, cmd => cmd.action === 'busy' ? pending : { ...ok(), ids: ['local'] });
  const busy = h.workbench.sendRaw('{"action":"busy"}');
  h.view.setBuiltinWritable(true); await tick();
  assert.equal(h.operations(), 1);
  h.view.setBuiltinWritable(false); await tick();
  release(ok()); await busy; await tick();
  assert.deepEqual(h.calls.map(c => c.command.action), ['busy', 'query']);
  assert.deepEqual(h.last().ids, ['local']);
  assert.ok(!h.states.some(s => s.phase === 'failed'));
});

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
