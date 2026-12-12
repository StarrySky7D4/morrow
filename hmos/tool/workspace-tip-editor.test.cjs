'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const test = require('node:test');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const { harness, plain, source } = require('./index-appearance-test-harness.cjs');
const root = path.resolve(__dirname, '../entry/src/main/ets');
function compile(file, text) {
  const result = ts.transpileModule(text, { fileName: file, reportDiagnostics: true,
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } });
  assert.deepEqual((result.diagnostics || []).filter(d => d.category === ts.DiagnosticCategory.Error), []);
  return result.outputText;
}
const tipFile = path.join(root, 'pages/WorkspaceTipEditor.ets');
const panel = fs.readFileSync(tipFile, 'utf8');
const start = panel.indexOf('export struct WorkspaceTipEditor'), end = panel.indexOf('\n  @Builder', start);
assert.ok(start > 0 && end > start);
const component = compile(tipFile, panel.slice(start, end).replace('export struct', 'export class')
  .replace(/@(State|Prop|Watch\('[^']*'\))\s*/g, '') + '\n}');
const orderFile = path.join(root, 'model/CardOrder.ets');
const order = {}, catalog = {}, catalogFile = path.join(root, 'model/WorkspaceCatalog.ets');
vm.runInNewContext(compile(catalogFile, fs.readFileSync(catalogFile,'utf8')), {exports:catalog});
vm.runInNewContext(compile(orderFile, fs.readFileSync(orderFile,'utf8')), {
  exports:order, require: name=>{assert.equal(name,'./WorkspaceCatalog');return catalog;}
});

// Only viewport, geometry, timers and focus are simulated. The draft and its save
// use the same Index methods and preference model as the settings destination.
async function setup() {
  const h = harness();
  await h.boot();
  const p = h.page;
  p.settingsOpen = true; p.settingsPage = '材质 / 此刻的小事'; p.materialDraft.id = 'daily';
  p.settingsRoutes.pushPath({name:'组件与卡片'}); p.settingsRoutes.pushPath({name:p.settingsPage});
  p.loadTipDraft(h.page.tipTexts);
  const tasks = new Map(), loops = new Map(), scroll = [], focus = [], moves = [];
  let serial = 0, y = 0;
  const rect = (top, bottom) => ({ left: 10, right: 510, top, bottom });
  const boxes = new Map([['settings-scroll', rect(100,500)], ['tip-editor',rect(100,2000)]]);
  const entry = {};
  vm.runInNewContext(component, { exports:entry, ...h.actual, ...order,
    componentDragBounds: (_ctx,id) => boxes.get(id), Curve:{Ease:1}, Scroller:class {},
    setTimeout: (fn, ms) => {tasks.set(++serial,{fn,ms});return serial;},
    setInterval: fn => {loops.set(++serial, fn);return serial;},
    clearInterval: id=>loops.delete(id), clearTimeout:id=>tasks.delete(id) });
  const view = new entry.WorkspaceTipEditor();
  Object.assign(view, { active:true, daily:true, epoch:p.tipEpoch, revision:p.tipRevision, rows:p.tipDraft,
    owns: (epoch,rev)=>p.canEditTipDraft(epoch) && p.tipRevision===rev,
    append: epoch=>p.addTip(epoch), focus:(id,epoch)=>{if(p.canEditTipDraft(epoch))p.tipFocused=id;},
    reorder:(...args)=>{moves.push(args);p.reorderTip(...args);},
    getUIContext:()=>({getFocusController:()=>({requestFocus:id=>focus.push(id)})}),
    scroller:{currentOffset:()=>({yOffset:y}),scrollTo:v=>{scroll.push(v);y=v.yOffset;},scrollBy:(_x,d)=>{y+=d;scroll.push(d);},isAtEnd:()=>false}
  });
  view.aboutToAppear();
  const sync=()=>{view.rows=p.tipDraft;view.revision=p.tipRevision;view.draftChanged();};
  const tick=()=>{const [key,task]=tasks.entries().next().value;tasks.delete(key);task.fn();return task.ms;};
  const mount=(id,top)=>{boxes.set('tip-row:'+id,rect(top,top+100));boxes.set('tip-text:'+id,rect(top+42,top+88));view.trackVisible(id,view.epoch,true);};
  const event=(x,y)=>({fingerList:[{globalX:x,globalY:y}]});
  return {h,p,view,boxes,scroll,focus,moves,tasks,loops,tick,sync,mount,event,ids:p.tipDraft.map(r=>r.id)};
}

test('add waits for the new layout, scrolls to Flutter alignment and focuses the new field once',async()=>{
  const {view,p,scroll,focus,tick,sync,mount,tasks,h}=await setup();
  view.add();const id=p.tipDraft.at(-1).id;
  assert.match(id,/^daily:[0-9a-f]{32}$/);tick();assert.deepEqual(focus,[]);assert.deepEqual(scroll,[]);
  sync();mount(id,905);tick();
  assert.equal(scroll[0].yOffset,700);assert.equal(scroll[0].animation.duration,220);assert.deepEqual(focus,[]);
  mount(id,205);assert.equal(tick(),252);assert.deepEqual(focus,['tip-text:'+id]);assert.equal(tasks.size,0);
  view.rowFocus(id,p.tipEpoch,true);p.editTipText(id,'Keep this new task',p.tipEpoch);await p.saveTipSettings([]);
  assert.equal(p.tipTexts.daily.at(-1).text,'Keep this new task');assert.equal(h.counts().puts,1);
});
test('second add replaces pending focus and reduced motion skips animation', async()=>{
  const {view,p,scroll,focus,tick,sync,mount,tasks}=await setup();
  view.motion=false;view.add();const stale=tasks.values().next().value.fn;sync();
  view.add();sync();stale();const id=p.tipDraft.at(-1).id;
  mount(id,905);tick();assert.equal(scroll[0].animation,false);mount(id,205);tick();
  assert.deepEqual(focus,['tip-text:'+id]);assert.equal(tasks.size,0);
});
test('late add cannot take focus after removal, reset, manual focus, background or navigation',async()=>{
  const {view,p,focus,tick,sync,mount,tasks,ids}=await setup();
  for(const action of ['remove','reset','other','hide','route','dispose']){
    p.foreground=true;p.settingsOpen=true;view.epoch=p.tipEpoch;sync();
    view.add();sync();const id=p.tipDraft.at(-1).id;mount(id,905);tick();const delayed=tasks.values().next().value.fn;
    if(action==='remove')p.removeTip(id,p.tipEpoch);
    if(action==='reset')p.resetTipDraft();
    if(action==='other')view.rowFocus(ids[0],p.tipEpoch,true);
    if(action==='hide')p.foreground=false;
    if(action==='route')p.settingsOpen=false;
    if(action==='dispose')view.aboutToDisappear();
    mount(id,205);delayed();assert.deepEqual(focus,[],action);
  }
});
test('held reorder uses measured halves, retains identities and rejects a stale revision at commit',async()=>{
  const {view,p,ids,mount,event,moves,loops}=await setup();
  ids.forEach((id,i)=>mount(id,100+i*100));const epoch=p.tipEpoch;
  view.begin(ids[0],epoch,event(56,130));view.updateDrag(ids[0],epoch,event(56,245),false);
  assert.deepEqual(plain(view.insertion),{target:ids[1],side:'before'});
  view.updateDrag(ids[0],epoch,event(56,255),true);
  assert.deepEqual(plain(p.tipDraft.map(x=>x.id)), [ids[1],ids[0],ids[2]]);
  assert.equal(loops.size,0);assert.equal(view.dragging,'');assert.equal(view.insertion,undefined);
  p.reorderTip(ids[0],ids[2],true,epoch,moves[0][4]);
  assert.deepEqual(plain(p.tipDraft.map(x=>x.id)),[ids[1],ids[0],ids[2]]);
});
test('held edge scroll stops on order drift or disappearance and a stale timer cannot move a new drag',async()=>{
  const {view,p,ids,mount,event,moves,loops,scroll,sync}=await setup();
  const epoch=p.tipEpoch;
  mount(ids[0],200);mount(ids[1],420);
  view.begin(ids[0],epoch,event(58,239));view.updateDrag(ids[0],epoch,event(58,482),false);
  const tick=loops.values().next().value;tick();assert.deepEqual(scroll,[12]);
  p.moveTip(ids[1],1,epoch);sync();assert.equal(loops.size,0);
  view.begin(ids[0],epoch,event(58,205));tick();assert.deepEqual(scroll,[12]);
  for(const [x,y] of [[8,482],[58,508],[58,NaN]]){
    view.begin(ids[0],epoch,event(58,239));view.updateDrag(ids[0],epoch,event(x,y),true);
  }
  view.begin(ids[0],epoch,event(58,239));view.updateDrag(ids[0],epoch,event(58,482),false);
  view.aboutToDisappear();assert.equal(loops.size,0);assert.deepEqual(moves,[]);
});
test('two-line drag preview stays in the viewport when scrolling at either edge',async()=>{
  const {view,p,ids,boxes,event}=await setup();
  boxes.set('tip-editor',{left:10,right:510,top:-550,bottom:1600});
  view.begin(ids[0],p.tipEpoch,event(20,109));
  assert.equal(view.previewY-550,125);
  assert.equal(view.previewX,0);
  view.updateDrag(ids[0],p.tipEpoch,event(509,491),false);
  assert.equal(view.previewY-550,407);
  assert.equal(view.previewX,260);
  view.stopDrag();
});
test('aggregate length blocks writes and remains editable until the user fits the budget',async()=>{
  const {p,h,ids}=await setup();p.tipFocused=ids[0];p.editTipText(ids[0],'🙂'.repeat(8000),p.tipEpoch);
  assert.equal(p.tipTooLong(),true);assert.equal(p.canApplyTipSettings(),false);await p.saveTipSettings([]);
  assert.equal(h.counts().puts,0);assert.equal(p.tipDraft[0].text.length,16000);
  p.editTipText(ids[0],'After editing',p.tipEpoch);assert.equal(p.canApplyTipSettings(),true);await p.saveTipSettings([]);
  assert.equal(h.counts().puts,1);assert.equal(p.tipTexts.daily[0].text,'After editing');
});
test('tip controls and workbench actions use material icons, state-dependent hints and the actual scroll owner',()=>{
  assert.match(panel,/LongPressGesture\(\{ fingers: 1, repeat: false, duration: 380/);
  assert.match(panel,/ReorderLine\('tip-insert:'/);assert.match(panel,/ReorderPreview\(/);
  assert.match(source,/this\.tipSettingsRoute\(page\) \? this\.tipScroller/);
  assert.match(source,/WorkspaceTipEditor\(\{[\s\S]{1,600}scroller: this\.tipScroller/);
  assert.match(source,/bindTips\(this\.t\(this\.sidebarExpanded \?/);
  assert.equal(source.match(/bindTips\(this\.cardFavoriteLabel\(c\)\)/g).length,3);
});
