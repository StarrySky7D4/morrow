'use strict';
// Verbatim Index math and Builder guards. Stack children are captured at an
// ArkUI boundary; this does not measure, draw, blur or rasterize a device UI.
const test = require('node:test'), assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const file = path.resolve(__dirname, '../entry/src/main/ets/pages/Index.ets'), source = fs.readFileSync(file, 'utf8');
const modelFile = path.resolve(__dirname, '../entry/src/main/ets/model/Appearance.ets');
const plain = value => JSON.parse(JSON.stringify(value));
function compile(value, filename) {
  const result = ts.transpileModule(value, { fileName: filename, reportDiagnostics: true,
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } });
  assert.deepEqual((result.diagnostics || []).filter(d => d.category === ts.DiagnosticCategory.Error), []); return result.outputText;
}
function method(name) {
  const found = new RegExp('^  (?:private )?' + name + '\\(', 'm').exec(source); assert.ok(found, 'actual Index method: ' + name);
  const prefix = 'class Actual {\n', parsed = ts.createSourceFile(file, prefix + source.slice(found.index) + '\n}', ts.ScriptTarget.ES2020, true, ts.ScriptKind.TS);
  const node = parsed.statements[0]?.members[0]; assert.ok(ts.isMethodDeclaration(node)); assert.equal(node.name.getText(parsed), name);
  return source.slice(found.index, found.index + node.end - prefix.length);
}
function builder(name) {
  const found = new RegExp('^  (?:private )?' + name + '\\(', 'm').exec(source);
  assert.ok(found, 'actual Index builder: ' + name);
  const start = found.index;
  const end = source.indexOf('\n  }', start); assert.ok(end > start);
  const actual = source.slice(start, end + '\n  }'.length);
  if (name === 'MusicPanel') return actual;
  const container = name === 'Editor' ? 'Column' : 'Stack';
  assert.equal(actual.split(container + '() {').length, 2, 'single actual outer container');
  // Retain every actual guard, child call and attribute. Only ArkUI's outer
  // Stack-child syntax becomes a JS block so it can execute at a call seam.
  return actual.replace(container + '() {', 'const actualContainer = ' + container + '(); {')
    .replace(/}\s*\.width\(/, '}\n    actualContainer.width(');
}
const appearance = {}; vm.runInNewContext(compile(fs.readFileSync(modelFile, 'utf8'), modelFile), { exports: appearance });
const canvasRefraction = {};
const canvasRefractionFile = path.join(path.dirname(modelFile), 'CanvasRefraction.ets');
vm.runInNewContext(compile(fs.readFileSync(canvasRefractionFile, 'utf8'), canvasRefractionFile), { exports: canvasRefraction });
const motionFile = path.join(path.dirname(file), 'GlassMaterialMotion.ets');
const motionSource = fs.readFileSync(motionFile, 'utf8');
const motionMethods = motionSource.slice(motionSource.indexOf('const duration'))
  .replace('@Component\nexport struct', 'export class').replace(/@(?:Prop|State|Watch\('[^']+'\)) /g, '');
const motion = {}, paintedRims = [];
vm.runInNewContext(compile(motionMethods, motionFile), { exports: motion, ...appearance, Color: { Transparent: 'transparent' },
  GradientDirection: { RightBottom: 'right-bottom' },
  GlassRim: props => paintedRims.push(plain(props)),
  curves: { cubicBezierCurve(...controls) { assert.deepEqual(controls, [.645, .045, .355, 1]); return { interpolate: t => t }; } } });
const methods = ['themePalette', 'themeOverridesMaterials', 'surfaceShadow', 'surfaceHighlight', 'depthFor', 'material', 'modeFor', 'round', 'surface',
  'surfaceRadius', 'previewRadius', 'compassPreviewFor', 'tone', 'baseColor', 'ink',
  'solidTintColor', 'selectedSolidTint', 'chooseSolidTint', 'colorTargetAvailable',
  'muted', 'accent', 'line', 'glassEdge', 'glassBorder', 'targetGlassBorder', 'materialBlur', 'backdropRadius', 'gradient',
  'materialGradient', 'bareTipSurface', 'hasLiquidRim', 'rimHitTest',
  'liquidMotionEnabled', 'appearancePaneActive', 'appearanceSurfaceId', 'dialogGradient', 'canvasBackgroundColorValue',
  'textureRefractionReady', 'canvasRefractionKey', 'artworkDuration',
  'studioDialogHeight', 'studioDialogWidth', 'compactStudioDialog', 'studioActionPadding',
  'studioBarrierColor', 'inputAppearanceTarget', 'inputAppearance', 'editorFieldFocused', 'leaseFocusChanged', 'glassPaintTarget',
  'captureGlassPaint', 'finishGlassPaint', 'animateGlass', 'glassPaint', 'glassCorner'];
const builders = ['Rim', 'DraftRim', 'MusicPanel', 'CanvasGlass', 'Editor'];
const code = compile('export class ActualGlass {\n' + methods.map(method).join('\n') + '\n' + builders.map(builder).join('\n') + '\n}', file);
function page(density = 1) {
  const nodes = [], pxCalls = [], exports = {}, animations = [];
  function component(type, props) {
    const node = { type, props, attributes: {} }; nodes.push(node);
    return new Proxy({}, { get: (_, name) => (...args) => { node.attributes[name] = args; return new Proxy({}, handler(node)); } });
  }
  function handler(node) { return { get: (_, name) => (...args) => { node.attributes[name] = args; return new Proxy({}, handler(node)); } }; }
  vm.runInNewContext(code, { exports, ...appearance, ...motion, ...canvasRefraction, Color: { Transparent: 'transparent' }, HitTestMode: { None: 'none', Transparent: 'transparent' }, GradientDirection: { RightBottom: 'right-bottom' },
    Stack: () => component('Stack'), Column: () => component('Column'), Rect: () => component('Rect'),
    RecessedGlassRelief: props => component('RecessedGlassRelief', props),
    GlassRim: props => component('GlassRim', props), GlassMaterialRim: props => component('GlassMaterialRim', props),
    GlassShadows: props => component('GlassShadows', props),
    MusicPanelContent: props => component('MusicPanelContent', props) }, { filename: file });
  const p = new exports.ActualGlass(); Object.assign(p, { visualStyle: 'flat', styleDepth: 1, mode: '磨砂', dark: false,
    radius: 20, theme: '白色', themeColor: '', toneGray: 0, lightness: 88.5, materials: [], glassOpacity: 76,
    pageAlive: true, foreground: true, textureMotionReduced: false, settingsTransitionBusy: false, canvasBackground: '默认', solid: '',
    fontFamily: '', locale: 'zh', musicView: {}, musicCallbacks: {}, settingsPage: '设置',
    glassProgress: 1, glassAnimator: new motion.GlassMaterialAnimator(), surfaceAreas: { 'music:22': [220, 400], 'search:12': [400, 42] },
    getUIContext: () => ({ vp2px: value => { pxCalls.push(value); return value * density; }, createAnimator(config) {
      const a = { config, play() {}, cancel() { this.onCancel?.(); } }; animations.push(a); return a;
    } }),
    rememberSurface() {}, previewMode: () => p.mode, previewDepth: () => p.styleDepth, previewMaterial: () => undefined });
  return { p, nodes, pxCalls, animations, material: (id, values = {}) => Object.assign(new appearance.MaterialChoice(),
    { id, enabled: true, inheritRadius: !Object.hasOwn(values, 'radius') }, values) };
}

test('the live material and draft preview use the theme radius after restoring inheritance', () => {
  const { p, material } = page();
  const own = material('hero', { radius: 8, opacity: 35, color: '#224466' });
  p.materials = [own, material('search', { follow: 'hero' })];
  p.previewMaterial = () => own;
  assert.equal(p.round(20, 'search'), 8);
  assert.equal(p.previewRadius(), 8);
  own.inheritRadius = true;
  p.radius = 13;
  p.visualStyle = 'industrial';
  const effective = 13 * appearance.styleRadiusScale('industrial');
  assert.equal(p.round(20, 'hero'), effective);
  assert.equal(p.round(20, 'search'), effective);
  assert.equal(p.previewRadius(), effective);
  assert.equal(p.material('hero').opacity, 35);
  assert.equal(p.material('hero').color, '#224466');
});

test('quick capture uses its imported panel for fill, rim, border and animated paint', () => {
  const { p, material, nodes, animations } = page();
  const footer = source.slice(source.indexOf('  WorkspaceFooter() {'), source.indexOf('  WorkspaceCardContent('));
  const id = 'quick-capture', panel = 'panel:' + id;
  for (const expression of ["glassPaint('panel:quick-capture').blur", "glassPaint('panel:quick-capture').gradient",
    "Rim('quick-capture', 17)", "rememberSurface('quick-capture', 17, area)",
    "glassCorner(17, 'panel:quick-capture')", "glassBorder('quick-capture')"]) {
    assert.ok(footer.includes(expression), expression);
  }
  p.materials = [material(id, { mode: '液体玻璃', blur: 7, radius: 10, color: '#224466', opacity: 50 })];
  p.surfaceAreas[id + ':17'] = [316, 64];
  p.Rim(id, 17);
  assert.equal(nodes[0].attributes.width[0], 316);
  assert.equal(nodes[2].props.intensity, 1);
  assert.equal(nodes[2].props.radius, 8.5);
  assert.equal(p.glassPaint(panel).gradient.colors[0][0], '#80224466');
  p.animateGlass(() => { p.materials = [material(id, { blur: 13 })]; });
  animations[0].onFrame(.5);
  assert.equal(p.glassPaint(panel).blur, 10);
  assert.equal(p.glassPaint(panel).liquid, .5);
});

test('the floating footer is clear until its own material is enabled', () => {
  const { p, material } = page();
  p.mode = '液体玻璃';
  p.visualStyle = 'neumorphism';
  const bare = plain(p.glassPaintTarget('panel:footer'));
  assert.equal(bare.blur, 0);
  assert.equal(bare.border.width, 0);
  assert.equal(bare.liquid, 0);
  assert.deepEqual(bare.shadows, []);
  assert.ok(bare.gradient.colors.every(([color]) => color === '#00000000'));

  const custom = material('footer', { color: '#224466', opacity: 50, blur: 9 });
  p.materials = [custom];
  const painted = plain(p.glassPaintTarget('panel:footer'));
  assert.equal(painted.blur, 9);
  assert.equal(painted.liquid, 1);
  assert.ok(painted.shadows.length > 0);
  assert.equal(painted.gradient.colors[0][0], '#80224466');

  custom.enabled = false;
  assert.deepEqual(plain(p.glassPaintTarget('panel:footer')), bare);
});

test('sidebar tip animates from a plain accent fill to the followed glass material', () => {
  const { p, animations, material } = page();
  const tip = source.slice(source.indexOf('  CornerTip() {'), source.indexOf('  Header() {'));
  for (const expr of ["glassPaint('panel:corner-tips').gradient", "glassPaint('panel:corner-tips').blur",
    "glassBorder('corner-tips')"]) assert.ok(tip.includes(expr), expr);
  const id = 'panel:corner-tips';
  p.mode = '液体玻璃';
  p.visualStyle = 'clay';
  const bare = plain(p.glassPaint(id));
  assert.equal(bare.blur, 0);
  assert.equal(bare.border.width, 0);
  assert.equal(bare.liquid, 0);
  assert.deepEqual(bare.shadows, []);
  assert.ok(bare.gradient.colors.every(([color]) => color === appearance.alpha(p.accent(), .065)));
  const base = material('hero', { color: '#224466', blur: 10, opacity: 50 });
  p.animateGlass(() => { p.materials = [base, material('corner-tips', { follow: 'hero' })]; });
  animations[0].onFrame(.5);
  assert.equal(p.glassPaint(id).blur, 5);
  assert.equal(p.glassPaint(id).liquid, .5);
  assert.equal(p.glassBorder('corner-tips').width, .5);
  animations[0].onFinish();
  assert.equal(p.glassPaint(id).gradient.colors[0][0], '#80224466');
  base.enabled = false;
  assert.deepEqual(plain(p.glassPaint(id)), bare);
});

test('theme tint and full overrides style enabled tips without enabling bare ones', () => {
  const { p, material } = page();
  const light = { surface: '#FFF8EF', accent: '#995171', ink: '#543327', radius: 24 };
  const entry = { overrideMaterials: false };
  p.themeView = { presentation: { entry, description: { light } } };
  p.materials = ['corner-tips', 'footer'].map(id =>
    material(id, { mode: '液体玻璃', color: '#224466', opacity: 50, blur: 9 }));
  for (const id of ['panel:corner-tips', 'panel:footer']) {
    const tinted = p.glassPaint(id);
    assert.equal(tinted.gradient.colors[0][0], '#80FFF8EF');
    assert.equal(tinted.blur, 9);
    assert.equal(tinted.liquid, 1);
  }
  entry.overrideMaterials = true;
  for (const id of ['panel:corner-tips', 'panel:footer']) {
    assert.deepEqual(plain(p.glassPaint(id)), plain(p.glassPaint('panel:hero')));
    assert.equal(p.glassPaint(id).gradient.colors[0][0], '#f2FFF8EF');
    assert.equal(p.glassPaint(id).blur, 22);
  }
  p.materials = [];
  assert.equal(p.glassBorder('corner-tips').width, 0);
  assert.equal(p.glassPaint('panel:footer').blur, 0);
});

test('solid presets track light and dark, with follow theme using the active background', () => {
  const { p } = page();
  p.canvasBackground = '纯色';
  p.themeColor = '#4F3BA8';
  const presets = [['#E5DEF0', '#DDE9E2', '#F0E3D8'], ['#282437', '#20322D', '#342923']];
  for (const dark of [false, true]) {
    p.dark = dark;
    p.theme = dark ? '深色' : '白色';
    const colors = [p.baseColor(), ...presets[Number(dark)]];
    colors.forEach((color, index) => {
      p.solidTint = index;
      assert.equal(p.canvasBackgroundColorValue(), color);
      assert.equal(p.selectedSolidTint(index), true);
      assert.equal(p.selectedSolidTint((index + 1) % 4), false);
    });
  }
  p.canvasBackground = '默认';
  assert.equal(p.canvasBackgroundColorValue(), p.baseColor());
});

test('a custom swatch keeps its exact RGB until an active solid preset is chosen', () => {
  const { p } = page();
  const writes = [];
  Object.assign(p, { dark: true, canvasBackground: '纯色', solid: '#DDE9E2', solidTint: 2,
    settingsPaneVisible: false, textureMotionReduced: true, persistAppearance() { writes.push([this.solid, this.solidTint]); } });
  assert.equal(p.selectedSolidTint(2), false);
  assert.equal(p.canvasBackgroundColorValue(), '#DDE9E2');
  p.chooseSolidTint(2, true);
  p.colorCompass = { target: 'solid' };
  p.chooseSolidTint(2, false);
  assert.deepEqual(writes, []);
  p.colorCompass = undefined;
  p.chooseSolidTint(2, false);
  p.chooseSolidTint(2, false);
  assert.equal(p.canvasBackgroundColorValue(), '#20322D');
  p.chooseSolidTint(0, false);
  assert.equal(p.canvasBackgroundColorValue(), p.baseColor());
  p.canvasBackground = '纹理';
  p.chooseSolidTint(1, false);
  assert.deepEqual(writes, [['', 2], ['', 0]]);
});

test('theme plugin tokens follow light and dark while material override is independently reversible', () => {
  const { p, material } = page();
  const own = material('hero', { opacity: 48, radius: 8 });
  p.materials = [own];
  p.mode = '液体玻璃';
  p.canvasBackground = '纯色';
  p.solid = '#F0E3D8';
  const light = { background: '#FFF5E8', surface: '#FFF8EF', ink: '#332117', muted: '#725544',
    accent: '#995171', secondary: '#C58F53', line: '#EDD4BC', radius: 24 };
  const dark = { ...light, background: '#1D1418', surface: '#322329', ink: '#F4DECE' };
  const entry = { overrideMaterials: false };
  p.themeView = { presentation: { entry, description: { light, dark } } };
  assert.equal(p.ink(), light.ink);
  assert.equal(p.accent(), light.accent);
  assert.equal(p.line(), light.line);
  assert.equal(p.canvasBackgroundColorValue(), p.solid);
  assert.equal(p.round(20, 'hero'), own.radius);
  entry.overrideMaterials = true;
  assert.equal(p.modeFor('hero'), '磨砂');
  assert.equal(p.material('hero'), undefined);
  assert.equal(p.round(20, 'hero'), light.radius);
  assert.equal(p.canvasBackgroundColorValue(), light.background);
  assert.equal(p.gradient('hero').colors[0][0], '#f2FFF8EF');
  p.dark = true;
  assert.equal(p.ink(), dark.ink);
  assert.equal(p.canvasBackgroundColorValue(), dark.background);
  entry.overrideMaterials = false;
  assert.equal(p.canvasBackgroundColorValue(), p.solid);
  assert.equal(p.round(20, 'hero'), own.radius);
  assert.equal(p.modeFor('hero'), '液体玻璃');
});

test('actual Glass primary cast converts Flutter logical radius and offsets to SDK physical px', () => {
  const expected = { neumorphism: [5, 1.5, 1.5], paper: [1, 0, 2], clay: [4, 1, 2], fluent: [4, 0, 1.5], brutalist: [0, 2.5, 2.5], industrial: [1, 0, 2] };
  for (const density of [1, 2, 3]) for (const [style, [radius, x, y]] of Object.entries(expected)) {
    const { p } = page(density);
    const result = motion.glassShadowOptions(p.surfaceShadow('music', style, .5), p.getUIContext());
    assert.equal(result.radius, radius * density); assert.equal(result.offsetX || 0, x * .5 * density); assert.equal(result.offsetY, y * .5 * density);
    assert.equal(result.fill, false, 'cast does not fill a translucent Glass center');
    assert.equal(p.surfaceShadow('music', style, .5).blurStyle, 'outer');
  }
});

test('actual Glass primary alpha saturates at full depth without removing its designed geometry', () => {
  const { p } = page(3); const half = p.surfaceShadow('music', 'neumorphism', .5), full = p.surfaceShadow('music', 'neumorphism', 1), deep = p.surfaceShadow('music', 'neumorphism', 2);
  assert.equal(half.color, '#0f8A8299'); assert.equal(full.color, '#1f8A8299'); assert.equal(deep.color, full.color);
  assert.equal(deep.offsetX, full.offsetX * 2); assert.equal(deep.radius, full.radius);
  for (const style of ['neumorphism', 'paper', 'clay', 'fluent', 'brutalist', 'industrial']) {
    assert.equal(p.surfaceShadow('music', style, 0).color.slice(1, 3), '00');
  }
});

test('actual Glass paints the source highlight outside the panel at the same depth and density as its primary cast', () => {
  const expected = { neumorphism: [5, -1.5, -1.5, '#42FFFFFF', '#17FFFFFF'], clay: [3, -1, -1.5, '#42FFFFFF', '#14FFFFFF'],
    industrial: [0, 0, -1, '#94FFFFFF', '#1aFFFFFF'] };
  const { p, nodes, material } = page(3);
  for (const [style, [radius, x, y, day, night]] of Object.entries(expected)) {
    p.visualStyle = style; p.dark = false;
    assert.deepEqual(plain(p.surfaceHighlight('music')), { radius, offsetX: x, offsetY: y, color: day, blurStyle: 'outer' });
    p.dark = true;
    assert.equal(p.surfaceHighlight('music').color, night);
    assert.equal(p.surfaceHighlight('search'), undefined);
    assert.equal(p.surfaceHighlight('footer'), undefined);
    assert.equal(p.surfaceHighlight('music', 0).color, '#00FFFFFF');
  }
  p.visualStyle = 'neumorphism'; p.dark = false;
  p.materials = [material('music', { depth: 2, radius: 10 })];
  p.Rim('music', 22);
  assert.deepEqual(plain(nodes[0].attributes.clip), [false]);
  assert.deepEqual(plain(nodes[1].props), { panelWidth: 220, panelHeight: 400, corner: 11,
    shadows: [
      { radius: 5, offsetX: -3, offsetY: -3, color: '#42FFFFFF', blurStyle: 'outer' },
      { radius: 5, offsetX: 3, offsetY: 3, color: '#1f8A8299', blurStyle: 'outer' },
    ] });
  for (const style of ['flat', 'paper', 'fluent', 'brutalist']) {
    p.visualStyle = style;
    assert.equal(p.surfaceHighlight('music'), undefined);
  }
});

test('glass casts paint shifted shapes outside the rounded panel within the six-point boundary', () => {
  const filename = path.join(path.dirname(file), 'GlassShadows.ets');
  const script = fs.readFileSync(filename, 'utf8')
    .replace(/^import .*\n/gm, '')
    .replace('@Component\nexport struct', 'export class').replace(/@(?:Prop|Watch\('[^']+'\)) /g, '')
    .replaceAll('Stack() {}.', 'Stack().');
  const nodes = [], exports = {};
  const drawing = {
    RoundRect: class { constructor(bounds, rx, ry) { Object.assign(this, { bounds, rx, ry }); } },
    Brush: class {
      setColor(color) { this.color = color; }
      setAntiAlias(antiAlias) { this.antiAlias = antiAlias; }
      setMaskFilter(filter) { this.filter = filter; }
    },
    MaskFilter: { createBlurMaskFilter: (type, sigma) => ({ type, sigma }) },
    BlurType: { NORMAL: 'normal', OUTER: 'outer' },
    ClipOp: { DIFFERENCE: 'difference' },
  };
  const Stack = options => {
    const node = { options };
    nodes.push(node);
    const api = new Proxy({}, { get: (_, name) => (...args) => { node[name] = args.length > 1 ? args : args[0]; return api; } });
    return api;
  };
  vm.runInNewContext(compile(script, filename), {
    exports, Stack, drawing, DrawModifier: class { invalidate() {} },
    HitTestMode: { None: 'none' },
  });
  const casts = new exports.GlassShadows();
  casts.build();
  assert.equal(nodes.length, 0);
  Object.assign(casts, { panelWidth: 137.5, panelHeight: 60, corner: 10 });
  casts.build();
  assert.equal(nodes.length, 0, 'a panel with no casts needs no paint layer');
  casts.shadows = [
    { radius: 5, offsetX: -1, offsetY: -2, color: '#20FFFFFF', blurStyle: 'outer' },
    { radius: 6, offsetX: 2, offsetY: 3, color: '#20000000', blurStyle: 'normal' },
  ];
  casts.aboutToAppear();
  casts.build();
  assert.equal(nodes.length, 1);
  const { drawModifier, ...layer } = nodes[0];
  assert.deepEqual(plain(layer), { width: 149.5, height: 72, position: { x: -6, y: -6 },
    clip: true, hitTestBehavior: 'none', accessibilityLevel: 'no' });
  const commands = [];
  const canvas = new Proxy({}, { get: (_, command) => (...args) => commands.push([command, ...args]) });
  const context = { canvas, size: { width: 149.5, height: 72 }, sizeInPixel: { width: 299, height: 144 } };
  drawModifier.drawBehind(context);
  assert.deepEqual(plain(commands), [
    ['save'],
    ['clipRoundRect', { bounds: { left: 12, top: 12, right: 287, bottom: 132 }, rx: 20, ry: 20 }, 'difference', true],
    ['attachBrush', { color: { alpha: 32, red: 255, green: 255, blue: 255 }, antiAlias: true,
      filter: { type: 'outer', sigma: (5 * .57735 + .5) * 2 } }],
    ['drawRoundRect', { bounds: { left: 10, top: 8, right: 285, bottom: 128 }, rx: 20, ry: 20 }],
    ['detachBrush'],
    ['attachBrush', { color: { alpha: 32, red: 0, green: 0, blue: 0 }, antiAlias: true,
      filter: { type: 'normal', sigma: (6 * .57735 + .5) * 2 } }],
    ['drawRoundRect', { bounds: { left: 16, top: 18, right: 291, bottom: 138 }, rx: 20, ry: 20 }],
    ['detachBrush'],
    ['restore'],
  ]);
  commands.length = 0;
  casts.shadows = [
    { radius: 0, offsetX: 2.5, offsetY: 2.5, color: '#A6242035', blurStyle: 'outer' },
    { radius: 5, offsetX: -1, offsetY: -2, color: '#00FFFFFF', blurStyle: 'outer' },
  ];
  casts.updatePainter();
  drawModifier.drawBehind(context);
  assert.deepEqual(plain(commands.slice(2, -1)), [
    ['attachBrush', { color: { alpha: 166, red: 36, green: 32, blue: 53 }, antiAlias: true }],
    ['drawRoundRect', { bounds: { left: 17, top: 17, right: 292, bottom: 137 }, rx: 20, ry: 20 }],
    ['detachBrush'],
  ]);
});

test('material rim draws the current scene intensity and retires the Canvas as the transition completes', () => {
  const rim = new motion.GlassMaterialRim();
  paintedRims.length = 0;
  rim.build();
  assert.equal(paintedRims.length, 0);
  rim.intensity = .4;
  rim.build();
  assert.deepEqual(paintedRims.at(-1), { dark: false, radius: 20, intensity: .4, interactive: true });
  rim.intensity = .001;
  rim.build();
  assert.equal(paintedRims.length, 1);
  rim.intensity = 1; rim.motion = false;
  rim.build();
  assert.deepEqual(paintedRims.at(-1), { dark: false, radius: 20, intensity: 1, interactive: false });
});

test('the ordinary border and the optical rim follow one material frame through a rapid reversal', () => {
  const { p, nodes, animations } = page();
  p.mode = '超透';
  p.animateGlass(() => { p.mode = '液体玻璃'; });
  const first = animations[0];
  assert.equal(first.config.duration, 360);
  assert.deepEqual(plain(p.glassBorder('hero')), { width: 1, color: '#80ffffff' });
  assert.equal(p.glassPaint('panel:hero').liquid, 0);
  first.onFrame(.4);
  assert.deepEqual(plain(p.glassBorder('hero')), { width: 1.24, color: '#4d999999' });
  p.Rim('hero');
  assert.equal(nodes.find(n => n.type === 'GlassMaterialRim').props.intensity, .4);
  assert.equal(p.glassPaint('panel:footer').liquid, 0);
  assert.equal(p.glassPaint('panel:corner-tips').liquid, 0);
  const displayed = plain(p.glassPaint('panel:hero'));
  p.animateGlass(() => { p.mode = '超透'; });
  first.onFrame(.9);
  first.onFinish();
  assert.deepEqual(plain(p.glassPaint('panel:hero')), displayed);
  animations[1].onFrame(.5);
  assert.equal(p.glassPaint('panel:hero').liquid, .2);
  assert.equal(p.glassBorder('hero').width, 1.12);
  animations[1].onFinish();
  assert.deepEqual(plain(p.glassBorder('hero')), { width: 1, color: '#80ffffff' });
  assert.equal(p.rimHitTest('panel:hero'), 'none');
});

test('actual glass material animates tint and blur through the displayed frame for shared and overridden panels', () => {
  const { p, animations, material } = page();
  p.materials = [material('music', { blur: 12, opacity: 50 })];
  const start = plain(p.glassPaint('panel:hero'));
  const retained = plain(p.glassPaint('panel:music'));
  p.animateGlass(() => { p.mode = '超透'; });
  assert.deepEqual(plain(p.glassPaint('panel:hero')), start);
  animations[0].onFrame(.5);
  const middle = plain(p.glassPaint('panel:hero'));
  assert.equal(middle.blur, 11.5);
  assert.equal(middle.gradient.colors[0][0], '#6effffff');
  const overridden = plain(p.glassPaint('panel:music'));
  assert.equal(overridden.blur, retained.blur);
  assert.deepEqual(overridden.gradient, retained.gradient);
  assert.deepEqual(overridden.border, middle.border, 'the local material shares the palette edge from Flutter');
  p.animateGlass(() => { p.mode = '液体玻璃'; });
  assert.deepEqual(plain(p.glassPaint('panel:hero')), middle);
  animations[0].onFinish();
  animations[1].onFrame(.5);
  assert.equal(p.glassPaint('panel:hero').blur, 8.25);
  animations[1].onFinish();
  assert.equal(p.glassPaint('panel:hero').blur, 5);
  p.textureMotionReduced = true;
  p.animateGlass(() => { p.mode = '磨砂'; });
  assert.deepEqual(plain(p.glassPaint('panel:hero')), start);
  assert.equal(animations.length, 2);
});

test('style changes animate the edge and radius together while keeping fill and blur', () => {
  const { p, animations } = page();
  const previous = plain(p.glassPaint('panel:hero'));
  p.animateGlass(() => { p.visualStyle = 'brutalist'; });
  assert.equal(animations.length, 1);
  assert.deepEqual(plain(p.glassPaint('panel:hero')), previous);
  animations[0].onFrame(.5);
  const middle = plain(p.glassPaint('panel:hero'));
  assert.equal(middle.border.width, 1.4);
  assert.equal(middle.radius, (previous.radius + p.round(20, 'hero')) / 2);
  assert.equal(middle.blur, previous.blur);
  assert.deepEqual(middle.gradient, previous.gradient);
  animations[0].onFinish();
  assert.equal(p.glassBorder('hero').width, 1.8);
});

test('radius-only changes share one frame across surfaces, their rims and cast masks', () => {
  const { p, nodes, animations, material } = page();
  p.mode = '液体玻璃';
  p.materials = [material('search', { radius: 10 })];
  p.settingsPage = '材质 / 首页引导';
  p.previewRadius = () => p.radius;
  p.animateGlass(() => { p.radius = 8; });
  assert.equal(p.glassCorner(28, 'dialog'), 28);
  animations[0].onFrame(.5);
  assert.equal(p.glassCorner(20, 'panel:hero'), 14);
  assert.equal(p.glassCorner(20, 'preview'), 14);
  assert.equal(p.glassCorner(12, 'panel:search'), 6);
  p.Rim('search', 12);
  for (const node of nodes.filter(n => n.props?.radius !== undefined || n.props?.corner !== undefined)) {
    assert.equal(node.props.radius ?? node.props.corner, 6, node.type);
  }
  p.animateGlass(() => { p.radius = 20; });
  assert.equal(p.glassCorner(20, 'panel:hero'), 14);
  animations[1].onFrame(.5);
  assert.equal(p.glassCorner(20, 'panel:hero'), 17);
  animations[1].onFinish();
  assert.equal(p.glassCorner(28, 'dialog'), 28);
});

test('interrupted style changes keep the displayed relief and input border state', () => {
  const { p, nodes, animations, material } = page();
  p.materials = [material('search', { depth: 1.5 })];
  p.animateGlass(() => { p.visualStyle = 'brutalist'; });
  animations[0].onFrame(.5);
  p.Rim('search', 12);
  const inset = nodes.find(node => node.type === 'RecessedGlassRelief').props.frame;
  const input = p.inputAppearance();
  assert.deepEqual(Array.from(inset.weights), [.5, 0, 0, 0, 0, .5, 0]);
  assert.deepEqual(Array.from(input.relief.weights), Array.from(inset.weights));
  assert.equal(inset.depth, 1.5);
  assert.equal(input.relief.depth, 1);
  assert.equal(appearance.inputBorderPaint(input, false, true).width, 1.5);
  assert.equal(appearance.inputBorderPaint(input, true, true).width, 1.75);
  p.animateGlass(() => { p.visualStyle = 'neumorphism'; p.dark = true; });
  assert.deepEqual(plain(p.inputAppearance().borders), plain(input.borders));
  animations[1].onFrame(.5);
  const next = p.inputAppearance();
  assert.deepEqual(Array.from(next.relief.weights), [.25, .5, 0, 0, 0, .25, 0]);
  assert.equal(next.relief.darkness, .5);
  assert.equal(appearance.inputBorderPaint(next, false, true).width, 1.25);
});

test('actual Glass keeps style edges, palette lines and the liquid optical rim distinct', () => {
  const { p, material } = page();
  assert.deepEqual(plain(p.glassBorder('music')), { width: 1, color: '#3edad9dd' });
  assert.equal(p.line(), '#13302D43');
  p.mode = '超透';
  assert.deepEqual(plain(p.glassBorder('music')), { width: 1, color: '#80ffffff' });
  p.materials = [material('music', { mode: '液体玻璃' })];
  assert.deepEqual(plain(p.glassBorder('music')), { width: 1.6, color: '#00000000' });
  assert.equal(p.glassBorder('daily').color, '#80ffffff');
  p.dark = true; p.visualStyle = 'clay';
  assert.equal(p.glassBorder('music').color, '#1aFFFFFF');
  p.visualStyle = 'neumorphism';
  assert.equal(p.glassBorder('music').color, '#21FFFFFF');
  p.visualStyle = 'brutalist';
  assert.deepEqual(plain(p.glassBorder('music')), { width: 1.8, color: '#a6F0EDF8' });
  assert.equal(p.line(), '#21F0EDF8');
});

test('actual flat frosted, clear and liquid preserve their distinct inherited Glass shadows', () => {
  const { p } = page(); const frosted = p.surfaceShadow('music'); assert.equal(frosted.radius, 18); assert.equal(frosted.offsetY, 8); assert.equal(frosted.color, '#09716386');
  assert.equal(frosted.blurStyle, 'normal');
  p.mode = '超透'; const clear = p.surfaceShadow('music'); assert.equal(clear.radius, 14); assert.equal(clear.offsetY, 4); assert.equal(clear.color, '#06716386');
  p.dark = true; assert.equal(p.surfaceShadow('music').color, '#06000000');
  p.mode = '液体玻璃'; assert.equal(p.surfaceShadow('music'), undefined);
  assert.equal(p.surfaceShadow('music', 'fluent').color, '#38000000', 'an explicit visual style still retains its cast in liquid mode');
});

test('actual recessed search and default Footer suppress only their specified outer casts', () => {
  const h = page(3); for (const style of ['neumorphism', 'paper', 'clay', 'fluent', 'brutalist', 'industrial']) {
    assert.equal(h.p.surfaceShadow('search', style), undefined);
    assert.equal(h.p.surfaceShadow('footer', style), undefined);
  }
  assert.equal(h.p.surfaceShadow('search', 'flat').radius, 18, 'Flutter flat returns inherited material before recessed style changes');
  h.p.materials = [h.material('footer', {})]; assert.equal(h.p.surfaceShadow('footer', 'clay').radius, 4);
});

test('outer casts follow the displayed material through style changes and interruptions', () => {
  const { p, nodes, animations } = page();
  p.settingsPage = '材质 / 首页引导';
  p.previewMode = () => '超透';
  p.animateGlass(() => { p.visualStyle = 'brutalist'; });
  animations[0].onFrame(.5);

  const halfway = { radius: 9, offsetX: 1.25, offsetY: 5.25, color: '#58514865', blurStyle: 'outer' };
  for (const id of ['hero', 'music', 'card:one', '']) {
    nodes.length = 0;
    p.Rim(id);
    assert.deepEqual(plain(nodes.find(n => n.type === 'GlassShadows').props.shadows), [halfway]);
  }
  const search = [{ radius: 9, offsetX: 0, offsetY: 4, color: '#09716386', blurStyle: 'normal' }];
  assert.deepEqual(plain(p.glassPaint('panel:search').shadows), search);
  assert.deepEqual(plain(p.glassPaint('panel:footer').shadows), []);
  nodes.length = 0;
  p.DraftRim();
  assert.equal(nodes.find(n => n.type === 'GlassShadows').props.shadows[0].radius, 7);

  p.animateGlass(() => { p.visualStyle = 'clay'; });
  animations[0].onFrame(.95);
  assert.deepEqual(plain(p.glassPaint('panel:hero').shadows), [halfway]);
  assert.deepEqual(plain(p.glassPaint('panel:search').shadows), search);
  animations[1].onFrame(.25);
  const casts = plain(p.glassPaint('panel:hero').shadows);
  assert.equal(casts[0].radius, 7.5);
  assert.deepEqual(casts[1], { radius: 1, offsetX: .25, offsetY: .5, color: '#21000000', blurStyle: 'outer' });
  animations[1].onFinish();
  assert.deepEqual(plain(p.glassPaint('panel:search').shadows), []);
  assert.deepEqual(plain(p.glassPaint('panel:hero').shadows),
    [plain(p.surfaceHighlight()), plain(p.surfaceShadow())]);
});

test('actual normal Glass has no extra relief Canvas; search retains its real shared inset', () => {
  for (const style of appearance.visualStyles) {
    const h = page(); h.p.visualStyle = style;
    for (const id of ['navigation', 'hero', 'appearance', 'daily', 'music', 'quick-capture', 'summary', 'query-status', 'card:one', '']) {
      h.nodes.length = 0; h.p.Rim(id);
      assert.deepEqual(h.nodes.map(n => n.type), ['Stack', 'GlassShadows', 'GlassMaterialRim'], `${id} ${style}: ordinary Glass uses only its prescribed material layers`);
      assert.equal(h.nodes[2].props.intensity, 0);
    }
    h.nodes.length = 0; h.p.materials = [h.material('search', { radius: 6, depth: .4 })]; h.p.Rim('search', 12);
    assert.deepEqual(h.nodes.map(n => n.type), ['Stack', 'GlassShadows', 'RecessedGlassRelief', 'GlassMaterialRim']);
    const inset = h.nodes[2].props; assert.equal(inset.depthMultiplier, -1); assert.equal(inset.frame.depth, .4);
    assert.equal(inset.radius, 3.6); assert.equal(inset.frame.surface, h.p.surface());
  }
});

test('pending and failed queries use the same measured, nonblocking Glass layers as an empty result', () => {
  const h = page(); h.p.mode = '液体玻璃'; h.p.visualStyle = 'neumorphism';
  const workspace = source.slice(source.indexOf('  WorkspaceStatus() {'), source.indexOf('  // The dock and its top gap'));
  for (const id of ['query-status', 'empty']) {
    assert.ok(workspace.includes(".overlay(this.Rim('" + id + "', 20))"));
    assert.ok(workspace.includes("this.rememberSurface('" + id + "', 20, area)"));
    h.nodes.length = 0;
    h.p.surfaceAreas[id + ':20'] = [449, 160];
    h.p.Rim(id, 20);
    const [stack, shadows, rim] = h.nodes;
    assert.equal(stack.attributes.hitTestBehavior[0], 'transparent');
    assert.equal(shadows.props.panelWidth, 449);
    assert.equal(shadows.props.panelHeight, 160);
    assert.ok(shadows.props.shadows.length);
    assert.equal(rim.props.intensity, 1);
  }
});

test('material choices paint Flutter inset or edge only, including depth and disabled contrast', () => {
  const relief = path.join(path.dirname(file), 'RecessedGlassRelief.ets');
  const body = fs.readFileSync(relief, 'utf8');
  const code = body.slice(body.indexOf('  private color('), body.indexOf('  private cast('));
  const out = {};
  vm.runInNewContext(compile('export class Choice {\n' + code + '\n}', relief), { exports: out });
  const calls = [];
  const choice = Object.assign(new out.Choice(), {
    ctx: { width: 95, height: 40, clearRect: () => { calls.length = 0; } },
    paintOutset: 0, style: 'neumorphism', controlEnabled: true, depth: 1,
    choiceSelected: true, dark: false,
    inset: (...args) => calls.push(['inset', ...args]), edge: (...args) => calls.push(['edge', ...args]),
  });
  choice.draw();
  assert.deepEqual(calls, [['inset', 'rgba(0,0,0,0.22)', 'rgba(255,255,255,0.72)', 1.5, 3]]);
  choice.choiceSelected = false;
  choice.draw();
  assert.deepEqual(calls, [['edge', 1.2, 'rgba(255,255,255,0.75)', 'rgba(0,0,0,0.22)', 1.2]]);
  choice.depth = 2; choice.dark = true; choice.controlEnabled = false;
  choice.draw();
  assert.deepEqual(calls, [['edge', 2.4, 'rgba(255,255,255,' + .18 * .38 + ')', 'rgba(0,0,0,' + .48 * .38 + ')', 2.4]]);
  choice.choiceSelected = true; choice.depth = .5;
  choice.draw();
  assert.deepEqual(calls, [['inset', 'rgba(0,0,0,' + .48 * .19 + ')', 'rgba(255,255,255,' + .14 * .19 + ')', .75, 3]]);
  for (const depth of [0, -1, NaN, Infinity]) {
    choice.depth = depth; choice.draw(); assert.deepEqual(calls, []);
  }
  choice.depth = 1; choice.style = 'flat'; choice.draw(); assert.deepEqual(calls, []);
});

test('actual Liquid rim remains optical and Footer/preview keep their separate material guards', () => {
  const h = page(); h.p.mode = '液体玻璃'; h.p.Rim('music', 22); assert.equal(h.nodes[2].props.intensity, 1);
  h.nodes.length = 0; h.p.Rim('footer', 14); assert.equal(h.nodes[2].props.intensity, 0);
  h.p.materials = [h.material('footer', {})]; h.nodes.length = 0; h.p.Rim('footer', 14); assert.equal(h.nodes[2].props.intensity, 1);
  h.nodes.length = 0; h.p.DraftRim(); assert.equal(h.nodes[2].props.intensity, 1);
  h.p.mode = '磨砂'; h.nodes.length = 0; h.p.DraftRim(); assert.equal(h.nodes[2].props.intensity, 0);
});

test('rim overlays pass through input with static and interactive optics', () => {
  const h = page();
  h.p.mode = '液体玻璃';
  h.p.Rim('hero', 23);
  assert.equal(h.nodes[2].props.motion, true);
  assert.deepEqual(plain(h.nodes[0].attributes.hitTestBehavior), ['transparent']);
  for (const [flag, value] of [['textureMotionReduced', true], ['foreground', false], ['settingsTransitionBusy', true]]) {
    const next = page();
    next.p.mode = '液体玻璃'; next.p[flag] = value;
    next.p.Rim('hero', 23);
    assert.equal(next.nodes[2].props.motion, false);
    assert.deepEqual(plain(next.nodes[0].attributes.hitTestBehavior), ['transparent']);
  }
  h.nodes.length = 0; h.p.Rim('corner-tips', 16);
  assert.equal(h.nodes[2].props.intensity, 0);
  assert.deepEqual(plain(h.nodes[0].attributes.hitTestBehavior), ['transparent']);
});

test('readable dialogs inherit the solid canvas color and preserve per-mode opacity', () => {
  const { p, material } = page();
  p.canvasBackground = '纯色'; p.solid = '#E5DEF0';
  assert.deepEqual(plain(p.dialogGradient().colors), [['#c2E5DEF0', 0], ['#c2E5DEF0', .5], ['#c2E5DEF0', 1]]);
  assert.deepEqual(plain(p.gradient('hero').colors), [['#c2FFFFFF', 0], ['#c2FFFFFF', .5], ['#c2FFFFFF', 1]]);
  p.mode = '超透';
  assert.deepEqual(plain(p.dialogGradient().colors), [['#dbE5DEF0', 0], ['#d4E5DEF0', .5], ['#ccE5DEF0', 1]]);
  p.mode = '液体玻璃';
  assert.deepEqual(plain(p.dialogGradient().colors), [['#e0E5DEF0', 0], ['#d1E5DEF0', .5], ['#e0E5DEF0', 1]]);
  p.solid = ''; p.mode = '磨砂';
  assert.deepEqual(plain(p.dialogGradient().colors), [['#c2F9F8FC', 0], ['#c2F9F8FC', .5], ['#c2F9F8FC', 1]]);
  p.canvasBackground = '纹理';
  assert.deepEqual(plain(p.dialogGradient().colors), [['#c2FFFFFF', 0], ['#c2FFFFFF', .5], ['#c2FFFFFF', 1]]);
  const local = material('sample', { opacity: 15, color: '#123456' });
  assert.deepEqual(plain(p.materialGradient(local, '超透', true).colors), [['#cc123456', 0], ['#cc123456', .5], ['#cc123456', 1]]);
  assert.deepEqual(plain(p.materialGradient(local, '超透').colors), [['#26123456', 0], ['#26123456', .5], ['#26123456', 1]]);
});

test('folding makes room for four detail actions without shrinking their hit areas', () => {
  const { p } = page();
  p.viewportWidth = 1008 / (460 / 160);
  assert.equal(p.compactStudioDialog(), true);
  const compact = plain(p.studioActionPadding());
  assert.deepEqual(compact, { left: 10, right: 10 });
  assert.deepEqual(plain(p.studioActionPadding(22)), compact);
  // Native button text widths in vp on the folded Chinese fixture, rounded up.
  const required = (widths, padding) => widths.reduce(
    (total, width) => total + Math.max(48, width + padding.left + padding.right), 8 * (widths.length - 1));
  const available = p.studioDialogWidth(460) - 2 * (24 + 1);
  assert.ok(required([51, 24, 24, 24], compact) <= available);
  assert.ok(required([40, 48, 48], compact) <= available);
  p.viewportWidth = 400;
  assert.equal(p.compactStudioDialog(), false);
  assert.deepEqual(plain(p.studioActionPadding()), { left: 16, right: 16 });
  assert.deepEqual(plain(p.studioActionPadding(22)), { left: 22, right: 22 });
  assert.ok(required([51, 24, 24, 24], p.studioActionPadding()) > available);
  assert.ok(required([51, 24, 24, 24], p.studioActionPadding()) <= p.studioDialogWidth(460) - 50);
});

test('studio dialogs use the reference viewport insets and dim texture backgrounds less', () => {
  const { p, nodes } = page();
  p.viewportWidth = 440; p.viewportHeight = 674;
  assert.equal(p.studioDialogWidth(460), 400);
  assert.equal(p.studioDialogWidth(820), 400);
  assert.equal(p.studioDialogHeight(), 634);
  assert.equal(p.studioBarrierColor(), '#33000000');
  p.viewportWidth = 1107; p.viewportHeight = 1000; p.canvasBackground = '纹理';
  assert.equal(p.studioDialogWidth(460), 460);
  assert.equal(p.studioDialogWidth(820), 820);
  assert.equal(p.studioDialogHeight(), 760);
  assert.equal(p.studioBarrierColor(), '#1f000000');
  for (const id of ['card-detail', 'texture-link-surface']) {
    assert.ok(source.includes(`.studioSurface().overlay(this.Rim('', 28, '${id}'))`));
  }
  const layers = [];
  p.Rim = (material, radius, panel) => { layers.push(['rim', material, radius, panel]); return panel; };
  p.EditorContents = owner => layers.push(['inputs', owner]);
  p.Editor('test-editor');
  assert.deepEqual(layers, [['inputs', 'test-editor'], ['rim', '', 28, 'studio-editor']]);
  assert.deepEqual(plain(nodes[0].attributes.width), [820]);
  assert.deepEqual(plain(nodes[0].attributes.constraintSize), [{ maxHeight: 760 }]);
  assert.equal(nodes[0].attributes.height, undefined);
  assert.deepEqual(plain(nodes[0].attributes.studioSurface), []);
  assert.deepEqual(plain(nodes[0].attributes.overlay), ['studio-editor']);
});

test('studio dialog rims are overlays of the measured surface and fullscreen media omits its rim', () => {
  for (const [panel, radius] of [
    ['color-compass-panel', 28], ['draft-list-panel', 24], ['draft-review-panel', 28],
    ['draft-history-panel', 28], ['draft-handoff-panel', 28], ['editor-save-recovery-panel', 28],
    ['import-decisions-panel', 28], ['studio-editor', 28]
  ]) {
    assert.ok(source.includes(`.overlay(this.Rim('', ${radius}, '${panel}'))`), panel);
    assert.ok(source.includes(`this.rememberSurface('${panel}', ${radius}, area)`), panel);
  }
  assert.ok(source.includes(".overlay(this.Rim('', 28, panelId)).onClick"));
  assert.ok(source.includes(".overlay(this.Rim('', 28, 'attachment-preview-panel', !this.mediaFullscreen))"));
  const { p, nodes } = page();
  p.surfaceAreas['attachment-preview-panel:28'] = [460, 520];
  p.Rim('', 28, 'attachment-preview-panel');
  assert.deepEqual(plain(nodes[0].attributes.width), [460]);
  assert.deepEqual(plain(nodes[0].attributes.height), [520]);
  assert.equal(nodes[2].type, 'GlassMaterialRim');
  nodes.length = 0;
  p.Rim('', 28, 'attachment-preview-panel', false);
  assert.equal(nodes.length, 1);
  assert.deepEqual(plain(nodes[0].attributes.width), [0]);
  assert.deepEqual(plain(nodes[0].attributes.height), [0]);
  assert.deepEqual(plain(nodes[0].attributes.hitTestBehavior), ['transparent']);
});

test('only the focused field of the current editor gets the accented border', () => {
  const { p } = page();
  p.editorFocusIntent = 0;
  p.editorFieldFocus = null;
  p.ownsEditorView = owner => owner === 'new';
  const focus = [];
  p.focusDraftField = name => focus.push(['focus', name]);
  p.blurDraftField = name => focus.push(['blur', name]);
  const border = (owner, name) => appearance.inputBorderPaint(p.inputAppearance(), p.editorFieldFocused(owner, name), true);
  assert.equal(border('new', 'title').color, p.line());
  p.leaseFocusChanged('old', 'title', true);
  assert.equal(border('new', 'title').color, p.line());
  p.leaseFocusChanged('new', 'title', true);
  assert.equal(border('new', 'title').color, p.accent());
  assert.equal(border('old', 'title').color, p.line());
  p.leaseFocusChanged('old', 'title', false);
  assert.equal(border('new', 'title').color, p.accent());
  p.leaseFocusChanged('new', 'hypothesis', true);
  p.leaseFocusChanged('new', 'title', false);
  assert.equal(border('new', 'hypothesis').color, p.accent());
  assert.equal(border('new', 'title').color, p.line());
  p.leaseFocusChanged('new', 'hypothesis', false);
  assert.equal(border('new', 'hypothesis').color, p.line());
  assert.deepEqual(focus, [['focus', 'title'], ['focus', 'hypothesis'], ['blur', 'title'], ['blur', 'hypothesis']]);
});

test('shared liquid canvas has a tint and blur behind content only on opaque backgrounds', () => {
  const h = page(3);
  assert.match(source, /if \(!this\.themeOverridesMaterials\(\) && this\.canvasLiquid\) \{ this\.CanvasGlass\(\) \}[\s\S]*?SettingsPageTransition\(/);
  h.p.visualStyle = 'brutalist'; h.p.radius = 2; h.p.mode = '超透';
  for (const background of ['默认', '纯色', '纹理', '透明']) {
    h.nodes.length = 0;
    h.p.canvasBackground = background;
    h.p.CanvasGlass();
    const transparent = background === '透明';
    assert.deepEqual(h.nodes.map(n => n.type), transparent ? ['Stack', 'GlassRim'] : ['Stack', 'Rect', 'GlassRim']);
    assert.deepEqual(plain(h.nodes[0].attributes), {
      width: ['100%'], height: ['100%'], borderRadius: [20], clip: [true], hitTestBehavior: ['none']
    });
    assert.deepEqual(plain(h.nodes.at(-1).props), { dark: false, radius: 20 });
    if (!transparent) {
      assert.deepEqual(plain(h.nodes[1].attributes.backdropBlur), [(15 - .5) / .57735]);
      assert.deepEqual(plain(h.nodes[1].attributes.linearGradient[0].colors), [['#40FFFFFF', 0], ['#17FFFFFF', .5], ['#2eFFFFFF', 1]]);
      assert.deepEqual(plain(h.nodes[1].attributes.hitTestBehavior), ['none']);
    }
  }
});

test('shared backdrop blur converts logical sigma at the renderer boundary', () => {
  for (const density of [2.875, 3]) {
    const { p, pxCalls } = page(density);
    const values = [0, .1, 1, 5, 11.5, 22, 40];
    assert.deepEqual(values.map(value => p.backdropRadius(value)), [0, 0,
      ...values.slice(2).map(value => (value * density - .5) / .57735)]);
    assert.deepEqual(pxCalls, values);
  }
});

test('canvas artwork fades only during a live motion-enabled switch outside refraction and color preview', () => {
  const { p } = page();
  Object.assign(p, { ready: true, pageAlive: true, foreground: true, settingsTransitionBusy: false,
    textureMotionReduced: false, canvasLiquid: false, colorCompass: undefined });
  assert.equal(p.artworkDuration(), 360);
  for (const [key, value] of Object.entries({ready: false, pageAlive: false, foreground: false,
    settingsTransitionBusy: true, textureMotionReduced: true, canvasLiquid: true, colorCompass: { target: 'solid' }})) {
    const old = p[key]; p[key] = value;
    assert.equal(p.artworkDuration(), 0, key); p[key] = old;
  }
});

test('canvas refraction follows decoded images and the current presented GIF or video frame', () => {
  const { p } = page();
  assert.equal(p.canvasRefractionKey(), '');
  p.canvasLiquid = true;
  const ambient = p.canvasRefractionKey();
  assert.ok(ambient);
  p.mode = '超透';
  assert.notEqual(p.canvasRefractionKey(), ambient);
  p.canvasBackground = '纹理';
  assert.ok(p.canvasRefractionKey(), 'procedural paper is available');
  const paper = p.canvasRefractionKey();
  p.ink = () => '#2C4831';
  assert.notEqual(p.canvasRefractionKey(), paper, 'changing only the theme ink must replace the grain sample');
  p.textureCanvas = { token: 2, kind: 'image' };
  p.textureImageReady = 1;
  assert.equal(p.canvasRefractionKey(), '', 'a previous image cannot authorize its replacement');
  p.textureImageReady = 2;
  assert.ok(p.canvasRefractionKey());
  p.foreground = false;
  assert.equal(p.canvasRefractionKey(), '');
  p.foreground = true;
  p.textureCanvas = { token: 3, kind: 'gif' };
  assert.equal(p.canvasRefractionKey(), '', 'the GIF has not presented its first frame');
  p.textureImageReady = 3;
  const gif = p.canvasRefractionKey();
  assert.ok(gif);
  p.textureCanvas = { token: 4, kind: 'video' };
  p.textureVideoView = { token: 2, frame: true };
  assert.equal(p.canvasRefractionKey(), '', 'a retired video cannot authorize a replacement');
  p.textureVideoView = { token: 4, frame: false };
  assert.equal(p.canvasRefractionKey(), '', 'the current video has not presented a frame');
  p.textureVideoView.frame = true;
  assert.ok(p.canvasRefractionKey());
  assert.notEqual(p.canvasRefractionKey(), gif);
  p.canvasBackground = '透明';
  assert.equal(p.canvasRefractionKey(), '');
  p.canvasBackground = '默认';
  p.themeOverridesMaterials = () => true;
  assert.equal(p.canvasRefractionKey(), '');
});

test('frosted outline uses the same default and chosen solid canvas colors as the backdrop', () => {
  const { p } = page();
  p.canvasBackground = '纯色';
  assert.equal(p.glassBorder().color, '#3ed5d3db');
  p.solid = '#E5DEF0';
  assert.equal(p.glassBorder().color, '#3ec4bed1');
});

function canvasArtwork() {
  const file = path.resolve(__dirname, '../entry/src/main/ets/pages/StudioArtwork.ets');
  const art = fs.readFileSync(file, 'utf8');
  const colors = art.slice(art.indexOf('function canvasColor'), art.indexOf('// Design geometry'));
  const grain = art.slice(art.indexOf('class PaperGrain'), art.indexOf('@Component\nexport struct PaperBackdrop'))
    .replace('class PaperGrain', 'export class PaperGrain');
  const logic = ['AmbientBackdrop', 'IdeaOrb', 'PaperBackdrop'].map(name => {
    const start = art.indexOf('export struct ' + name);
    return art.slice(start, art.indexOf('  build() {', start)).replace('export struct', 'export class')
      .replace(/@Prop |@Watch\('[^']+'\) /g, '') + '}';
  }).join('\n');
  class Drawing {
    width = 400;
    height = 600;
    fills = [];
    strokes = [];
    gradients = [];
    filter = 'none';
    saved = [];
    clearRect() { this.fills.length = 0; this.strokes.length = 0; this.gradients.length = 0; }
    gradient(kind, coordinates) {
      const stops = [];
      this.gradients.push({ kind, coordinates, stops });
      return { addColorStop: (offset, color) => stops.push([offset, color]), stops };
    }
    createRadialGradient(...args) { return this.gradient('radial', args); }
    createConicGradient(...args) { return this.gradient('conic', args); }
    save() { this.saved.push(this.filter); }
    restore() { this.filter = this.saved.pop(); }
    translate() {}
    rotate() {}
    beginPath() {}
    moveTo(x, y) { this.from = [x, y]; }
    lineTo() {}
    bezierCurveTo() {}
    arc(...circle) { (this.arcs ??= []).push([this.from, ...circle]); }
    ellipse() {}
    fill() { this.fills.push({ style: this.fillStyle, filter: this.filter }); }
    stroke() { this.strokes.push({ style: this.strokeStyle, width: this.lineWidth }); }
  }
  const exports = {};
  vm.runInNewContext(compile(colors + grain + logic, file), {
    exports, ...appearance, CanvasRenderingContext2D: Drawing, RenderingContextSettings: class {}
  });
  return exports;
}

test('paper jitter matches the first 100000 triples of Dart VM Random(19)', () => {
  const { PaperGrain } = canvasArtwork(), sequence = new PaperGrain();
  const samples = Buffer.alloc(300000 * 8);
  for (let i = 0; i < samples.length; i += 8) samples.writeDoubleLE(sequence.next(), i);
  // Dart 3.12 VM, Float64List filled in order with Random(19).nextDouble().
  assert.equal(require('node:crypto').createHash('sha256').update(samples).digest('hex'),
    '99f689760c9b0f8030a49ab39ce595f48dddcea66c933c1488e6e18cf3e60488');
});

test('paper uses independent round grains on a seven vp grid, repeats after resize and follows theme ink', () => {
  const { PaperBackdrop } = canvasArtwork(), art = new PaperBackdrop();
  const c = art.ctx;
  c.width = 32; c.height = 18;
  art.draw();
  assert.equal(c.arcs.length, 15);
  assert.equal(c.fills.length, 3);
  assert.equal(c.fills[0].style, 'rgba(48,45,67,0.085)');
  const first = c.arcs;
  for (const [i, [from, x, y, r, start, end]] of first.entries()) {
    const left = 2 + i % 5 * 7, top = 2 + Math.floor(i / 5) * 7;
    assert.ok(x >= left && x < left + 2 && y >= top && y < top + 2);
    assert.ok(r >= .45 && r < .70);
    assert.deepEqual(from, [x + r, y]);
    assert.deepEqual([start, end], [0, 2 * Math.PI]);
  }
  assert.equal(new Set(first.map(dot => dot[3])).size, 15);
  c.width = 22; c.arcs = []; art.draw(); assert.equal(c.arcs.length, 9);
  c.width = 32; c.arcs = []; art.dark = true; art.ink = '#CCD0F0'; art.draw();
  assert.deepEqual(c.arcs, first);
  assert.equal(c.fills[0].style, 'rgba(204,208,240,0.075)');
});

test('ambient canvas repaints palette glows and uses the Flutter line alpha for clear glass', () => {
  const { AmbientBackdrop } = canvasArtwork();
  const canvas = new AmbientBackdrop();
  canvas.paint();
  assert.equal(canvas.ctx.gradients[0].stops[0][1], 'rgba(196,172,238,0.42)');
  assert.equal(canvas.ctx.gradients[0].stops[1][1], 'rgba(196,172,238,0)');
  assert.deepEqual(canvas.ctx.strokes, Array.from({ length: 5 }, () => ({ width: 1, style: 'rgba(118,98,186,0.045)' })));
  Object.assign(canvas, { dark: true, clear: true, themeColor: '#005532', toneGray: 0, accent: '#A3E7C2' });
  canvas.paint();
  assert.equal(canvas.ctx.gradients[0].stops[0][1], 'rgba(78,120,125,0.25)');
  assert.equal(canvas.ctx.strokes[0].style, 'rgba(163,231,194,0.1)');
  canvas.toneGray = 100;
  canvas.paint();
  assert.equal(canvas.ctx.gradients[0].stops[0][1], 'rgba(111,111,111,0.25)');
});

test('overview artwork uses one closed sweep per ring and a blurred filled shadow', () => {
  const { IdeaOrb } = canvasArtwork();
  const orb = new IdeaOrb();
  orb.paint();
  assert.equal(orb.ctx.strokes.length, 50);
  assert.deepEqual(orb.ctx.fills, [{ style: 'rgba(112,98,131,0.15)', filter: 'blur(21px)' }]);
  assert.equal(orb.ctx.filter, 'none');
  const gradients = orb.ctx.gradients;
  assert.equal(gradients.length, 48);
  assert.deepEqual(gradients[0].coordinates, [0, 0, -10]);
  assert.deepEqual(gradients[47].coordinates, [.7, 0, 13]);
  assert.deepEqual(gradients[0].stops, [[0, 'rgba(229,219,240,0.65)'], [.2, 'rgba(150,124,175,0.48)'],
    [.4, 'rgba(216,228,220,0.83)'], [.6, 'rgba(255,255,255,0.94)'], [.8, 'rgba(177,161,202,0.6)'], [1, 'rgba(229,219,240,0.65)']]);
  orb.themeColor = '#005532'; orb.accent = '#005532';
  orb.paint();
  assert.equal(gradients[0].stops[0][1], 'rgba(92,139,126,0.65)');
  assert.equal(orb.ctx.strokes.at(-1).style, 'rgba(0,85,50,0.5)');
});

function opticalRim() {
  const artPath = path.resolve(__dirname, '../entry/src/main/ets/pages/StudioArtwork.ets');
  const art = fs.readFileSync(artPath, 'utf8');
  const start = art.indexOf('export struct GlassRim');
  const logic = art.slice(start, art.indexOf('  build() {', start)).replace('export struct', 'export class')
    .replace(/@Prop |@Watch\('[^']+'\) /g, '') + '}';
  const timers = new Map(), animators = [], exports = {};
  let timer = 0;
  class Drawing {
    width = 200;
    height = 100;
    gradients = [];
    strokes = [];
    clearRect() { this.gradients.length = 0; this.strokes.length = 0; }
    createLinearGradient(...coordinates) {
      const stops = [];
      this.gradients.push({ coordinates, stops });
      return { addColorStop: (stop, color) => stops.push([stop, color]) };
    }
    stroke() { this.strokes.push(this.lineWidth); }
    beginPath() {}
    moveTo() {}
    lineTo() {}
    arcTo() {}
    closePath() {}
  }
  const MouseAction = { Move: 1, Press: 2 }, MouseButton = { Left: 1, Right: 2 };
  const TouchType = { Down: 1, Cancel: 2 }, SourceType = { Mouse: 1, TouchScreen: 2 };
  vm.runInNewContext(compile(logic, artPath), { exports, CanvasRenderingContext2D: Drawing, RenderingContextSettings: class {},
    MouseAction, MouseButton, TouchType, SourceType,
    setTimeout(callback) { timers.set(++timer, callback); return timer; },
    clearTimeout(handle) { timers.delete(handle); }
  });
  const rim = new exports.GlassRim();
  rim.canvasReady = true;
  rim.interactive = true;
  rim.getUIContext = () => ({ createAnimator(config) {
    const a = { config, play() {}, cancel() { this.onCancel?.(); } };
    animators.push(a); return a;
  } });
  function draw() { const pending = [...timers.values()]; timers.clear(); pending.forEach(callback => callback()); }
  return { rim, draw, timers, animators, MouseAction, MouseButton, TouchType, SourceType };
}

test('liquid rim repositions both gradients and preserves the three designed strokes', () => {
  const h = opticalRim();
  h.rim.mouse({ action: h.MouseAction.Move, x: 20, y: 15 });
  h.rim.mouse({ action: h.MouseAction.Move, x: 180, y: 85 });
  assert.equal(h.timers.size, 1, 'pointer moves coalesce to one redraw');
  h.draw();
  assert.deepEqual(h.rim.ctx.strokes, [1.6, 3, .65]);
  const [outer, inner] = h.rim.ctx.gradients;
  const round = values => plain(values).map(value => Math.round(value * 100) / 100);
  assert.deepEqual(round(outer.coordinates), [179.36, 84.44, 20.64, 15.56]);
  assert.deepEqual(round(inner.coordinates), [179.36, 84.44, 100, 50]);
  h.rim.interactive = false;
  h.rim.motionChanged();
  h.draw();
  assert.equal(h.rim.lightX, -.65); assert.equal(h.rim.lightY, -.8);
  h.rim.mouse({ action: h.MouseAction.Move, x: 180, y: 85 });
  assert.equal(h.timers.size, 0);
});

test('primary input pulses for 180 then 320 ms and retires callbacks when the rim disappears', () => {
  const h = opticalRim();
  h.rim.mouse({ action: h.MouseAction.Press, button: h.MouseButton.Right, x: 20, y: 15 });
  assert.equal(h.animators.length, 0);
  h.rim.touch({ type: h.TouchType.Down, source: h.SourceType.Mouse, changedTouches: [{ x: 20, y: 15 }] });
  assert.equal(h.animators.length, 0, 'synthesized mouse touch does not start a duplicate pulse');
  h.rim.touch({ type: h.TouchType.Down, source: h.SourceType.TouchScreen, changedTouches: [{ x: 20, y: 15 }] });
  assert.equal(h.animators[0].config.duration, 180);
  h.animators[0].onFrame(1); h.draw();
  assert.equal(h.rim.ctx.gradients[0].stops[0][1], 'rgba(255,255,255,1)');
  h.animators[0].onFinish();
  assert.equal(h.animators[1].config.duration, 320);
  h.animators[1].onFrame(.4);
  h.rim.aboutToDisappear();
  h.animators[1].onFrame(.9); h.animators[1].onFinish();
  assert.equal(h.rim.press, 0);
  assert.equal(h.timers.size, 0);
});

test('actual music inner uses global Appearance while outer material keeps local radius and depth', () => {
  const h = page(); h.p.visualStyle = 'clay'; h.p.styleDepth = .4; h.p.radius = 20;
  h.p.materials = [h.material('music', { radius: 2, depth: 2, mode: '超透' })]; h.p.MusicPanel();
  const music = h.nodes.find(n => n.type === 'MusicPanelContent'); assert.ok(music);
  assert.equal(music.props.depth, .4); assert.equal(music.props.radiusScale, 1.3);
  assert.equal(music.attributes.borderRadius[0], 2.2); assert.equal(music.props.surface, h.p.surface());
  assert.equal(h.p.depthFor('music'), 2, 'local outer depth is preserved');
  assert.equal(music.attributes.shadow, undefined);
  h.p.Rim('music', 22);
  assert.equal(h.nodes.find(n => n.type === 'GlassShadows').props.shadows[1].offsetY, 4);
});

test('actual candidate material preview passes its own mode instead of the saved global mode', () => {
  const { p, nodes } = page(3); assert.equal(p.mode, '磨砂');
  assert.equal(p.surfaceShadow('', 'flat', 1, '液体玻璃'), undefined);
  assert.equal(p.surfaceShadow('', 'flat', 1, '超透').radius, 14);
  assert.equal(p.surfaceShadow('', 'flat', 1, '磨砂').radius, 18); assert.equal(p.mode, '磨砂');
  p.previewMode = () => '超透'; p.DraftRim();
  assert.equal(nodes.find(n => n.type === 'GlassShadows').props.shadows[0].radius, 14);
});

test('style samples keep the seven Flutter glyphs, outlines and casts', () => {
  const file = path.resolve(__dirname, '../entry/src/main/ets/pages/VisualStyleSwatch.ets');
  const text = fs.readFileSync(file, 'utf8');
  const module = {};
  vm.runInNewContext(compile(text.slice(text.indexOf('export interface'), text.indexOf('@Component')), file),
    { exports: module, ...appearance });
  const tokens = { background: '#F9F8FC', surface: '#FFFFFF', ink: '#302D43', muted: '#777184',
    accent: '#7662BA', line: '#13302D43', dark: false, inheritedRadius: 8 };
  const style = name => module.styleSwatchPaint(name, tokens);
  assert.deepEqual(plain(appearance.visualStyles.map(name => [style(name).icon, style(name).radius, style(name).border])),
    [[0xe0b7, 8, 1], [0xf157, 8, 0], [0xee93, 0, 1], [0xe163, 13, 0], [0xf02c3, 7, 1], [0xe1ae, 0, 2], [0xf36e, 2, 1.5]]);
  assert.deepEqual(plain(style('neumorphism').shadows.map(s => [s.offsetX, s.offsetY, s.radius])), [[3, 3, 5], [-3, -3, 5]]);
  assert.notEqual(style('fluent').fill, style('fluent').end);
  assert.equal(style('industrial').line, tokens.muted);
  assert.equal(style('brutalist').shadows[0].color, tokens.accent);
});

test('signed control relief reverses from the displayed depth and respects reduced motion', () => {
  const file = path.resolve(__dirname, '../entry/src/main/ets/pages/SurfaceRelief.ets');
  const text = fs.readFileSync(file, 'utf8');
  const methods = text.slice(text.indexOf('const paintOutset'), text.indexOf('\n  build()'))
    .replace('@Component\nexport struct', 'export class').replace(/@(?:Prop|State|Watch\('[^']+'\)) /g, '');
  const module = {}, frames = [];
  vm.runInNewContext(compile(methods + '\n}', file), { exports: module, ...appearance,
    curves: { cubicBezierCurve(...controls) { assert.deepEqual(controls, [.215, .61, .355, 1]); return { interpolate: t => t }; } } });
  const view = new module.SurfaceRelief();
  view.getUIContext = () => ({ createAnimator(config) {
    const result = { config, play() {}, cancel() { this.onCancel(); } };
    frames.push(result);
    return result;
  } });
  const relief = depth => appearance.reliefFrame('neumorphism', depth, false, '#FFFFFF');
  view.frame = relief(.55); view.radius = 13; view.aboutToAppear();
  view.frame = relief(-.55); view.sync();
  assert.equal(frames[0].config.duration, 160);
  frames[0].onFrame(.75);
  assert.ok(view.displayed.depth < 0);
  const current = view.displayed.depth;
  view.frame = relief(.7); view.sync();
  assert.equal(view.displayed.depth, current);
  frames[0].onFrame(1); assert.equal(view.displayed.depth, current);
  frames[1].onFrame(.2);
  view.animate = false; view.sync();
  assert.equal(view.displayed.depth, .7);
  frames[1].onFrame(.95); assert.equal(view.displayed.depth, .7);
  view.aboutToDisappear();
});
