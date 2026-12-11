import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { SelectedPluginFile } from './PluginFiles';
import { PluginEntry } from './PluginWorkbench';
import { workbench } from './Workbench';

export interface FileTaskChoice {
  key: string;
  label: string;
  plugin: PluginEntry;
  handler: string;
}

export interface FileTaskReceipt {
  submission: string;
  phase: string;
  terminal: boolean;
  length: number | null;
  received: number;
  sha256: string | null;
  preview: string | null;
  entries?: number | null;
  metadataBytes?: number;
  listed?: number;
  pages?: number;
}

export class FileTaskView {
  job: FileTaskReceipt | null = null;
  history: FileTaskReceipt[] = [];
  otherSession: boolean = false;
  pending: string = '';
  recovered: boolean = false;
}

interface TaskArgs {
  submission: string;
  maxBytes?: number;
  maxEntries?: number;
  maxMetadataBytes?: number;
  timeoutMs?: number;
}
interface PluginArgs {
  revision: string;
  id?: string;
  digest?: string;
  handler?: string;
  fileTask?: TaskArgs;
  directoryTask?: TaskArgs;
}
export interface FileTaskCommand { action: string; plugin: PluginArgs; }
interface Reply { ok: boolean; error: string; effect: string; plugin?: FileTaskView; }

interface ReadAttempt {
  submission: string;
  receipt: FileTaskReceipt | null;
}

interface ReadJournal {
  version: number;
  current: ReadAttempt | null;
  history: FileTaskReceipt[];
}

export type ReadControl = 'status' | 'cancel' | 'acknowledge' | 'abandon';

export class FileTaskError extends Error {
  readonly uncertain: boolean;
  constructor(message: string, uncertain: boolean) {
    super(message);
    this.uncertain = uncertain;
  }
}

const maxFileBytes: number = 256 * 1024 * 1024;
const maxDirectoryEntries: number = 1024;
const maxDirectoryBytes: number = 1024 * 1024;
const failures: string[] = ['cancelled', 'revoked', 'expired', 'quota', 'source', 'guest', 'unknown'];
const submissionId: RegExp = /^[0-9a-f]{64}$/;
const journalLimit: number = 16384;

export function fileTaskChoices(plugins: PluginEntry[], directory: boolean = false): FileTaskChoice[] {
  const result: FileTaskChoice[] = [];
  for (const plugin of plugins) {
    if (!plugin.enabled || plugin.approvedIo?.includes(directory ? 'file-list' : 'file-read') !== true) { continue; }
    const handlers = directory ? plugin.directoryHandlers : plugin.fileHandlers;
    for (const handler of handlers ?? []) {
      result.push({ key: plugin.digest + ':' + handler, label: plugin.name + ' · ' + handler, plugin, handler });
    }
  }
  return result;
}

export function prepareFileTask(revision: string, choice: FileTaskChoice, ceiling: string, timeout: string,
  metadata?: string): FileTaskCommand {
  const directory = metadata !== undefined;
  if (!/^\d{1,9}$/.test(ceiling) || Number(ceiling) > (directory ? maxDirectoryEntries : maxFileBytes) ||
    !/^[1-9]\d{0,4}$/.test(timeout) || Number(timeout) > 30000 ||
    (directory && (!/^\d{1,7}$/.test(metadata!) || Number(metadata) > maxDirectoryBytes))) {
    throw new FileTaskError('PluginFileOptionsInvalid', false);
  }
  const submission = (util.generateRandomUUID(true) + util.generateRandomUUID(true)).replace(/-/g, '').toLowerCase();
  const plugin: PluginArgs = { revision, id: choice.plugin.id, digest: choice.plugin.digest, handler: choice.handler };
  if (directory) {
    plugin.directoryTask = { submission, maxEntries: Number(ceiling), maxMetadataBytes: Number(metadata),
      timeoutMs: Number(timeout) };
  } else { plugin.fileTask = { submission, maxBytes: Number(ceiling), timeoutMs: Number(timeout) }; }
  return { action: directory ? 'plugin_directory_start' : 'plugin_file_start', plugin };
}

function boundedCount(value: number | undefined, ceiling: number): boolean {
  return typeof value === 'number' && Number.isInteger(value) && value >= 0 && value <= ceiling;
}

function validReceipt(value: FileTaskReceipt, history: boolean, directory: boolean): boolean {
  if (!value || typeof value.submission !== 'string' || !submissionId.test(value.submission) ||
    typeof value.terminal !== 'boolean') { return false; }
  if (directory) {
    const phase = value.terminal ? value.phase === 'completed' || failures.includes(value.phase)
      : ['capturing', 'running', 'stopping'].includes(value.phase);
    if (!phase || !boundedCount(value.metadataBytes, maxDirectoryBytes) ||
      !boundedCount(value.pages, maxDirectoryEntries) || !boundedCount(value.listed, value.entries ?? 0)) { return false; }
    return value.entries === null ? value.metadataBytes === 0 && value.pages === 0 && value.phase !== 'completed'
      : boundedCount(value.entries, maxDirectoryEntries);
  }
  const phase = value.terminal ? ['verified', 'integrity'].includes(value.phase) || failures.includes(value.phase)
    : ['capturing', 'reading', 'finishing', 'stopping'].includes(value.phase);
  if (!phase || !Number.isInteger(value.received) || value.received < 0 ||
    (value.length === null ? value.received !== 0 : !Number.isInteger(value.length) ||
      value.length < value.received || value.length > maxFileBytes)) { return false; }
  if (value.phase === 'verified') {
    return value.length !== null && value.length === value.received && value.sha256 !== null &&
      /^[0-9a-f]{64}$/.test(value.sha256) && (history ? value.preview === null : value.preview !== null &&
      /^[0-9a-f]*$/.test(value.preview) && value.preview.length === Math.min(value.length, 64) * 2);
  }
  return value.sha256 === null && value.preview === null;
}

async function call(command: FileTaskCommand, scope: string, file?: SelectedPluginFile): Promise<FileTaskView> {
  const directory = command.action.startsWith('plugin_directory_');
  let reply: Reply;
  try {
    const serialized = JSON.stringify(command);
    const result = file ? await workbench.importFd(serialized, file.fd, scope) : await workbench.sendRaw(serialized, scope);
    reply = JSON.parse(result) as Reply;
  } catch (error) {
    const changed = (error as Error).message === 'PluginFileLibraryChanged';
    throw new FileTaskError(changed ? 'PluginFileLibraryChanged' : 'PluginFileReplyUnavailable', !changed);
  }
  if (!reply?.ok) {
    throw new FileTaskError(reply?.error || 'PluginFileReplyUnavailable', reply?.effect !== 'not_committed');
  }
  const view = reply.plugin;
  if (!view || typeof view.otherSession !== 'boolean' || (view.job !== null && !validReceipt(view.job!, false, directory)) ||
    !Array.isArray(view.history) || view.history.length > 5 ||
    view.history.some((receipt: FileTaskReceipt): boolean => !validReceipt(receipt, true, directory) || !receipt.terminal)) {
    throw new FileTaskError('PluginFileReplyUnavailable', true);
  }
  return view;
}

function retainedReceipt(value: FileTaskReceipt): FileTaskReceipt {
  // The file prefix and the selected URI stay within the original live view.
  return { submission: value.submission, phase: value.phase, terminal: true, length: value.length ?? null,
    received: value.received ?? 0, sha256: value.sha256 ?? null, preview: null, entries: value.entries,
    metadataBytes: value.metadataBytes, listed: value.listed, pages: value.pages };
}

export class FileTaskSession {
  private readonly scope: string;
  private readonly path: string;
  private readonly directory: boolean;

  constructor(root: string, scope: string, directory: boolean) {
    if (scope && !/^library-[A-Za-z0-9]{6}$/.test(scope)) { throw new FileTaskError('PluginFileLibraryChanged', false); }
    this.scope = scope;
    this.directory = directory;
    this.path = root + '/plugin-read-v1-' + (directory ? 'directory' : 'file') + (scope ? '-' + scope : '') + '.json';
  }

  private read(): ReadJournal {
    try {
      if (fs.statSync(this.path).size > journalLimit) { throw new Error('Oversized file task journal'); }
      const value = JSON.parse(fs.readTextSync(this.path)) as ReadJournal;
      if (!value || value.version !== 1 || !Array.isArray(value.history) || value.history.length > 5 ||
        value.history.some((item: FileTaskReceipt): boolean => !this.validStored(item)) ||
        new Set(value.history.map((item: FileTaskReceipt): string => item.submission)).size !== value.history.length) {
        throw new Error('Invalid file task journal');
      }
      const current = value.current;
      if (current !== null && (!current || typeof current.submission !== 'string' || !submissionId.test(current.submission) ||
        value.history.some((item: FileTaskReceipt): boolean => item.submission === current.submission) ||
        (current.receipt !== null && (!this.validStored(current.receipt) || current.receipt.submission !== current.submission)))) {
        throw new Error('Invalid current file task');
      }
      return value;
    } catch (error) {
      if ((error as BusinessError).code === 13900002) { return { version: 1, current: null, history: [] }; }
      throw new FileTaskError('PluginFileHistoryUnavailable', true);
    }
  }

  private validStored(value: FileTaskReceipt): boolean {
    return validReceipt(value, true, this.directory) && value.terminal && value.preview === null;
  }

  private save(value: ReadJournal): void {
    const temporary = this.path + '.' + util.generateRandomUUID(true) + '.tmp';
    try {
      const bytes = new util.TextEncoder().encodeInto(JSON.stringify(value));
      if (bytes.length > journalLimit) { throw new Error('Oversized file task journal'); }
      const file = fs.openSync(temporary, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.NOFOLLOW);
      try {
        for (let offset = 0; offset < bytes.byteLength;) {
          const written = fs.writeSync(file.fd, bytes.buffer.slice(bytes.byteOffset + offset, bytes.byteOffset + bytes.byteLength));
          if (written <= 0 || written > bytes.byteLength - offset) { throw new Error('Incomplete file task journal'); }
          offset += written;
        }
        fs.fsyncSync(file.fd);
      } finally { fs.closeSync(file); }
      fs.renameSync(temporary, this.path);
    } catch (_) {
      try { fs.unlinkSync(temporary); } catch (_) {}
      throw new FileTaskError('PluginFileHistoryUnavailable', true);
    }
  }

  private view(native: FileTaskView): FileTaskView {
    const state = this.read();
    const current = state.current;
    const result = new FileTaskView();
    result.history = state.history;
    result.pending = current?.submission ?? '';
    const owned = !!native.job && native.job.submission === current?.submission;
    result.otherSession = native.otherSession || (!!native.job && !owned);
    result.job = owned ? native.job : null;
    if (current) {
      const observed = result.job?.terminal ? result.job :
        native.history.find((entry: FileTaskReceipt): boolean => entry.submission === current.submission);
      if (observed) {
        const receipt = retainedReceipt(observed);
        if (JSON.stringify(current.receipt) !== JSON.stringify(receipt)) {
          current.receipt = receipt;
          this.save(state);
        }
      }
      if (!result.job && current.receipt && !result.otherSession) {
        result.job = current.receipt;
        result.recovered = true;
      }
    }
    return result;
  }

  async submit(command: FileTaskCommand, file: SelectedPluginFile): Promise<FileTaskView> {
    const state = this.read();
    if (state.current) { throw new FileTaskError('PluginFileJobActive', false); }
    const submission = (this.directory ? command.plugin.directoryTask : command.plugin.fileTask)?.submission;
    if (!submission || !submissionId.test(submission) || command.action !== this.action('start') ||
      state.history.some((entry: FileTaskReceipt): boolean => entry.submission === submission)) {
      throw new FileTaskError('PluginFileOptionsInvalid', false);
    }
    state.current = { submission, receipt: null };
    this.save(state);
    try {
      const native = await call(command, this.scope, file);
      if (native.job?.submission !== submission) { throw new FileTaskError('PluginFileReplyUnavailable', true); }
      return this.view(native);
    } catch (error) {
      const failure = error as FileTaskError;
      if (!failure.uncertain) {
        const latest = this.read();
        if (latest.current?.submission === submission) {
          latest.current = null;
          this.save(latest);
        }
      }
      throw failure;
    }
  }

  private action(suffix: string): string {
    return (this.directory ? 'plugin_directory_' : 'plugin_file_') + suffix;
  }

  private inspect(action: string, submission: string): Promise<FileTaskView> {
    const plugin: PluginArgs = { revision: '' };
    if (this.directory) { plugin.directoryTask = { submission }; } else { plugin.fileTask = { submission }; }
    return call({ action: this.action(action), plugin }, this.scope);
  }

  async control(action: ReadControl, submission: string = ''): Promise<FileTaskView> {
    if (action === 'status') { return this.view(await this.inspect('status', '')); }
    if (this.read().current?.submission !== submission) { throw new FileTaskError('PluginFileReplyUnavailable', true); }
    if (action === 'cancel') {
      const cancelled = await this.inspect('cancel', submission);
      if (cancelled.job?.submission !== submission) { throw new FileTaskError('PluginFileReplyUnavailable', true); }
      return this.view(cancelled);
    }
    let native = await this.inspect('status', '');
    const before = this.view(native);
    if (before.otherSession || (action === 'abandon' ? before.job !== null : !before.job?.terminal)) { return before; }
    let confirmed: FileTaskReceipt | null = before.job;
    if (action === 'acknowledge' && !before.recovered) {
      native = await this.inspect('acknowledge', submission);
      if (native.job || native.history[0]?.submission !== submission) {
        throw new FileTaskError('PluginFileReplyUnavailable', true);
      }
      confirmed = native.history[0];
    }
    const latest = this.read();
    if (latest.current?.submission !== submission) { throw new FileTaskError('PluginFileReplyUnavailable', true); }
    const interrupted: FileTaskReceipt = { submission, phase: 'unknown', terminal: true, length: null, received: 0,
      sha256: null, preview: null, entries: null, metadataBytes: 0, listed: 0, pages: 0 };
    const receipt = action === 'abandon' ? interrupted : confirmed ? retainedReceipt(confirmed) : null;
    if (!receipt) { throw new FileTaskError('PluginFileHistoryUnavailable', true); }
    latest.current = null;
    latest.history = [receipt].concat(latest.history).slice(0, 5);
    this.save(latest);
    return this.view(native);
  }
}
