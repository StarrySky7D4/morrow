// Runs the actual pure ArkTS model through the SDK's TypeScript compiler.
// This validates policy/math, not ArkUI rendering or platform preferences.
const fs = require('node:fs'), vm = require('node:vm'), path = require('node:path');
const assert = require('node:assert/strict');
const { test } = require('node:test');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const source = fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets/model/Appearance.ets'), 'utf8');
const exportsObject = {};
vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText, { exports: exportsObject });
const { MaterialChoice, normalizeMaterials, resolveMaterial, canFollow, blockedMaterialSources, materialFollowChain, styleRadiusScale, visualStyles,
  summaryMaterialId, summaryMaterialIds, defaultInputAppearance, inputBorderPaint } = exportsObject;
const material = (id, values = {}) => Object.assign(new MaterialChoice(), { id }, values);
test('workbench foreground follows the accent contrast even with a custom theme', () => {
  for (const [accent, foreground] of [['#7662BA', '#FFFFFF'], ['#C0AFFA', '#000000'],
    ['#757575', '#FFFFFF'], ['#767676', '#000000'], ['#00ff00', '#000000']]) {
    assert.equal(exportsObject.onAccent(accent), foreground);
    assert.ok(exportsObject.contrast(foreground, accent) >= 4.5);
  }
});
test('the seven Flutter input styles share their normal, focused, error and disabled outline rules', () => {
  for (const style of visualStyles) {
    const theme = { ...defaultInputAppearance, style, line: '#80302D43' };
    const width = { industrial: 1.6, brutalist: 2 }[style] ?? 1;
    const idle = inputBorderPaint(theme, false, true), focused = inputBorderPaint(theme, true, true);
    assert.equal(idle.width, width);
    assert.equal(idle.color, theme.line);
    assert.equal(focused.width, width + (style === 'flat' ? 0 : .5));
    assert.equal(focused.color, theme.accent);
    const error = inputBorderPaint(theme, false, true, '#BA1A1A');
    const focusedError = inputBorderPaint(theme, true, true, '#BA1A1A');
    assert.equal(error.width, width);
    assert.equal(focusedError.width, focused.width);
    assert.equal(error.color, '#BA1A1A');
    assert.equal(focusedError.color, '#BA1A1A');
    const disabled = inputBorderPaint(theme, true, false);
    assert.equal(disabled.width, width);
    assert.equal(disabled.color, style === 'neumorphism' ? '#73302D43' : '#3a302D43');
    assert.equal(inputBorderPaint(theme, true, false, '#BA1A1A').color, disabled.color);
  }
});
test('old material preferences retain values and inherit depth', () => {
  const old = { id:'hero', enabled:true, mode:'超透', blur:7, opacity:39, radius:13, color:'#AABBCC' };
  const [loaded] = normalizeMaterials([old]);
  assert.equal(loaded.follow, ''); assert.equal(loaded.depth, -1);
  assert.equal(loaded.inheritRadius, false);
  for (const key of Object.keys(old)) assert.equal(loaded[key], old[key]);
});
test('quick capture keeps the local HMOS override and maps both follower IDs to the Flutter row', () => {
  const local = material('quick', { enabled: true, blur: 3, opacity: 21, depth: 0 });
  const imported = material('quick-capture', { enabled: true, blur: 36 });
  for (const inputs of [[local], [local, imported], [imported, local]]) {
    const rows = normalizeMaterials([...inputs, material('hero', { follow: 'quick' }),
      material('search', { follow: 'quick-capture' }), material('card:quick', { follow: 'hero' })]);
    assert.deepEqual(Array.from(rows, x => x.id), ['quick-capture', 'hero', 'search', 'card:quick']);
    for (const id of ['hero', 'search', 'card:quick', 'quick-capture']) {
      assert.equal(resolveMaterial(rows, id).blur, 3);
      assert.equal(canFollow(rows, 'quick-capture', id), false);
    }
    assert.deepEqual(normalizeMaterials(rows), rows);
  }
  assert.equal(local.id, 'quick');
  assert.equal(imported.blur, 36);
  assert.equal(normalizeMaterials([material('hero', { follow: 'quick' })])[0].follow, 'quick-capture');
});
test('quick capture alias migration preserves terminal materials without closing direct or indirect loops', () => {
  for (const [first, last] of [['quick', 'quick-capture'], ['quick-capture', 'quick']]) {
    for (const via of [[], [material('hero', { follow: last })]]) {
      const source = material(first, { enabled: true, follow: via.length ? 'hero' : last, opacity: 49 });
      const terminal = material(last, { enabled: true, opacity: 7 });
      const rows = normalizeMaterials([source, ...via, terminal]);
      const dangling = normalizeMaterials([source, ...via]);
      for (const id of ['quick-capture', ...via.map(x => x.id)]) {
        assert.equal(resolveMaterial(rows, id).opacity, 7);
        assert.equal(resolveMaterial(dangling, id), undefined);
      }
      assert.equal(dangling[0].opacity, 49);
      assert.deepEqual(normalizeMaterials(dangling), dangling);
      assert.throws(() => normalizeMaterials([source, ...via, material(last, { follow: first })]), /cycle/);
    }
  }
  assert.throws(() => normalizeMaterials([material('quick'), material('quick')]), /Invalid material/);
});
test('follow resolves complete terminal material even through disabled links', () => {
  const target = material('b', { enabled:true, depth:0, radius:0, inheritRadius:false, opacity:0, blur:0, color:'#123456' });
  const chain = normalizeMaterials([material('a', {follow:'b'}), target, material('c', {follow:'a'})]);
  for(const id of ['a','b','c']) {
    const v=resolveMaterial(chain,id); assert.equal(v.id,'b'); assert.equal(v.depth,0); assert.equal(v.radius,0); assert.equal(v.opacity,0); assert.equal(v.blur,0);
  }
  target.enabled=false;
  assert.equal(resolveMaterial([material('a',{follow:'b'}),target],'a'),undefined);
  assert.equal(resolveMaterial([material('a',{follow:'missing'})],'a'),undefined);
});
test('a draft follow chain reports intermediate and missing sources while bounding a legacy loop', () => {
  const values = [material('hero', { follow: 'search' }), material('search', { follow: 'missing' })];
  assert.deepEqual(Array.from(materialFollowChain(values, 'hero')), ['search', 'missing']);
  assert.deepEqual(Array.from(materialFollowChain(values, 'other')), []);
  const lab = summaryMaterialId('实验');
  const legacy = [material('summary', { follow: 'hero' }), material('hero', { follow: lab })];
  assert.deepEqual(Array.from(materialFollowChain(legacy, lab)), ['summary', 'hero']);
});
test('all cycles rejected including disabled components, missing targets allowed', () => {
  for(const values of [[material('a',{follow:'a'})],[material('a',{follow:'b'}),material('b',{follow:'a'})]]) {
    assert.throws(()=>normalizeMaterials(values),/cycle/); assert.throws(()=>resolveMaterial(values,'a'),/cycle/);
  }
  const chain=[material('a',{follow:'b'}),material('b',{follow:'c'})];
  assert.equal(canFollow(chain,'c','a'),false); assert.equal(canFollow(chain,'a','a'),false);
  assert.equal(canFollow(chain,'c','missing'),true); assert.equal(canFollow(chain,'a',''),true);
  assert.doesNotThrow(()=>normalizeMaterials(chain));
});
test('the source menu keeps nonselectable direct, indirect and legacy cycle targets visible', () => {
  const lab = summaryMaterialId('实验');
  const values = [material('hero', { follow: 'search' }), material('daily', { follow: 'hero' }),
    material('summary', { follow: lab }), material('card:old', { follow: 'missing' })];
  const sources = ['', 'hero', 'daily', 'search', lab, 'summary', 'card:old', 'missing'];
  const blocked = Array.from(blockedMaterialSources(values, 'search', sources));
  assert.deepEqual(blocked, ['hero', 'daily', 'search', lab, 'summary']);
  assert.deepEqual(blocked, sources.filter(id => !canFollow(values, 'search', id)));
});
test('per-section material IDs match Flutter and keep the trash summary independent', () => {
  const sections = ['灵感', '进行中', '实验', '收藏', '回收站'];
  const ids = ['summary:灵感收件箱', 'summary:小项目', 'summary:实验室', 'summary:已收藏', 'summary:回收站'];
  assert.deepEqual(sections.map(summaryMaterialId), ids);
  assert.deepEqual(Array.from(summaryMaterialIds), ids);
  assert.equal(summaryMaterialId('概览'), '');
});
test('legacy summary material is inherited until a section saves an explicit choice', () => {
  const inbox = summaryMaterialId('灵感');
  const projects = summaryMaterialId('进行中');
  const legacy = material('summary', { follow: 'hero' });
  const hero = material('hero', { enabled: true, opacity: 48, radius: 17 });
  const follower = material('card:a', { follow: projects });
  const before = normalizeMaterials([legacy, hero, follower]);
  for (const id of summaryMaterialIds) { assert.equal(resolveMaterial(before, id).id, 'hero'); }
  assert.equal(resolveMaterial(before, follower.id).id, 'hero');
  const after = normalizeMaterials(JSON.parse(JSON.stringify([
    ...before, material(inbox), material(projects, { enabled: true, opacity: 80, radius: 4 })
  ])));
  assert.equal(resolveMaterial(after, inbox), undefined);
  assert.equal(resolveMaterial(after, projects).radius, 4);
  assert.equal(resolveMaterial(after, follower.id).opacity, 80);
  assert.equal(resolveMaterial(after, summaryMaterialId('收藏')).opacity, 48);
  assert.equal(resolveMaterial(after, 'summary:unknown'), undefined);
});
test('legacy dangling follows remain loadable and new follows avoid implicit cycles', () => {
  const lab = summaryMaterialId('实验');
  const values = normalizeMaterials([material('summary', { follow: 'hero' }), material('hero', { follow: lab })]);
  for (const id of [...summaryMaterialIds, 'hero', 'summary']) { assert.equal(resolveMaterial(values, id), undefined); }
  assert.equal(canFollow(values, lab, 'summary'), false);
  assert.equal(canFollow([material('summary', { enabled: true })], 'summary', lab), false);
  assert.equal(canFollow([material('summary', { enabled: true }), material(lab)], 'summary', lab), true);
  const repaired = normalizeMaterials([...values, material(lab, { enabled: true, radius: 8 })]);
  assert.equal(resolveMaterial(repaired, summaryMaterialId('收藏')).radius, 8);
});
test('invalid material data fails before replacing accepted values', () => {
  for(const field of ['blur','opacity','radius','depth']) for(const value of [NaN, Infinity, -2, 300])
    assert.throws(()=>normalizeMaterials([material('a',{[field]:value})]));
  for(const invalid of [{id:''},{color:'bad'},{mode:'future'},{follow:4},{enabled:'yes'}])
    assert.throws(()=>normalizeMaterials([material('a',invalid)]));
  assert.throws(()=>normalizeMaterials([material('a'),material('a')]));
});
test('maximum chain is bounded and survives JSON restart without losing overrides', () => {
  const chain=Array.from({length:4096},(_,i)=>material('m'+i,i<4095?{follow:'m'+(i+1)}:{enabled:true,depth:2}));
  const saved=JSON.stringify(normalizeMaterials(chain)); const restored=normalizeMaterials(JSON.parse(saved));
  assert.equal(resolveMaterial(restored,'m0').depth,2);
  assert.throws(()=>normalizeMaterials([...chain,material('overflow')]));
});
test('seven style radius rules match Flutter and keep a square radius square', () => {
  const expected=[1,1,.24,1.3,.55,.18,.4];
  visualStyles.forEach((style,i)=>{assert.equal(styleRadiusScale(style),expected[i]);assert.equal(0*styleRadiusScale(style),0);});
});
