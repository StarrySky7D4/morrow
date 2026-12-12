'use strict';
// Execute the Hero builder and orb painter against a recording ArkUI boundary.
// The simulated bounds here are logical units, not screenshots or text metrics.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const page = name => fs.readFileSync(path.join(__dirname, '../entry/src/main/ets/pages/' + name + '.ets'), 'utf8');

const index = page('Index');
const artwork = page('StudioArtwork');
const orb = artwork.slice(artwork.indexOf('export struct IdeaOrb'), artwork.indexOf('// Flutter LiquidRimPainter'))
  .replace('export struct IdeaOrb', 'export class Painter').replace(/@Prop |@Watch\('[^']+'\) /g, '');
const helpers = artwork.slice(artwork.indexOf('function canvasColor'), artwork.indexOf('// Design geometry'));
// Keep all original nested container attributes, children and callbacks. Only
// translate ArkUI child blocks and cut off the workspace-level context menus.
const hero = index.slice(index.indexOf('  private heroTrailingInset('), index.indexOf("      .id('component-menu-hero')"))
  .replace('  @Builder', '')
  .replace(/^( *)(Stack|Column|Row|Button)\((.*)\) \{$/gm, '$1container("$2", () => {')
  .replace(/^        }(?=\r?\n        Text\()/m, '        })')
  .replace(/^( *)}\./gm, '$1}).');
const script = ts.transpileModule(helpers + orb + '\nexport class View {\n' + hero + '\n  }\n}', {
  reportDiagnostics: true, compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
});
assert.deepEqual(script.diagnostics.filter(d => d.category === ts.DiagnosticCategory.Error)
  .map(d => [d.start, d.messageText, d.file.text.slice(d.start - 34, d.start + 42)]), []);

function fixture(overrides = {}) {
  const nodes = [], events = [], centers = [], exports = {};
  function container(type, children, value) {
    const node = { type, value };
    nodes.push(node);
    children?.();
    const chain = new Proxy({}, { get: (_, key) => first => { node[key] = first; return chain; } });
    return chain;
  }
  class Drawing {
    width = 0;
    height = 0;
    translate(...args) { centers.push(args); }
    clearRect() {} save() {} restore() {} rotate() {} beginPath() {} ellipse() {}
    fill() {} stroke() {} moveTo() {} lineTo() {}
    createConicGradient() { return { addColorStop() {} }; }
  }
  const context = { exports, container, CanvasRenderingContext2D: Drawing, RenderingContextSettings: class {},
    ForEach: (items, render) => items.forEach(render), themeTint: color => color,
    Color: { Transparent: 'transparent' }, HorizontalAlign: {}, WordBreak: {}, FontWeight: {}, HitTestMode: { None: 'none' },
    LayoutPolicy: { wrapContent: 'wrap' } };
  for (const type of ['Canvas', 'IdeaOrb', 'ThemeArtwork', 'Text', 'Circle']) {
    context[type] = value => container(type, null, value);
  }
  vm.runInNewContext(script.outputText, context);
  const view = Object.assign(new exports.View(), {
    contentWidth: 550, heroContentHeight: 0, themeView: {}, locale: 'de', builtinWritable: true, ready: true, busy: false,
    t: value => value, Glyph() {}, Rim() {}, compassPreviewFor: () => '', accent() {}, ink() {}, muted() {},
    glassCorner() {}, glassBorder() {}, glass() {}, round() {}, glassPaint: () => ({}), backdropRadius() {},
    appearanceFocusBox() {}, trackWorkbenchFocus(...args) { events.push(args); }, newCard() { events.push('created'); },
    ...overrides
  });
  function render() {
    nodes.length = 0;
    view.Hero();
  }
  render();
  return { nodes, render, view, events, centers, byId: id => nodes.find(n => n.id === id), orb: new exports.Painter() };
}

test('a folded canvas keeps the Flutter orb center relative to the right edge as the card grows', () => {
  const { nodes, view, render, byId, centers, orb } = fixture({ contentWidth: 326 });
  const text = nodes.find(n => n.type === 'Column');
  const height = () => nodes.filter(n => n.type === 'Stack')[1].height;
  assert.equal(height(), 214);
  text.onAreaChange({}, { height: '298' });
  render();
  assert.equal(height(), 298);
  assert.equal(byId('hero-orb').position.right, -145);
  assert.equal(byId('hero-orb').opacity, .24);
  orb.build();
  const canvas = nodes.find(n => n.type === 'Canvas');
  assert.equal(canvas.height, '100%');
  assert.equal(canvas.hitTestBehavior, 'none');
  Object.assign(orb.ctx, { width: 340, height: 214 });
  canvas.onReady();
  Object.assign(orb.ctx, { width: 326, height: height() });
  canvas.onSizeChange();
  const [first, folded] = centers;
  assert.ok(Math.abs(first[0] - 340 * .57) < 1e-6);
  assert.ok(Math.abs(first[1] - (354 * .52 - 70)) < 1e-6);
  assert.ok(Math.abs((first[0] - 340) - (folded[0] - 326)) < 1e-6);
  assert.ok(Math.abs(folded[1] - ((298 + 140) * .52 - 70)) < 1e-6);
  text.onAreaChange({}, { height: 186 });
  render();
  assert.equal(height(), 214);
  assert.equal(view.heroContentHeight, 186);
});

test('the 520 vp switch reserves space for bright rings without starving the narrow text column', () => {
  const { view, nodes, render, byId } = fixture();
  for (const width of [240, 270, 326, 420, 519, 520, 550, 980]) {
    view.contentWidth = width;
    render();
    const compact = width < 520;
    const art = byId('hero-orb');
    assert.equal(art.position.right, compact ? -145 : -20);
    assert.equal(art.opacity, compact ? .24 : 1);
    const pad = nodes.find(n => n.type === 'Column').padding;
    assert.equal(pad.left, 25);
    assert.ok(pad.right >= 25);
    assert.ok(width - pad.left - pad.right >= Math.min(220, width - 50));
    if (width >= 347) assert.ok(pad.right >= 100 + 340 * .43 + art.position.right);
  }
});

test('plugin illustrations retain full caption width, original fade and localized fallback', () => {
  const theme = { entry: { digest: 'fixture' }, artwork: {},
    description: { artwork: { width: 32, height: 16 }, caption: { en: 'Plugin caption' } } };
  const { view, nodes, render, byId } = fixture({ contentWidth: 380, themeView: { presentation: theme } });
  assert.equal(byId('hero-orb'), undefined);
  assert.equal(byId('theme-hero-artwork').opacity, .18);
  assert.equal(byId('theme-hero-artwork').width, '100%');
  assert.equal(nodes.filter(n => n.type === 'Stack')[1].height, 254);
  assert.equal(nodes.find(n => n.type === 'Column').padding.right, 25);
  assert.equal(nodes.find(n => n.value === 'Plugin caption').flexShrink, 1);
  view.contentWidth = 900;
  render();
  assert.equal(byId('theme-hero-artwork').width, 381);
  assert.equal(byId('theme-hero-artwork').opacity, 1);
});

test('capture is a keyboard button that uses the editor route and respects write availability', () => {
  const { view, events, render, byId } = fixture();
  const capture = byId('hero-capture');
  assert.equal(capture.type, 'Button');
  assert.equal(capture.accessibilityText, '记录此刻的想法');
  assert.equal(capture.enabled, true);
  capture.onFocus();
  capture.onClick();
  capture.onBlur();
  assert.deepEqual(events, [['hero-capture', true], 'created', ['hero-capture', false]]);
  for (const state of [{ ready: false }, { busy: true }, { builtinWritable: false }]) {
    Object.assign(view, { ready: true, busy: false, builtinWritable: true }, state);
    render();
    assert.equal(byId('hero-capture').enabled, false);
  }
});
