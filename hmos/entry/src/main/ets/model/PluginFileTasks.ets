import { util } from '@kit.ArkTS';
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
let pendingSubmission: string = '';
let pendingDirectory: string = '';

export function filePendingSubmission(directory: boolean = false): string {
  return directory ? pendingDirectory : pendingSubmission;
}

export function clearFilePendingSubmission(submission: string, directory: boolean = false): void {
  if (filePendingSubmission(directory) !== submission) { return; }
  if (directory) { pendingDirectory = ''; } else { pendingSubmission = ''; }
}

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
  if (!value || !/^[0-9a-f]{64}$/.test(value.submission) || typeof value.terminal !== 'boolean') { return false; }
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

async function call(command: FileTaskCommand, file?: SelectedPluginFile): Promise<FileTaskView> {
  const directory = command.action.startsWith('plugin_directory_');
  let reply: Reply;
  try {
    const serialized = JSON.stringify(command);
    const result = file ? await workbench.importFd(serialized, file.fd) : await workbench.sendRaw(serialized);
    reply = JSON.parse(result) as Reply;
  } catch (_) {
    throw new FileTaskError('PluginFileReplyUnavailable', true);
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

export async function submitFileTask(command: FileTaskCommand, file: SelectedPluginFile): Promise<FileTaskView> {
  const directory = command.action === 'plugin_directory_start';
  if (filePendingSubmission(directory)) { throw new FileTaskError('PluginFileJobActive', false); }
  const submission = (directory ? command.plugin.directoryTask! : command.plugin.fileTask!).submission;
  if (directory) { pendingDirectory = submission; } else { pendingSubmission = submission; }
  try {
    const view = await call(command, file);
    if (view.job?.submission !== submission) { throw new FileTaskError('PluginFileReplyUnavailable', true); }
    clearFilePendingSubmission(submission, directory);
    return view;
  } catch (error) {
    const failure = error as FileTaskError;
    if (!failure.uncertain) { clearFilePendingSubmission(submission, directory); }
    throw failure;
  }
}

export async function controlFileTask(action: string, submission: string): Promise<FileTaskView> {
  const directory = action.startsWith('plugin_directory_');
  const args: PluginArgs = { revision: '' };
  if (directory) { args.directoryTask = { submission }; } else { args.fileTask = { submission }; }
  const view = await call({ action, plugin: args });
  if (action.endsWith('_cancel') && view.job?.submission !== submission) {
    throw new FileTaskError('PluginFileReplyUnavailable', true);
  }
  if (action.endsWith('_acknowledge') && (view.job || view.history[0]?.submission !== submission)) {
    throw new FileTaskError('PluginFileReplyUnavailable', true);
  }
  if (view.job) { clearFilePendingSubmission(view.job.submission, directory); }
  return view;
}
