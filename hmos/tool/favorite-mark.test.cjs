'use strict';
// Test the actual data source and favorite icon using a controlled ArkUI
// animation clock. Device layout and frame scheduling are outside this test.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const read = name => fs.readFileSync(path.join(__dirname, '../entry/src/main/ets', name + '.ets'), 'utf8');
const index = read('pages/Index');
const source = read('model/CardDataSource').replace(/^import .*;$/gm, '').replace('@Observed', '');
const mark = read('pages/FavoriteMark').replace(/^import .*;$/gm, '')
  .replace(/@(?:Component|Builder|Prop|State|Watch\('[^']+'\))/g, '').replace('export struct', 'export class')
  .replace('Stack() {', 'const root = Stack(); {').replace('}.width(17)', '} root.width(17)');
const method = name => index.match(new RegExp('^  private ' + name + '\\([\\s\\S]*?^  }', 'm'))[0];
const compiled = ts.transpileModule(source + '\n' + mark + '\nexport class View {\n' +
  ['updateWorkspaceCards', 'rememberCardNode'].map(method).join('\n') + '\n}', {
  reportDiagnostics: true, compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
});
assert.deepEqual(compiled.diagnostics.filter(d => d.category === ts.DiagnosticCategory.Error).map(d => d.messageText), []);

const card = (revision, favorite, id = 'a') => ({ id, revision, favorite, source: 'cas-' + revision });
function setup() {
  const exports = {}, frames = [], glyphs = [];
  const clock = { time: 1000 };
  function node(icon) {
    const values = { icon };
    if (icon) glyphs.push(values);
    const chain = new Proxy({}, { get: (_, key) => first => { values[key] = first; return chain; } });
    return chain;
  }
  vm.runInNewContext(compiled.outputText, {
    exports, Date: { now: () => clock.time }, Text: node, Stack: node, TextAlign: {}, HitTestMode: {},
    cardOrderPage: () => '', curves: { cubicBezierCurve(...args) {
      assert.deepEqual(args, [.215, .61, .355, 1]);
      return { interpolate: x => x * (2 - x) }; // distinguish eased and linear paths
    } }
  });
  const data = new exports.CardDataSource();
  const view = Object.assign(new exports.View(), {
    section: '概览', foreground: true, libraryScope: 'db1', visibleCardNodes: new Map(),
    workspaceCards: data, workspaceQueryPending: () => false, visibleCards() { return this.rows; },
    cardOrder: { setView() {} }
  });
  function update(...rows) { view.rows = rows; view.updateWorkspaceCards(); }
  function mount(item, options = {}) {
    const icon = Object.assign(new exports.FavoriteMark(), {
      revision: item.card.revision, favorite: item.card.favorite, swap: item.favoriteSwap, active: true,
      getUIContext: () => ({ createAnimator(config) {
        const frame = { config, play() { this.started = true; }, cancel() { this.onFrame(.2); this.onCancel(); } };
        frames.push(frame); return frame;
      } }),
      ...options
    });
    icon.aboutToAppear();
    return icon;
  }
  function render(icon) { glyphs.length = 0; icon.build(); return glyphs; }
  update(card('1', false), card('1', false, 'b'));
  const item = data.getData(0);
  view.rememberCardNode(item, true);
  return { data, view, item, update, mount, render, frames, clock, commit: () => update(card('2', true), card('1', false, 'b')) };
}

test('only an updated favorite revision mints a single transition for the visible slot', () => {
  const { data, item, commit, mount, update, frames } = setup();
  const old = item.card;
  mount(item);
  update(card('1', true), card('1', false, 'b'));
  assert.equal(item.card, old);
  assert.equal(frames.length, 0);
  commit();
  assert.equal(data.getData(0), item);
  assert.equal(item.card.source, 'cas-2');
  assert.equal(old.favorite, false);
  assert.equal(old.source, 'cas-1');
  assert.equal(item.favoriteSwap.claim('1'), false);
  mount(item);
  mount(item);
  commit();
  mount(item);
  assert.equal(frames.length, 1);
  update(card('3', true), card('2', true, 'b'));
  mount(item);
  mount(data.getData(1));
  assert.equal(frames.length, 1, 'same favorite and offscreen cards stay static');
});

test('inactive, hidden, reordered or expired transitions cannot replay on a later mount', () => {
  for (const patch of [{ foreground: false }, { settingsOpen: true }, { textureMotionReduced: true },
    { libraryScope: 'db2' }, { section: '灵感' }, { settingsTransitionBusy: true }]) {
    const f = setup();
    Object.assign(f.view, patch);
    f.commit();
    f.mount(f.data.getData(0));
    assert.equal(f.frames.length, 0, JSON.stringify(patch));
  }
  for (const interrupt of [
    f => f.view.rememberCardNode(f.item, false),
    f => f.update(card('1', false, 'b'), card('2', true)),
    f => f.update(),
    f => { f.clock.time += 220; },
    f => { f.clock.time -= 1; },
    f => f.mount(f.item, { active: false })
  ]) {
    const f = setup();
    f.commit();
    interrupt(f);
    f.view.rememberCardNode(f.item, true);
    f.mount(f.item);
    assert.equal(f.frames.length, 0, String(interrupt));
  }
});

test('220 ms bookmark swap uses the Flutter glyphs, eased incoming scale, linear exit and a single final mark', () => {
  const { commit, item, frames, mount, render, update } = setup();
  commit();
  const icon = mount(item);
  const [animator] = frames;
  assert.equal(animator.started, true);
  assert.equal(animator.config.duration, 220);
  assert.deepEqual(render(icon).map(g => g.icon.codePointAt(0)), [0xf5cf, 0xf5d1]);
  animator.onFrame(.5);
  const [old, current] = render(icon);
  assert.equal(old.opacity, .5);
  assert.equal(current.opacity, .75);
  assert.equal(current.scale.x, .9 + current.opacity * .1);
  assert.equal(old.scale.y, .9 + old.opacity * .1);
  animator.onFinish();
  assert.deepEqual(render(icon).map(g => [g.icon.codePointAt(0), g.opacity]), [[0xf5d1, 1]]);
  update(card('3', false), card('1', false, 'b'));
  const off = mount(item);
  assert.deepEqual(render(off).map(g => g.icon.codePointAt(0)), [0xf5d1, 0xf5cf]);
  off.active = false;
  off.activityChanged();
  frames[1].onFrame(0);
  assert.deepEqual(render(off).map(g => [g.icon.codePointAt(0), g.opacity]), [[0xf5cf, 1]]);
});

test('disposal and animator failure cannot leave an outgoing icon alive on the replacement slot', () => {
  const f = setup();
  f.commit();
  const icon = f.mount(f.item);
  icon.aboutToDisappear();
  f.frames[0].onFrame(.8);
  assert.equal(icon.animator, undefined);
  assert.equal(f.mount(f.item).progress, 1);
  f.update(card('3', false), card('1', false, 'b'));
  assert.equal(f.mount(f.item, { getUIContext() { throw new Error('detached'); } }).progress, 1);
});

test('the revision-keyed button retains current card events and the decorative marks own no taps or semantics', () => {
  const slot = index.slice(index.indexOf('struct WorkspaceCardSlot'), index.indexOf('struct WorkspaceQueryProgress'));
  assert.match(slot, /ForEach\(\[this\.value\.card\][\s\S]*?this\.content\(card, this\.value\)[\s\S]*?=> card\.revision/);
  const button = index.slice(index.indexOf('FavoriteMark({'), index.indexOf('this.CardTitle(c, 14'));
  assert.match(button, /revision: c\.revision, swap: placement\.favoriteSwap/);
  assert.match(button, /active: this\.liquidMotionEnabled\(\) && this\.workbenchShortcutAvailable\(\)/);
  assert.match(button, /\.accessibilitySelected\(c\.favorite\)/);
  assert.match(button, /\.onClick\(\(\) => this\.favoriteCard\(c\)\)/);
  assert.match(mark, /\.accessibilityLevel\('no-hide-descendants'\)\.hitTestBehavior\(HitTestMode\.None\)/);
});
