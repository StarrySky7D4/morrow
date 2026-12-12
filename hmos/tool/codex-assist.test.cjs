'use strict';

const assert = require('node:assert/strict');
const { createHash } = require('node:crypto');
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
  }, setTimeout, clearTimeout }, { filename: path });
  return exports;
}

const response = load('CodexResponse');
const codexText = load('CodexText');
const kit = { util: {
  TextEncoder: class { encodeInto(str) { return new TextEncoder().encode(str); } },
  TextDecoder: { create() { const decoder = new TextDecoder('utf-8', { fatal: true });
    return { decodeWithStream(bytes, options) { return decoder.decode(bytes, options); } }; } },
  Base64Helper: class {
    decodeSync(text) { return new Uint8Array(Buffer.from(text, 'base64')); }
    encodeToStringSync(bytes) { return Buffer.from(bytes).toString('base64'); }
  }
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

test('the transcript follows within 40 vp after a user scroll and preserves older reading positions', () => {
  const source = readFileSync(resolve(__dirname, '../entry/src/main/ets/pages/CodexTranscript.ets'), 'utf8')
    .replace(/\r\n/g, '\n');
  const start = source.indexOf('  private keepLatestInView()');
  const end = source.indexOf('\n  @Builder\n  Turn(', start);
  assert.ok(start >= 0 && end > start);
  const methods = source.slice(start, end);
  const exports = {};
  const timers = [];
  const scrolled = [];
  const ScrollSource = { DRAG: 1, FLING: 2, OTHER_USER_INPUT: 3, SCROLL_BAR: 4, SCROLL_BAR_FLING: 5, SCROLLER: 6 };
  vm.runInNewContext(ts.transpileModule('export class Transcript {\n' + methods + '\n}', {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
  }).outputText, {
    exports, ScrollSource, ScrollAlign: { END: 'end' },
    setTimeout: callback => { timers.push(callback); return timers.length; }
  });
  let row = { y: 210, height: 330 };
  let atEnd = false;
  const transcript = Object.assign(new exports.Transcript(), {
    live: true, following: true, viewportHeight: 500, followTimer: -1, userScrollPending: false,
    data: { totalCount: () => 5 },
    scroller: {
      isAtEnd: () => atEnd, getItemRect: index => { assert.equal(index, 4); return row; },
      scrollToIndex: (...args) => scrolled.push(args),
    }
  });

  transcript.keepLatestInView();
  transcript.willScroll(-40, ScrollSource.DRAG);
  timers.shift()();
  assert.deepEqual(scrolled, [], 'a pending user scroll suspends a queued follow');
  transcript.didScroll();
  assert.equal(transcript.following, false, '40 vp is outside the follow distance');

  atEnd = true;
  transcript.willScroll(1, ScrollSource.SCROLLER);
  transcript.didScroll();
  assert.equal(transcript.following, false, 'programmatic positioning does not resume follow');
  atEnd = false;
  row = { y: 209, height: 330 };
  transcript.willScroll(1, ScrollSource.FLING);
  transcript.didScroll();
  transcript.keepLatestInView();
  timers.shift()();
  assert.deepEqual(scrolled, [[4, false, 'end']]);

  row = { y: 0, height: 0 };
  transcript.willScroll(-10, ScrollSource.OTHER_USER_INPUT);
  transcript.didScroll();
  transcript.keepLatestInView();
  assert.equal(timers.length, 0, 'an offscreen latest turn cannot trigger follow');
});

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

test('send review reads current card versions in the selected order and leaves the saved links intact', async () => {
  const model = assistant();
  const links = [
    { id: 'first', title: 'Previous name', source: 'initial-revision' },
    { id: 'second', title: 'Previous second name', source: 'second-initial' }
  ];
  const checked = [];
  const referenced = await model.readCodexLinks(links, async id => {
    checked.push(id);
    return { id, title: id === 'first' ? 'Updated name' : '', source: 'current-' + id, deleted: false };
  }, 'Untitled', () => true);
  assert.deepEqual(checked, ['first', 'second']);
  assert.deepEqual(plain(referenced), [
    { id: 'first', title: 'Updated name', source: 'current-first' },
    { id: 'second', title: 'Untitled', source: 'current-second' }
  ]);
  assert.equal(links[0].source, 'initial-revision');
  assert.equal(links[0].title, 'Previous name');
});

test('review neither skips an unavailable reference nor reads a second card after ownership changes', async () => {
  const model = assistant();
  const links = [{ id: 'first', title: 'First', source: 'first' }, { id: 'second', title: 'Second', source: 'second' }];
  for (const invalid of [undefined, { id: 'another', source: 'some' }, { id: 'first', source: 'some', deleted: true }]) {
    await assert.rejects(model.readCodexLinks(links, async id => {
      assert.equal(id, 'first');
      return invalid;
    }, 'Untitled', () => true), /CodexReferenceUnavailable/);
  }
  let current = true;
  const abandoned = await model.readCodexLinks(links, async id => {
    assert.equal(id, 'first');
    current = false;
    return { id, title: 'First', source: 'first-current' };
  }, 'Untitled', () => current);
  assert.equal(abandoned, undefined);
});

test('the original-draft action requires a completed breakdown or rewrite that read its only pinned card', () => {
  const model = assistant();
  const reference = { id: 'card', title: 'Original', source: 'pinned-revision' };
  const breakdown = { state: 'complete', references: [reference], action: 'codex.assist.breakdown', readSource: reference.source };
  assert.equal(model.canReviewCodexOriginal({ ...breakdown, readSource: undefined }), false);
  assert.equal(model.canReviewCodexOriginal({ ...breakdown, readSource: 'newer' }), false);
  assert.equal(model.canReviewCodexOriginal(breakdown), true);
  assert.equal(model.canReviewCodexOriginal({ ...breakdown, action: 'codex.assist.rewrite' }), true);
  assert.equal(model.canReviewCodexOriginal({ ...breakdown, action: 'codex.assist.ask' }), false);
  assert.equal(model.canReviewCodexOriginal({ ...breakdown, state: 'stopped' }), false);
  assert.equal(model.canReviewCodexOriginal({ ...breakdown, references: [{ ...reference, source: '' }] }), false);
  assert.equal(model.canReviewCodexOriginal({ ...breakdown, references: [reference, { ...reference, id: 'other' }] }), false);
});

test('the proposal handler keeps checklist output tied to a breakdown action', async () => {
  const handler = { name: 'codex.assist.proposal' };
  const entry = { enabled: true, runnable: true, handlers: [handler] };
  const breakdown = { state: 'complete', action: 'codex.assist.breakdown', answer: '- One\n- Two' };
  const model = assistant();
  const project = (turn, output) => model.codexProposal({
    async transformBytes(revision, plugin, selected, bytes) {
      assert.equal(revision, '9'); assert.equal(plugin, entry); assert.equal(selected, handler);
      assert.deepEqual(JSON.parse(Buffer.from(bytes).toString('utf8')), { action: turn.action, text: turn.answer });
      return Buffer.from(JSON.stringify(output));
    }
  }, '9', entry, turn);
  assert.deepEqual(plain(await project(breakdown, { todos: ['One', 'Two'] })), { todos: ['One', 'Two'] });
  await assert.rejects(project(breakdown, { body: 'A replacement body' }), /CodexIncompleteResponse/);
  await assert.rejects(project(breakdown, { todos: ['One', '  '] }), /CodexIncompleteResponse/);
  const rewrite = { ...breakdown, action: 'codex.assist.rewrite' };
  assert.deepEqual(plain(await project(rewrite, { body: 'Revised body' })), { body: 'Revised body' });
  await assert.rejects(project(rewrite, { todos: ['One'] }), /CodexIncompleteResponse/);
});

test('the proposal transform uses Flutter’s 8192-byte boundary even when JSON escaping would overflow the guest', async () => {
  const entry = { enabled: true, runnable: true, handlers: [{ name: 'codex.assist.proposal' }] };
  const { codexProposal } = assistant();
  const review = (answer, result, action = 'codex.assist.rewrite') => codexProposal({
    async transformBytes(_revision, _entry, _handler, bytes) {
      assert.ok(bytes.length <= 65536);
      const payload = JSON.parse(Buffer.from(bytes).toString());
      assert.deepEqual(payload, Buffer.byteLength(answer) > 8192 && action !== 'codex.assist.breakdown'
        ? { action, text_ref: 'full_reply' } : { action, text: answer });
      return Buffer.from(JSON.stringify(result));
    }
  }, '8', entry, { state: 'complete', action, answer });
  const boundary = '🧪'.repeat(2048);
  assert.equal((await review(boundary, { body: boundary })).body, boundary);
  for (const text of [boundary + '!', '"'.repeat(32768), '  ' + '界'.repeat(12000) + '\n']) {
    assert.equal((await review(text, { body_ref: 'full_reply' })).body, text.trim());
  }
  for (const answer of ['  ', 'a\0b']) await assert.rejects(review(answer, { body: 'bad' }), /CodexIncompleteResponse/);
  for (const value of [null, [], { body: 'a\0b' }, { body: 'a'.repeat(32769) }, { body: 'a', todos: ['b'] },
    { body_ref: 'full_reply' }]) await assert.rejects(review('a', value), /CodexIncompleteResponse/);
  const breakdown = 'codex.assist.breakdown';
  await assert.rejects(review('a', { todos: ['a\0b'] }, breakdown), /CodexIncompleteResponse/);
  await assert.rejects(review('"'.repeat(32768), { todos: ['a'] }, breakdown), /CodexProposalTooLarge/);
  assert.deepEqual(plain(await review(boundary + '!', { todos: ['a'] }, breakdown)), { todos: ['a'] });
});

function connectionSetup(handle = () => assert.fail('Address validation must not read or write an approval')) {
  const workbench = { sendRaw: async wire => JSON.stringify(await handle(JSON.parse(wire))) };
  const endpoints = load('PluginEndpoints', { './Workbench': { workbench } });
  const credentials = load('PluginCredentials', { './Workbench': { workbench } });
  const http = load('PluginHttpTasks', { './Workbench': { workbench }, '@kit.ArkTS': kit });
  return load('CodexSetup', { '@kit.ArkTS': { url: { URL: { parseURL: value => new URL(value) } } },
    './CodexAssist': assistant(http), './CodexModels': codexModels, './PluginCredentials': credentials,
    './PluginEndpoints': endpoints });
}

const setupFields = { address: 'http://127.0.0.1:18755/tenant/v1', model: 'fixture-model', format: 'chat', exactPath: false };
const setupSecret = 'fixture-key-v121';

test('Codex connection recognizes Windows base URLs, exact API endpoints and native custom paths', () => {
  const setup = connectionSetup();
  assert.deepEqual(plain(setup.parseCodexAddress(' HTTPS://Api.Example.test:443/tenant/v1/ ', 'chat')),
    { origin: 'https://api.example.test', target: '/tenant/v1/chat/completions', format: 'chat', profile: 1 });
  assert.deepEqual(plain(setup.parseCodexAddress('https://api.example.test', 'responses')),
    { origin: 'https://api.example.test', target: '/v1/responses', format: 'responses', profile: 1 });
  assert.deepEqual(plain(setup.parseCodexAddress('http://[::1]:18755/tenant/responses', 'chat')),
    { origin: 'http://[::1]:18755', target: '/tenant/responses', format: 'responses', profile: 2 });
  assert.equal(setup.parseCodexAddress('https://localhost/v1', 'chat').profile, 3);
  assert.equal(setup.parseCodexAddress('http://127.0.0.9:18755/compat/infer', 'chat', true).target, '/compat/infer');
  assert.equal(setup.parseCodexAddress('http://127.0.0.9:18755/compat/responses', 'chat', true).format, 'chat');
  assert.equal(setup.customCodexAddress('https://api.example.test/compat/responses', 'chat'), true);
  assert.equal(setup.switchCodexApi('https://api.example.test/tenant/responses/', 'chat'), 'https://api.example.test/tenant/chat/completions');
  assert.equal(setup.switchCodexApi('https://responses', 'chat'), 'https://responses');
  for (const value of ['ftp://api.example.test', 'https://user@api.example.test', 'https://api.example.test/v1?x=y',
    'https://api.example.test/v1#mark', 'https://api.example.test/v1/../x', 'https://api.example.test/v1/%2e%2e/x',
    'https://api.example.test/v1//x', 'https://api.example.test:0', 'https://api.example.test:65536', 'https://api.example.test\\other']) {
    assert.throws(() => setup.parseCodexAddress(value, 'chat'), /CodexServiceAddress/, value);
  }
  assert.throws(() => setup.parseCodexAddress('http://api.example.test/v1', 'chat'), /CodexServiceHttps/);
});

test('the connection preview retains existing approvals and never embeds API key text', () => {
  const setup = connectionSetup();
  const previous = { policy: { origin: 'http://127.0.0.1:18755', profile: 2, methods: ['POST'], rootCertificate: '',
    maxRequestBytes: 32768, maxResponseBytes: 16384, maxHeaderBytes: 8192, maxConcurrent: 1, timeoutMs: 12000, maxFrameBytes: 131072 } };
  const reuse = setup.planCodexConnection(setupFields, '', previous);
  assert.equal(reuse.previous, previous);
  assert.equal(reuse.draft, undefined);
  const plan = setup.planCodexConnection(setupFields, setupSecret, previous);
  assert.deepEqual(plain(plan.draft.methods), ['POST']);
  assert.equal(plan.draft.limits[4], '12000');
  assert.equal(plan.draft.lifetimeDays, '29');
  assert.equal(JSON.stringify(plan).includes(setupSecret), false);
  assert.throws(() => setup.planCodexConnection({ ...setupFields, address: 'https://api.example.test/v1' }, '', previous), /CodexServiceChanged/);
  assert.throws(() => setup.planCodexConnection({ ...setupFields, model: '🧪'.repeat(33) }, ''), /CodexServiceModel/);
  assert.throws(() => setup.planCodexConnection(setupFields, 'Bearer prefixed'), /CodexServiceKey/);
  const bundle = readFileSync(resolve(__dirname, '../entry/src/main/resources/rawfile', setup.codexHttpBundle));
  assert.equal(createHash('sha256').update(bundle).digest('hex'), setup.codexHttpDigest);
});

function nativeConnectionSetup(endpointResult, credentialResult = 'saved') {
  const wireActions = [];
  const revision = '32';
  const createdMs = Date.now();
  const day = 86400000;
  const credential = { reference: 'a'.repeat(64), revision: '1', createdMs: String(createdMs), expiresMs: String(createdMs + 30 * day),
    disabled: false, expired: false };
  let savedEndpoint;
  const committed = plugin => ({ ok: true, effect: 'committed', plugin });
  const setup = connectionSetup(({ action, plugin }) => {
    wireActions.push(action);
    switch (action) {
      case 'plugin_credential_list': return committed({ available: true, snapshot: '0'.repeat(64), entries: [], after: null });
      case 'plugin_credential_save': {
        const request = plugin.credential;
        assert.deepEqual(request, { reference: '', expectedRevision: '0', headerName: 'authorization', headerValue: 'Bearer ' + setupSecret,
          lifetimeDays: 30 });
        if (credentialResult === 'unknown') throw new Error('Lost credential reply');
        return committed({ record: credential });
      }
      case 'plugin_endpoint_save': {
        const { reference, expectedRevision, lifetimeDays, policy } = plugin.endpoint;
        assert.deepEqual([plugin.revision, reference, expectedRevision, lifetimeDays], [revision, '', '0', 29]);
        assert.equal(policy.origin, 'http://127.0.0.1:18755');
        assert.equal(policy.credentialReference, credential.reference);
        assert.deepEqual(policy.methods, ['GET', 'POST']);
        assert.equal(policy.packageDigest, setup.codexHttpDigest);
        assert.equal(policy.timeoutMs, 30000);
        savedEndpoint = { reference: 'b'.repeat(64), revision: '1', createdMs: String(createdMs), expiresMs: String(createdMs + 29 * day),
          disabled: false, expired: false, usesCredential: true, credentialExpiresMs: credential.expiresMs, policy };
        if (endpointResult === 'unknown') throw new Error('Lost endpoint reply');
        if (endpointResult === 'rejected') return { ok: false, effect: 'not_committed', error: 'PluginEndpointOriginInvalid' };
        return committed({ revision, record: savedEndpoint });
      }
      case 'plugin_endpoint_list': return committed({ revision, snapshot: '3'.repeat(64), entries: [savedEndpoint], after: null });
      case 'plugin_credential_disable':
        assert.deepEqual(plugin.credential, { reference: credential.reference, expectedRevision: '1' });
        return committed({ record: { ...credential, disabled: true, revision: '2' } });
      default: assert.fail('Unexpected native action ' + action);
    }
  });
  const transport = { id: 'org.example.morrow.http-forward', digest: setup.codexHttpDigest, enabled: true, supportsHttp: true,
    approvedIo: ['http-request', 'credential-use'] };
  const plan = setup.planCodexConnection(setupFields, setupSecret);
  return { wireActions, apply: () => setup.saveCodexApproval(plan, setupSecret, revision, transport, [], () => true),
    toConnection: endpoint => setup.codexConnectionFromPlan(plan, endpoint) };
}

test('connection approval saves the key in the vault and persists only the confirmed endpoint identity', async () => {
  const fixture = nativeConnectionSetup('saved');
  assert.deepEqual(plain(fixture.toConnection(await fixture.apply())), { reference: 'b'.repeat(64), revision: '1',
    format: 'chat', target: '/tenant/v1/chat/completions', model: 'fixture-model' });
  assert.deepEqual(fixture.wireActions, ['plugin_credential_list', 'plugin_credential_save', 'plugin_endpoint_save']);
});

test('a lost endpoint reply is reconciled without repeating the approval or disabling its key', async () => {
  const fixture = nativeConnectionSetup('unknown');
  assert.equal((await fixture.apply()).reference, 'b'.repeat(64));
  assert.deepEqual(fixture.wireActions, ['plugin_credential_list', 'plugin_credential_save', 'plugin_endpoint_save', 'plugin_endpoint_list']);
});

test('a rejected endpoint rolls back the newly issued credential; an unknown vault write stops before the endpoint', async () => {
  const rejected = nativeConnectionSetup('rejected');
  await assert.rejects(rejected.apply(), /PluginEndpointOriginInvalid/);
  assert.deepEqual(rejected.wireActions, ['plugin_credential_list', 'plugin_credential_save', 'plugin_endpoint_save', 'plugin_credential_disable']);
  const unknown = nativeConnectionSetup('saved', 'unknown');
  await assert.rejects(unknown.apply(), /CodexApprovalUnconfirmed/);
  assert.deepEqual(unknown.wireActions, ['plugin_credential_list', 'plugin_credential_save']);
});

function sessionHistory(journal) {
  const path = '/fixture/codex-assist-v1.json';
  const directory = '/fixture/codex-assist-v2/';
  const indexPath = directory + 'index.json';
  const files = new Map(journal === undefined ? [] : [[path, JSON.stringify(journal)]]);
  let serial = 0;
  let rejectRename = false;
  let beforeRead;
  const writes = [];
  const reads = [];
  const readFile = name => {
    if (!files.has(name)) throw Object.assign(new Error('absent'), { code: 13900002 });
    return files.get(name);
  };
  const fs = {
    OpenMode: { CREATE: 1, WRITE_ONLY: 2, NOFOLLOW: 4 },
    mkdirSync() {},
    listFileSync(name) { return [...files.keys()].filter(file => file.startsWith(name + '/')).map(file => file.slice(name.length + 1)); },
    readTextSync(name) {
      reads.push({ name, mode: 'sync' });
      return readFile(name);
    },
    async readText(name) {
      reads.push({ name, mode: 'async' });
      if (beforeRead) await beforeRead(name);
      return readFile(name);
    },
    openSync(name) { files.set(name, ''); return { fd: name }; },
    writeSync(fd, bytes) {
      files.set(fd, files.get(fd) + Buffer.from(bytes).toString());
      return bytes.byteLength;
    },
    fsyncSync() {}, closeSync() {},
    renameSync(source, dest) {
      if (rejectRename && dest === indexPath) throw new Error('cannot replace journal');
      files.set(dest, files.get(source));
      files.delete(source);
      writes.push(dest);
    },
    unlinkSync(name) { files.delete(name); }
  };
  const api = load('CodexHistory', {
    '@kit.ArkTS': { util: { ...kit.util, generateRandomUUID: () => 'f0000000-0000-4000-8000-' + (++serial).toString(16).padStart(12, '0') } },
    '@kit.CoreFileKit': { fileIo: fs }, './CodexAssist': assistant(), './CodexModels': codexModels
  });
  return { ...api, open: () => new api.CodexHistory('/fixture'), files, path, directory, indexPath, reads, writes,
    index: () => JSON.parse(files.get(indexPath)),
    holdReads(callback) { beforeRead = callback; },
    rejectRename(value) { rejectRename = value; } };
}

async function readConversationBook(store) {
  const journal = store.load();
  for (const chat of journal.chats) if (!chat.turns) chat.turns = await store.readTurns(chat.id);
  return journal;
}

const savedSession = { id: 'a', title: 'Previous', links: [{ id: 'card', title: 'Local card', source: 'revision' }],
  turns: [{ number: 1, question: 'Previous question', action: 'codex.assist.ask', state: 'complete',
    answer: 'Previous answer', error: '', references: [] }] };

function controlledWorkspace() {
  const fixture = sessionHistory({ version: 1, current: 'a', chats: [savedSession,
    { id: 'b', title: 'Another conversation', links: [], turns: [] }] });
  const activity = [];
  let release;
  const gate = new Promise(resolveGate => { release = resolveGate; });
  const model = assistant();
  const { CodexWorkspace } = load('CodexWorkspace', { './CodexHistory': fixture, './CodexAssist': {
    codexActions: model.codexActions,
    CodexRun: class {
      constructor(_, current) { this.current = current; }
      stop() { this.stopped = true; }
      cancelled() { return !!this.stopped; }
      async run(_, _assistant, turn, history, readCard, preview) {
        assert.equal(this.current(), true);
        assert.equal(history.length, 1);
        activity.push('started-' + turn.number);
        preview('Partial answer');
        await gate;
        if (this.stopped || !this.current()) { throw new Error('CodexStopped'); }
        const card = await readCard(turn.references[0].id);
        assert.equal(card.source, turn.references[0].source);
        this.readSource = card.source;
        return 'Answer from the original turn';
      }
    }
  } });
  const workspace = new CodexWorkspace(fixture.open(), () => ({
    async refresh() { activity.push('transport-open'); },
    dispose() { activity.push('transport-disposed'); }
  }), () => true);
  const request = {
    chatId: 'a', title: 'Previous',
    turn: { ...savedSession.turns[0], number: 2, question: 'Read the linked card', answer: '', state: 'sending',
      references: savedSession.links },
    provider: { endpoint: { policy: { origin: 'http://127.0.0.1:18743' } },
      connection: { reference: '2'.repeat(64), revision: '1', model: 'fixture', format: 'responses', target: '/v1/responses' } },
    assistant: {},
    async readCard(id) { activity.push('read-' + id); return { id, source: 'revision' }; }
  };
  return { fixture, workspace, request, release, activity };
}

test('the confirmed workspace turn survives a panel remount and saves to its original conversation', async () => {
  const { fixture, workspace, request, release, activity } = controlledWorkspace();
  let firstView;
  const detach = workspace.subscribe(view => { firstView = view; });
  assert.equal(workspace.start(request), true);
  await new Promise(setImmediate);
  assert.equal(firstView.runningChat, 'a');
  detach();
  const detachedView = firstView;
  assert.equal(workspace.start(request), false, 'the same request cannot start in a reopened surface');
  let secondView;
  workspace.subscribe(view => { secondView = view; });
  assert.equal(secondView.preview, 'Partial answer');
  assert.equal(secondView.runningChat, 'a');
  const journal = secondView.journal;
  workspace.save({ ...journal, current: 'b', chats: [journal.chats[0], { ...journal.chats[1], draft: 'Another unsent question' }] });
  release();
  await new Promise(setImmediate);
  assert.equal(firstView, detachedView);
  assert.equal(secondView.runningChat, '');
  const cold = await readConversationBook(fixture.open());
  assert.equal(cold.current, 'b');
  assert.equal(cold.chats[1].draft, 'Another unsent question');
  assert.equal(cold.chats[0].turns[1].answer, 'Answer from the original turn');
  assert.equal(cold.chats[0].turns[1].readSource, 'revision');
  assert.equal(request.turn.readSource, undefined, 'the original request stays unchanged');
  assert.deepEqual(activity, ['transport-open', 'started-2', 'read-card', 'transport-disposed']);
});

test('a failed final history write preserves the exact local answer across remounts and retries without replay', async () => {
  const { fixture, workspace, request, release, activity } = controlledWorkspace();
  let view;
  const detach = workspace.subscribe(value => { view = value; });
  assert.equal(workspace.start(request), true);
  await new Promise(setImmediate);
  const partial = view.journal;
  workspace.save({ ...partial, current: 'b', chats: [partial.chats[0], { ...partial.chats[1], draft: 'next question' }] });
  fixture.rejectRename(true);
  release();
  await new Promise(setImmediate);
  assert.equal(view.runningChat, '');
  assert.equal(view.unsavedAnswerChat, 'a');
  assert.equal(view.saveFailed, true);
  assert.equal(view.journal.current, 'b');
  const answer = view.journal.chats[0].turns[1];
  assert.equal(answer.state, 'complete');
  assert.equal(answer.answer, 'Answer from the original turn');
  detach();
  let remounted;
  workspace.subscribe(value => { remounted = value; });
  assert.equal(remounted.journal.chats[0].turns[1], answer);
  assert.equal(workspace.retryAnswer(), false);
  assert.equal(remounted.unsavedAnswerChat, 'a');
  const durable = await readConversationBook(fixture.open());
  assert.equal(durable.chats[0].turns[1].answer, 'Partial answer');
  assert.equal(durable.chats[0].turns[1].state, 'interrupted');
  fixture.rejectRename(false);
  assert.throws(() => workspace.save(partial), /CodexHistoryUnavailable/);
  assert.throws(() => workspace.save(fixture.changeCodexSession(remounted.journal, 'a', 'delete')), /CodexHistoryUnavailable/);
  assert.equal(workspace.start({ ...request, chatId: 'b', turn: { ...request.turn, number: 1 } }), false);
  assert.equal(workspace.retryAnswer(), true);
  assert.equal(remounted.unsavedAnswerChat, '');
  assert.equal(remounted.saveFailed, false);
  const writes = fixture.writes.length;
  assert.equal(workspace.retryAnswer(), false);
  assert.equal(fixture.writes.length, writes);
  const cold = await readConversationBook(fixture.open());
  assert.deepEqual(plain(cold.chats[0].turns[1]), plain(answer));
  assert.equal(cold.current, 'b');
  assert.equal(cold.chats[1].draft, 'next question');
  assert.deepEqual(activity, ['transport-open', 'started-2', 'read-card', 'transport-disposed']);
});

test('an unsaved stop is retained on the next local draft save, with no new run or request', async () => {
  const { fixture, workspace, request, release, activity } = controlledWorkspace();
  let view;
  workspace.subscribe(value => { view = value; });
  workspace.start(request);
  await new Promise(setImmediate);
  workspace.stop();
  fixture.rejectRename(true);
  release();
  await new Promise(setImmediate);
  assert.equal(view.unsavedAnswerChat, 'a');
  assert.equal(view.journal.chats[0].turns[1].state, 'stopped');
  fixture.rejectRename(false);
  const { journal } = view;
  workspace.save({ ...journal, chats: [fixture.updateCodexChat(journal.chats[0], { draft: 'keep me' }), journal.chats[1]] });
  assert.equal(view.unsavedAnswerChat, '');
  const saved = (await readConversationBook(fixture.open())).chats[0];
  assert.equal(saved.draft, 'keep me');
  assert.equal(saved.turns[1].state, 'stopped');
  assert.equal(saved.turns[1].answer, 'Partial answer');
  assert.deepEqual(activity, ['transport-open', 'started-2', 'transport-disposed']);
});

test('retry cannot replace another writer’s history or publish from a closed workspace', async () => {
  const { fixture, workspace, request, release, activity } = controlledWorkspace();
  let view;
  workspace.subscribe(value => { view = value; });
  workspace.start(request);
  await new Promise(setImmediate);
  const other = fixture.open();
  const replacement = await readConversationBook(other);
  replacement.chats[1].draft = 'another writer';
  other.save(replacement);
  const index = fixture.files.get(fixture.indexPath);
  release();
  await new Promise(setImmediate);
  assert.equal(view.unsavedAnswerChat, 'a');
  assert.equal(workspace.retryAnswer(), false);
  workspace.dispose();
  assert.equal(workspace.retryAnswer(), false);
  assert.equal(fixture.files.get(fixture.indexPath), index);
  assert.equal((await readConversationBook(fixture.open())).chats[1].draft, 'another writer');
  assert.deepEqual(activity, ['transport-open', 'started-2', 'read-card', 'transport-disposed']);
});

test('a reopened panel can stop the original workspace request without read or replay', async () => {
  const { fixture, workspace, request, release, activity } = controlledWorkspace();
  const detach = workspace.subscribe(() => {});
  assert.equal(workspace.start(request), true);
  await new Promise(setImmediate);
  detach();
  let current;
  workspace.subscribe(view => { current = view; });
  assert.equal(current.runningChat, 'a');
  workspace.stop();
  release();
  await new Promise(setImmediate);
  const cold = await readConversationBook(fixture.open());
  assert.equal(cold.chats[0].turns[1].state, 'stopped');
  assert.equal(cold.chats[0].turns[1].answer, 'Partial answer');
  assert.equal(current.runningChat, '');
  assert.deepEqual(activity, ['transport-open', 'started-2', 'transport-disposed']);
});

test('legacy conversation survives archive, restart and restore with replies, links and unsent draft', async () => {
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
  assert.deepEqual(plain({ ...restored.chats[0], turns: await reopened.readTurns('a') }), { ...savedSession, title: 'Renamed', draft: 'Unsent\nquestion',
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
  const confirmed = [...fixture.files];
  fixture.rejectRename(true);
  assert.throws(() => panel.save(fixture.changeCodexSession(latest, 'a', 'delete')), /cannot replace journal/);
  assert.deepEqual([...fixture.files], confirmed);
  assert.equal(fixture.open().load().chats[0].draft, 'new unsent text');
});

test('migration publishes the legacy journal only after the new index and keeps all old fields on a failed commit', async () => {
  const journal = { version: 1, current: 'a', chats: [savedSession, { ...savedSession, id: 'archive', archived: true }] };
  const fixture = sessionHistory(journal);
  const history = fixture.open();
  const legacy = history.load();
  fixture.rejectRename(true);
  assert.throws(() => history.save(legacy), /cannot replace journal/);
  assert.deepEqual([...fixture.files], [[fixture.path, JSON.stringify(journal)]]);
  fixture.rejectRename(false);
  history.save(legacy);
  assert.equal(fixture.index().version, 2);
  assert.equal(fixture.files.has(fixture.path), false);
  assert.deepEqual(plain(await readConversationBook(fixture.open())), journal);
});

test('editing a draft and streaming one turn leave the other conversation and earlier replies on their original files', async () => {
  const prior = { ...savedSession.turns[0], answer: 'long previous text 🧪'.repeat(25000) };
  const pending = { ...savedSession.turns[0], number: 2, question: 'Stream here', answer: '', state: 'sending' };
  const journal = { version: 1, current: 'a', chats: [{ ...savedSession, turns: [prior] }, { ...savedSession, id: 'b' }] };
  const fixture = sessionHistory(journal);
  const history = fixture.open();
  const value = history.load();
  history.save(value);
  const baseline = fixture.index();
  value.chats[0].turns.push(pending);
  history.save(value);
  const submitted = fixture.index();
  assert.equal(submitted.chats[0].turns[0], baseline.chats[0].turns[0]);
  fixture.writes.length = 0;
  value.current = 'b';
  value.chats[1].draft = 'Draft while reply is still arriving';
  history.save(value);
  assert.equal(fixture.writes.length, 2);
  assert.deepEqual(fixture.index().chats[0], submitted.chats[0]);
  assert.equal(fixture.index().chats[1].turns[0], submitted.chats[1].turns[0]);
  fixture.writes.length = 0;
  pending.answer = 'Received text 🚀';
  history.save(value);
  const checkpoint = fixture.index();
  assert.equal(fixture.writes.length, 2);
  assert.equal(checkpoint.chats[0].metadata, submitted.chats[0].metadata);
  assert.equal(checkpoint.chats[0].turns[0], submitted.chats[0].turns[0]);
  assert.equal(fixture.files.has(fixture.directory + submitted.chats[0].turns[1] + '.json'), false);
  const restored = await readConversationBook(fixture.open());
  assert.equal(restored.current, 'b');
  assert.equal(restored.chats[1].draft, value.chats[1].draft);
  assert.equal(restored.chats[0].turns[0].answer, prior.answer);
  assert.deepEqual(plain(restored.chats[0].turns[1]), { ...pending, state: 'interrupted', error: 'CodexUnconfirmedRequest' });
});

test('confirmed deletion removes its records and verified history permits orphan collection', async () => {
  const fixture = sessionHistory({ version: 1, current: 'a', chats: [savedSession, { ...savedSession, id: 'b' }] });
  const store = fixture.open();
  const value = store.load();
  store.save(value);
  const before = fixture.index();
  store.save(fixture.changeCodexSession(value, 'a', 'delete'));
  const survivor = before.chats[1];
  assert.deepEqual(fixture.index().chats, [survivor]);
  for (const id of [before.chats[0].metadata, ...before.chats[0].turns]) {
    assert.equal(fixture.files.has(fixture.directory + id + '.json'), false);
  }
  const orphan = fixture.directory + 'f0000000-0000-4000-8000-123456789abc.json';
  const staging = fixture.directory + 'f0000000-0000-4000-8000-123456789abd.tmp';
  const unrelated = fixture.directory + 'note.txt';
  for (const file of [orphan, staging, unrelated]) fixture.files.set(file, 'unreferenced');
  const reopened = fixture.open();
  assert.equal(reopened.load().current, 'b');
  assert.equal(fixture.files.has(orphan), true);
  await reopened.readTurns('b');
  assert.equal(fixture.files.has(orphan), false);
  assert.equal(fixture.files.has(staging), false);
  assert.equal(fixture.files.has(unrelated), true);
  assert.equal(fixture.files.has(fixture.directory + survivor.turns[0] + '.json'), true);
});

test('a published index with a missing or invalid record stays authoritative and preserves its evidence', async () => {
  const journal = { version: 1, current: 'a', chats: [savedSession] };
  const fixture = sessionHistory(journal);
  const history = fixture.open();
  history.save(history.load());
  const index = fixture.index();
  const entry = index.chats[0];
  fixture.files.set(fixture.path, JSON.stringify(journal));
  fixture.files.delete(fixture.directory + entry.turns[0] + '.json');
  const reopened = fixture.open();
  assert.equal(reopened.load().chats[0].turns, undefined);
  await assert.rejects(reopened.readTurns('a'), /absent/);
  assert.equal(fixture.files.has(fixture.path), true);
  assert.equal(fixture.files.has(fixture.directory + entry.metadata + '.json'), true);
  entry.turns[0] = '../codex-assist-v1';
  fixture.files.set(fixture.indexPath, JSON.stringify(index));
  assert.throws(() => fixture.open().load(), /CodexHistoryUnavailable/);
});

test('loading reads only metadata until a session opens and isolates a missing answer from other sessions', async () => {
  const journal = { version: 1, current: 'a', chats: [savedSession, { ...savedSession, id: 'b' }] };
  const fixture = sessionHistory(journal);
  const first = fixture.open();
  first.save(first.load());
  const [a, b] = fixture.index().chats;
  const aTurn = fixture.directory + a.turns[0] + '.json';
  const bTurn = fixture.directory + b.turns[0] + '.json';
  const preserved = fixture.files.get(bTurn);
  fixture.files.delete(bTurn);
  fixture.reads.length = 0;
  const history = fixture.open();
  const value = history.load();
  assert.equal(value.chats[0].turns, undefined);
  assert.equal(value.chats[1].turns, undefined);
  assert.ok(!fixture.reads.some(op => op.name === aTurn || op.name === bTurn));
  assert.deepEqual(plain(await history.readTurns('a')), savedSession.turns);
  assert.deepEqual(fixture.reads.filter(op => op.name === aTurn || op.name === bTurn), [{ name: aTurn, mode: 'async' }]);
  value.chats[0].draft = 'Kept while a different session is unavailable';
  history.save(value);
  assert.deepEqual(fixture.index().chats[1], b);
  await assert.rejects(history.readTurns('b'), /absent/);
  fixture.files.set(bTurn, preserved);
  assert.deepEqual(plain(await history.readTurns('b')), savedSession.turns);
});

test('switching away cancels the remaining pages and unrelated saves preserve an in-flight read', async () => {
  const manyTurns = Array.from({ length: 18 }, (_, index) => ({ ...savedSession.turns[0], number: index + 1 }));
  const fixture = sessionHistory({ version: 1, current: 'a', chats: [savedSession, { ...savedSession, id: 'b', turns: manyTurns }] });
  const first = fixture.open();
  first.save(first.load());
  const history = fixture.open();
  const value = history.load();
  let release;
  const blocked = new Promise(resolve => { release = resolve; });
  fixture.holdReads(() => blocked);
  let current = true;
  const abandoned = history.readTurns('b', () => current);
  current = false;
  release();
  assert.equal(await abandoned, undefined);
  assert.equal(fixture.reads.filter(op => op.mode === 'async').length, 8);

  const continuing = history.readTurns('b');
  value.chats[0].draft = 'Saved while another conversation is reading';
  history.save(value);
  assert.deepEqual(plain(await continuing), manyTurns);
  const loaded = history.load();
  assert.equal(loaded.chats[0].draft, value.chats[0].draft);
  assert.equal(loaded.chats[1].turns, undefined);
});

test('a reopened empty conversation can append its first turn without mutating the stored snapshot', async () => {
  const fixture = sessionHistory();
  const first = fixture.open();
  first.save(first.load());
  const reopened = fixture.open();
  const journal = reopened.load();
  journal.chats[0].turns.push(savedSession.turns[0]);
  reopened.save(journal);
  assert.equal(fixture.index().chats[0].turns.length, 1);
  assert.deepEqual(plain(await reopened.readTurns(journal.current)), savedSession.turns);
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

function privateMethods(source, methods) {
  return methods.map(name => {
    const match = new RegExp('^  private (?:async )?' + name + '\\(', 'm').exec(source);
    assert.ok(match, name);
    const index = match.index;
    const prefix = 'class Fixture {\n';
    const parsed = ts.createSourceFile('fixture-member.ts', prefix + source.slice(index) + '\n}', ts.ScriptTarget.ES2020, true);
    const member = parsed.statements[0].members[0];
    assert.equal(member.name.getText(parsed), name);
    return source.slice(index, index + member.end - prefix.length);
  }).join('\n');
}

function detailCodexForTest(viewportWidth = 440, textureMotionReduced = false) {
  const source = readFileSync(resolve(__dirname, '../entry/src/main/ets/pages/Index.ets'), 'utf8');
  const members = privateMethods(source, ['topStudioDialog', 'foregroundSurfaceAvailable', 'settingsSurfaceVisible', 'workbenchShortcutAvailable',
    'codexLink', 'showCodex', 'returnToCodexRail', 'codexVisible', 'openSettings', 'paneRoute', 'canChangeCard', 'closeDetail', 'canAskCodexFromDetail', 'askCodexFromDetail',
    'studioDialogsAnimate', 'beginStudioExit', 'finishStudioExit', 'codexCardTitle', 'workspaceContentChanged']);
  const code = ts.transpileModule(`export class Detail {\n${members}\n}`, { compilerOptions: {
    target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS
  }});
  const exported = {};
  const requests = [];
  vm.runInNewContext(code.outputText, { exports: exported, util: { generateRandomUUID: () => {
    requests.push('link-request');
    return 'fixture-request';
  } } });
  const card = { id: 'shown', title: 'Identical visible title', source: 'revision-one', deleted: false };
  const other = { ...card, id: 'not-shown', source: 'other-revision' };
  const routes = [];
  const view = Object.assign(new exported.Detail(), {
    detailId: card.id, selected: card.id, detailPluginCard: '', cards: [other, card], codexInitial: null, studioClosing: '',
    editorInputEpoch: 1, pageAlive: true, foreground: true, ready: true, builtinWritable: true, busy: false, pending: '',
    musicView: { lyricsOpen: false, lyricsSearch: false }, viewportWidth, textureMotionReduced,
    settingsOpen: false, settingsPaneVisible: false, showAppearance: false, codexFace: false,
    section: '概览', libraryScope: 'detail-library', rememberWorkspace() {},
    settingsRoutes: {
      getAllPathName: () => routes.slice(),
      clear() { routes.length = 0; },
      pushPath({ name }) { routes.push(name); }
    },
    finishSavedTaskDrag() {}, updateMarkdown() {}, persistAppearance() { assert.equal(this.detailId, ''); }
  });
  return { card, other, view, requests };
}

test('the card list generation advances and Codex resolves only live titles by ID', () => {
  const { card, other, view } = detailCodexForTest();
  Object.assign(view, { contentGeneration: 0, t: () => 'Untitled', refreshUndoWindows() {},
    updateWorkspaceCards() {}, workspaceConditionsChanged() {} });
  assert.equal(view.codexCardTitle(card.id), card.title);
  const refresh = changes => {
    view.cards = [other, { ...card, ...changes }];
    view.workspaceContentChanged();
    return view.codexCardTitle(card.id);
  };
  assert.equal(refresh({ title: 'New title' }), 'New title');
  assert.equal(refresh({ title: '' }), 'Untitled');
  assert.equal(refresh({ source: '' }), undefined);
  assert.equal(refresh({ deleted: true }), undefined);
  assert.equal(view.codexCardTitle('missing'), undefined);
  assert.equal(view.codexCardTitle(other.id), other.title);
  assert.equal(view.contentGeneration, 4);
});

test('read-only detail keeps the card open without queuing a Codex link', () => {
  const { card, view, requests } = detailCodexForTest();
  view.builtinWritable = false;
  assert.equal(view.canAskCodexFromDetail(card), false);
  view.askCodexFromDetail(card);
  assert.equal(view.detailId, card.id);
  assert.deepEqual(requests, []);
});

test('Ask Codex opens after the detail exits and links the displayed card instead of a same-title card', () => {
  for (const [width, reduced] of [[440, false], [1049, true], [1050, false], [1107, true]]) {
    const { card, view, requests } = detailCodexForTest(width, reduced);
    assert.equal(view.canAskCodexFromDetail(card), true);
    view.askCodexFromDetail(card);
    if (!reduced) {
      assert.equal(view.detailId, card.id);
      assert.equal(view.studioClosing, 'detail');
      assert.equal(view.codexInitial, null);
      assert.equal(view.settingsOpen, false);
      view.askCodexFromDetail(card);
      view.finishStudioExit('detail');
    }
    assert.equal(view.detailId, '');
    assert.equal(view.selected, '');
    assert.equal(view.editorInputEpoch, 2);
    assert.equal(view.codexFace, true);
    assert.equal(view.showAppearance, true);
    assert.equal(view.topStudioDialog(), '');
    assert.equal(view.settingsOpen, width < 1050);
    assert.deepEqual(view.settingsRoutes.getAllPathName(), width < 1050 ? ['设置'] : []);
    if (width < 1050) {
      assert.equal(view.settingsReturnFocus.id, 'appearance-toggle');
      assert.equal(view.codexVisible(), false, 'the settings pane is still entering');
      view.settingsPaneVisible = true;
      assert.equal(view.workbenchShortcutAvailable(), false);
    }
    assert.equal(view.codexVisible(), true);
    assert.deepEqual(plain(view.codexInitial), { nonce: 'fixture-request', link: { id: card.id, title: card.title, source: card.source } });
    assert.deepEqual(requests, ['link-request']);
  }
});

test('a card opened from compact Codex returns only to a visible Codex panel without pushing settings again', () => {
  for (const next of [{}, { settingsPage: '网络与文件访问' }, { codexFace: false }, { settingsPaneVisible: false }]) {
    const { card, view, requests } = detailCodexForTest();
    Object.assign(view, { settingsOpen: true, settingsPaneVisible: true, settingsPage: '设置', codexFace: true, showAppearance: true });
    view.settingsRoutes.pushPath({ name: '设置' });
    view.askCodexFromDetail(card);
    assert.equal(view.studioClosing, 'detail');
    Object.assign(view, next);
    view.finishStudioExit('detail');
    assert.deepEqual(view.settingsRoutes.getAllPathName(), ['设置']);
    if (Object.keys(next).length === 0) {
      assert.equal(view.codexInitial.link.id, card.id);
      assert.deepEqual(requests, ['link-request']);
    } else {
      assert.equal(view.codexInitial, null);
      assert.deepEqual(requests, []);
    }
  }
});

test('a detail exit cannot queue a stale reference, and ordinary close only dismisses the detail', () => {
  const { card, other, view, requests } = detailCodexForTest();
  assert.equal(view.canAskCodexFromDetail(other), false);
  view.askCodexFromDetail(card);
  view.cards = [other, { ...card, source: 'new-revision' }];
  view.finishStudioExit('detail');
  assert.equal(view.detailId, '');
  assert.equal(view.codexInitial, null);
  assert.deepEqual(requests, []);
  assert.equal(view.settingsOpen, false);
  assert.equal(view.codexFace, false);
  view.detailId = other.id;
  view.detailPluginCard = other.id;
  assert.equal(view.canAskCodexFromDetail(other), false);
  view.closeDetail();
  view.finishStudioExit('detail');
  assert.equal(view.detailId, '');
  assert.equal(view.codexInitial, null);
  assert.deepEqual(view.settingsRoutes.getAllPathName(), []);
});

function composerForTest(useActualSend = false) {
  const source = readFileSync(resolve(__dirname, '../entry/src/main/ets/pages/CodexAssistant.ets'), 'utf8');
  const header = source.slice(source.indexOf('class CodexReferenceSource '), source.indexOf('\n@Component'))
    .replace('class CodexReferenceSource', 'export class CodexReferenceSource');
  const members = privateMethods(source, ['promptChanged', 'composerKey', 'label', 'prompt', 'canConfirmSend', 'clearSendReview', 'confirmSend', 'send', 'canEditSessions', 'requestBusy',
    'updateLinkSearch', 'closeLinkPicker', 'chooseReference', 'referenceListChanged']);
  const exported = {};
  const model = assistant();
  const sent = [];
  const admissions = [];
  const KeyCode = { KEYCODE_ENTER: 2054, KEYCODE_NUMPAD_ENTER: 2119 };
  const KeyType = { Down: 1, Up: 2 };
  const code = ts.transpileModule(header + '\nexport class Composer {\n' + members + '\n}', {
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
  });
  vm.runInNewContext(code.outputText, { exports: exported, KeyCode, KeyType, ScrollAlign: { START: 0 },
    canAskCodex: model.canAskCodex, codexActions: model.codexActions, readCodexLinks: model.readCodexLinks,
    scalarPrefix: codexText.scalarPrefix, uiText: load('UiStrings').uiText,
    codexTransport: () => ({ id: 'local-fixture-transport' }) });
  const connection = { reference: modelScope.reference, revision: '1', model: 'fixture-default', format: 'chat', target: '/v1/chat/completions' };
  const chat = { ...savedSession, links: savedSession.links.map(link => ({ ...link })) };
  const alerts = [];
  const scrolls = [];
  const view = Object.assign(new exported.Composer(), {
    active: true, alive: true, busy: false, journal: { current: chat.id }, question: 'Saved draft', action: model.codexActions[0],
    choosing: true, referenceCount: 0, referenceRead: 0, readingReference: false,
    references: new exported.CodexReferenceSource(), referenceScroller: { scrollToIndex: (...args) => scrolls.push(args) },
    chat: () => chat, selectedConnection: () => connection, connectionEndpoint: () => ({ policy: { origin: modelScope.origin } }),
    assistant: () => true, flushDraft: () => true, t: (_, en) => en, getUIContext: () => ({ showAlertDialog: alert => alerts.push(alert) }),
    editPrompt(id, value, action) { assert.equal(id, chat.id); this.question = value; this.action = action; },
    readCard: async id => chat.links.find(link => link.id === id),
    library: {}, catalog: { ready: true, entries: [], revision: '1' }, async refresh() {},
    workspace: { start(request) {
      admissions.push(plain({ chatId: request.chatId, references: request.turn.references }));
      sent.push(plain(request.turn));
      return true;
    } },
    useCurrentChat() {}
  });
  if (!useActualSend) { view.send = review => sent.push(review); }
  const key = (keyCode, flags = [], extra = {}) => ({ keyCode, type: KeyType.Down,
    getModifierKeyState: wanted => wanted.every(flag => flags.includes(flag)), ...extra });
  return { view, chat, alerts, sent, admissions, connection, scrolls, key, KeyCode, KeyType };
}

test('the exact composer shortcut opens one review, respects IME composition, and leaves plain Enter to the editor', async () => {
  const { view, chat, alerts, sent, key, KeyCode, KeyType } = composerForTest();
  assert.equal(view.composerKey(chat.id, key(KeyCode.KEYCODE_ENTER)), false);
  assert.equal(view.composerKey(chat.id, key(KeyCode.KEYCODE_ENTER, ['Ctrl', 'Shift'])), false);
  assert.equal(view.composerKey(chat.id, key(KeyCode.KEYCODE_ENTER, ['Ctrl'], { type: KeyType.Up })), false);
  assert.equal(view.composerKey(chat.id, key(KeyCode.KEYCODE_ENTER, ['Ctrl'], { metaKey: 1 })), false);
  view.promptChanged(chat.id, 'Partial input', { value: 'partial' });
  assert.equal(view.question, 'Saved draft');
  assert.equal(view.canConfirmSend(), false);
  assert.equal(view.composerKey(chat.id, key(KeyCode.KEYCODE_ENTER, ['Ctrl'])), true);
  assert.equal(alerts.length, 0);
  view.promptChanged(chat.id, 'Committed question');
  assert.equal(view.composerKey('other-chat', key(KeyCode.KEYCODE_ENTER, ['Ctrl'])), false);
  assert.equal(view.composerKey(chat.id, key(KeyCode.KEYCODE_NUMPAD_ENTER, ['Ctrl'])), true);
  view.composerKey(chat.id, key(KeyCode.KEYCODE_ENTER, ['Ctrl']));
  await new Promise(setImmediate);
  assert.equal(alerts.length, 1);
  assert.equal(sent.length, 0);
  alerts[0].secondaryButton.action();
  alerts[0].secondaryButton.action();
  assert.deepEqual(sent.map(review => review.turn.question), ['Committed question']);
});

test('a destination change is named at review, and a dismissed review cannot dispatch the request', async () => {
  const { view, chat, alerts, sent, connection } = composerForTest();
  chat.lastDestination = { origin: modelScope.origin, connection: { ...connection, model: 'previous model' } };
  await view.confirmSend();
  assert.equal(alerts[0].title, 'Continue this conversation with a new connection?');
  assert.match(alerts[0].message, /127\.0\.0\.1:18743\/v1\/chat\/completions\nfixture-default/);
  let dismissed = false;
  alerts[0].onWillDismiss({ dismiss() { dismissed = true; } });
  alerts[0].secondaryButton.action();
  assert.equal(dismissed, true);
  assert.equal(sent.length, 0);
  assert.equal(view.canConfirmSend(), true);
  chat.lastDestination = { origin: modelScope.origin, connection };
  await view.confirmSend();
  assert.equal(alerts[1].title, 'Confirm send');
});

test('consent cannot outlive a disabled assistant or a catalog change while checking links', async () => {
  for (const when of ['before-confirm', 'during-refresh', 'during-card-read', 'catalog-replaced']) {
    const { view, chat, alerts, admissions } = composerForTest(true);
    await view.confirmSend();
    assert.equal(alerts.length, 1);
    const disable = () => { view.assistant = () => undefined; };
    if (when === 'before-confirm') disable();
    if (when === 'during-refresh') view.refresh = async () => disable();
    view.readCard = async id => {
      if (when === 'during-card-read') disable();
      if (when === 'catalog-replaced') view.catalog.revision = '2';
      return chat.links.find(link => link.id === id);
    };
    alerts[0].secondaryButton.action();
    await new Promise(setImmediate);
    assert.deepEqual(admissions, [], when);
    assert.equal(view.question, 'Saved draft');
  }
});

test('a renamed linked card is shown before consent, and a revision change after consent requires a fresh review', async () => {
  const { view, chat, alerts, sent, admissions } = composerForTest(true);
  chat.turns = [{ ...chat.turns[0], references: chat.links.slice() }];
  let card = { id: chat.links[0].id, title: 'Current card name', source: 'revision-two', deleted: false };
  view.readCard = async () => card;
  await view.confirmSend();
  assert.match(alerts[0].message, /Current card name \(updated\)/);
  assert.equal(chat.links[0].source, 'revision');
  assert.equal(admissions.length, 0);
  const original = view.pendingReview;
  alerts[0].primaryButton.action();
  assert.equal(view.canConfirmSend(), true);
  card = { ...card, source: 'revision-three' };
  await view.send(original);
  assert.equal(view.status, 'CodexReferenceChanged');
  assert.equal(admissions.length, 0);
  assert.equal(sent.length, 0);
  assert.equal(view.question, 'Saved draft');

  await view.confirmSend();
  alerts[1].secondaryButton.action();
  await new Promise(setImmediate);
  assert.equal(admissions.length, 1);
  assert.equal(sent.length, 1);
  assert.equal(admissions[0].chatId, chat.id);
  assert.deepEqual(admissions[0].references, sent[0].references);
  assert.equal(admissions[0].references[0].source, 'revision-three');
  assert.equal(chat.turns[0].references[0].source, 'revision');
});

test('the reference picker keeps all matching titles, excludes linked cards, and returns to the start on a new search', () => {
  const { view, scrolls } = composerForTest();
  const source = readFileSync(resolve(__dirname, '../entry/src/main/ets/pages/Index.ets'), 'utf8');
  const method = source.slice(source.indexOf('  private codexCards('), source.indexOf('  private showCodex('));
  const output = ts.transpileModule('export class Workbench {\n' + method + '\n}', {
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
  });
  const exported = {};
  vm.runInNewContext(output.outputText, { exports: exported });
  const linked = { id: 'card', title: 'old', source: 'revision' };
  const rows = Array.from({ length: 96 }, (_, i) => ({ id: 'picker-' + i, title: 'Library match ' + i, source: 'revision-' + i }));
  const workbench = Object.assign(new exported.Workbench(), { cards: [linked, ...rows, { id: 'deleted', title: 'Library', source: 'revision', deleted: true }], t: value => value });
  view.findCards = query => workbench.codexCards(query);
  view.updateLinkSearch('');
  assert.equal(view.referenceCount, 96);
  assert.equal(view.references.totalCount(), 96);
  assert.deepEqual(plain(view.references.getData(95)), { id: 'picker-95', title: 'Library match 95' });
  view.updateLinkSearch('MATCH 95');
  assert.equal(view.referenceCount, 1);
  assert.deepEqual(plain(view.references.getData(0)), { id: 'picker-95', title: 'Library match 95' });
  assert.deepEqual(scrolls, [[0, false, 0]]);
});

test('an open picker refreshes the current search and invalidates late selections on library edits', async () => {
  const { view } = composerForTest();
  const choice = { id: 'picker-95', title: 'Prior title' };
  let release;
  view.hasReferenceCards = true;
  view.findCards = value => { assert.equal(value, 'title'); return [choice]; };
  view.updateLinkSearch('title');
  view.addLink = () => assert.fail('old selection added after a revision');
  view.readCard = () => new Promise(resolveRead => { release = resolveRead; });
  const pending = view.chooseReference(choice);
  view.findCards = value => { assert.equal(value, 'title'); return [{ ...choice, title: 'New title' }]; };
  view.referenceListChanged();
  release({ ...choice, source: 'old' });
  await pending;
  assert.equal(view.readingReference, false);
  assert.equal(view.references.getData(0).title, 'New title');
  view.hasReferenceCards = false;
  view.referenceListChanged();
  assert.equal(view.choosing, false);
  assert.equal(view.references.totalCount(), 0);
});

test('choosing a reference pins the current card and expires reads from a closed picker', async () => {
  const { view } = composerForTest();
  const choice = { id: 'picker-95', title: 'Prior title' };
  const picked = [];
  let release;
  view.addLink = value => { picked.push(plain(value)); view.closeLinkPicker(); };
  view.readCard = () => new Promise(resolveRead => { release = resolveRead; });
  const pending = view.chooseReference(choice);
  assert.equal(view.readingReference, true);
  assert.equal(view.canConfirmSend(), false);
  view.closeLinkPicker();
  release({ id: choice.id, title: 'Current title', source: 'current-record' });
  await pending;
  assert.deepEqual(picked, []);
  view.choosing = true;
  view.readCard = async () => ({ id: choice.id, title: 'Current title', source: 'current-record' });
  await view.chooseReference(choice);
  assert.deepEqual(picked, [{ id: choice.id, title: 'Current title', source: 'current-record' }]);
  view.choosing = true;
  view.readCard = async () => ({ id: choice.id, title: 'Deleted card', source: 'deleted-record', deleted: true });
  await view.chooseReference(choice);
  assert.equal(view.status, 'CodexReferenceUnavailable');
  assert.equal(view.choosing, true);
  assert.equal(view.readingReference, false);
  assert.equal(picked.length, 1);
  view.locale = 'en';
  view.readCard = async () => ({ id: choice.id, title: '', source: 'untitled-record' });
  await view.chooseReference(choice);
  assert.deepEqual(picked[1], { id: choice.id, title: load('UiStrings').uiText('还没起名字的想法', 'en'), source: 'untitled-record' });
});

test('the last destination and selected operation survive a draft save and cold history load', () => {
  const connection = { reference: modelScope.reference, revision: '1', model: 'historical', format: 'chat', target: '/v1/chat/completions' };
  const lastDestination = { origin: modelScope.origin, connection };
  const fixture = sessionHistory({ version: 1, current: 'a', chats: [{ ...savedSession, lastDestination }] });
  const first = fixture.open();
  first.save(first.load());
  const cold = fixture.open();
  const journal = cold.load();
  assert.equal(journal.chats[0].turns, undefined);
  journal.chats[0] = fixture.updateCodexChat(journal.chats[0], { draft: 'Draft remains', action: 'codex.assist.rewrite' });
  cold.save(journal);
  const saved = fixture.open().load().chats[0];
  assert.deepEqual(plain(saved.lastDestination), lastDestination);
  assert.equal(saved.action, 'codex.assist.rewrite');
  assert.equal(saved.draft, 'Draft remains');
});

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

test('a selected model survives session updates and restart at its own approved origin and API path', async () => {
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
  const read = await readConversationBook(fixture.open());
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
      return { job: task, result: { encoding: 'text', body, bodyBytes: Buffer.byteLength(body),
        headers: [{ name: 'Content-Type', encoding: 'text', value: 'Application/JSON; charset=utf-8' }] } };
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

test('a pinned revision is recorded only after the reader obtains matching card or attachment data', async () => {
  const { CodexTurnReader } = assistant();
  const asset = { id: 'asset', name: 'data.txt', byte_length: '9', sha256: 'digest' };
  const card = { id: 'one', source: 'frozen', title: 'Title', description: 'Card', tasks: [], assets: [asset] };
  let current = card;
  const reader = new CodexTurnReader(turn, [], async () => current);
  for (const ref of ['question', 'history', 'card:2', 'card:1/attachment:1']) await reader.read(call(ref));
  await reader.read({ ...call('card:1'), arguments: JSON.stringify({ ref: 'card:1', offset: 10000 }) });
  assert.equal(reader.readSource, undefined);
  current = { ...card, source: 'stale' };
  await reader.read(call('card:1'));
  assert.equal(reader.readSource, undefined);
  current = card;
  await reader.read(call('card:1'));
  assert.equal(reader.readSource, card.source);
  const attached = new CodexTurnReader(turn, [], async () => current, async () => ({ text: 'test', next_offset: null }));
  await attached.read(call('card:1/attachment:1'));
  assert.equal(attached.readSource, card.source);
  const changed = new CodexTurnReader(turn, [], async () => current, async () => {
    current = { ...card, source: 'new' };
    return { text: 'test', next_offset: null };
  });
  await changed.read(call('card:1/attachment:1'));
  assert.equal(changed.readSource, undefined);
  assert.equal(turn.readSource, undefined);
});

test('discovery and send map terminal receipts without reading rejected response bodies or resubmitting', async () => {
  let active;
  let reads = 0;
  const codes = [[401, 'CodexAuthenticationFailed'], [403, 'CodexAuthenticationFailed'],
    [404, 'CodexEndpointNotFound'], [429, 'CodexRateLimited'], [500, 'CodexServiceUnavailable'],
    [599, 'CodexServiceUnavailable'], [600, 'CodexRequestFailed'], [302, 'CodexRequestFailed'],
    [200, 'CodexUnconfirmedRequest', 'outcome-unknown'], [403, 'CodexConnectionChanged', 'revoked'],
    [401, 'CodexRequestFailed', 'failed'], [undefined, 'CodexRequestFailed']];
  const methods = [], ack = [];
  let next;
  const { CodexRun } = assistant({
    httpTaskPlugin: () => modelTransport,
    prepareHttpTask(_rev, _entry, _endpoint, method) {
      methods.push(method);
      return { plugin: { httpTask: { submission: String(methods.length) } } };
    },
    async submitHttpTask(command) {
      active = { submission: command.plugin.httpTask.submission, state: 'ready', ...next };
      return { job: active };
    },
    async controlHttpTask(action, submission) {
      if (action === 'plugin_http_read') {
        reads++;
        return { job: active, result: { headers: [{ name: 'content-type', encoding: 'text', value: 'text/html' }],
          body: '{"data":[]}', encoding: 'text', bodyBytes: 11 } };
      }
      if (action === 'plugin_http_acknowledge') { ack.push(submission); active = null; }
      return { job: active };
    }
  });
  for (const [httpStatus, code, status = 'completed'] of codes) {
    next = { status, httpStatus };
    const run = new CodexRun(modelProvider, () => true);
    await assert.rejects(run.listModels(), { message: code });
    await assert.rejects(run.request('POST', '/v1/responses', '{}', 'text/event-stream'), { message: code });
  }
  assert.deepEqual(methods, codes.flatMap(() => ['GET', 'POST']));
  assert.deepEqual(ack, methods.map((_, i) => String(i + 1)));
  assert.equal(reads, 0);
  next = { status: 'completed', httpStatus: 200 };
  await assert.rejects(new CodexRun(modelProvider, () => true).listModels(), /CodexIncompleteResponse/);
  assert.equal(reads, 1);
});

test('both APIs mark omitted lookups once, preserve the last group and charge the reminder to the request budget', async () => {
  const { CodexRun } = assistant();
  const library = { async transformBytes(_revision, _entry, _handler, bytes) {
    return Buffer.from(JSON.stringify({ instructions: 'Read', input: JSON.parse(Buffer.from(bytes).toString()) }));
  } };
  const plugin = { enabled: true, runnable: true, handlers: [{ name: 'codex.assist.session' }] };
  for (const format of ['chat', 'responses']) {
    const sent = [];
    const provider = { ...modelProvider, endpoint: { policy: { maxRequestBytes: 4800 } },
      connection: { ...modelProvider.connection, format } };
    const run = new CodexRun(provider, () => true);
    run.exchange = async body => {
      assert.ok(Buffer.byteLength(body) <= 4800);
      const json = JSON.parse(body);
      const items = format === 'chat' ? json.messages.slice(1) : json.input;
      sent.push(items);
      if (sent.length === 4) return { text: 'done', calls: [], replay: [] };
      const request = call('card:1', 'read-' + sent.length);
      return { text: '', calls: [{ ...request, id: request.call_id }], replay: [] };
    };
    assert.equal(await run.run(library, plugin, turn, [], async () => ({
      id: 'one', source: 'frozen', title: 'Linked', description: 'x'.repeat(3000), tasks: []
    }), () => {}), 'done');
    const reminder = 'Earlier reference lookups in this turn are available again through morrow_read.';
    assert.equal(sent[1].length, 2);
    for (const i of [2, 3]) {
      assert.equal(sent[i].length, 3);
      assert.deepEqual(sent[i][1], { role: 'user', content: reminder });
      assert.equal(sent[i][2].tool_call_id ?? sent[i][2].call_id, 'read-' + i);
    }
  }
});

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

test('a long card lists attachment handles before its body and reassembles across Unicode page boundaries', async () => {
  const { CodexTurnReader } = assistant();
  const ref = 'card:1';
  const linked = { ...card, description: '📄'.repeat(5000) + '尾', tasks: [{ text: 'Check', completion: 1 }],
    assets: [asset, { ...asset, id: 'second', name: '笔记📝.txt', byte_length: '42' }] };
  const attachments = [
    { ref: 'card:1/attachment:1', name: asset.name, bytes: asset.byte_length },
    { ref: 'card:1/attachment:2', name: '笔记📝.txt', bytes: '42' }
  ];
  const reader = new CodexTurnReader(turn, [], async () => linked, async () => {
    assert.fail('Listing attachment handles must not read the files');
  });
  const expected = { title: linked.title, attachments, body: linked.description, category: linked.category,
    stage: linked.stage, tasks: [{ text: 'Check', completed: true }] };
  const characters = [...JSON.stringify(expected)];
  let offset = 0, text = '';
  do {
    const page = JSON.parse((await reader.read({ ...call(ref), arguments: JSON.stringify({ ref, offset }) })).text);
    if (offset === 0) assert.ok(page.text.includes(JSON.stringify(attachments)), 'first page must list both attachments');
    assert.equal(page.characters, characters.length);
    assert.equal(page.text, characters.slice(offset, offset + 2400).join(''));
    assert.equal(page.next_offset, offset + 2400 < characters.length ? offset + 2400 : null);
    text += page.text;
    offset = page.next_offset;
  } while (offset !== null);
  assert.deepEqual(JSON.parse(text), expected);
});

test('cards without attachments omit the attachment list', async () => {
  const { CodexTurnReader } = assistant();
  for (const assets of [[], undefined]) {
    const reader = new CodexTurnReader(turn, [], async () => ({ ...card, assets }));
    const page = JSON.parse((await reader.read(call('card:1'))).text);
    assert.deepEqual(JSON.parse(page.text), { title: card.title, body: card.description,
      category: card.category, stage: card.stage, tasks: [] });
  }
});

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
    '@kit.ArkTS': kit, '@kit.CoreFileKit': {}, '@kit.CoreVisionKit': {}, '@kit.ImageKit': {}, '@kit.PDFKit': {},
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
    '@kit.ArkTS': kit, '@kit.CoreVisionKit': {}, '@kit.ImageKit': {}, '@kit.PDFKit': {},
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

test('local PDF viewing reads a verified dialog file with the separate page-image budget', async () => {
  const calls = [];
  const page = { text: '', image: 'data:image/jpeg;base64,/9j/AAAA', pages: 3, next_offset: 2,
    text_preview_truncated: false };
  const { readAttachmentPdfPage } = load('CodexAttachment', {
    './CodexText': codexText,
    'libmorrow.so': { default: { async codexPdf(request, fd) {
      assert.equal(fd, 81);
      assert.deepEqual(JSON.parse(request), { byte_length: 1024, sha256: asset.sha256, offset: 1,
        image_budget: 2 * 1024 * 1024, attachment_view: true });
      calls.push('read');
      return JSON.stringify({ ok: true, page });
    } } },
    '@kit.ArkTS': kit, '@kit.CoreVisionKit': {}, '@kit.ImageKit': {}, '@kit.PDFKit': {},
    '@kit.CoreFileKit': { fileIo: { OpenMode: { READ_ONLY: 0, NOFOLLOW: 65536 },
      async open(filePath, flags) {
        assert.equal(filePath, '/private/dialog/data');
        assert.equal(flags, 65536);
        calls.push('open');
        return { fd: 81 };
      },
      async close() { calls.push('close'); },
    } },
    './AttachmentFiles': { ATTACHMENT_EXPORT_LIMIT: 200 * 1024 * 1024 }, './Workbench': {},
  });
  const preview = { purpose: 'dialog', path: '/private/dialog/data', byte_length: '1024', sha256: asset.sha256 };
  assert.deepEqual(plain(await readAttachmentPdfPage(preview, 1)), page);
  await assert.rejects(readAttachmentPdfPage({ ...preview, purpose: 'inline' }, 1), /CodexAttachmentPdfUnreadable/);
  assert.deepEqual(calls, ['open', 'read', 'close']);
});

test('local PDF search checks the read-only dialog source, hit ranges and native reply bounds', async () => {
  const calls = [];
  const valid = { pages: 3, hits: [{ page: 1, start: 8, end: 12 }], incomplete: false, pages_without_text: [0, 2] };
  let search = valid;
  const { searchAttachmentPdf } = load('CodexAttachment', {
    './CodexText': codexText,
    'libmorrow.so': { default: { async attachmentPdfSearch(request, fd) {
      assert.equal(fd, 81);
      assert.deepEqual(JSON.parse(request), { byte_length: 1024, sha256: asset.sha256, query: 'page' });
      calls.push('search');
      return JSON.stringify({ ok: true, search });
    } } },
    '@kit.ArkTS': kit, '@kit.CoreVisionKit': {}, '@kit.ImageKit': {}, '@kit.PDFKit': {},
    '@kit.CoreFileKit': { fileIo: { OpenMode: { READ_ONLY: 0, NOFOLLOW: 65536 },
      async open(filePath, flags) {
        assert.equal(filePath, '/private/dialog/data');
        assert.equal(flags, 65536);
        calls.push('open');
        return { fd: 81 };
      },
      async close() { calls.push('close'); },
    } },
    './AttachmentFiles': { ATTACHMENT_EXPORT_LIMIT: 200 * 1024 * 1024 }, './Workbench': {},
  });
  const preview = { purpose: 'dialog', path: '/private/dialog/data', byte_length: '1024', sha256: asset.sha256 };
  assert.deepEqual(plain(await searchAttachmentPdf(preview, 'page')), valid);
  search = { ...valid, hits: [{ page: 3, start: 8, end: 12 }] };
  await assert.rejects(searchAttachmentPdf(preview, 'page'), /CodexAttachmentPdfUnreadable/);
  search = { ...valid, pages_without_text: [2, 2] };
  await assert.rejects(searchAttachmentPdf(preview, 'page'), /CodexAttachmentPdfUnreadable/);
  await assert.rejects(searchAttachmentPdf({ ...preview, purpose: 'inline' }, 'page'), /CodexAttachmentPdfUnreadable/);
  assert.deepEqual(calls, ['open', 'search', 'close', 'open', 'search', 'close', 'open', 'search', 'close']);
});

function opticalAttachment({ usePdfKit = false, available = true, text = '', recognize, init = async () => true }) {
  const events = [];
  const large = Buffer.alloc(3000, 0x41), small = Buffer.alloc(900, 0x42);
  const sentImage = 'data:image/jpeg;base64,' + small.toString('base64');
  const frame = { async release() { events.push('release pixels'); } };
  const { readCodexAttachment, recognizeAttachmentPdfPage, findOpticalPdfText } = load('CodexAttachment', {
    './CodexText': codexText,
    './AttachmentFiles': { ATTACHMENT_EXPORT_LIMIT: 200 * 1024 * 1024 },
    './Workbench': {},
    'libmorrow.so': { default: { async codexPdf(wire, fd) {
      assert.equal(fd, 81);
      assert.deepEqual(JSON.parse(wire), { byte_length: 1024, sha256: asset.sha256, offset: 1,
        image_budget: 1000, include_ocr_source: true });
      return JSON.stringify({ ok: true, page: { text, pages: 2, next_offset: null, image: sentImage,
        text_preview_truncated: false, ocr_jpeg: large.toString('base64') } });
    } } },
    '@kit.ArkTS': kit,
    '@kit.CoreFileKit': { fileIo: { OpenMode: { READ_ONLY: 0, NOFOLLOW: 65536 },
      async open() { return { fd: 81 }; },
      async close() { events.push('close verified fd'); }
    } },
    '@kit.CoreVisionKit': { textRecognition: {
      async init() { events.push('init OCR'); return init(); },
      async recognizeText(info) { assert.equal(info.pixelMap, frame); events.push('recognize'); return recognize(); },
      async release() { events.push('release OCR'); }
    } },
    '@kit.ImageKit': { image: {
      PixelMapFormat: { RGBA_8888: 3 },
      createImageSource(buffer) {
        assert.deepEqual(Buffer.from(buffer), large);
        return {
          async getImageInfo() { return {size: {width: 1200, height: 1600}}; },
          async createPixelMap(options) { assert.equal(options.desiredPixelFormat, 3); return frame; },
          async release() { events.push('release image source'); }
        };
      },
      createImagePacker() {
        let count = 0;
        return { async packToData() { return Uint8Array.from(count++ === 0 ? large : small).buffer; },
          async release() { events.push('release image packer'); } };
      }
    } },
    '@kit.PDFKit': { pdfService: { PdfMatrix: class {}, ParseResult: {PARSE_SUCCESS: 0}, PdfDocument: class {
      loadDocument() { return 0; }
      getPageCount() { return 2; }
      getPage(offset) {
        assert.equal(offset, 1);
        return { getWidth: () => 300, getHeight: () => 400, getTextContent: () => text,
          getAreaPixelMap(_matrix, width, height) {
            events.push([width, height]);
            return { async release() {} };
          },
          release() { events.push('release PDF page'); }
        };
      }
      releaseDocument() { events.push('release PDF'); }
    } } }
  }, { canIUse: cap => cap === 'SystemCapability.AI.OCR.TextRecognition' ? available : usePdfKit });
  const files = {
    async previewFile() { return { path: '/private/Review.pdf', token: 'verified' }; },
    async releasePreview(token) { assert.equal(token, 'verified'); events.push('release verified preview'); }
  };
  return { events, sentImage, findOpticalPdfText,
    read: () => readCodexAttachment(files, { ...card, revision: 'rev' }, asset, 1, 1000),
    recognizePage: () => recognizeAttachmentPdfPage('data:image/jpeg;base64,' + large.toString('base64')) };
}

test('scanned PDF pages use the original raster and only return the budgeted image and bounded OCR text', async () => {
  const body = '字'.repeat(2799) + '🧪';
  for (const usePdfKit of [false, true]) {
    const { events, sentImage, read } = opticalAttachment({ usePdfKit,
      recognize: async () => ({value: ' ' + body + '\u0000尾\n'}) });
    assert.deepEqual(plain(await read()), { image: sentImage, text: body, pages: 2, next_offset: null,
      text_preview_truncated: true });
    if (usePdfKit) {
      assert.deepEqual(events.slice(0, 5), [[1200, 1600], [864, 1152], 'release image packer', 'release PDF page', 'release PDF']);
    } else { assert.equal(events[0], 'close verified fd'); }
    assert.deepEqual(events.slice(-6), ['init OCR', 'recognize', 'release OCR', 'release pixels', 'release image source', 'release verified preview']);
  }
});

test('local Word preview binds a read-only document source and accepts only embedded image references', async () => {
  const markdown = load('Markdown');
  const picture = 'docx-' + 'e'.repeat(64);
  const inline = { text: 'Diagram', image: true, href: 'attachment:' + picture };
  const block = new markdown.MarkdownBlock();
  block.runs = [Object.assign(new markdown.MarkdownRun(), { text: 'Heading\nBody' }),
    Object.assign(new markdown.MarkdownRun(), inline)];
  const document = new markdown.MarkdownDoc(); document.blocks = [block];
  const page = { document, images: [{ id: picture, uri: 'data:image/png;base64,YWJj' }], next_offset: 4, omitted: false };
  const calls = [];
  const { readAttachmentDocx, docxPageText } = load('DocxAttachment', {
    './Markdown': markdown, './AttachmentFiles': { ATTACHMENT_EXPORT_LIMIT: 200 * 1024 * 1024 },
    './VerifiedImages': { VerifiedImageView: class {} },
    'libmorrow.so': { default: { async attachmentDocx(wire, fd) {
      assert.equal(fd, 81);
      assert.deepEqual(JSON.parse(wire), { byte_length: 1024, sha256: asset.sha256, offset: 3 });
      calls.push('read'); return JSON.stringify({ ok: true, page });
    } } },
    '@kit.CoreFileKit': { fileIo: { OpenMode: { READ_ONLY: 0, NOFOLLOW: 65536 },
      async open(name, flags) { assert.equal(name, '/private/dialog/original.docx'); assert.equal(flags, 65536);
        calls.push('open'); return { fd: 81 }; },
      async close() { calls.push('close'); },
    } },
  });
  const preview = { name: 'original.docx', purpose: 'dialog', path: '/private/dialog/original.docx',
    byte_length: '1024', sha256: asset.sha256 };
  const view = await readAttachmentDocx(preview, 3);
  assert.equal(view.nextOffset, 4);
  assert.equal(view.images[0].uri, page.images[0].uri);
  assert.equal(docxPageText(view.document), 'Heading\nBodyDiagram');
  block.runs[1].href = 'https://example.com/image.png';
  await assert.rejects(readAttachmentDocx(preview, 3), /DocxAttachmentUnreadable/);
  await assert.rejects(readAttachmentDocx({ ...preview, purpose: 'inline' }, 3), /DocxAttachmentUnreadable/);
  assert.deepEqual(calls, ['open', 'read', 'close', 'open', 'read', 'close']);
});

test('workbook preview closes the pinned source and preserves merged geometry and multiline clipboard text', async () => {
  const cells = [
    { row: 4, column: 2, rows: 1, columns: 2, source_row: 4, source_column: 1, value: 'Header', formula: null },
    { row: 5, column: 2, rows: 1, columns: 1, source_row: 5, source_column: 2, value: 'Line "one"\nLine two', formula: null },
    { row: 5, column: 3, rows: 1, columns: 1, source_row: 5, source_column: 3, value: null, formula: 'B4' },
  ];
  const view = { sheets: ['Plan'], sheet: 0, row: 4, column: 2, rows: 2, columns: 2,
    last_row: 5, last_column: 3, cells };
  const preview = { purpose: 'dialog', path: '/private/dialog/plan.xlsx', name: 'plan.XLSX',
    byte_length: '1024', sha256: asset.sha256 };
  const calls = [];
  const { readAttachmentXlsx, xlsxAddress, xlsxPosition, xlsxRangeText } = load('XlsxAttachment', {
    './AttachmentFiles': { ATTACHMENT_EXPORT_LIMIT: 200 * 1024 * 1024 },
    'libmorrow.so': { default: { async attachmentXlsx(wire, fd) {
      assert.equal(fd, 81);
      assert.deepEqual(JSON.parse(wire), { byte_length: 1024, sha256: asset.sha256, sheet: 0, row: 4, column: 2 });
      calls.push('read');
      return JSON.stringify({ ok: true, view });
    } } },
    '@kit.CoreFileKit': { fileIo: { OpenMode: { READ_ONLY: 0, NOFOLLOW: 65536 },
      async open(name, flags) { assert.equal(name, preview.path); assert.equal(flags, 65536); calls.push('open'); return { fd: 81 }; },
      async close(file) { assert.equal(file.fd, 81); calls.push('close'); },
    } },
  });
  const projected = await readAttachmentXlsx(preview, 0, 4, 2);
  assert.deepEqual(plain(projected), view);
  assert.equal(xlsxRangeText(projected), 'Header\t\n"Line ""one""\nLine two"\t');
  assert.equal(xlsxAddress(1048576, 16384), 'XFD1048576');
  assert.deepEqual(plain(xlsxPosition(' $xFd$1048576 ')), { row: 1048576, column: 16384 });
  assert.equal(xlsxPosition('XFE1'), undefined);
  assert.equal(xlsxPosition('A1048577'), undefined);
  cells[2].column = 2;
  await assert.rejects(readAttachmentXlsx(preview, 0, 4, 2), /XlsxAttachmentUnreadable/);
  await assert.rejects(readAttachmentXlsx({ ...preview, purpose: 'inline' }, 0, 4, 2), /XlsxAttachmentUnreadable/);
  assert.deepEqual(calls, ['open', 'read', 'close', 'open', 'read', 'close']);
});

test('PDF text layers skip recognition and a rejected OCR call preserves the budgeted scan', async () => {
  const embedded = opticalAttachment({ text: 'digital text', recognize: async () => assert.fail('OCR read a digital page') });
  assert.equal((await embedded.read()).text, 'digital text');
  assert.deepEqual(embedded.events, ['close verified fd', 'release verified preview']);
  const unavailable = opticalAttachment({ recognize: async () => { throw new Error('OCR busy'); } });
  assert.deepEqual(plain(await unavailable.read()), { text: '', image: unavailable.sentImage, pages: 2, next_offset: null,
    text_preview_truncated: false });
  assert.deepEqual(unavailable.events.slice(-4), ['release OCR', 'release pixels', 'release image source', 'release verified preview']);
});

test('reader OCR keeps full local text and maps multiline matches to original UTF-16 offsets', async () => {
  const text = '🙂İ  Foo\nbar\n' + '字'.repeat(4200);
  const fixture = opticalAttachment({ recognize: async () => ({ value: text }) });
  assert.deepEqual(plain(await fixture.recognizePage()), { text, truncated: false });
  const hits = plain(fixture.findOpticalPdfText(text, 'FOO bar', 2));
  assert.deepEqual(hits, [{ page: 2, start: 5, end: 12 }]);
  assert.equal(text.slice(hits[0].start, hits[0].end), 'Foo\nbar');
  assert.deepEqual(plain(fixture.findOpticalPdfText(text, 'i\u0307', 2)), [{ page: 2, start: 2, end: 3 }]);
  assert.deepEqual(fixture.events, ['init OCR', 'recognize', 'release OCR', 'release pixels', 'release image source']);
  const unavailable = opticalAttachment({ available: false, recognize: async () => assert.fail('OCR is unavailable') });
  assert.equal(await unavailable.recognizePage(), undefined);
  assert.deepEqual(unavailable.events, []);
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
  assert.equal(run.readSource, 'frozen');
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
