'use strict';

const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

function load(name, imports = {}, globals = {}) {
  const path = resolve(__dirname, '../entry/src/main/ets/model', name + '.ets');
  const exports = {};
  const source = ts.transpileModule(readFileSync(path, 'utf8'), { compilerOptions: {
    module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020
  }}).outputText;
  vm.runInNewContext(source, { ...globals, exports, require(specifier) {
    assert.ok(Object.hasOwn(imports, specifier), 'unexpected import ' + specifier);
    return imports[specifier];
  }, setTimeout }, { filename: path });
  return exports;
}

const response = load('CodexResponse');
const codexText = load('CodexText');
const kit = { util: {
  TextEncoder: class { encodeInto(str) { return new TextEncoder().encode(str); } },
  TextDecoder: { create() { const decoder = new TextDecoder('utf-8', { fatal: true });
    return { decodeWithStream(bytes, options) { return decoder.decode(bytes, options); } }; } },
  Base64Helper: class { decodeSync(text) { return new Uint8Array(Buffer.from(text, 'base64')); } }
} };
const codexModels = load('CodexModels', { '@kit.ArkTS': kit });
const event = value => 'data: ' + JSON.stringify(value) + '\r\n\r\n';
const done = 'data: [DONE]\r\n\r\n';
const delta = (text) => event({ type: 'response.output_text.delta', delta: text });
const end = (output, id = 'r-1') => event({ type: 'response.completed', response: { id, status: 'completed', output } });
const message = text => ({ type: 'message', role: 'assistant', content: [{ type: 'output_text', text }] });
const call = (ref, id = 'read-1', name = 'morrow_read') => ({
  type: 'function_call', call_id: id, name, arguments: JSON.stringify({ ref, offset: 0 })
});
const plain = value => JSON.parse(JSON.stringify(value));

test('Responses preview only becomes an answer after the original complete event agrees', () => {
  const stream = new response.CodexResponse('responses', false);
  const wire = delta('你好 🧪') + end([message('你好 🧪')]) + done;
  for (const char of wire) stream.push(char);
  assert.equal(stream.finish().text, '你好 🧪');
  const partial = new response.CodexResponse('responses', false);
  assert.equal(partial.push(delta('part')), 'part');
  assert.throws(() => partial.finish(), /CodexIncompleteResponse/);
  assert.throws(() => partial.push(end([message('different')])), /CodexIncompleteResponse/);
});

test('a completed Responses tool call must be a unique, authorized Morrow reference read', () => {
  const valid = new response.CodexResponse('responses', true);
  valid.push(end([call('card:1')]));
  assert.equal(valid.finish().calls[0].name, 'morrow_read');
  for (const [allow, items] of [[false, [call('card:1')]], [true, [call('card:1'), call('card:2')]],
    [true, [call('card:1', 'r', 'write_card')]]]) {
    assert.throws(() => new response.CodexResponse('responses', allow).push(end(items)), /CodexUnexpectedTool/);
  }
});

test('Chat Completions collects one tool call and rejects a truncated stop', () => {
  const stream = new response.CodexResponse('chat', true);
  const chunk = (delta, reason = null) => event({ id: 'chat-1', choices: [{ index: 0, delta, finish_reason: reason }] });
  stream.push(chunk({ role: 'assistant', tool_calls: [{ id: 'chat-call-1', index: 0, function: { name: 'morrow_read', arguments: '{' } }] }));
  stream.push(chunk({ tool_calls: [{ index: 0, function: { arguments: '"ref":"card:1","offset":0}' } }] }, 'tool_calls') + done);
  assert.deepEqual(plain(stream.finish().calls), [{ id: 'chat-call-1', name: 'morrow_read', arguments: '{"ref":"card:1","offset":0}' }]);
  assert.throws(() => new response.CodexResponse('chat', false).push(chunk({ content: 'cut off' }, 'length')), /CodexIncompleteResponse/);
});

function assistant(http = {}) {
  return load('CodexAssist', { '@kit.ArkTS': kit, './CodexResponse': response, './PluginHttpTasks': http,
    './CodexText': codexText, './CodexModels': codexModels });
}

function sessionHistory(journal) {
  const path = '/fixture/codex-assist-v1.json';
  const files = new Map(journal === undefined ? [] : [[path, JSON.stringify(journal)]]);
  let serial = 0;
  let rejectRename = false;
  const fs = {
    OpenMode: { CREATE: 1, WRITE_ONLY: 2, NOFOLLOW: 4 },
    readTextSync(name) {
      if (!files.has(name)) throw Object.assign(new Error('absent'), { code: 13900002 });
      return files.get(name);
    },
    openSync(name) { files.set(name, ''); return { fd: name }; },
    writeSync(fd, bytes) {
      files.set(fd, files.get(fd) + Buffer.from(bytes).toString());
      return bytes.byteLength;
    },
    fsyncSync() {}, closeSync() {},
    renameSync(source, dest) {
      if (rejectRename) throw new Error('cannot replace journal');
      files.set(dest, files.get(source));
      files.delete(source);
    },
    unlinkSync(name) { files.delete(name); }
  };
  const api = load('CodexHistory', {
    '@kit.ArkTS': { util: { ...kit.util, generateRandomUUID: () => 'fixture-' + ++serial } },
    '@kit.CoreFileKit': { fileIo: fs }, './CodexAssist': assistant(), './CodexModels': codexModels
  });
  return { ...api, open: () => new api.CodexHistory('/fixture'), files, path,
    rejectRename(value) { rejectRename = value; } };
}

const savedSession = { id: 'a', title: 'Previous', links: [{ id: 'card', title: 'Local card', source: 'revision' }],
  turns: [{ number: 1, question: 'Previous question', action: 'codex.assist.ask', state: 'complete',
    answer: 'Previous answer', error: '', references: [] }] };

test('legacy conversation survives archive, restart and restore with replies, links and unsent draft', () => {
  const fixture = sessionHistory({ version: 1, current: 'a', chats: [savedSession, { id: 'b', title: '', links: [], turns: [] }] });
  const store = fixture.open();
  const legacy = store.load();
  assert.deepEqual(plain(legacy.chats[0]), savedSession);
  legacy.chats[0] = { ...legacy.chats[0], title: 'Renamed', draft: 'Unsent\nquestion', action: 'codex.assist.breakdown' };
  const archived = fixture.changeCodexSession(legacy, 'a', 'archive');
  assert.equal(archived.current, 'b');
  assert.equal(legacy.chats[0].archived, undefined);
  store.save(archived);
  const reopened = fixture.open();
  const loaded = reopened.load();
  assert.equal(loaded.chats[0].archived, true);
  const restored = fixture.changeCodexSession(loaded, 'a', 'restore');
  reopened.save(restored);
  assert.equal(fixture.open().load().current, 'a');
  assert.deepEqual(plain(restored.chats[0]), { ...savedSession, title: 'Renamed', draft: 'Unsent\nquestion',
    action: 'codex.assist.breakdown', archived: false });
});

test('archiving or deleting the sole active conversation picks a fresh one and archived deletion leaves it selected', () => {
  const fixture = sessionHistory({ version: 1, current: 'a', chats: [savedSession] });
  const history = fixture.open();
  const archived = fixture.changeCodexSession(history.load(), 'a', 'archive');
  assert.deepEqual(plain(archived.chats.map(chat => chat.archived ?? false)), [false, true]);
  assert.equal(archived.current, archived.chats[0].id);
  history.save(archived);
  const removed = fixture.changeCodexSession(archived, 'a', 'delete');
  assert.equal(removed.current, archived.current);
  assert.equal(removed.chats.length, 1);
  const replacement = fixture.changeCodexSession(removed, removed.current, 'delete');
  assert.notEqual(replacement.current, removed.current);
  assert.deepEqual(plain(replacement.chats[0]), { id: replacement.current, title: '', links: [], turns: [] });
  history.save(replacement);
});

test('archival rejects missing, already archived and in-flight sessions without rewriting the journal', () => {
  const journal = { version: 1, current: 'a', chats: [savedSession,
    { ...savedSession, id: 'b', archived: true },
    { ...savedSession, id: 'c', turns: [{ ...savedSession.turns[0], state: 'sending' }] }] };
  const fixture = sessionHistory(journal);
  for (const [id, change] of [['missing', 'delete'], ['b', 'archive'], ['a', 'restore'], ['c', 'archive'], ['c', 'delete']]) {
    assert.equal(fixture.changeCodexSession(journal, id, change), undefined);
  }
  assert.equal(fixture.files.get(fixture.path), JSON.stringify(journal));
  assert.equal(fixture.open().load().chats[2].turns[0].state, 'interrupted');
});

test('a stale panel or failed journal replacement cannot lose the last confirmed conversation', () => {
  const fixture = sessionHistory({ version: 1, current: 'a', chats: [savedSession] });
  const oldPanel = fixture.open();
  const old = oldPanel.load();
  const panel = fixture.open();
  const latest = panel.load();
  latest.chats[0].draft = 'new unsent text';
  panel.save(latest);
  assert.throws(() => oldPanel.save(old), /CodexHistoryUnavailable/);
  const confirmed = fixture.files.get(fixture.path);
  fixture.rejectRename(true);
  assert.throws(() => panel.save(fixture.changeCodexSession(latest, 'a', 'delete')), /cannot replace journal/);
  assert.deepEqual([...fixture.files], [[fixture.path, confirmed]]);
  assert.equal(fixture.open().load().chats[0].draft, 'new unsent text');
});

test('session loading rejects an archived current session or malformed optional composer fields', () => {
  for (const patch of [{ archived: true }, { archived: 1 }, { draft: [] }, { action: 'unknown' }]) {
    const fixture = sessionHistory({ version: 1, current: 'a', chats: [{ ...savedSession, ...patch }] });
    const history = fixture.open();
    assert.throws(() => history.load(), /CodexHistoryUnavailable/);
    assert.equal(fixture.files.get(fixture.path), JSON.stringify({ version: 1, current: 'a', chats: [{ ...savedSession, ...patch }] }));
  }
});

const modelScope = { reference: 'a'.repeat(64), origin: 'http://127.0.0.1:18743', target: '/v1/models' };

test('model discovery follows the exact API suffix and only shows valid distinct model IDs', () => {
  assert.equal(codexModels.codexModelsTarget('/proxy/v1/responses', 'responses'), '/proxy/v1/models');
  assert.equal(codexModels.codexModelsTarget('/proxy/v1/chat/completions', 'chat'), '/proxy/v1/models');
  for (const target of ['/proxy/custom', '/proxy/responses', '/a/../chat/completions', 'https://example.test/v1/chat/completions']) {
    assert.equal(codexModels.codexModelsTarget(target, 'chat'), '');
  }
  assert.deepEqual(plain(codexModels.parseCodexModelList(JSON.stringify({ data: [null, 'model', { id: 'fixture-1' },
    { id: 'fixture-1' }, { id: ' fixture-2' }, { id: 'bad\nmodel' }, { id: '🚀'.repeat(33) }, { id: 'fixture-2' }] }))),
  ['fixture-1', 'fixture-2']);
  assert.throws(() => codexModels.parseCodexModelList('{"data":{}}'), /CodexModelListUnavailable/);
});

test('a selected model survives session updates and restart at its own approved origin and API path', () => {
  const connection = { reference: modelScope.reference, revision: '1', model: 'legacy-default',
    target: '/v1/responses', format: 'responses' };
  const fixture = sessionHistory({ version: 1, connection, current: 'a', chats: [savedSession, { ...savedSession, id: 'b' }] });
  const store = fixture.open();
  const journal = store.load();
  const otherPath = { ...modelScope, target: '/other/models' };
  const picks = codexModels.chooseCodexModel(undefined, modelScope, 'fixture-1');
  journal.chats[0] = fixture.updateCodexChat(journal.chats[0], { models: codexModels.chooseCodexModel(picks, otherPath, 'fixture-2') });
  journal.chats[0] = fixture.updateCodexChat(journal.chats[0], { draft: 'Existing draft', title: 'Renamed session' });
  store.save(journal);
  const read = fixture.open().load();
  assert.equal(codexModels.modelForScope(read.chats[0].models, modelScope), 'fixture-1');
  assert.equal(codexModels.modelForScope(read.chats[0].models, otherPath), 'fixture-2');
  assert.equal(codexModels.modelForScope(read.chats[0].models, { ...modelScope, origin: 'http://127.0.0.1:18744' }), undefined);
  assert.equal(codexModels.modelForScope(read.chats[1].models, modelScope), undefined);
  assert.equal(read.connection.model, 'legacy-default');
  assert.deepEqual(plain(read.chats[0].turns), savedSession.turns);
  assert.throws(() => store.save({ ...read, chats: [{ ...read.chats[0], models: picks.concat(picks) }, read.chats[1]] }), /CodexHistoryUnavailable/);
});

const modelTransport = { id: 'org.example.morrow.http-forward' };
const modelProvider = {
  endpoint: { reference: modelScope.reference, revision: '7', usesCredential: false,
    policy: { packageId: modelTransport.id, methods: ['GET', 'POST'], timeoutMs: 1000, maxResponseBytes: 65536 } },
  connection: { reference: modelScope.reference, revision: '7', model: 'original', format: 'chat', target: '/proxy/v1/chat/completions' },
  transport: modelTransport, revision: '3'
};

test('a model request uses one GET and reconciles the original receipt through the approved HTTP transport', async () => {
  let submits = 0;
  const controls = [];
  const task = { submission: 'model-operation', state: 'ready', status: 'completed', httpStatus: 200 };
  const body = JSON.stringify({ data: [{ id: 'hosted-model' }] });
  const { CodexRun } = assistant({
    httpTaskPlugin: (_endpoint, entries) => entries[0],
    prepareHttpTask(revision, transport, endpoint, method, target, headers, requestBody, encoded, timeout) {
      assert.deepEqual([revision, transport, endpoint], ['3', modelTransport, modelProvider.endpoint]);
      assert.deepEqual([method, target, headers, requestBody, encoded, timeout],
        ['GET', '/proxy/v1/models', 'Accept: application/json', '', false, '1000']);
      return { plugin: { httpTask: { submission: task.submission } } };
    },
    async submitHttpTask() { submits++; throw Object.assign(new Error('missing reply'), { uncertain: true }); },
    async controlHttpTask(action, submission) {
      controls.push([action, submission]);
      if (!submission) return { job: null };
      return { job: task, result: { encoding: 'text', body, bodyBytes: Buffer.byteLength(body) } };
    }
  });
  assert.deepEqual(plain(await new CodexRun(modelProvider, () => true).listModels()), ['hosted-model']);
  assert.equal(submits, 1);
  assert.deepEqual(controls, [['plugin_http_status', undefined], ['plugin_http_status', task.submission],
    ['plugin_http_read', task.submission], ['plugin_http_status', task.submission], ['plugin_http_acknowledge', task.submission]]);
});

test('closing the picker cancels one in-flight model lookup and releases it without reading the reply', async () => {
  const calls = [];
  let state = 'running';
  const submission = 'cancel-model-operation';
  const { CodexRun } = assistant({
    httpTaskPlugin: (_endpoint, entries) => entries[0],
    prepareHttpTask: () => ({ plugin: { httpTask: { submission } } }),
    async submitHttpTask() { run.stop(); return { job: { submission, state } }; },
    async controlHttpTask(action, target, offset) {
      assert.equal(offset, undefined);
      if (!target) return { job: null };
      assert.equal(target, submission);
      calls.push(action);
      if (action === 'plugin_http_cancel') state = 'ready';
      return { job: { submission, state } };
    }
  });
  const run = new CodexRun(modelProvider, () => true);
  await assert.rejects(run.listModels(), /CodexStopped/);
  assert.equal(calls.filter(action => action === 'plugin_http_cancel').length, 1);
  assert.equal(calls.filter(action => action === 'plugin_http_acknowledge').length, 1);
  assert.ok(!calls.includes('plugin_http_read'));
});

test('a POST-only or replaced endpoint cannot dispatch model discovery', async () => {
  const { CodexRun } = assistant({ prepareHttpTask() { assert.fail('model discovery was not approved'); } });
  const endpoint = modelProvider.endpoint;
  for (const change of [{ policy: { ...endpoint.policy, methods: ['POST'] } }, { revision: '8' }]) {
    await assert.rejects(new CodexRun({ ...modelProvider, endpoint: { ...endpoint, ...change } }, () => true).listModels(),
      /CodexModelListUnavailable/);
  }
});

const turn = { number: 2, question: 'Read the linked card', action: 'codex.assist.ask', state: 'sending',
  answer: '', error: '', references: [{ id: 'one', title: 'Linked', source: 'frozen' }] };

test('the Windows question threshold and collapsed preview retain whole Unicode characters', () => {
  const inline = '🧪'.repeat(900);
  assert.equal(codexText.codexQuestionPreview(inline), inline);
  assert.equal(codexText.codexQuestionPreview(inline + '!'), '🧪'.repeat(420) + '…');
  const boundary = '字'.repeat(419) + '🚀' + 'x'.repeat(2000);
  assert.equal(codexText.codexQuestionPreview(boundary), '字'.repeat(419) + '🚀…');
});

test('question and history reads use scalar offsets across a surrogate pair and an exact page boundary', async () => {
  const first = 'a'.repeat(2399) + '🧪';
  const tail = '🚀界!';
  const question = first + tail;
  const { CodexTurnReader } = assistant();
  const prior = { ...turn, number: 1, state: 'complete', question: '源'.repeat(119) + '🧪rest' };
  const reader = new CodexTurnReader({ ...turn, question }, [prior], async () => {
    assert.fail('Reading the current question must not look up a card');
  });
  const read = async (ref, offset) => JSON.parse((await reader.read({ ...call(ref), arguments: JSON.stringify({ ref, offset }) })).text);
  assert.deepEqual(await read('question', 0), { ref: 'question', text: first, next_offset: 2400, characters: 2403 });
  assert.deepEqual(await read('question', 2400), { ref: 'question', text: tail, next_offset: null, characters: 2403 });
  assert.deepEqual(await read('question', 2405), { ref: 'question', text: '', next_offset: null, characters: 2403 });
  assert.deepEqual(await read('history', 0), { questions: [{ turn: 1, question: '源'.repeat(119) + '🧪' }], next_offset: null });
});

test('reference reads expose only the selected card revision and completed conversation turns', async () => {
  const { CodexTurnReader } = assistant();
  let revision = 'frozen';
  const seen = [];
  const read = new CodexTurnReader(turn, [{ ...turn, number: 1, state: 'failed' }], async id => {
    seen.push(id);
    return { id, title: 'Linked', source: revision, description: 'original', category: 'idea', stage: 'inbox', tasks: [] };
  });
  assert.match((await read.read(call('card:1'))).text, /original/);
  revision = 'changed';
  assert.deepEqual(JSON.parse((await read.read(call('card:1'))).text), { error: 'Card changed or unavailable' });
  assert.deepEqual(JSON.parse((await read.read(call('card:2'))).text), { error: 'Card is not linked to this turn' });
  assert.deepEqual(JSON.parse((await read.read(call('turn:1'))).text), { error: 'Turn is not available' });
  assert.deepEqual(seen, ['one', 'one']);
});

const asset = { id: 'fixture', name: 'Review.pdf', byte_length: '1024', sha256: 'a'.repeat(64) };
const card = { id: 'one', title: 'Linked', source: 'frozen', description: 'Approved content',
  category: 'idea', stage: 'inbox', tasks: [], assets: [asset] };

test('attachment pagination follows Rust Unicode scalar offsets on ArkTS', async () => {
  const text = '界'.repeat(2398) + '🧪X';
  const fixture = { ...asset, name: 'Page.txt' };
  const calls = [];
  class ArkArray extends Array {
    static from(value, ...args) {
      return typeof value === 'string' ? value.split('') : super.from(value, ...args);
    }
  }
  const { readCodexAttachment } = load('CodexAttachment', {
    'libmorrow.so': {},
    './CodexText': codexText,
    '@kit.ArkTS': kit, '@kit.CoreFileKit': {}, '@kit.ImageKit': {}, '@kit.PDFKit': {},
    './AttachmentFiles': { ATTACHMENT_EXPORT_LIMIT: 200 * 1024 * 1024 },
    './Workbench': { workbench: { async sendRaw(wire) {
      const request = JSON.parse(wire);
      calls.push(request);
      const offset = request.codex_attachment_offset;
      return JSON.stringify({ ok: true, codex_attachment: {
        text: offset === 0 ? text : '尾', characters: 2401, next_offset: offset === 0 ? 2400 : null
      }});
    } } }
  }, { Array: ArkArray });
  const files = { previewFile() { assert.fail('text lookup should use the workbench'); } };
  assert.deepEqual(plain(await readCodexAttachment(files, card, fixture, 0, 14000)),
    { text, characters: 2401, next_offset: 2400 });
  assert.deepEqual(plain(await readCodexAttachment(files, card, fixture, 2400, 14000)),
    { text: '尾', characters: 2401, next_offset: null });
  assert.deepEqual(calls[1], { action: 'codex_attachment_text', id: 'one', source: 'frozen',
    attachment_id: 'fixture', codex_attachment_offset: 2400 });
});

test('PDF without PDFKit uses the verified private descriptor and releases it on success or rejection', async () => {
  const page = { text: 'Page two', image: 'data:image/jpeg;base64,/9j/AAAA', pages: 2, next_offset: null,
    text_preview_truncated: false };
  const calls = [];
  let result = { ok: true, page };
  const { readCodexAttachment } = load('CodexAttachment', {
    './CodexText': codexText,
    'libmorrow.so': { default: { async codexPdf(request, fd) {
      assert.equal(fd, 81);
      assert.deepEqual(JSON.parse(request), { byte_length: 1024, sha256: asset.sha256, offset: 1, image_budget: 2800 });
      calls.push('read');
      return JSON.stringify(result);
    } } },
    '@kit.ArkTS': kit, '@kit.ImageKit': {}, '@kit.PDFKit': {},
    '@kit.CoreFileKit': { fileIo: { OpenMode: { READ_ONLY: 0, NOFOLLOW: 65536 },
      async open(path, flags) {
        assert.equal(path, '/private/Review.pdf');
        assert.equal(flags, 65536);
        calls.push('open');
        return { fd: 81 };
      },
      async close(file) { assert.equal(file.fd, 81); calls.push('close'); }
    } },
    './AttachmentFiles': { ATTACHMENT_EXPORT_LIMIT: 200 * 1024 * 1024 }, './Workbench': {}
  }, { canIUse: () => false });
  const files = {
    async previewFile(request, name, _send, purpose, bytes, digest) {
      assert.deepEqual(JSON.parse(request), { action: 'attachment_export', id: 'one', source: 'frozen', generation: 'revision1',
        attachment_id: 'fixture' });
      assert.deepEqual([name, purpose, bytes, digest], ['Review.pdf', 'codex', '1024', asset.sha256]);
      calls.push('verified-preview');
      return { path: '/private/Review.pdf', token: 'pdf-lease' };
    },
    async releasePreview(token) { assert.equal(token, 'pdf-lease'); calls.push('release'); }
  };
  const snapshot = { ...card, revision: 'revision1' };
  assert.deepEqual(plain(await readCodexAttachment(files, snapshot, asset, 1, 2800)), page);
  result = { ok: true, page: { ...page, next_offset: 2 } };
  await assert.rejects(readCodexAttachment(files, snapshot, asset, 1, 2800), /CodexAttachmentPdfUnreadable/);
  const lifecycle = ['verified-preview', 'open', 'read', 'close', 'release'];
  assert.deepEqual(calls, [...lifecycle, ...lifecycle]);
});

test('attachment references keep the card revision, attachment identity and page offset', async () => {
  const { CodexTurnReader } = assistant();
  let current = card;
  const opened = [];
  const reader = new CodexTurnReader(turn, [], async () => current, async (snapshot, attachment, offset, budget) => {
    opened.push({ source: snapshot.source, id: attachment.id, offset, budget });
    if (offset === 2) current = { ...card, source: 'edited' };
    return { text: 'review text', image: 'data:image/jpeg;base64,AAAA', pages: 4, next_offset: offset + 1 };
  });
  const content = JSON.parse(JSON.parse((await reader.read(call('card:1'))).text).text);
  assert.deepEqual(content.attachments, [{ ref: 'card:1/attachment:1', name: asset.name, bytes: asset.byte_length }]);
  for (const ref of ['card:2/attachment:1', 'card:1/attachment:2', 'card:1/attachment:01']) {
    assert.equal(typeof JSON.parse((await reader.read(call(ref))).text).error, 'string');
  }
  assert.equal(opened.length, 0);
  const lookup = offset => ({ ...call('card:1/attachment:1'), arguments: JSON.stringify({ ref: 'card:1/attachment:1', offset }) });
  const result = await reader.read(lookup(1), 9000);
  assert.equal(result.image, 'data:image/jpeg;base64,AAAA');
  assert.deepEqual(JSON.parse(result.text), { ref: 'card:1/attachment:1', name: asset.name, text: 'review text',
    next_offset: 2, page: 2, pages: 4 });
  const changed = await reader.read(lookup(2));
  assert.equal(changed.image, undefined);
  assert.deepEqual(JSON.parse(changed.text), { error: 'Attachment changed during this turn' });
  assert.deepEqual(opened, [{ source: 'frozen', id: 'fixture', offset: 1, budget: 9000 },
    { source: 'frozen', id: 'fixture', offset: 2, budget: 14000 }]);
});

test('an original HTTP receipt is reconciled without a second POST, then one confirmed read opens the next round', async () => {
  let current = null;
  const sent = [];
  const acknowledged = [];
  const { CodexRun } = assistant({
    prepareHttpTask(_revision, _entry, _endpoint, _method, _target, _headers, body) {
      return { plugin: { httpTask: { submission: String(sent.length + 1) } }, body };
    },
    async submitHttpTask(command) {
      const { submission } = command.plugin.httpTask;
      current = { submission, state: 'ready', status: 'completed', httpStatus: 200 };
      sent.push(JSON.parse(command.body));
      if (submission === '1') throw Object.assign(new Error('unconfirmed'), { uncertain: true });
      return { job: current };
    },
    async controlHttpTask(action, submission) {
      if (action === 'plugin_http_read') {
        assert.equal(current.submission, submission);
        const body = submission === '1' ? end([call('card:1')]) : delta('complete') + end([message('complete')]);
        return { job: current, result: { encoding: 'text', body, bodyBytes: Buffer.byteLength(body),
          headers: [{ name: 'Content-Type', encoding: 'text', value: 'text/event-stream' }] } };
      }
      if (action === 'plugin_http_acknowledge') { acknowledged.push(submission); current = null; }
      return { job: current };
    }
  });
  const library = { async transformBytes(_revision, _entry, _handler, bytes) {
    return new TextEncoder().encode(JSON.stringify({ instructions: 'Read the linked card', input: JSON.parse(new TextDecoder().decode(bytes)) }));
  } };
  const guest = { enabled: true, runnable: true, handlers: [{ name: 'codex.assist.session' }] };
  const provider = { endpoint: { policy: { maxRequestBytes: 65536, maxResponseBytes: 65536, timeoutMs: 1000 } },
    connection: { target: '/v1/responses', format: 'responses', model: 'fixture' }, revision: '6', transport: {} };
  const run = new CodexRun(provider, () => true);
  assert.equal(await run.run(library, guest, turn, [], async id => ({ id, title: 'Linked', source: 'frozen',
    description: 'approved body', category: 'idea', stage: 'inbox', tasks: [] }), () => {}), 'complete');
  assert.equal(sent.length, 2);
  assert.ok(!JSON.stringify(sent[0]).includes('approved body'));
  assert.match(sent[1].input.find(item => item.type === 'function_call_output').output, /approved body/);
  assert.deepEqual(acknowledged, ['1', '2']);
});

test('image results use the matching multimodal envelope for Responses and Chat Completions', async () => {
  for (const format of ['responses', 'chat']) {
    const sent = [];
    let job = null;
    const lookup = call('card:1/attachment:1');
    const chatChunk = (delta, finish_reason) => event({ id: 'fixture-chat', choices: [{ index: 0, delta, finish_reason }] });
    const tool = format === 'responses' ? end([lookup]) : chatChunk({
      tool_calls: [{ index: 0, id: lookup.call_id, function: { name: lookup.name, arguments: lookup.arguments } }]
    }, 'tool_calls');
    const answer = format === 'responses' ? end([message('complete')]) : chatChunk({ content: 'complete' }, 'stop');
    const { CodexRun } = assistant({
      prepareHttpTask(_revision, _entry, _endpoint, _method, _target, _headers, body) {
        return { plugin: { httpTask: { submission: String(sent.length + 1) } }, body };
      },
      async submitHttpTask(command) {
        job = { submission: command.plugin.httpTask.submission, state: 'ready', status: 'completed', httpStatus: 200 };
        sent.push(JSON.parse(command.body));
        return { job };
      },
      async controlHttpTask(action) {
        if (action === 'plugin_http_acknowledge') job = null;
        if (action !== 'plugin_http_read') return { job };
        const body = job.submission === '1' ? tool : answer;
        return { job, result: { encoding: 'text', body, bodyBytes: Buffer.byteLength(body),
          headers: [{ name: 'content-type', encoding: 'text', value: 'text/event-stream' }] } };
      }
    });
    const library = { async transformBytes(_revision, _entry, _handler, bytes) {
      return new TextEncoder().encode(JSON.stringify({ instructions: 'Read the card', input: JSON.parse(new TextDecoder().decode(bytes)) }));
    } };
    const guest = { enabled: true, runnable: true, handlers: [{ name: 'codex.assist.session' }] };
    const provider = { endpoint: { policy: { maxRequestBytes: 65536, maxResponseBytes: 65536, timeoutMs: 1000 } },
      connection: { target: '/v1/responses', format, model: 'fixture' }, revision: '6', transport: {} };
    const image = 'data:image/png;base64,AAAA';
    const run = new CodexRun(provider, () => true);
    assert.equal(await run.run(library, guest, turn, [], async () => card, () => {}, async () => ({
      text: 'sample', next_offset: null, image
    })), 'complete');
    assert.equal(sent.length, 2);
    assert.ok(!JSON.stringify(sent[0]).includes(image));
    if (format === 'responses') {
      const output = sent[1].input.find(item => item.type === 'function_call_output');
      assert.equal(output.call_id, lookup.call_id);
      assert.equal(JSON.parse(output.output[0].text).text, 'sample');
      assert.deepEqual(output.output[1], { type: 'input_image', image_url: image });
    } else {
      const output = sent[1].messages.find(item => item.role === 'tool');
      assert.equal(output.tool_call_id, lookup.call_id);
      assert.equal(JSON.parse(output.content).text, 'sample');
      assert.deepEqual(sent[1].messages.at(-1).content[1], { type: 'image_url', image_url: { url: image } });
    }
  }
});
