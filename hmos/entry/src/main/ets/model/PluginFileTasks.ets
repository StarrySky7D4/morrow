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
}

export class FileTaskView {
  job: FileTaskReceipt | null = null;
  history: FileTaskReceipt[] = [];
  otherSession: boolean = false;
}

interface TaskArgs { submission: string; maxBytes?: number; timeoutMs?: number; }
interface PluginArgs { revision: string; id?: string; digest?: string; handler?: string; fileTask: TaskArgs; }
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
const activePhases: string[] = ['capturing', 'reading', 'finishing', 'stopping'];
const terminalPhases: string[] = ['verified', 'cancelled', 'revoked', 'expired', 'quota', 'source', 'guest',
  'integrity', 'unknown'];
let pendingSubmission: string = '';

export function filePendingSubmission(): string { return pendingSubmission; }

export function clearFilePendingSubmission(submission: string): void {
  if (pendingSubmission === submission) { pendingSubmission = ''; }
}

export function fileTaskChoices(plugins: PluginEntry[]): FileTaskChoice[] {
  const result: FileTaskChoice[] = [];
  for (const plugin of plugins) {
    if (!plugin.enabled || plugin.approvedIo?.includes('file-read') !== true) { continue; }
    for (const handler of plugin.fileHandlers ?? []) {
      result.push({ key: plugin.digest + ':' + handler, label: plugin.name + ' · ' + handler, plugin, handler });
    }
  }
  return result;
}

export function prepareFileTask(revision: string, choice: FileTaskChoice, ceiling: string, timeout: string): FileTaskCommand {
  if (!/^\d{1,9}$/.test(ceiling) || Number(ceiling) > maxFileBytes || !/^[1-9]\d{0,4}$/.test(timeout) ||
    Number(timeout) > 30000) {
    throw new FileTaskError('PluginFileOptionsInvalid', false);
  }
  const submission = (util.generateRandomUUID(true) + util.generateRandomUUID(true)).replace(/-/g, '').toLowerCase();
  return { action: 'plugin_file_start', plugin: { revision, id: choice.plugin.id, digest: choice.plugin.digest,
    handler: choice.handler, fileTask: { submission, maxBytes: Number(ceiling), timeoutMs: Number(timeout) } } };
}

function validReceipt(value: FileTaskReceipt, history: boolean): boolean {
  if (!value || !/^[0-9a-f]{64}$/.test(value.submission) ||
    !(value.terminal ? terminalPhases : activePhases).includes(value.phase) ||
    typeof value.terminal !== 'boolean' || !Number.isInteger(value.received) || value.received < 0 ||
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
  if (!view || typeof view.otherSession !== 'boolean' || (view.job !== null && !validReceipt(view.job!, false)) ||
    !Array.isArray(view.history) || view.history.length > 5 ||
    view.history.some((receipt: FileTaskReceipt): boolean => !validReceipt(receipt, true) || !receipt.terminal)) {
    throw new FileTaskError('PluginFileReplyUnavailable', true);
  }
  return view;
}

export async function submitFileTask(command: FileTaskCommand, file: SelectedPluginFile): Promise<FileTaskView> {
  if (pendingSubmission) { throw new FileTaskError('PluginFileJobActive', false); }
  const submission = command.plugin.fileTask.submission;
  pendingSubmission = submission;
  try {
    const view = await call(command, file);
    if (view.job?.submission !== submission) { throw new FileTaskError('PluginFileReplyUnavailable', true); }
    clearFilePendingSubmission(submission);
    return view;
  } catch (error) {
    const failure = error as FileTaskError;
    if (!failure.uncertain) { clearFilePendingSubmission(submission); }
    throw failure;
  }
}

export async function controlFileTask(action: string, submission: string): Promise<FileTaskView> {
  const view = await call({ action, plugin: { revision: '', fileTask: { submission } } });
  if (action === 'plugin_file_cancel' && view.job?.submission !== submission) {
    throw new FileTaskError('PluginFileReplyUnavailable', true);
  }
  if (action === 'plugin_file_acknowledge' && (view.job || view.history[0]?.submission !== submission)) {
    throw new FileTaskError('PluginFileReplyUnavailable', true);
  }
  if (view.job) { clearFilePendingSubmission(view.job.submission); }
  return view;
}
