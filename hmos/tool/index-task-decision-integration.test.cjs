'use strict';
// Actual Index task guards/actions/menu/submit/retry and actual Workbench queue.
// Native Store/provider replies stay controlled; not SDK/UI/device qualification.
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const {harness,plain,settle,deferred,assertSourceUnchanged}=require('./index-business-test-harness.cjs');
const source=fs.readFileSync(path.resolve(__dirname,'../entry/src/main/ets/pages/Index.ets'),'utf8');
const ts=require('C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
function fixture(t,options={}){
 const h=harness({mode:'edit'}),p=h.page;t.after(()=>{assertSourceUnchanged();h.dispose();});
 const card={...plain(p.cards[0]),content_kind:'v2',...options.format,tasks:options.tasks||[{id:'task-a',text:'same',completion:2},{id:'task-b',text:'same',completion:2}]};
 p.cards=[card];p.detailId=options.editor?'':card.id;p.editorOpen=!!options.editor;
 if(!options.clean) h.adopt('todos','independent raw todo');
 const history=new Map(),mutationWires=[];let stored=plain(card);
 function receive(wire,c){
  if(history.has(c.operation)){const prior=history.get(c.operation);assert.equal(wire,prior.wire);return {ok:true,error:'',effect:'committed',receipt_revision:prior.revision,cards:[plain(stored)],drafts:[]};}
  const current=plain(stored);if(current.source!==c.source)return {ok:false,error:'CAS conflict',effect:'not_committed',receipt_revision:'',cards:[]};
  const target=current.tasks.find(task=>task.id===c.task_id);if(!target)return {ok:false,error:'unknown TaskId',effect:'not_committed',receipt_revision:'',cards:[]};
  target.completion=c.flag?1:0;current.revision=String(BigInt(current.revision)+1n);current.source=Buffer.from('controlled-source:'+c.operation+':'+current.revision).toString('hex');
  stored=plain(current);history.set(c.operation,{wire,revision:current.revision});return {ok:true,error:'',effect:'committed',receipt_revision:current.revision,cards:[current],drafts:[]};
 }
 h.setIntercept(async(wire,c,route)=>{
  if(c.action!=='task_toggle')return route();mutationWires.push(wire);return options.reply?options.reply(wire,c,()=>receive(wire,c),h):receive(wire,c);
 });
 const owner=options.editor?p.editorViewOwner:'',snapshot=()=>({card:plain(p.cards[0]),owner,epoch:p.editorInputEpoch});
 return {...h,p,owner,history,mutationWires,snapshot,decision:(s,id,flag)=>p.taskAction(s.card,s.card.tasks.find(task=>task.id===id),flag,s.owner,s.epoch)};
}
function actualCallback(kind,p,c,task,owner,epoch){
 const start=source.indexOf('  '+(kind==='checkbox'?'TaskCompletionControl':'TaskPendingDecision')+'(');
 const end=source.indexOf('\n  '+(kind==='checkbox'?'@Builder':'private pageCards('),start+1),body=source.slice(start,end);
 const re=kind==='checkbox'?/\.onChange\((\(value: boolean\) => this\.taskAction\(c, task, value, owner, this\.renderedTaskEpoch\(owner, epoch\)\))\)/g:/\.onClick\((\(\) => this\.taskAction\(c, task, (?:true|false), owner, this\.renderedTaskEpoch\(owner, epoch\)\))\)/g;
 const arrows=[...body.matchAll(re)].map(x=>x[1]);assert.equal(arrows.length,kind==='checkbox'?1:2,'exact actual UI callbacks');
 const code=ts.transpileModule('exports.callbacks=['+arrows.join(',')+'];',{compilerOptions:{target:ts.ScriptTarget.ES2020,module:ts.ModuleKind.CommonJS}}).outputText;
 const context={exports:{},c,task,owner,epoch};vm.runInNewContext('(function(){'+code+'}).call(page)',{...context,page:p});return context.exports.callbacks;
}
test('pending ordinary toggle and retired generic entrypoint cannot dispatch either context',async t=>{
 for(const editor of [false,true]){const h=fixture(t,{editor}),s=h.snapshot();await h.decision(s,'task-a',undefined);h.p.mutate('task_toggle',s.card.tasks[0]);await settle();assert.equal(h.mutationWires.length,0);assert.equal(h.p.cards[0].tasks[0].completion,2);}
});
test('actual pending button callbacks send true/false per TaskId in detail and editor after actual raw flush',async t=>{
 for(const editor of [false,true])for(const flag of [true,false]){const h=fixture(t,{editor}),s=h.snapshot(),callbacks=actualCallback('pending',h.p,s.card,s.card.tasks[0],s.owner,s.epoch);
  await callbacks[flag?0:1]();assert.equal(h.mutationWires.length,1);const c=JSON.parse(h.mutationWires[0]);assert.equal(c.task_id,'task-a');assert.equal(c.flag,flag);assert.equal(c.source,s.card.source);
  assert.equal(h.p.cards[0].tasks[0].completion,flag?1:0);assert.equal(h.p.cards[0].tasks[1].completion,2);assert.equal(h.p.pending,'');
  if(editor)assert.ok(h.events.findIndex(e=>e.kind==='admit'&&e.action==='draft_save')<h.events.findIndex(e=>e.kind==='admit'&&e.action==='task_toggle'));
  assert.equal(h.draft.current.todos.text,'independent raw todo');assert.equal(h.p.taskText,'independent raw todo');
 }
});
test('migrated V2 cards resolve duplicate task names by ID in detail and editor and reject a stale callback', async t => {
  for (const editor of [false, true]) {
    const h = fixture(t, { editor, clean: true, format: { content_kind: 'legacy', format_version: 2 } });
    const original = h.snapshot();
    await h.decision(original, 'task-a', true);
    await h.decision(original, 'task-b', false);
    assert.equal(h.mutationWires.length, 1);
    await h.decision(h.snapshot(), 'task-b', false);
    assert.deepEqual(h.mutationWires.map(wire => JSON.parse(wire).task_id), ['task-a', 'task-b']);
    assert.deepEqual(plain(h.p.cards[0].tasks).map(task => task.completion), [1, 0]);
    assert.equal(h.p.cards[0].content_kind, 'legacy');
    assert.equal(h.p.cards[0].format_version, 2);
    assert.equal(h.p.pending, '');
  }
});
test('missing migration format, unknown kinds and contradictory versions cannot authorize task changes', async t => {
  for (const format of [{content_kind:'legacy'}, {content_kind:'legacy',format_version:1},
    {content_kind:'legacy',format_version:'2'}, {content_kind:'v2',format_version:1},
    {content_kind:undefined,format_version:2}, {content_kind:'unknown',format_version:2}]) {
    const h = fixture(t, {format});
    await h.decision(h.snapshot(), 'task-a', true);
    assert.equal(h.mutationWires.length, 0);
  }
  const h = fixture(t, {format:{content_kind:'legacy',format_version:2}});
  const snapshot = h.snapshot();
  h.p.cards[0].content_kind = 'v2';
  await h.decision(snapshot, 'task-a', true);
  assert.equal(h.mutationWires.length, 0);
});
test('a migrated task receipt without its original versioned identity is not consumed', async t => {
  for (const replacement of [{format_version:undefined}, {content_kind:'v2'}]) {
    const h = fixture(t, { format: {content_kind:'legacy',format_version:2}, reply: (_wire, _cmd, receive) => {
      const reply = receive();
      Object.assign(reply.cards[0], replacement);
      return reply;
    }});
    await h.decision(h.snapshot(), 'task-a', true);
    assert.equal(h.p.pending, h.mutationWires[0]);
    assert.equal(h.p.cards[0].tasks[0].completion, 2);
  }
});
test('duplicate names are decided independently on actual revised snapshot, preserving order and distinct operations',async t=>{
 const h=fixture(t);await h.decision(h.snapshot(),'task-a',true);await h.decision(h.snapshot(),'task-b',false);assert.deepEqual(plain(h.p.cards[0].tasks).map(task=>[task.id,task.completion]),[['task-a',1],['task-b',0]]);
 const commands=h.mutationWires.map(JSON.parse);assert.notEqual(commands[0].operation,commands[1].operation);assert.notEqual(commands[0].source,commands[1].source);assert.equal(h.p.cards[0].tasks.every(task=>task.text==='same'),true);
});
test('an open editor follows consecutive task receipts while retaining its raw journal and owner',async t=>{
 for(const clean of [true,false]){
  const h=fixture(t,{editor:true,clean}),s=h.snapshot(),scope=h.draft.scope;
  await h.decision(s,'task-a',true);
  await h.decision(h.snapshot(),'task-b',false);
  assert.deepEqual(plain(h.p.cards[0].tasks.map(row=>[row.id,row.completion])),[['task-a',1],['task-b',0]]);
  assert.equal(h.draft.scope.source,h.p.cards[0].source);
  assert.equal(h.draft.scope.source_revision,'9');
  assert.equal(h.draft.scope.draft_id,scope.draft_id);
  assert.equal(h.p.editorViewOwner,s.owner);
  assert.equal(h.p.draftConflict,false);
  assert.equal(h.draft.current.todos.text,clean?'':'independent raw todo');
  const saves=h.calls.map(JSON.parse).filter(cmd=>cmd.action==='draft_save').map(cmd=>cmd.draft);
  assert.equal(saves.length,clean?0:3);
  if(!clean)assert.deepEqual(saves.slice(1).map(draft=>draft.source_task_operation),h.mutationWires.map(wire=>JSON.parse(wire).operation));
 }
});

test('visible editor controls take new input versions while an old card snapshot remains ineligible',async t=>{
 const h=fixture(t,{editor:true,tasks:[{id:'a',text:'ordinary',completion:0}]}),s=h.snapshot();
 const [checkbox]=actualCallback('checkbox',h.p,s.card,s.card.tasks[0],s.owner,s.epoch);
 const menu=h.p.taskMenu(s.card,s.card.tasks[0],s.owner,s.epoch,true);
 h.adopt('todos','new raw input after the task row mounted');
 assert.notEqual(h.p.editorInputEpoch,s.epoch);
 await checkbox(true);
 assert.equal(h.p.cards[0].tasks[0].completion,1);
 assert.equal(h.draft.current.todos.text,'new raw input after the task row mounted');
 menu[0].action();
 await settle();
 assert.equal(h.mutationWires.length,1);
});

test('a lost draft continuation reply retains the exact request and reconciles without another task command',async t=>{
 const h=fixture(t,{editor:true}),s=h.snapshot(),attempts=[];
 h.setRawIntercept(async wire=>{
  if(JSON.parse(wire).draft.source_task_operation){attempts.push(wire);if(attempts.length===1)throw Error('lost draft continuation');}
 });
 await h.decision(s,'task-a',true);
 assert.equal(h.p.cards[0].tasks[0].completion,1);
 assert.equal(h.p.pending,'');
 assert.equal(h.draft.pending,attempts[0]);
 assert.equal(h.p.draftConflict,true);
 await h.p.recoverDraftWrite('retry',h.owner,h.draft.pending);
 assert.deepEqual(attempts,[attempts[0],attempts[0]]);
 assert.equal(h.draft.scope.source,h.p.cards[0].source);
 assert.equal(h.p.draftConflict,false);
 assert.equal(h.mutationWires.length,1);
});

test('a historical task receipt cannot move a draft to another operation’s card revision',async t=>{
 const h=fixture(t,{editor:true,reply:(_wire,_cmd,receive)=>{
  const reply=receive();reply.cards[0].revision='9';reply.cards[0].source='ffff';reply.cards[0].title='Later unrelated edit';return reply;
 }});
 const s=h.snapshot();await h.decision(s,'task-a',true);
 assert.equal(h.p.cards[0].revision,'9');
 assert.equal(h.draft.scope.source,s.card.source);
 assert.equal(h.p.draftConflict,true);
 assert.equal(h.draft.current.todos.text,'independent raw todo');
 assert.equal(h.calls.map(JSON.parse).filter(cmd=>cmd.draft?.source_task_operation).length,0);
});
test('actual ordinary checkbox callbacks preserve 0/1 explicit directions without pending promotion',async t=>{
 for(const editor of [false,true])for(const completion of [0,1]){const h=fixture(t,{editor,tasks:[{id:'a',text:'ordinary',completion}]}),s=h.snapshot();
  const callbacks=actualCallback('checkbox',h.p,s.card,s.card.tasks[0],s.owner,s.epoch);await callbacks[0](completion===0);assert.equal(JSON.parse(h.mutationWires[0]).flag,completion===0);assert.equal(h.p.cards[0].tasks[0].completion,1-completion);
 }
});
test('saved task menu keys work on the foreground row without sending a command on open', async t => {
 const key=(keyCode, modifiers=[],type=1)=>({keyCode,type,getModifierKeyState:keys=>keys.every(k=>modifiers.includes(k))});
 for(const editor of [false,true]) {
  const h=fixture(t,{editor, clean:true}),p=h.p,s=h.snapshot(),[task,other]=s.card.tasks;
  const open=(event,row=task)=>p.showTaskMenu(event,s.card,row,s.owner,s.epoch);
  for(const e of [key(2099),key(2099,['Shift','Ctrl']),key(2099,['Alt','Shift']),key(2067,[],2)]) assert.equal(open(e),false);
  assert.equal(p.openSavedTaskMenu(s.card,task,s.owner,s.epoch),true);
  assert.equal(p.keyboardMenuAnchor,p.taskMenuAnchor(s.card,task,s.owner));
  assert.equal(open(key(2067),other),false);
  p.keyboardMenuDismissed(p.keyboardMenuAnchor);
  for(const e of [key(2067),key(2099,['Shift'])]){
   assert.equal(open(e),true);
   const id=p.taskMenuAnchor(s.card,task,s.owner);
   assert.equal(p.keyboardMenuAnchor,id);
   assert.equal(open(e,other),false);
   assert.equal(h.mutationWires.length,0);
   for(const changed of [{...s.card,id:'other'}, {...s.card,revision:'9876'}]) {
    p.keyboardMenuDismissed(p.taskMenuAnchor(changed,task,s.owner));
    assert.equal(p.keyboardMenuAnchor,id);
   }
   p.keyboardMenuDismissed(id);
  }
  for(const field of ['attachmentPreviewOpen','colorCompass','taskConfirmation','savedTaskDrag','studioClosing','selectFieldMenu']) {
    const old=p[field]; p[field]=true; assert.equal(open(key(2067)),false,field);p[field]=old;
  }
  assert.equal(open(key(2067)),true);
  const menu=p.taskMenu(s.card,task,s.owner,s.epoch,true);
  assert.equal(menu.find(it=>it.value==='上移').enabled,false);
  assert.equal(menu.find(it=>it.value==='下移').enabled,true);
  p.attachmentPreviewOpen=true;
  menu[0].action();await settle();
  assert.equal(h.mutationWires.length,0);
  p.attachmentPreviewOpen=false;
  menu[0].action();await settle();
  assert.equal(p.keyboardMenuAnchor,'');
  assert.equal(h.mutationWires.length,1);
 }
});
test('read-only saved tasks keep copy available and a legacy or deleted row offers no edit menu',t=>{
 for(const editor of [false,true]){
  const h=fixture(t,{editor,clean:true}),p=h.p,s=h.snapshot(),task=s.card.tasks[0];
  p.builtinWritable=false;
  assert.deepEqual(plain(p.taskMenu(s.card,task,s.owner,s.epoch)).filter(it=>it.enabled).map(it=>it.value),['复制']);
  for(const patch of [{content_kind:'legacy',format_version:1},{deleted:true}]){
   const card={...s.card,...patch};
   assert.equal(p.taskMenu(card,task,s.owner,s.epoch).length,0);
   assert.equal(p.showTaskMenu({keyCode:2067,type:1},card,task,s.owner,s.epoch),false);
  }
 }
});
test('pending menus provide both real directions and the same editing actions in both views',async t=>{
 for(const editor of [false,true])for(const flag of [true,false]){const h=fixture(t,{editor}),s=h.snapshot(),menu=h.p.taskMenu(s.card,s.card.tasks[0],s.owner,s.epoch);
  assert.deepEqual(plain(menu).map(x=>x.value),['确认已完成','确认未完成','重命名','复制','上移','下移','删除']);
  assert.deepEqual(plain(menu).map(x=>x.glyph),[0xe15a,0xef53,0xf00d,0xef7f,0xe0a0,0xe097,0xe1bb]);
  assert.equal(menu.every(x=>typeof x.action==='function'),true);menu[flag?0:1].action();await settle();assert.equal(JSON.parse(h.mutationWires[0]).flag,flag);
 }
});
test('ordinary menu offers only opposite completion while pending menu has two choices',t=>{
  for(const completion of [0,1]){const h=fixture(t,{tasks:[{id:'a',text:'ordinary',completion}]}),s=h.snapshot(),menu=h.p.taskMenu(s.card,s.card.tasks[0],s.owner,s.epoch);
   assert.deepEqual(plain(menu).filter(item=>item.value.startsWith('确认')).map(item=>item.value),[completion===0?'确认已完成':'确认未完成']);}
});
test('stale rendered source/task/epoch/editor owner/menu cannot mint a new decision',async t=>{
 for(const editor of [false,true])for(const change of ['source','revision','removed','completion','text','epoch','page','foreground','selected','route']){
  const h=fixture(t,{editor}),s=h.snapshot(),menu=h.p.taskMenu(s.card,s.card.tasks[0],s.owner,s.epoch);const c=h.p.cards[0];
  if(change==='source')c.source='aabb';if(change==='revision')c.revision='8';if(change==='removed')c.tasks.shift();if(change==='completion')c.tasks[0].completion=0;if(change==='text')c.tasks[0].text='changed';
  if(change==='epoch')h.p.editorInputEpoch++;if(change==='page')h.p.pageAlive=false;if(change==='foreground')h.p.foreground=false;if(change==='selected')h.p.selected='other';
  if(change==='route'){if(editor)h.p.editorViewOwner='replacement';else h.p.detailId='';}
  menu[0].action();await h.decision(s,'task-a',false);await settle();assert.equal(h.mutationWires.length,0,editor+':'+change);
 }
});
test('all write blockers, unknown task state, incomplete/legacy DTO and invalid explicit value forbid decisions',async t=>{
 for(const editor of [false,true])for(const blocker of ['busy','pending','dirty','taskEditId','attachmentWorking','pasteWorking','fieldValidationWorking','draftWorking','draftRetiring','draftRetirementUnknown','draftConflict','draftCaptureIncomplete','rawFork','rawForkWorking','editorBoundary','businessWorking','notReady','deleted','unknownTask','duplicateIds','legacy','invalidFlag']){
  const h=fixture(t,{editor}),s=h.snapshot();let flag=true;
  if(blocker==='notReady')h.p.ready=false;else if(blocker==='deleted')h.p.cards[0].deleted=true;else if(blocker==='unknownTask'){h.p.cards[0].tasks[0].completion=3;s.card.tasks[0].completion=3;}
  else if(blocker==='duplicateIds'){h.p.cards[0].tasks[1].id='task-a';s.card.tasks[1].id='task-a';}else if(blocker==='legacy'){h.p.cards[0].content_kind='legacy';s.card.content_kind='legacy';}
  else if(blocker==='invalidFlag')flag='true';else h.p[blocker]=['pending','taskEditId','editorBoundary'].includes(blocker)?'original-pending':blocker==='rawFork'?{}:true;
  await h.decision(s,'task-a',flag);assert.equal(h.mutationWires.length,0,editor+':'+blocker);
 }
});
test('an incomplete editor capture keeps the accepted task replay bound to its original writer',async t=>{
 const started=deferred(),gate=deferred();
 const h=fixture(t,{editor:true,reply:async(_wire,_c,receive)=>{
  const result=receive();started.resolve();await gate.promise;return result;
 }});
 const initial=h.snapshot();
 const run=h.decision(initial,'task-a',true);await started.promise;
 const original=h.p.pending;
 h.p.draftCaptureIncomplete=true;gate.resolve();await run;
 assert.equal(h.p.pending,original);assert.equal(h.p.cards[0].tasks[0].completion,2);
 assert.equal(h.draft.scope.source_revision,initial.card.revision);assert.equal(h.p.draftConflict,false);
 h.p.draftCaptureIncomplete=false;
 const replacement=fixture(t,{editor:true});
 h.p.editorDraft=replacement.draft;await h.p.retry();
 assert.equal(h.mutationWires.length,1);assert.equal(h.p.pending,original);
 h.p.editorDraft=h.draft;await h.p.retry();
 assert.deepEqual(h.mutationWires,[original,original]);assert.equal(h.p.pending,'');
 assert.equal(h.p.cards[0].tasks[0].completion,1);
 assert.equal(h.draft.scope.source_revision,String(BigInt(initial.card.revision)+1n));
 assert.equal(h.draft.current.todos.text,'independent raw todo');
});
test('registration of raw input must remain owned through actual flush before task dispatch',async t=>{
 const h=fixture(t,{editor:true}),s=h.snapshot(),gate=deferred();h.setRawIntercept(async()=>{await gate.promise;});const run=h.decision(s,'task-a',true);await settle();h.p.editorInputEpoch++;gate.resolve();await run;
 assert.equal(h.mutationWires.length,0);assert.equal(h.p.pending,'');assert.equal(h.draft.current.todos.text,'independent raw todo');
});

test('actual raw flush cannot outlive retirement, source, page lease or complete original input',async t=>{
 for(const change of ['retiring','retirementUnknown','restoring','retired','source','owner','disposed','rawText','foreground']){
  const h=fixture(t,{editor:true}),s=h.snapshot(),gate=deferred(),started=deferred();
  h.setRawIntercept(async()=>{started.resolve();await gate.promise;});const run=h.decision(s,'task-a',true);await started.promise;
  if(change==='retiring')h.p.draftRetiring=true;if(change==='retirementUnknown')h.p.draftRetirementUnknown=true;if(change==='restoring')h.p.draftRestoreInput=true;
  if(change==='retired')h.p.draftRetiredIdentity=h.draft.scope.draft_id;if(change==='source')h.p.cards[0].source='aabb';if(change==='owner')h.p.editorViewOwner='replaced-view';
  if(change==='disposed')h.draft.dispose();if(change==='rawText')h.adopt('todos','S2 complete raw while flush');if(change==='foreground')h.p.foreground=false;
  gate.resolve();await run;assert.equal(h.mutationWires.length,0,change);assert.equal(h.p.pending,'',change);
  if(change!=='disposed')assert.equal(h.draft.current.todos.text,change==='rawText'?'S2 complete raw while flush':'independent raw todo',change);
 }
});

test('task reply loses its current view ownership on actual field or lifecycle change and explicit retry retains exact wire',async t=>{
 for(const editor of [false,true])for(const change of ['epoch','selected','detail','editorOpen','viewOwner','attachmentOwner','draft','page','foreground','rawInput']){
  if(!editor&&['viewOwner','rawInput'].includes(change))continue;
  const started=deferred(),gate=deferred();let first=true;
  const h=fixture(t,{editor,reply:async(wire,c,receive)=>{const reply=receive();if(first){first=false;started.resolve();await gate.promise;}return reply;}}),s=h.snapshot();
  const originalDraft=h.p.editorDraft;const run=h.decision(s,'task-a',true);await started.promise;
  if(change==='epoch')h.p.editorInputEpoch++;if(change==='selected')h.p.selected='different-card';if(change==='detail')h.p.detailId='different-card';
  if(change==='editorOpen')h.p.editorOpen=!editor;if(change==='viewOwner')h.p.editorViewOwner='replacement-view';if(change==='attachmentOwner')h.p.attachmentEditorIdentity='replacement-identity';
  if(change==='draft')h.p.editorDraft=undefined;if(change==='page')h.p.pageAlive=false;if(change==='foreground')h.p.foreground=false;if(change==='rawInput')h.adopt('description','S2 later full body input');
  const original=h.p.pending;gate.resolve();await run;
  assert.equal(h.p.pending,original,editor+':'+change);assert.equal(h.p.cards[0].tasks[0].completion,2,editor+':'+change);assert.equal(h.p.submittedTaskCard.source,s.card.source);
  // Explicit reconciliation is a new foreground response boundary, while the
  // prior card/CAS/operation/TaskId/flag/wire remain untouched.
  h.p.pageAlive=true;h.p.foreground=true;h.p.selected=s.card.id;h.p.detailId=editor?'':s.card.id;h.p.editorOpen=editor;h.p.editorDraft=originalDraft;
  h.p.editorViewOwner='reacquired-view';h.p.attachmentEditorIdentity='reacquired-view';h.p.editorInputEpoch++;
  await h.p.retry();assert.equal(h.mutationWires.length,2);assert.equal(h.mutationWires[1],original);assert.equal(h.p.pending,'');assert.equal(h.p.cards[0].tasks[0].completion,1);
  if(change==='rawInput'){assert.equal(h.draft.current.description.text,'S2 later full body input');assert.equal(h.p.description,'S2 later full body input');}
 }
});

test('Unknown cannot retry against a replacement card, while a neutral foreground explicit reconciliation uses the original target',async t=>{
 let first=true;const h=fixture(t,{reply:(wire,c,receive)=>{if(first){first=false;receive();throw Error('lost task receipt');}return receive();}});
 await h.decision(h.snapshot(),'task-a',false);const original=h.p.pending;h.p.selected='different-card';h.p.detailId='different-card';await h.p.retry();assert.equal(h.mutationWires.length,1);assert.equal(h.p.pending,original);
 h.p.selected='';h.p.detailId='';await h.p.retry();assert.equal(h.mutationWires.length,2);assert.equal(h.mutationWires[1],original);assert.equal(h.p.pending,'');assert.equal(h.p.cards[0].tasks[0].completion,0);
});

test('actual menu rename/reorder/remove retain their original TaskIds and confirmation ownership',async t=>{
 {const h=fixture(t,{editor:true}),s=h.snapshot();h.p.taskMenu(s.card,s.card.tasks[0],s.owner,s.epoch)[2].action();assert.equal(h.p.taskEditId,'task-a');assert.equal(h.p.taskRenameValue.text,'same');assert.equal(h.mutationWires.length,0);}
 {const h=fixture(t,{editor:true}),s=h.snapshot();h.p.taskMenu(s.card,s.card.tasks[0],s.owner,s.epoch).find(item=>item.value==='下移').action();await settle();const command=h.calls.map(JSON.parse).find(c=>c.action==='task_reorder');assert.deepEqual(command.order,['task-b','task-a']);assert.equal(command.source,s.card.source);}
 for(const change of ['none','epoch','source','owner','foreground']){
  const h=fixture(t,{editor:true}),s=h.snapshot();
  h.p.taskMenu(s.card,s.card.tasks[0],s.owner,s.epoch).find(item=>item.value==='删除').action();
  const request=h.p.taskConfirmation;assert.ok(request);
  if(change==='epoch')h.p.editorInputEpoch++;if(change==='source')h.p.cards[0].source='aabb';if(change==='owner')h.p.editorViewOwner='different-owner';if(change==='foreground')h.p.foreground=false;
  h.p.finishTaskConfirmation(request,true);await settle();const commands=h.calls.map(JSON.parse).filter(c=>c.action==='task_remove');assert.equal(commands.length,change==='none'?1:0,change);
  if(commands.length){assert.equal(commands[0].task_id,'task-a');assert.equal(commands[0].source,s.card.source);}
 }
});

function detailFixture(t, transformReply, options) {
 const h=fixture(t,options);const {p}=h;
 p.detailTaskIncarnation=0;p.bindDetailTasks(p.detailId);
 let stored=plain(p.cards[0]);const wires=[],history=new Map();
 h.setIntercept(async(wire,cmd,route)=>{
  if(!cmd.action.startsWith('task_')&&cmd.action!=='stage'&&cmd.action!=='category')return route();
  wires.push(wire);
  const prior=history.get(cmd.operation);
  if(prior){assert.equal(prior.wire,wire);return plain(prior.reply);}
  assert.equal(cmd.id,stored.id);assert.equal(cmd.source,stored.source);
  const next=plain(stored);
  if(cmd.action==='task_add')next.tasks.push({id:cmd.task_id,text:cmd.text,completion:0});
  else if(cmd.action==='task_rename')next.tasks.find(task=>task.id===cmd.task_id).text=cmd.text;
  else if(cmd.action==='task_remove')next.tasks=next.tasks.filter(task=>task.id!==cmd.task_id);
  else if(cmd.action==='task_reorder')next.tasks=cmd.order.map(id=>next.tasks.find(task=>task.id===id));
  else if(cmd.action==='task_complete_all'){next.tasks.forEach(task=>task.completion=1);next.stage=cmd.stage;}
  else if(cmd.action==='stage')next.stage=cmd.stage;
  else if(cmd.action==='category'){next.category=cmd.category;next.stage=cmd.stage;}
  else assert.fail(cmd.action);
  next.revision=String(BigInt(stored.revision)+1n);next.source=Buffer.from('accepted:'+cmd.operation+':'+next.revision).toString('hex');
  stored=plain(next);
  const reply={ok:true,error:'',effect:'committed',receipt_revision:next.revision,cards:[next]};
  history.set(cmd.operation,{wire,reply:plain(reply)});
  return transformReply ? transformReply(plain(reply),cmd) : reply;
 });
 return {...h,wires};
}

test('adding from the detail view waits for committed IME text and leaves later input intact',async t=>{
 const inbound=deferred(), release=deferred();
 const h=detailFixture(t,async reply=>{inbound.resolve();await release.promise;return reply;});
 const {p}=h,s=h.snapshot(),input=p.detailTaskAdd;
 p.detailTaskTextChanged(s.card.id,input,'第一项',{value:'候选',offset:1});
 await p.submitDetailTaskText(s.card,input,s.epoch);
 assert.deepEqual(h.wires,[]);
 p.detailTaskTextChanged(s.card.id,input,' 第一项 ');
 const writing=p.submitDetailTaskText(s.card,input,s.epoch);await inbound.promise;
 assert.equal(JSON.parse(h.wires[0]).text,'第一项');
 p.detailTaskTextChanged(s.card.id,input,'稍后还要添加');
 release.resolve();await writing;
 assert.equal(p.cards[0].tasks[2].text,'第一项');assert.equal(p.cards[0].tasks[2].completion,0);
 assert.equal(p.detailTaskAdd.text,'稍后还要添加');assert.equal(p.pending,'');
 assert.equal(h.draft.current.todos.text,'independent raw todo');
});

test('detail rename checks the original TaskId and retries the exact request after a bad receipt',async t=>{
 const h=detailFixture(t,reply=>{reply.cards[0].tasks[1].text='错误修改另一个同名任务';return reply;});
 const {p}=h,s=h.snapshot();
 p.taskMenu(s.card,s.card.tasks[0],'',s.epoch).find(item=>item.value==='重命名').action();
 const input=p.detailTaskRename;assert.equal(input.taskId,'task-a');
  await p.submitDetailTaskText(s.card,input,s.epoch);
  assert.equal(h.wires.length,0);
 p.detailTaskTextChanged(s.card.id,input,'第一个同名待办');
 await p.submitDetailTaskText(s.card,input,s.epoch);
 assert.equal(p.pending,h.wires[0]);assert.equal(JSON.parse(p.pending).task_id,'task-a');
 assert.equal(p.detailTaskRename.text,'第一个同名待办');assert.equal(p.cards[0].tasks[0].text,'same');
 await p.retry();assert.equal(h.wires[1],h.wires[0]);
 assert.equal(p.pending,'');assert.equal(p.detailTaskRename,undefined);
 assert.deepEqual(plain(p.cards[0].tasks.map(task=>[task.id,task.text])),[['task-a','第一个同名待办'],['task-b','same']]);
});

test('details reorder, confirm removal and apply a chosen stage with all tasks completed',async t=>{
 const h=detailFixture(t),{p}=h;
 let s=h.snapshot();
 p.taskMenu(s.card,s.card.tasks[1],'',s.epoch).find(item=>item.value==='上移').action();await settle();
 assert.deepEqual(plain(p.cards[0].tasks.map(task=>task.id)),['task-b','task-a']);
 s=h.snapshot();p.chooseDetailTaskStage(s.card,s.epoch,'已整理');p.openTaskConfirmation(s.card,'',s.epoch);
 assert.equal(p.taskConfirmationMessage(p.taskConfirmation),'将所有待办标为完成，并将阶段设为“已整理”？');
 p.finishTaskConfirmation(p.taskConfirmation,true);await settle();
 assert.equal(p.cards[0].stage,'已整理');assert.ok(p.cards[0].tasks.every(task=>task.completion===1));
 s=h.snapshot();p.openTaskConfirmation(s.card,'',s.epoch,s.card.tasks[0]);
 p.editorInputEpoch++;p.finishTaskConfirmation(p.taskConfirmation,true);await settle();assert.equal(h.wires.length,2);
 s=h.snapshot();p.openTaskConfirmation(s.card,'',s.epoch,s.card.tasks[0]);
 p.finishTaskConfirmation(p.taskConfirmation,true);await settle();
 assert.equal(JSON.parse(h.wires[2]).task_id,'task-b');assert.deepEqual(plain(p.cards[0].tasks.map(task=>task.id)),['task-a']);
});

test('detail stage follows accepted category and navigation while preserving same-category edits and add text', async t => {
 const h = detailFixture(t), { p } = h;
 let s = h.snapshot();
 const addText = '稍后要提交的待办';
 p.detailTaskTextChanged(s.card.id, p.detailTaskAdd, addText);
 p.chooseDetailTaskStage(s.card, s.epoch, '已整理');
 p.taskMenu(s.card, s.card.tasks[1], '', s.epoch).find(item => item.value === '上移').action();
 await settle();
 s = h.snapshot();
 assert.equal(s.card.stage, '待整理');
 assert.equal(p.detailTaskStageValue(s.card), '已整理');

 p.cardAction(s.card, 'category', '进行中');
 await settle();
 s = h.snapshot();
 assert.equal(s.card.category, '进行中');
 assert.equal(p.detailTaskStageValue(s.card), '计划中');
 p.cardAction(s.card, 'category', '灵感');
 await settle();
 s = h.snapshot();
 assert.equal(s.card.category, '灵感');
 assert.equal(p.detailTaskStageValue(s.card), '待整理');

 p.chooseDetailTaskStage(s.card, s.epoch, '已整理');
 const previousInput = p.detailTaskAdd;
 p.bindDetailTasks(s.card.id);
 assert.equal(p.detailTaskStageValue(s.card), '待整理');
 assert.notEqual(p.detailTaskAdd.incarnation, previousInput.incarnation);
 assert.equal(p.detailTaskAdd.text, addText);

 p.chooseDetailTaskStage(s.card, s.epoch, '已整理');
 p.setWorkspaceCards([{ ...s.card, stage: '已整理' }]);
 assert.equal(p.detailTaskStageValue(p.cards[0]), '已整理');
 p.setWorkspaceCards([{ ...s.card, stage: '待整理' }]);
 assert.equal(p.detailTaskStageValue(p.cards[0]), '待整理');
});

test('detail complete-all can apply a stage to an empty versioned card after confirmation', async t => {
 const h = detailFixture(t, undefined, { tasks: [] }), { p } = h;
 const { card, epoch } = h.snapshot();
 p.chooseDetailTaskStage(card, epoch, '已整理');
 p.openTaskConfirmation(card, '', epoch);
 const cancelled = p.taskConfirmation;
 assert.equal(p.topStudioDialog(), 'task-confirmation');
 assert.equal(p.taskConfirmationMessage(cancelled), '将所有待办标为完成，并将阶段设为“已整理”？');
 p.finishTaskConfirmation(cancelled, false);
 assert.equal(h.wires.length, 0);
 assert.equal(p.cards[0].stage, '待整理');
 assert.equal(p.topStudioDialog(), 'detail');

 p.openTaskConfirmation(card, '', epoch);
 p.finishTaskConfirmation(cancelled, true);
 assert.equal(h.wires.length, 0);
 p.finishTaskConfirmation(p.taskConfirmation, true);
 await settle();
 assert.equal(h.wires.length, 1);
 const command = JSON.parse(h.wires[0]);
 assert.equal(command.action, 'task_complete_all');
 assert.equal(command.source, card.source);
 assert.equal(p.cards[0].stage, '已整理');
 assert.equal(p.cards[0].tasks.length, 0);
});

test('task confirmation uses literal task text and rechecks the captured card after its exit animation', async t => {
 const original = 'Draft $& {task} 🧪';
 const h = detailFixture(t, undefined, { tasks: [{ id: 'task-a', text: original, completion: 0 }] });
 const { p } = h, { card, epoch } = h.snapshot();
 p.locale = 'en';
 p.textureMotionReduced = false;
 p.openTaskConfirmation(card, '', epoch, card.tasks[0]);
 const request = p.taskConfirmation;
 assert.equal(p.taskConfirmationMessage(request), 'Remove task “' + original + '”?');
 p.finishTaskConfirmation(request, true);
 assert.equal(p.studioClosing, 'task-confirmation');
 p.setWorkspaceCards([{ ...card, source: '001122', revision: String(BigInt(card.revision) + 1n) }]);
 p.finishStudioExit('task-confirmation');
 await settle();
 assert.equal(p.taskConfirmation, undefined);
 assert.equal(h.wires.length, 0);
 assert.equal(p.cards[0].tasks[0].id, 'task-a');
});

test('saved task focus links use the current TaskId order and skip unavailable inputs', t => {
 const h = detailFixture(t, undefined, { tasks: [
  { id: 'task-a', text: 'same', completion: 2 },
  { id: 'task-b', text: 'same', completion: 0 }
 ] }), { p } = h;
 const { card, epoch } = h.snapshot();
 const [first, second] = card.tasks;
 assert.equal(p.nextSavedTaskControl(card, first, '', epoch), 'detail-task:task-b');
 assert.equal(p.previousSavedTaskControl(card, second, '', epoch), 'detail-task-incomplete:task-a');
 assert.deepEqual(plain(p.savedTaskTabOrder(card, second, '', epoch, 'remove')), {
  backward: 'detail-task-up:task-b', forward: 'detail-task-menu:task-b'
 });
 assert.deepEqual(plain(p.savedTaskTabOrder(card, first, '', epoch, 'menu')), {
  backward: 'detail-task-remove:task-a', forward: 'detail-task-complete:task-a'
 });
 assert.deepEqual(plain(p.savedTaskTabOrder(card, second, '', epoch, 'down')), {});
 assert.equal(p.nextSavedTaskControl(card, second, '', epoch), 'detail-task-add-input');
 assert.equal(p.detailStagePreviousControl(card, epoch), 'detail-task-add-input');
 p.detailTaskTextChanged(card.id, p.detailTaskAdd, 'Third task');
 assert.equal(p.detailStagePreviousControl(card, epoch), 'detail-task-add');

 p.pending = 'original request';
 assert.equal(p.nextSavedTaskControl(card, first, '', epoch), 'detail-task-menu:task-b');
 assert.equal(p.previousSavedTaskControl(card, second, '', epoch), 'detail-task-menu:task-a');
 assert.equal(p.nextSavedTaskControl(card, second, '', epoch), 'detail-task-retry');
 p.pending = '';

 const full = { ...card, tasks: Array.from({ length: 128 }, (_, index) => ({ id: `row-${index}`, text: 'same', completion: 1 })) };
 p.setWorkspaceCards([full]);
 assert.equal(p.nextSavedTaskControl(full, full.tasks[127], '', epoch), 'detail-stage');
 assert.equal(p.detailStagePreviousControl(full, epoch), 'detail-task-menu:row-127');

 const editor = fixture(t, { editor: true });
 const saved = editor.snapshot();
 assert.equal(editor.p.nextSavedTaskControl(saved.card, saved.card.tasks[0], saved.owner, saved.epoch), 'editor-task-rename:task-b');
 assert.equal(editor.p.nextSavedTaskControl(saved.card, saved.card.tasks[1], saved.owner, saved.epoch), 'draft-todos');
 assert.equal(editor.p.previousSavedTaskControl(saved.card, saved.card.tasks[1], saved.owner, saved.epoch), 'editor-task-incomplete:task-a');
});

function taskDragEvent(x,y) {
 return {getWindowX:()=>x,getWindowY:()=>y,setResult(result){this.result=result;}};
}

test('saved tasks accept only the current drag, view and visible target row',async t=>{
 const h=detailFixture(t),{p}=h,s=h.snapshot(),[first,second]=s.card.tasks;
 const viewport={left:10,top:0,right:300,bottom:300};
 const target={left:30,top:85,right:260,bottom:185};
 p.dragBounds=id=>id==='detail-scroll'?viewport:id===p.savedTaskRowId(second,'')?target:undefined;
 assert.ok(!p.startSavedTaskDrag(s.card,first,'replaced-editor').extraInfo);
 const getPayload=()=>JSON.stringify({extraInfo:p.startSavedTaskDrag(s.card,first,'').extraInfo});
 const release=()=>taskDragEvent(100,160);
 const payload=getPayload();
 p.rememberSavedTaskRow(p.savedTaskRowId(second,''),true);
 const wrongOwner=release();p.dropSavedTasks('replaced-editor',wrongOwner,payload);
 assert.equal(wrongOwner.result,'failed');
 const wrongNonce=release();p.dropSavedTasks('',wrongNonce,JSON.stringify({extraInfo:'earlier drag'}));
 assert.equal(wrongNonce.result,'failed');
 const outside=taskDragEvent(285,160);p.dropSavedTasks('',outside,payload);
 assert.equal(outside.result,'failed');
 assert.equal(p.savedTaskDrag,undefined);
 const invisible=getPayload();p.rememberSavedTaskRow(p.savedTaskRowId(second,''),false);
 const covered=release();p.dropSavedTasks('',covered,invisible);
 assert.equal(covered.result,'failed');
 const oldRevision=getPayload();p.editorInputEpoch++;
 const stale=release();p.dropSavedTasks('',stale,oldRevision);
 assert.equal(stale.result,'failed');
 p.finishSavedTaskDrag();
 assert.deepEqual(h.wires,[]);
});

test('a saved task drag scrolls its viewport and recomputes the insertion from the current bounds',async t=>{
 const h=detailFixture(t),{p}=h,s=h.snapshot(),[first,second]=s.card.tasks;
 const viewport={left:10,top:0,right:300,bottom:300};
 const target={left:30,top:261,right:260,bottom:295};
 p.dragBounds=id=>id==='detail-scroll'?viewport:id===p.savedTaskRowId(second,'')?target:undefined;
 p.rememberSavedTaskRow(p.savedTaskRowId(second,''),true);
 let delta=0;
 p.detailScroller={isAtEnd:()=>false,scrollBy(x,y){
  assert.equal(x,0);delta+=y;target.top-=y;target.bottom-=y;
  p.savedTasksScrolled('');
 }};
 p.editorInputEpoch++;
 const payload=JSON.stringify({extraInfo:p.startSavedTaskDrag(s.card,first,'').extraInfo});
 assert.equal(p.savedTaskDrag.epoch,p.editorInputEpoch,'keeps the epoch at gesture start, after the row was rendered');
 const hover=taskDragEvent(100,254);p.hoverSavedTasks('',hover,payload);
 assert.equal(hover.result,'enabled');
 assert.equal(p.savedTaskInsertion,undefined,'a hover gap does not show a guide');
 assert.ok(p.savedTaskDragTimer>0);
 p.scrollHeldTask(p.savedTaskDrag);
 assert.equal(delta,12);
 assert.equal(p.savedTaskInsertion.side,'before');
 p.scrollHeldTask(p.savedTaskDrag);
 assert.equal(delta,24);
 assert.equal(p.savedTaskInsertion.side,'after');
 const drop=taskDragEvent(100,254);p.dropSavedTasks('',drop,payload);await settle();
 assert.equal(drop.result,'moved');
 assert.deepEqual(JSON.parse(h.wires[0]).order,['task-b','task-a']);
 assert.equal(p.savedTaskDrag,undefined);
 assert.equal(p.savedTaskInsertion,undefined);
 assert.equal(p.savedTaskDragTimer,-1);
 assert.ok(!p.startSavedTaskDrag(s.card,first,'').extraInfo);
});
test('Unknown outcome before/after commit blocks replacement direction and retry reuses original wire/CAS/operation/flag',async t=>{
 for(const committed of [false,true]){let fail=true;const h=fixture(t,{reply:(wire,c,receive,base)=>{if(fail){fail=false;if(committed){const r=receive();base.page.cards=plain(r.cards);}throw Error('Lost task response');}return receive();}}),s=h.snapshot();
  await h.decision(s,'task-a',true);const original=h.p.pending;assert.equal(original,h.mutationWires[0]);await h.decision(h.snapshot(),'task-a',false);assert.equal(h.mutationWires.length,1);
  await h.p.retry();assert.equal(h.mutationWires.length,2);assert.equal(h.mutationWires[1],original);assert.equal(h.p.pending,'');assert.equal(h.p.cards[0].tasks[0].completion,1);
 }
});
test('malformed task successes and false no-commit receipts retain original wire and actual pending view',async t=>{
 for(const change of ['effect','receiptMissing','receiptZero','receiptLeadingZero','receiptOverU64','receiptFuture','targetMissing','duplicateCards','missingDTO','unknownCompletion','wrongFlag','wrongOtherTask','wrongTaskOrder','oldSource','sameOldRevision','malformedNoCommit']){
  const h=fixture(t,{reply:(wire,c,receive)=>{const r=receive();if(change==='effect')r.effect='unknown';if(change==='receiptMissing')delete r.receipt_revision;if(change==='receiptZero')r.receipt_revision='0';if(change==='receiptLeadingZero')r.receipt_revision='08';if(change==='receiptOverU64')r.receipt_revision='18446744073709551616';if(change==='receiptFuture')r.receipt_revision='9';if(change==='targetMissing')r.cards=[];if(change==='duplicateCards')r.cards.push(plain(r.cards[0]));if(change==='missingDTO')delete r.cards[0].tasks;if(change==='unknownCompletion')r.cards[0].tasks[0].completion=3;if(change==='wrongFlag')r.cards[0].tasks[0].completion=0;if(change==='wrongOtherTask')r.cards[0].tasks[1].completion=1;if(change==='wrongTaskOrder')r.cards[0].tasks.reverse();if(change==='oldSource')r.cards[0].source=c.source;if(change==='sameOldRevision')r.cards[0].revision='7';if(change==='malformedNoCommit')return {ok:false,error:'claimed no commit',effect:'not_committed',receipt_revision:'8'};return r;}}),s=h.snapshot();
  await h.decision(s,'task-a',true);assert.equal(h.p.pending,h.mutationWires[0],change);assert.equal(h.p.cards[0].tasks[0].completion,2,change);assert.equal(h.p.submittedTaskCard.source,s.card.source,change);
 }
});
test('real known no-commit clears only original operation and leaves pending task/raw text untouched',async t=>{
 const h=fixture(t,{reply:()=>({ok:false,error:'CAS conflict',effect:'not_committed',receipt_revision:''})}),s=h.snapshot();await h.decision(s,'task-a',false);
 assert.equal(h.p.pending,'');assert.equal(h.p.submittedTaskCard,undefined);assert.equal(h.p.cards[0].tasks[0].completion,2);assert.equal(h.draft.current.todos.text,'independent raw todo');assert.match(h.p.message,/未提交/);
});
test('historical receipt accepts Native latest state or removed/deleted task without restoring old decision',async t=>{
 for(const later of ['different','removed','deleted']){const h=fixture(t,{reply:(wire,c,receive)=>{const r=receive();r.cards[0].revision='9';r.cards[0].source=Buffer.from('newer actual controlled view').toString('hex');if(later==='different')r.cards[0].tasks[0].completion=0;if(later==='removed')r.cards[0].tasks.shift();if(later==='deleted')r.cards[0].deleted=true;return r;}});
  await h.decision(h.snapshot(),'task-a',true);assert.equal(h.p.pending,'');assert.equal(h.p.cards[0].revision,'9');if(later==='different')assert.equal(h.p.cards[0].tasks[0].completion,0);if(later==='removed')assert.equal(h.p.cards[0].tasks.some(task=>task.id==='task-a'),false);if(later==='deleted')assert.equal(h.p.cards[0].deleted,true);
 }
});
test('receipt comparisons retain full canonical u64 precision beyond JS safe integers',t=>{
 const h=fixture(t),original=plain(h.p.cards[0]);original.revision='9007199254740993';h.p.submittedTaskCard=original;
 const cmd={action:'task_toggle',id:original.id,source:original.source,task_id:'task-a',flag:true},current=plain(original);current.source='aabb';current.revision='9007199254740994';current.tasks[0].completion=1;
 const r={ok:true,error:'',effect:'committed',receipt_revision:'9007199254740994',cards:[current]};assert.equal(h.p.taskReceipt(cmd,r),true);r.receipt_revision='9007199254740995';assert.equal(h.p.taskReceipt(cmd,r),false);
 original.revision='18446744073709551613';current.revision='18446744073709551615';r.receipt_revision='18446744073709551614';assert.equal(h.p.taskReceipt(cmd,r),true);r.receipt_revision='18446744073709551616';assert.equal(h.p.taskReceipt(cmd,r),false);
});
