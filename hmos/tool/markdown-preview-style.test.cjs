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

test('short tables share the actual reader width, including after resizing a second table', () => {
  const start = preview.indexOf('  private measureTable(');
  const end = preview.indexOf('  @Builder', start);
  assert.ok(start > 0 && end > start);
  const { Reader } = compile('export class Reader { tableWidths = [];\n' + preview.slice(start, end) + '}', styles);
  const reader = new Reader();
  let scale = 1;
  reader.getUIContext = () => ({ fp2px: size => size * scale * 3, px2vp: px => px / 3 });
  const table = { rows: [{ cells: Array.from('ABCD', text => ({ runs: [{ text }] })) }] };
  const width = index => reader.tableWidth(table, 4, reader.tableWidths[index] ?? 0);
  reader.measureTable(1, { width: 356.9 });
  reader.measureTable(3, { width: 258 });
  assert.equal(width(1), 356);
  assert.equal(width(3), 258);
  for (const value of [0, -1, NaN, Infinity]) reader.measureTable(3, { width: value });
  assert.equal(width(3), 258);
  reader.measureTable(1, { width: 225 });
  assert.equal(width(1), 237); // 4 × (18 padding + 1 border + 40 text) + 1
  scale = 1.5;
  assert.equal(width(3), 317);
  reader.measureTable(1, { width: 670 });
  assert.equal(width(1), 670);
  assert.equal(width(3), 317);
});

test('an image offer reserves icon and caption room, with merged cells sharing that space', () => {
  const cell = { runs: [{ text: 'before' }, { image: true }, { text: 'after' }] };
  const block = { rows: [{ cells: [] }, { cells: [{ runs: [] }, cell] }] };
  assert.equal(styles.markdownTableWidth(block, 4, 280, 13), 385);
  assert.equal(styles.markdownTableWidth(block, 4, 468, 13), 468);
  assert.equal(styles.markdownTableWidth(block, 4, 280, 26), 489);
  cell.span = 2;
  assert.equal(styles.markdownTableWidth(block, 4, 280, 13), 280);
  assert.equal(styles.markdownTableWidth(block, 8, 320, 13), 473);
});

test('code uses a monospace strut and drops only the fence newline without mutating runs', () => {
  assert.deepEqual(metrics(style('code', 0, 1)), [12, 400, 17.16, .25]);
  const runs = [{ text: '  a\n\n' }, { text: 'b  \n\n' }];
  assert.equal(styles.markdownCodeText(runs), '  a\n\nb  \n');
  assert.equal(runs[1].text, 'b  \n\n');
  assert.equal(styles.markdownCodeText([{ text: '  x  ' }]), '  x  ');
  assert.equal(styles.markdownCodeText([]), '');
});

test('fenced language is semantic only, and thematic rules add no extra margins', () => {
  const start = preview.indexOf('  private Block(');
  const block = preview.slice(start, preview.indexOf('  @Builder', start))
    .replace('Row() {', 'Row(() => {')
    .replace('Column({ space: blockSpacing }) {', 'Column({ space: blockSpacing }, () => {')
    .replace('Scroll() {', 'Scroll(() => {')
    .replaceAll('}.', '}).');
  const texts = [], divider = {}, scroll = {};
  const record = target => new Proxy(target, {
    get: (obj, name, self) => value => { obj[name] = value; return self; },
  });
  const { Reader } = compile('export class Reader {' + block + '}', {
    ...styles, blockSpacing: 8, LayoutPolicy: {}, ScrollDirection: { Horizontal: 1 }, BarState: {}, Alignment: {},
    HorizontalAlign: {}, VerticalAlign: {}, Color: {}, alpha() {}, Divider: () => record(divider),
    Text: value => { const text = { value }; texts.push(text); return record(text); },
    Row: children => { children(); return record({}); }, Column: (_, children) => { children(); return record({}); },
    Scroll: children => { children(); return record(scroll); },
  });
  const reader = Object.assign(new Reader(), { ListMarker() {}, listInset: () => 0 });
  reader.Block({ kind: 'code', language: 'rust', runs: [{ text: '  let a = 1;\n' }] }, 1, 0, 0);
  assert.deepEqual(texts.map(t => t.value), ['  let a = 1;']);
  assert.equal(texts[0].accessibilityDescription, 'rust');
  assert.equal(scroll.scrollable, 1);
  reader.Block({ kind: 'rule' }, 2, 0, 0);
  assert.equal(divider.strokeWidth, 5);
  assert.equal(divider.margin, undefined);
});

test('code blocks follow live corner changes, including square themes, without rounding quote borders', () => {
  const block = preview.slice(preview.indexOf('  private Block('), preview.indexOf('  private Quote('));
  const modifier = block.match(/\.borderRadius\(([^\n]+)\)/);
  assert.ok(modifier);
  const { Preview } = compile('export class Preview { radius(block) { return ' + modifier[1] + '; } }');
  const view = new Preview();
  for (const value of [12, 0, 5.25, 19.2]) {
    view.codeRadius = value;
    assert.equal(view.radius({ kind: 'code' }), value);
    assert.equal(view.radius({ kind: 'paragraph', quote: 1 }), 0);
    assert.equal(view.radius({ kind: 'table' }), 0);
  }
});

test('completed assistant replies carry the same code radius to the shared Markdown component', () => {
  const assistant = read('pages/CodexAssistant.ets');
  const transcript = read('pages/CodexTranscript.ets');
  assert.match(assistant, /CodexTranscript\(\{[^}]*codeRadius: this\.codeRadius/);
  assert.match(transcript, /CodexCompletedReply\(\{[^}]*codeRadius: this\.codeRadius/);
  assert.match(transcript, /MarkdownPreview\(\{[^}]*codeRadius: this\.codeRadius/);
});

test('each inline image retains only its own measured space through a verified draft reread', () => {
  const start = preview.indexOf('  private remember(view: VerifiedImageView');
  const end = preview.indexOf('  build() {', start);
  assert.ok(start > 0 && end > start);
  const { Frame } = compile('export class Frame { measuredId = ""; measuredHeight = 0;\n' + preview.slice(start, end) + '}');
  const frame = new Frame();
  const original = { id: 'image', phase: 'ready', path: 'lease-1' };
  frame.view = original;
  assert.equal(frame.reserved(), 0);
  frame.remember(original, 245);
  frame.view = { id: original.id, phase: 'reading', path: '' };
  frame.remember(original, 1);
  assert.equal(frame.reserved(), 245);
  frame.view = { ...original, path: 'lease-2' };
  for (const height of [0, -2, NaN, Infinity]) frame.remember(frame.view, height);
  frame.remember(original, 7);
  assert.equal(frame.reserved(), 245);
  frame.remember(frame.view, 330);
  assert.equal(frame.reserved(), 300);
  frame.remember(frame.view, 100);
  assert.equal(frame.reserved(), 100);
  for (const other of [{ ...original, phase: 'failed' }, { ...original, id: 'other' }, undefined]) {
    frame.view = other;
    assert.equal(frame.reserved(), 0);
  }
  assert.match(preview, /minHeight: this\.reserved\(\)/);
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
    WordBreak: { BREAK_WORD: 'word' },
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
  assert.equal(text.wordBreak, 'word');
  assert.deepEqual(spans.map(span => span.fontWeight), [600, 700, 400, 600, 600]);
  assert.deepEqual([spans[2].fontSize, spans[2].fontFamily, spans[2].fontColor], [12, 'monospace', 'accent']);
  for (const span of spans) span.onClick();
  assert.deepEqual(opened, ['https://example.com']);
});
