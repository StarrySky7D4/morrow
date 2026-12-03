'use strict';

const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

function load(name, imports = {}) {
  const path = resolve(__dirname, '../entry/src/main/ets/model', name + '.ets');
  const exports = {};
  const source = ts.transpileModule(readFileSync(path, 'utf8'), { compilerOptions: {
    module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020
  }}).outputText;
  vm.runInNewContext(source, { exports, require(specifier) {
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
  assert.match((await read.read(call('card:1'))), /original/);
  revision = 'changed';
  assert.deepEqual(JSON.parse(await read.read(call('card:1'))), { error: 'Card changed or unavailable' });
  assert.deepEqual(JSON.parse(await read.read(call('card:2'))), { error: 'Card is not linked to this turn' });
  assert.deepEqual(JSON.parse(await read.read(call('turn:1'))), { error: 'Turn is not available' });
  assert.deepEqual(seen, ['one', 'one']);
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
