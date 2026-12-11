// Executes the actual ArkTS coordinator with controlled replies. These cases
// cover races and pending-work coalescing, not ArkUI/device rendering.
const fs=require('node:fs'),vm=require('node:vm'),path=require('node:path'),assert=require('node:assert/strict');
const {test}=require('node:test');
const {member}=require('./index-appearance-test-harness.cjs');
const ts=require(process.env.HMOS_TYPESCRIPT||'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const source=fs.readFileSync(path.resolve(__dirname,'../entry/src/main/ets/model/QueryCoordinator.ets'),'utf8');
const exportsObject={};
vm.runInNewContext(ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}}).outputText,
  {exports:exportsObject,setTimeout,clearTimeout});
const {QueryConditions,QueryCoordinator,QueryFailure}=exportsObject;
const conditions=(values={})=>Object.assign(new QueryConditions(),values);
const turn=()=>new Promise(resolve=>setTimeout(resolve,5));
function harness(debounce=20){
  const calls=[],states=[];
  let nextOperation=0;
  const q=new QueryCoordinator((c,operation)=>new Promise((resolve,reject)=>calls.push({c,operation,resolve,reject})),
    s=>states.push({phase:s.phase,ids:[...s.ids],refreshing:s.refreshing,error:s.error,terminal:s.terminal,capacity:s.capacity}),
    ()=>'query-'+(++nextOperation),debounce);
  return {q,calls,states,last:()=>states.at(-1)};
}

const indexExports = {};
const searchMethods = ['workspaceSearchChanged', 'clearWorkspaceSearch', 'workspaceConditionsChanged'];
vm.runInNewContext(ts.transpileModule(
  'export class ActualSearch {\n' + searchMethods.map(name => member(name)).join('\n') + '\n}',
  {compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}}).outputText,
  {exports:indexExports,QueryConditions});

function searchPage(queries, text = '') {
  const page = Object.assign(new indexExports.ActualSearch(), {
    queries, searchComposing: false, section: '概览', filter: '全部', sort: '默认顺序', ready: true,
    contentGeneration: 0, libraryScope: '', refreshWorkspaceCovers: () => {}
  });
  Object.defineProperty(page, 'search', {
    get: () => text,
    set: value => { text = value; page.workspaceConditionsChanged(); }
  });
  page.workspaceSearchController = {
    clearPreviewText: () => page.workspaceSearchChanged(text, { value: '', offset: 0 })
  };
  return page;
}
test('obsolete reply is discarded and only latest pending page reaches the owner',async()=>{
  const h=harness();h.q.select(conditions());await turn();assert.equal(h.calls.length,1);
  h.q.select(conditions({section:'小项目'}));h.q.select(conditions({section:'实验室'}));await turn();
  assert.equal(h.calls.length,1);assert.deepEqual(h.last().ids,[]);
  h.calls[0].resolve(['old']);await turn();assert.equal(h.calls.length,2);
  assert.equal(h.calls[1].c.section,'实验室');assert.deepEqual(h.last().ids,[]);
  h.calls[1].resolve(['current']);await turn();assert.deepEqual(h.last().ids,['current']);h.q.dispose();
});
test('typing is debounced while tabs and confirmed content refresh issue immediately',async()=>{
  const h=harness(40);h.q.select(conditions());await turn();h.calls[0].resolve(['a']);await turn();
  h.q.select(conditions({text:'f'}));await turn();h.q.select(conditions({text:'final'}));await turn();
  assert.equal(h.calls.length,1);assert.deepEqual(h.last().ids,[]);
  await new Promise(r=>setTimeout(r,45));assert.equal(h.calls.length,2);assert.equal(h.calls[1].c.text,'final');
  h.calls[1].resolve(['b']);await turn();
  h.q.select(conditions({text:'final',generation:1}));assert.equal(h.last().refreshing,true);assert.deepEqual(h.last().ids,['b']);
  await turn();assert.equal(h.calls.length,3);h.calls[2].resolve(['c']);await turn();
  h.q.select(conditions({text:'final',generation:1,section:'已收藏'}));await turn();
  assert.equal(h.calls.length,4);assert.deepEqual(h.last().ids,[]);h.q.dispose();
});
test('an unknown outcome clears stale membership and retries the same operation',async()=>{
  const h=harness();h.q.select(conditions());await turn();h.calls[0].resolve(['a']);await turn();
  h.q.select(conditions({generation:1}));await turn();h.calls[1].reject(new Error('budget'));
  await turn();assert.equal(h.last().phase,'failed');assert.deepEqual(h.last().ids,[]);
  assert.match(h.last().error,/budget/);h.q.retry();await turn();assert.equal(h.calls.length,3);
  assert.equal(h.calls[2].operation,h.calls[1].operation);
  h.calls[2].resolve([]);await turn();assert.equal(h.last().phase,'ready');assert.deepEqual(h.last().ids,[]);h.q.dispose();
});
test('capacity and a confirmed termination select the correct operation on retry', async t => {
  const h = harness();
  t.after(() => h.q.dispose());
  h.q.select(conditions()); await turn();
  const operation = h.calls[0].operation;
  h.calls[0].reject(new QueryFailure('capacity unknown', 'capacity')); await turn();
  assert.equal(h.last().capacity, true);
  assert.equal(h.last().terminal, false);
  h.q.retry(); await turn();
  assert.equal(h.calls[1].operation, operation);
  h.calls[1].reject(new QueryFailure('capacity confirmed', 'capacity_terminal')); await turn();
  assert.equal(h.last().capacity, true);
  assert.equal(h.last().terminal, true);
  h.q.retry(); await turn();
  assert.notEqual(h.calls[2].operation, operation);
  h.calls[2].resolve(['ready']); await turn();
  assert.equal(h.last().capacity, false);
  assert.deepEqual(h.last().ids, ['ready']);
});
test('confirmed views are read back again only within their library and content generation', async t => {
  const h = harness();
  t.after(() => h.q.dispose());
  h.q.select(conditions()); await turn();
  const operation = h.calls[0].operation;
  h.calls[0].resolve(['initial']); await turn();
  h.q.select(conditions({section:'实验室'})); await turn();
  h.calls[1].resolve([]); await turn();
  h.q.select(conditions()); await turn();
  assert.equal(h.calls[2].operation, operation);
  assert.deepEqual(h.last().ids, []);
  h.calls[2].resolve(['confirmed again']); await turn();
  h.q.select(conditions({generation:1})); await turn();
  assert.notEqual(h.calls[3].operation, operation);
  h.calls[3].resolve(['updated']); await turn();
  h.q.select(conditions({generation:1,scope:'another-library'})); await turn();
  assert.notEqual(h.calls[4].operation, h.calls[3].operation);
  assert.deepEqual(h.last().ids, []);
});
test('obsolete failure, invalidation and disposal cannot publish or replay pending work',async()=>{
  const h=harness();h.q.select(conditions());await turn();h.q.select(conditions({section:'小项目'}));await turn();
  h.calls[0].reject(new Error('obsolete'));await turn();assert.equal(h.calls.length,2);assert.notEqual(h.last().phase,'failed');
  h.q.invalidate();const count=h.states.length;h.calls[1].resolve(['old']);await turn();assert.equal(h.states.length,count);
  h.q.select(conditions());await turn();h.q.select(conditions({section:'实验室'}));await turn();
  h.q.dispose();const stopped=h.states.length;h.calls[2].resolve(['closed']);await turn();
  assert.equal(h.calls.length,3);assert.equal(h.states.length,stopped);
});
test('selection owns conditions and an unchanged view does not duplicate requests',async()=>{
  const h=harness(),c=conditions();h.q.select(c);c.section='external-change';await turn();
  assert.equal(h.calls[0].c.section,'概览');h.q.select(conditions());await turn();assert.equal(h.calls.length,1);
  h.calls[0].resolve(['a']);await turn();h.q.select(conditions());await turn();assert.equal(h.calls.length,1);h.q.dispose();
});

test('Index defers queries through IME replacement, filter changes and late replies', async t => {
  const h = harness(0);
  t.after(() => h.q.dispose());
  const page = searchPage(h.q, '原来的关键词');
  page.workspaceConditionsChanged();
  await turn();
  assert.equal(h.calls[0].c.text, '原来的关键词');

  page.workspaceSearchChanged('', { value: 'xiang', offset: 0 });
  assert.equal(page.search, '原来的关键词');
  assert.equal(page.searchComposing, true);
  page.section = '收藏';
  page.filter = '音视频';
  page.workspaceConditionsChanged();
  page.workspaceSearchChanged('', { value: 'xiangfa', offset: 0 });
  h.calls[0].resolve(['obsolete']);
  await turn();
  assert.equal(h.calls.length, 1);
  assert.deepEqual(h.last().ids, []);

  page.workspaceSearchChanged('想法', { value: '', offset: 0 });
  await turn();
  assert.equal(h.calls.length, 2);
  assert.equal(h.calls[1].c.text, '想法');
  assert.equal(h.calls[1].c.section, '已收藏');
  assert.equal(h.calls[1].c.filter, '音视频');
  h.calls[1].resolve(['current']);
  await turn();
  assert.deepEqual(h.last().ids, ['current']);
});

test('composition cancels a pending debounce and resumes with an unchanged committed value', async t => {
  const h = harness(20);
  t.after(() => h.q.dispose());
  const page = searchPage(h.q);
  page.workspaceConditionsChanged();
  await turn();
  h.calls[0].resolve(['all']);
  await turn();
  page.workspaceSearchChanged('想法');
  page.workspaceSearchChanged('想法', { value: 'x', offset: 2 });
  await new Promise(resolve => setTimeout(resolve, 25));
  assert.equal(h.calls.length, 1);
  page.workspaceSearchChanged('想法');
  await turn();
  assert.equal(h.calls.length, 2);
  assert.equal(h.calls[1].c.text, '想法');
  assert.equal(page.searchComposing, false);
});

test('clearing the search while composing issues just one unfiltered text read', async t => {
  const h = harness(0);
  t.after(() => h.q.dispose());
  const page = searchPage(h.q, '原词');
  page.workspaceConditionsChanged();
  await turn();
  h.calls[0].resolve(['matching']);
  await turn();
  page.workspaceSearchChanged('', { value: 'weishangping', offset: 0 });
  page.clearWorkspaceSearch();
  await turn();
  assert.equal(h.calls.length, 2);
  assert.equal(h.calls[1].c.text, '');
  assert.equal(page.search, '');
  assert.equal(page.searchComposing, false);
});
