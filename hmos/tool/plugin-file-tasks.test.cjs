'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const { randomUUID } = require('node:crypto');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const source = path.resolve(__dirname, '../entry/src/main/ets/model/PluginFileTasks.ets');
const script = ts.transpileModule(fs.readFileSync(source, 'utf8'), {
  fileName: source + '.ts',
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 },
}).outputText;

const submission = 'a'.repeat(64);
const otherSubmission = 'b'.repeat(64);
const ready = { submission, phase: 'verified', terminal: true, length: 12, received: 12,
  sha256: 'd'.repeat(64), preview: 'ef'.repeat(12) };
const directory = { submission, phase: 'completed', terminal: true, entries: 71,
  metadataBytes: 11072, listed: 71, pages: 3 };
const success = (job = null, history = [], otherSession = false) => ({ ok: true, plugin: { job, history, otherSession } });
const start = (folder, id = submission) => ({
  action: folder ? 'plugin_directory_start' : 'plugin_file_start',
  plugin: folder ? { directoryTask: { submission: id } } : { fileTask: { submission: id } },
});

function fixture() {
  const files = new Map();
  const handles = new Map();
  const flushed = new Set();
  const replies = [];
  const calls = [];
  const exports = {};
  let storageAvailable = true;
  let nextFd = 0;

  function read(file) {
    if (!files.has(file)) throw Object.assign(new Error('Missing journal'), { code: 13900002 });
    return files.get(file);
  }

  const fileIo = {
    OpenMode: { CREATE: 1, WRITE_ONLY: 2, NOFOLLOW: 4 },
    statSync: file => ({ size: read(file).length }),
    readTextSync: file => read(file).toString(),
    openSync(file) {
      if (!storageAvailable) throw new Error('Storage unavailable');
      const fd = ++nextFd;
      handles.set(fd, file);
      files.set(file, Buffer.alloc(0));
      return { fd };
    },
    writeSync(fd, bytes) {
      const file = handles.get(fd);
      const chunk = Buffer.from(bytes);
      files.set(file, Buffer.concat([read(file), chunk]));
      return chunk.length;
    },
    fsyncSync(fd) { flushed.add(handles.get(fd)); },
    closeSync(file) { handles.delete(file.fd); },
    renameSync(from, to) {
      assert.ok(flushed.delete(from), 'Commit only after writing and flushing the journal');
      files.set(to, read(from));
      files.delete(from);
    },
    unlinkSync(file) { files.delete(file); },
  };

  async function respond(wire, scope, fd) {
    const command = JSON.parse(wire);
    calls.push({ ...command, scope, fd });
    if (fd !== undefined) {
      const kind = command.action === 'plugin_directory_start' ? 'directory' : 'file';
      const file = '/test/plugin-read-v1-' + kind + (scope ? '-' + scope : '') + '.json';
      assert.equal(JSON.parse(read(file)).current.submission, command.plugin[kind + 'Task'].submission);
    }
    assert.ok(replies.length, 'Unexpected native call');
    const reply = replies.shift();
    if (reply instanceof Error) throw reply;
    return JSON.stringify(reply);
  }

  vm.runInNewContext(script, { exports, require(name) {
    if (name === '@kit.ArkTS') {
      return { util: { generateRandomUUID: () => randomUUID(), TextEncoder: class {
        encodeInto(text) { return new TextEncoder().encode(text); }
      } } };
    }
    if (name === '@kit.CoreFileKit') return { fileIo };
    assert.equal(name, './Workbench');
    return { workbench: { sendRaw: respond, importFd: (wire, fd, scope) => respond(wire, scope, fd) } };
  } }, { filename: source });

  return {
    files, calls, replies, storageAvailable(available) { storageAvailable = available; },
    open: (scope = '', folder = false) => new exports.FileTaskSession('/test', scope, folder),
  };
}

test('file receipt is recovered after a restart and archived without a stale native acknowledgement', async () => {
  const f = fixture();
  f.replies.push(success(ready));
  assert.equal((await f.open().submit(start(false), { fd: 9 })).job.preview, ready.preview);
  const restarted = f.open();
  f.replies.push(success());
  const recovered = await restarted.control('status');
  assert.equal(recovered.recovered, true);
  assert.equal(recovered.job.sha256, ready.sha256);
  assert.equal(recovered.job.preview, null);
  f.replies.push(success());
  const archived = await restarted.control('acknowledge', submission);
  assert.equal(archived.pending, '');
  assert.equal(archived.history[0].submission, submission);
  assert.equal(archived.history[0].sha256, ready.sha256);
  assert.equal(archived.history[0].preview, null);
  assert.deepEqual(f.calls.map(call => call.action), ['plugin_file_start', 'plugin_file_status', 'plugin_file_status']);
});

test('an interrupted start retains the ID, refuses a foreign job and archives Unknown only after fresh idle status', async () => {
  const f = fixture();
  f.replies.push(new Error('Lost start response'));
  await assert.rejects(f.open().submit(start(false), { fd: 4 }), error => error.uncertain === true);
  const restarted = f.open();
  f.replies.push(success());
  assert.equal((await restarted.control('status')).pending, submission);
  await assert.rejects(restarted.submit(start(false, otherSubmission), { fd: 7 }), /PluginFileJobActive/);
  f.replies.push(success({ ...ready, submission: otherSubmission }));
  const occupied = await restarted.control('abandon', submission);
  assert.equal(occupied.otherSession, true);
  assert.equal(occupied.job, null);
  assert.equal(occupied.pending, submission);
  f.replies.push(success());
  const archived = await restarted.control('abandon', submission);
  assert.equal(archived.pending, '');
  assert.equal(archived.history[0].submission, submission);
  assert.equal(archived.history[0].phase, 'unknown');
  assert.equal(f.calls.filter(call => call.action === 'plugin_file_start').length, 1);
});

test('directory counts are scoped to the original library and a lost acknowledgement cannot be replayed', async () => {
  const f = fixture();
  const original = f.open('library-ABC123', true);
  f.replies.push(success(directory));
  await original.submit(start(true), { fd: 18 });
  f.replies.push(success(directory), new Error('Lost acknowledgement'));
  await assert.rejects(original.control('acknowledge', submission), error => error.uncertain === true);
  f.replies.push(success());
  const different = await f.open('library-ABC124', true).control('status');
  assert.equal(different.job, null);
  assert.equal(different.pending, '');
  assert.equal(different.history.length, 0);
  const restarted = f.open('library-ABC123', true);
  f.replies.push(success(null, [directory]));
  const recovered = await restarted.control('status');
  assert.equal(recovered.job.entries, 71);
  assert.equal(recovered.job.metadataBytes, 11072);
  assert.equal(recovered.job.pages, 3);
  f.replies.push(success());
  const archived = await restarted.control('acknowledge', submission);
  assert.equal(archived.history[0].entries, 71);
  assert.equal(f.calls.filter(call => call.action === 'plugin_directory_acknowledge').length, 1);
  assert.equal(f.calls[0].scope, 'library-ABC123');
});

test('confirmed rejection clears its own attempt and storage failure prevents dispatch', async () => {
  const f = fixture();
  const reader = f.open();
  f.replies.push({ ok: false, effect: 'not_committed', error: 'PluginFileSelectionChanged' }, success());
  await assert.rejects(reader.submit(start(false), { fd: 4 }), error => error.uncertain === false);
  assert.equal((await reader.control('status')).pending, '');
  f.storageAvailable(false);
  await assert.rejects(reader.submit(start(false, otherSubmission), { fd: 7 }), /PluginFileHistoryUnavailable/);
  assert.equal(f.calls.filter(call => call.fd !== undefined).length, 1);
});

test('acknowledgement archives the final native receipt if authority changed after the last status', async () => {
  const f = fixture();
  const reader = f.open();
  f.replies.push(success(ready));
  await reader.submit(start(false), { fd: 4 });
  const revoked = { ...ready, phase: 'revoked', sha256: null, preview: null };
  f.replies.push(success(ready), success(null, [revoked]));
  const archived = await reader.control('acknowledge', submission);
  assert.equal(archived.history[0].phase, 'revoked');
  assert.equal(archived.history[0].sha256, null);
});

test('a queued picker descriptor cannot be admitted by a different open library', async () => {
  const workbenchSource = path.resolve(__dirname, '../entry/src/main/ets/model/Workbench.ets');
  const compiled = ts.transpileModule(fs.readFileSync(workbenchSource, 'utf8'), {
    fileName: workbenchSource + '.ts',
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 },
  }).outputText;
  const exported = {};
  const imports = [];
  const reads = [];
  const native = {
    request: async wire => {
      const command = JSON.parse(wire);
      reads.push(command);
      return JSON.stringify({ ok: true, library_scope: command.path });
    },
    importFile: async (wire, fd) => { imports.push({ wire, fd }); return 'imported'; },
  };
  vm.runInNewContext(compiled, { exports: exported, require(name) {
    if (name === 'libmorrow.so') return { default: native };
    if (name === '@kit.ArkTS') return { util: { generateRandomUUID: () => randomUUID() } };
    assert.equal(name, './WorkspaceCatalog');
    return { readWorkspace: async () => ({ ok: true }) };
  } }, { filename: workbenchSource });
  const workbench = exported.workbench;
  await workbench.send(JSON.stringify({ action: 'open', path: 'library-ABC123' }));
  const changed = workbench.send(JSON.stringify({ action: 'open', path: 'library-ABC124' }));
  const previousImport = workbench.importFd('old descriptor', 21, 'library-ABC123');
  const previousStatus = workbench.sendRaw('{"action":"plugin_file_status"}', 'library-ABC123');
  await changed;
  await assert.rejects(previousImport, /PluginFileLibraryChanged/);
  await assert.rejects(previousStatus, /PluginFileLibraryChanged/);
  assert.equal(reads.length, 2);
  assert.equal(imports.length, 0);
  assert.equal(await workbench.importFd('current descriptor', 22, 'library-ABC124'), 'imported');
  assert.deepEqual(imports, [{ wire: 'current descriptor', fd: 22 }]);
});
