'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const source = path.resolve(__dirname, '../entry/src/main/ets/model/PluginEndpoints.ets');
const script = ts.transpileModule(fs.readFileSync(source, 'utf8'), {
  fileName: source + '.ts',
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 },
}).outputText;

const entry = { id: 'fixture.http', digest: 'a'.repeat(64), declaredIo: ['http-request'], approvedIo: ['http-request'] };
const policy = { packageId: entry.id, packageDigest: entry.digest, origin: 'https://example.com',
  profile: 1, methods: ['GET'], rootCertificate: '', maxRequestBytes: 65536, maxResponseBytes: 65536,
  maxHeaderBytes: 16384, maxConcurrent: 1, timeoutMs: 10000, maxFrameBytes: 131072 };
const record = { reference: 'b'.repeat(64), revision: '1', createdMs: '1796220000000',
  expiresMs: (1796220000000 + 7 * 86400000).toString(), disabled: false, expired: false, usesCredential: false,
  credentialExpiresMs: null, policy };
const snapshot = 'd'.repeat(64);

function fixture() {
  const calls = [], replies = [], exports = {};
  const sendRaw = async wire => {
    calls.push(JSON.parse(wire));
    assert.ok(replies.length, 'unrequested request');
    const next = replies.shift();
    if (next instanceof Error) throw next;
    return JSON.stringify(next);
  };
  vm.runInNewContext(script, { exports, require(name) {
    assert.equal(name, './Workbench');
    return { workbench: { sendRaw } };
  } }, { filename: source });
  return { model: exports, replies, calls };
}

test('endpoint pagination keeps a single verified snapshot across empty credential pages', async () => {
  const f = fixture();
  f.replies.push({ ok: true, plugin: { revision: '4', snapshot, after: 'a'.repeat(64), entries: [] } });
  f.replies.push({ ok: true, plugin: { revision: '4', snapshot, after: null, entries: [record] } });
  const entries = await f.model.readEndpointApprovals('4');
  assert.equal(entries.length, 1);
  assert.equal(entries[0].reference, record.reference);
  assert.equal(f.calls[1].plugin.endpoint.snapshot, snapshot);
  assert.equal(f.calls[1].plugin.endpoint.after, 'a'.repeat(64));

  f.replies.push({ ok: true, plugin: { revision: '4', snapshot, after: record.reference, entries: [record] } });
  f.replies.push({ ok: true, plugin: { revision: '4', snapshot: 'e'.repeat(64), after: null, entries: [] } });
  await assert.rejects(f.model.readEndpointApprovals('4'), /PluginEndpointSnapshotChanged/);
});

test('endpoint save freezes package selection and rejects uncertain or mismatched write receipts', async () => {
  const f = fixture();
  const draft = f.model.draftFromEndpoint();
  draft.packageId = entry.id;
  draft.origin = 'https://example.com/';
  draft.limits[3] = '129';
  await assert.rejects(f.model.saveEndpointApproval('4', entry, draft), /PluginEndpointLimitsInvalid/);
  assert.equal(f.calls.length, 0);
  draft.limits[3] = '1';
  f.replies.push({ ok: true, effect: 'committed', plugin: { revision: '4', record } });
  const saved = await f.model.saveEndpointApproval('4', entry, draft);
  assert.equal(saved.policy.origin, policy.origin);
  assert.equal(f.calls[0].plugin.endpoint.policy.packageDigest, entry.digest);
  assert.equal(f.calls[0].plugin.endpoint.expectedRevision, '0');

  f.replies.push({ ok: true, effect: 'committed', plugin: { revision: '4', record: { ...record, revision: '2' } } });
  await assert.rejects(f.model.saveEndpointApproval('4', entry, draft), error => error.uncertain === true);
  f.replies.push(new Error('bridge interrupted'));
  await assert.rejects(f.model.disableEndpointApproval(record), error => error.uncertain === true);
  f.replies.push(null);
  await assert.rejects(f.model.disableEndpointApproval(record), error => error.uncertain === true);
  assert.deepEqual(f.calls.map(call => call.action),
    ['plugin_endpoint_save', 'plugin_endpoint_save', 'plugin_endpoint_disable', 'plugin_endpoint_disable']);
});
