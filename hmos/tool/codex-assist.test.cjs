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
const kit = { util: {
  TextEncoder: class { encodeInto(str) { return new TextEncoder().encode(str); } },
  TextDecoder: { create() { const decoder = new TextDecoder('utf-8', { fatal: true });
    return { decodeWithStream(bytes, options) { return decoder.decode(bytes, options); } }; } },
  Base64Helper: class { decodeSync(text) { return new Uint8Array(Buffer.from(text, 'base64')); } }
} };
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
  return load('CodexAssist', { '@kit.ArkTS': kit, './CodexResponse': response, './PluginHttpTasks': http });
}
const turn = { number: 2, question: 'Read the linked card', action: 'codex.assist.ask', state: 'sending',
  answer: '', error: '', references: [{ id: 'one', title: 'Linked', source: 'frozen' }] };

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
