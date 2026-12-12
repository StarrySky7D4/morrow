// Windows test.58 IdeaMarkdown + flutter_markdown_plus 1.0.12 + Material 3.
// Exercise the ArkTS style model and the Runs builder without a display.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const read = file => fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets', file), 'utf8');
function compile(source, globals = {}) {
  const exports = {};
  const result = ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 },
    reportDiagnostics: true,
  });
  assert.deepEqual(result.diagnostics.map(d => d.messageText), []);
  vm.runInNewContext(result.outputText, { exports, ...globals });
  return exports;
}
const styles = compile(read('model/MarkdownPreviewStyle.ets'));
const preview = read('pages/MarkdownPreview.ets');
const style = (kind, level = 0, quote = 0) => styles.markdownBlockStyle({ kind, level, quote });
const metrics = s => [s.size, s.weight, Number(s.lineHeight.toFixed(2)), s.letterSpacing];

test('all six headings inherit their own Material struts and tracking, distinct from paragraph spacing', () => {
  assert.deepEqual(metrics(style('paragraph')), [13, 400, 23.4, .25]);
  assert.deepEqual(metrics(style('heading', 1)), [25, 700, 33.25, 0]);
  assert.deepEqual(metrics(style('heading', 2)), [21, 600, 26.67, 0]);
  assert.deepEqual(metrics(style('heading', 3)), [16, 500, 24, .15]);
  for (const level of [4, 5, 6]) assert.deepEqual(metrics(style('heading', level)), [16, 400, 24, .5]);
});

test('quotes and table bodies use bodyMedium, and only unaligned headers default to center', () => {
  assert.deepEqual(metrics(style('paragraph', 0, 2)), [13, 400, 18.59, .25]);
  assert.deepEqual(metrics(styles.markdownBody), [13, 400, 18.59, .25]);
  assert.deepEqual(metrics(styles.markdownTableHead), [13, 600, 18.59, .25]);
  for (const header of [false, true]) {
    for (const align of ['left', 'center', 'right']) assert.equal(styles.markdownCellAlignment(align, header), align);
    for (const align of ['none', undefined]) assert.equal(styles.markdownCellAlignment(align, header), header ? 'center' : 'left');
  }
});

test('code uses a monospace strut and drops only the fence newline without mutating runs', () => {
  assert.deepEqual(metrics(style('code', 0, 1)), [12, 400, 17.16, .25]);
  const runs = [{ text: '  a\n\n' }, { text: 'b  \n\n' }];
  assert.equal(styles.markdownCodeText(runs), '  a\n\nb  \n');
  assert.equal(runs[1].text, 'b  \n\n');
  assert.equal(styles.markdownCodeText([{ text: '  x  ' }]), '  x  ');
  assert.equal(styles.markdownCodeText([]), '');
});

test('Runs keeps one line height across emphasis, inline code, and guarded links', () => {
  // Convert the Text child block to a callback. Record the actual modifiers
  // passed to Text/Span rather than simulating glyph layout or selection.
  const start = preview.indexOf('  Runs(');
  const end = preview.indexOf('  @Builder', start);
  assert.ok(start > 0 && end > start);
  const runs = preview.slice(start, end).replace('Text() {', 'Text(() => {').replace('}.fontSize(', '}).fontSize(');
  const text = {}, spans = [], opened = [];
  const record = target => new Proxy(target, {
    get: (obj, name, self) => value => { obj[name] = value; return self; },
  });
  const { Preview } = compile('export class Preview {' + runs + '}', {
    ...styles, FontStyle: { Normal: 0, Italic: 1 }, TextDecorationType: { Underline: 1, None: 0 },
    Text: children => { children(); return record(text); },
    Span: value => { const span = { value }; spans.push(span); return record(span); },
    ForEach: (items, build) => items.forEach(build),
  });
  const page = Object.assign(new Preview(), { family: 'Reader', ink: 'ink', accent: 'accent', openLink: url => opened.push(url) });
  page.Runs([
    { text: '标题', href: '' }, { text: 'bold', bold: true, href: '' }, { text: 'code', code: true, href: '' },
    { text: 'attachment', href: 'attachment:file' }, { text: 'link', href: 'https://example.com' },
  ], style('heading', 2), 'center');
  assert.equal(text.lineHeight, 21 * 1.27);
  assert.equal(text.textAlign, 'center');
  assert.deepEqual(spans.map(span => span.fontWeight), [600, 700, 400, 600, 600]);
  assert.deepEqual([spans[2].fontSize, spans[2].fontFamily, spans[2].fontColor], [12, 'monospace', 'accent']);
  for (const span of spans) span.onClick();
  assert.deepEqual(opened, ['https://example.com']);
});
