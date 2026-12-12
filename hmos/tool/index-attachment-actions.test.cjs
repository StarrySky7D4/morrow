'use strict';
// Exercise the actual tile guards, dispatch, request construction and asynchronous
// ownership checks. Only the native bytes, file picker and viewer are simulated.
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const { test } = require('node:test');
const { member } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

function compile(source, context = {}) {
  const code = ts.transpileModule(source, { reportDiagnostics: true,
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS } });
  assert.deepEqual(code.diagnostics.filter(item => item.category === ts.DiagnosticCategory.Error), []);
  const exports = {};
  vm.runInNewContext(code.outputText, { exports, Error, ...context });
  return exports;
}
const model = name => fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets/model/' + name + '.ets'), 'utf8');
const draftModel = compile(model('EditorDraft'));
const attachments = compile(model('Attachments'), { require(name) { assert.equal(name, './EditorDraft'); return draftModel; } });
const openModel = compile(model('AttachmentOpen'), { require: () => ({}) });
const markdown = compile(model('Markdown'));
const draftImages = compile(model('DraftImageReferences'), { require: name =>
  ({ './Markdown': markdown, './EditorDraft': draftModel, './Attachments': attachments })[name] });
const paste = compile(model('EditorPaste'), { require: () => draftModel });
const methods = ['topStudioDialog', 'current', 'canImportAttachment', 'ownsEditorView', 'draftActionsAvailable',
  'sameDraftSnapshot', 'activeDraftSnapshot', 'sameAttachment', 'attachmentReadCommand', 'attachmentReadRequest',
  'attachmentSourceCheck', 'attachmentOperation', 'canUseAttachmentActions', 'activateAttachment', 'removeEditorAsset',
  'saveAttachmentCopy', 'openSystemAttachment', 'previewAttachment', 'attachmentTileActionId', 'restoreAttachmentFocus',
  'canOpenPreviewExternally', 'attachmentPreviewIsDocument', 'attachmentPreviewExiting', 'attachmentName',
  'attachmentCaption', 'attachmentSystemPreview', 'stackAttachmentActions', 'studioDialogWidth', 'attachmentOpenMessage',
  'insertDraftImage', 'openMarkdownLink'];
const source = 'export class Page {\n' + methods.map(name => member(name)).join('\n') + '\n}';
class ExportDestinationError extends Error {}

function fixture(mode = 'detail', name = 'sample.bin') {
  const calls = [], released = [];
  const asset = { id: 'a', name, kind: attachments.attachmentKind(name), byte_length: '23', sha256: 'a'.repeat(64), media_type: '' };
  const card = { id: 'c', revision: '9007199254740993', deleted: false, source: '0102', assets: [{ ...asset }] };
  const record = new draftModel.DraftRecord(), pin = new draftModel.StoredAsset();
  Object.assign(record.scope, { card_id: 'c', draft_id: 'd' });
  record.generation = record.current_generation = '3';
  record.active = record.current_active = true;
  record.request_sha256 = 'b'.repeat(64);
  record.operation_id = 'op';
  pin.selection.asset_id = asset.id;
  Object.assign(pin, { display_name: name, byte_length: asset.byte_length, sha256: asset.sha256 });
  record.assets = [pin];
  record.values.assets = [pin.selection];
  const workbench = { async exportFd(wire) {
    calls.push(['native', JSON.parse(wire)]);
    return JSON.stringify({ ok: true, byte_length: asset.byte_length, sha256: asset.sha256 });
  } };
  const { Page } = compile(source, { ...draftModel, ...attachments, ...openModel, ...draftImages, ...paste,
    ExportDestinationError, Command: class {}, workbench });
  const page = Object.assign(new Page(), {
    pageAlive: true, foreground: true, ready: true, builtinWritable: false, pending: '', musicView: {},
    detailId: mode === 'detail' ? card.id : '', selected: card.id, cards: [card], libraryScope: 'library',
    draftsOpen: mode === 'review', draftReview: mode === 'review' ? record : undefined,
    editorOpen: mode === 'editor', editorViewOwner: 'owner', attachmentEditorIdentity: 'owner', editorAssets: [asset],
    editorDraft: mode === 'editor' ? {
      scope: record.scope, confirmed: record, get current() { return draftModel.copyValues(record.values); },
      update(values) { calls.push(['update', values.assets.length]); }
    } : undefined,
    draftSource: card.source, businessPending: () => false, t: text => '[' + text + ']',
    attachmentWorking: false, attachmentPreviewOpen: false, attachmentPreviewEpoch: 0, mediaView: {}, message: '',
    fileOpenState: new openModel.AttachmentOpenState(),
    fileOpen: { owns: () => false, async open(lease, external) { calls.push(['reader', external]); return true; } },
    attachmentFiles: {
      async exportToPicker(wire, name, send, verify) {
        await send(wire, 3);
        calls.push(['picker', name, verify]);
        return true;
      },
      async previewFile(wire, name, send, purpose, length, sha) {
        calls.push([purpose, JSON.parse(wire), length, sha]);
        return { token: 'file' };
      },
      async releasePreview(token) { released.push(token); },
      previewCleanupPending: () => false
    },
    async releaseImageToken(token) { released.push(token); }
  });
  const args = [asset, mode === 'detail' ? card : undefined, mode === 'review' ? record : undefined];
  const allowed = action => page.canUseAttachmentActions(...args, action, 'owner');
  const run = action => page.activateAttachment(...args, action, 'owner');
  return { page, asset, record, card, calls, released, allowed, run, workbench };
}

test('favorite covers can read the current image outside a dialog without enabling old detail actions', async () => {
  const { page, card, asset, allowed, run, calls } = fixture('detail', 'cover.png');
  page.detailId = '';
  const covers = compile(model('CardAttachments'), {
    require(name) { assert.equal(name, './VerifiedImages'); return compile(model('VerifiedImages')); }
  });
  const read = (image, entry) => page.attachmentReadRequest(image, entry);
  const visible = [{ ...card, favorite: true }];
  const targets = covers.cardCoverTargets(visible, 1024, read);
  assert.equal(targets.length, 1);
  assert.deepEqual(JSON.parse(targets[0].request), {
    action: 'attachment_export', id: card.id, generation: card.revision, source: card.source, attachment_id: asset.id
  });
  assert.ok(!allowed('primary') && !allowed('save'));
  await run('save');
  assert.deepEqual(calls, []);
  page.cards = [{ ...card, revision: '9007199254740994' }];
  assert.equal(covers.cardCoverTargets(visible, 1024, read).length, 0);
});

test('narrow and large-text attachment layouts keep space for names and separate action targets', () => {
  const { page, asset, card, record } = fixture();
  let scale = 1;
  page.getUIContext = () => ({ fp2px: x => x * scale * 3, px2vp: x => x / 3 });
  for (const width of [320, 350, 360]) {
    page.viewportWidth = width;
    assert.ok(page.stackAttachmentActions(asset, card));
    assert.ok(page.stackAttachmentActions(asset));
    assert.ok(page.stackAttachmentActions(asset, undefined, record));
  }
  page.viewportWidth = 432;
  assert.equal(page.stackAttachmentActions(asset, card), false);
  assert.equal(page.stackAttachmentActions(asset), true);
  assert.equal(page.stackAttachmentActions({ ...asset, kind: 'image' }), true);
  assert.equal(page.stackAttachmentActions({ ...asset, kind: 'image' }, card), false);
  page.viewportWidth = 1108;
  assert.equal(page.stackAttachmentActions(asset), false);
  assert.equal(page.stackAttachmentActions(asset, card), false);
  scale = 2;
  assert.equal(page.stackAttachmentActions(asset, card), true);
  assert.equal(page.stackAttachmentActions(asset), false);
});

test('inserting an image is restricted to readable selected images in an idle editor', () => {
  for (const name of ['image.png', 'animation.gif']) {
    const f = fixture('editor', name);
    assert.equal(f.allowed('insert'), true);
    f.page.fieldValidationWorking = true;
    assert.equal(f.allowed('insert'), false);
    f.page.fieldValidationWorking = false; f.page.editorAssets = [];
    assert.equal(f.allowed('insert'), false);
    for (const mode of ['detail', 'review']) assert.equal(fixture(mode, name).allowed('insert'), false);
  }
  assert.equal(fixture('editor', 'paper.pdf').allowed('insert'), false);
});

test('image insertion preflights the complete body and only edits the still selected draft', async () => {
  for (const variant of ['ok', 'limit', 'newer', 'hidden', 'stale-pin']) {
    const { page, asset, record, calls } = fixture('editor', 'photo.png');
    Object.assign(record.values.description, { text: '🧪 selected tail', selection_base: 11, selection_extent: 3 });
    const expected = '🧪 ![[图片]](attachment:a) tail';
    Object.assign(page, {
      editorInputEpoch: 1, editorValues: draftModel.copyValues(record.values), draftSelectionPending: new Set(),
      fieldPolicy: { async requireTextValue(field, next) {
        calls.push([field, next.text]);
        if (variant === 'limit') throw new Error('limit');
        if (variant === 'newer') page.editorInputEpoch++;
        if (variant === 'hidden') page.foreground = false;
        if (variant === 'stale-pin') record.assets[0].sha256 = 'b'.repeat(64);
      } },
      adoptExternalInput(key, next) { calls.push(['adopt', key, next.text, next.selection_extent]); },
      setBodyPreview(visible) { this.previewBody = visible; }, updateMarkdown() {}, bodyInputVisible() { return false; }
    });
    page.editorDraft.flush = async () => { calls.push(['flush']); };
    await page.insertDraftImage(asset, 'owner');
    assert.deepEqual(calls[0], ['description', expected]);
    assert.equal(page.fieldValidationWorking, false);
    if (variant === 'ok') {
      assert.deepEqual(calls.slice(1), [['adopt', 'description', expected, expected.indexOf(' tail')], ['flush']]);
      assert.equal(page.previewBody, true);
    } else assert.equal(calls.length, 1);
  }
});

test('assistant link failure is visible only to the same foreground workspace and cannot overwrite editor text', async () => {
  for (const event of ['current', 'background', 'changed', 'inert']) {
    const { page } = fixture();
    const toasts = [], opened = [];
    Object.assign(page, { detailId: '', codexWorkspace: {}, codexVisible: () => true, message: 'existing',
      getUIContext: () => ({
        getPromptAction: () => ({ showToast: options => toasts.push(options.message) }),
        getHostContext: () => ({ async openLink(url) {
          opened.push(url);
          if (event === 'background') page.foreground = false;
          if (event === 'changed') page.codexWorkspace = {};
          throw new Error('offline');
        } })
      })
    });
    await page.openMarkdownLink(event === 'inert' ? 'attachment:test' : 'https://example.test', true);
    assert.equal(opened.length, event === 'inert' ? 0 : 1);
    assert.equal(toasts.length, event === 'current' ? 1 : 0);
    assert.equal(page.message, 'existing');
  }
});

test('captions distinguish preview, external opening, export and missing metadata without translating user filenames', () => {
  const { page, asset } = fixture();
  assert.equal(page.attachmentCaption(asset), 'BIN · 1 KB · [使用默认应用打开]');
  for (const name of ['a.xlsx', 'a.docx', 'a.pdf', 'scan.PDF']) {
    assert.equal(page.attachmentSystemPreview({ ...asset, name }), true);
    assert.match(page.attachmentCaption({ ...asset, name }), /\[点击预览\]$/);
  }
  const blocked = { ...asset, name: 'old.cmd' };
  assert.equal(page.attachmentSystemPreview({ ...asset, kind: 'image', name: 'a.jpg' }), false);
  assert.equal(page.attachmentSystemPreview(blocked), false);
  assert.equal(page.attachmentCaption(blocked), 'CMD · 1 KB · [另存附件]');
  const literal = { ...asset, name: '附件信息待核对' };
  assert.equal(page.attachmentName(literal), literal.name);
  assert.equal(page.attachmentName({ ...literal, sha256: '' }), '[附件信息待核对]');
  assert.equal(page.attachmentCaption({ ...asset, sha256: '' }), '[附件信息待核对]');
  assert.equal(page.attachmentOpenMessage('打开失败 临时文件清理未完成，可明确重试。'), '[打开失败][ 临时文件清理未完成，可明确重试。]');
  assert.equal(page.attachmentOpenMessage('打开失败'), '[打开失败]');
});

test('a read-only card permits inspection and export with full source and decimal revision', async () => {
  const { page, card, asset, calls, run, allowed } = fixture();
  assert.ok(allowed('save') && allowed('primary') && allowed('system'));
  assert.equal(allowed('remove'), false);
  await run('save');
  assert.deepEqual(calls, [
    ['native', { action: 'attachment_export', id: card.id, source: card.source, generation: card.revision, attachment_id: asset.id }],
    ['picker', asset.name, false]
  ]);
  assert.equal(page.message, '[附件已导出。]');
  await run('primary');
  await run('system');
  assert.deepEqual(calls.filter(row => row[0] === 'reader'), [['reader', true], ['reader', false]]);
  assert.equal(page.attachmentWorking, false);
});

test('blocked suffixes use save only, and each system reader checks its own availability', async () => {
  const f = fixture('detail', 'sample.CMD');
  assert.equal(f.allowed('system'), false);
  await f.run('system');
  await f.run('primary');
  assert.deepEqual(f.calls.map(row => row[0]), ['native', 'picker']);
  const g = fixture();
  g.page.fileOpenState.can_open_default = false;
  assert.ok(!g.allowed('primary') && g.allowed('system') && g.allowed('save'));
  g.page.fileOpenState.can_open_default = true;
  g.page.fileOpenState.can_open_preview = false;
  assert.ok(g.allowed('primary') && !g.allowed('system'));
  g.page.fileOpen = undefined;
  assert.ok(!g.allowed('primary') && !g.allowed('system') && g.allowed('save'));
});

test('all attachment surfaces recheck busy, route, foreground and file service at selection', async () => {
  for (const mode of ['detail', 'editor', 'review']) {
    for (const name of ['sample.bin', 'test.png']) {
      const { page, run, allowed, calls } = fixture(mode, name);
      assert.ok(allowed('primary'));
      for (const patch of [{ busy: true }, { studioClosing: mode }, { foreground: false }, { attachmentWorking: true },
        { attachmentPreviewOpen: true }, { attachmentPreviewClosing: true }, { colorCompass: true }, { pageAlive: false },
        { attachmentFiles: undefined }]) {
        const key = Object.keys(patch)[0], old = page[key];
        Object.assign(page, patch);
        for (const action of ['primary', 'system', 'save']) {
          assert.equal(allowed(action), false, [mode, name, key, action].join(' / '));
          await run(action);
        }
        page[key] = old;
      }
      assert.deepEqual(calls, []);
    }
  }
});

test('an old card, deleted-state transition, pending save or swapped file cannot reach the picker', async () => {
  const f = fixture();
  for (const patch of [{ revision: '9007199254740994' }, { source: '00' }, { deleted: true }, { assets: [] },
    { assets: [{ ...f.asset, name: 'other.bin' }] }, { assets: [{ ...f.asset, sha256: '0'.repeat(64) }] }]) {
    f.page.cards = [{ ...f.card, ...patch }];
    assert.equal(f.allowed('primary'), false);
    await f.run('primary');
    await f.run('save');
  }
  f.page.cards = [f.card];
  f.page.pending = 'retry';
  assert.equal(f.allowed('save'), false);
  await f.run('save');
  f.page.pending = '';
  f.page.detailId = 'other';
  await f.run('save');
  assert.deepEqual(f.calls, []);
});

test('review stays read-only and requires the exact displayed draft and asset pin', async () => {
  const f = fixture('review');
  assert.equal(f.allowed('remove'), false);
  await f.run('save');
  assert.deepEqual(f.calls, [
    ['native', { action: 'draft_asset_export', id: 'c', draft_id: 'd', generation: '3', attachment_id: 'a' }],
    ['picker', 'sample.bin', true]
  ]);
  f.calls.length = 0;
  for (const patch of [{ operation_id: 'other' }, { current_active: false }, { generation: '4', current_generation: '4' },
    { assets: [] }, { assets: [{ ...f.record.assets[0], display_name: 'renamed.bin' }] }]) {
    f.page.draftReview = { ...f.record, ...patch };
    assert.equal(f.allowed('primary'), false);
    await f.run('save');
    await f.run('system');
  }
  assert.deepEqual(f.calls, []);
});

test('stale editor callbacks cannot affect the next editor even if it retained the same asset', async () => {
  const f = fixture('editor');
  assert.ok(f.allowed('save') && f.allowed('remove'));
  f.page.editorViewOwner = f.page.attachmentEditorIdentity = 'replacement';
  for (const action of ['primary', 'save', 'system', 'remove']) {
    assert.equal(f.allowed(action), false);
    await f.run(action);
  }
  f.page.editorViewOwner = f.page.attachmentEditorIdentity = 'owner';
  f.page.editorAssets = [{ ...f.asset, name: 'other.bin' }];
  await f.run('remove');
  assert.deepEqual(f.calls, []);
  f.page.editorAssets = [f.asset];
  f.record.assets[0].sha256 = '0'.repeat(64);
  assert.equal(f.allowed('save'), false, 'a changed draft pin cannot fall through to the source card');
  await f.run('remove');
  assert.deepEqual(f.calls, [['update', 0]]);
});

test('late responses cannot invoke a picker after the source changed or the byte receipt mismatched', async () => {
  for (const mode of ['detail', 'editor', 'review']) {
    for (const change of ['scope', 'receipt']) {
      const f = fixture(mode);
      f.workbench.exportFd = async () => {
        if (change === 'scope') f.page.libraryScope = 'other';
        return JSON.stringify({ ok: true, byte_length: '23', sha256: change === 'receipt' ? '0'.repeat(64) : f.asset.sha256 });
      };
      await f.run('save');
      assert.deepEqual(f.calls, []);
      assert.equal(f.page.attachmentWorking, false);
      if (change === 'scope') assert.equal(f.page.message, '');
      else if (mode === 'review') assert.equal(f.page.draftDrawerStatus, '[附件导出未完成。]');
      else assert.equal(f.page.message, '[附件导出未完成：][文件未能完成读取或验证。]');
    }
  }
});

test('a stale external open releases its private lease, but an adopted lease stays with the system', async () => {
  for (const adopted of [false, true]) {
    const f = fixture();
    const files = f.page.attachmentFiles;
    if (!adopted) files.previewFile = async () => { f.page.libraryScope = 'other'; return { token: 'old' }; };
    else {
      f.page.fileOpen.open = async (lease, external) => { f.calls.push(['reader', external]); throw new Error('provider'); };
      f.page.fileOpen.owns = () => true;
    }
    await f.run('primary');
    assert.deepEqual(f.released, adopted ? [] : ['old']);
    assert.equal(f.page.message, adopted ? '[文件打开未完成：][provider]' : '');
    assert.deepEqual(f.calls.filter(row => row[0] === 'reader'), adopted ? [['reader', true]] : []);
  }
});

test('a PDF preview binds external fallback to its original library and revision', async () => {
  const f = fixture('detail', 'sample.pdf');
  await f.run('primary');
  assert.ok(f.page.attachmentPreviewOpen && f.page.canOpenPreviewExternally());
  assert.equal(f.calls[0][0], 'dialog');
  f.page.cards = [{ ...f.card, revision: '9007199254740994' }];
  assert.equal(f.page.canOpenPreviewExternally(), false);
  f.page.cards = [f.card];
  f.page.libraryScope = 'other';
  assert.equal(f.page.canOpenPreviewExternally(), false);
});

test('saving a reviewed pin preserves the unconfirmed destination warning, separate from a cancelled picker', async () => {
  const f = fixture('review');
  f.page.attachmentFiles.exportToPicker = async () => { throw new ExportDestinationError(); };
  await f.run('save');
  assert.equal(f.page.draftDrawerStatus, '[附件保存结果待核对，请检查目标文件。]');
  f.page.attachmentFiles.exportToPicker = async () => false;
  await f.run('save');
  assert.equal(f.page.draftDrawerStatus, '');
  assert.equal(f.page.attachmentWorking, false);
});

test('a delayed in-app preview releases the candidate if its editor owner changes during the read', async () => {
  const f = fixture('editor', 'sample.png');
  f.page.attachmentFiles.previewFile = async () => {
    f.page.editorViewOwner = f.page.attachmentEditorIdentity = 'replacement';
    return { token: 'stale' };
  };
  await f.run('primary');
  assert.equal(f.page.attachmentPreview, undefined);
  assert.deepEqual(f.released, ['stale']);
  assert.equal(f.page.attachmentPreviewFailure, '[附件预览失败：][附件来源已变化，请重新打开卡片。]');
});
