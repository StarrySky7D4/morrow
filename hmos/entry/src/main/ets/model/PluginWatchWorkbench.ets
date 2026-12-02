import { util } from '@kit.ArkTS';
import { FileTaskError } from './PluginFileTasks';
import { SelectedPluginFile } from './PluginFiles';
import { PluginEntry, PluginWatchCapability } from './PluginWorkbench';
import { workbench } from './Workbench';

export interface WatchChoice {
  key: string;
  entry: PluginEntry;
  handler: string;
  limit: PluginWatchCapability;
}

interface WatchBatch { sequence: number; changes: number; bytes: number; digest: string; }
export interface WatchReceipt {
  submission: string;
  packageId: string;
  handler: string;
  folder: string;
  phase: string;
  terminal: boolean;
  reviewed: boolean;
  frames: number;
  changes: number;
  chargedBytes: number;
  batches?: WatchBatch[];
}
export class WatchView {
  job: WatchReceipt | null = null;
  history: WatchReceipt[] = [];
  otherSession: boolean = false;
}

interface WatchTaskArgs {
  submission: string;
  folder?: string;
  maxFrames?: number;
  maxWireBytes?: number;
  windowMs?: number;
}
interface WatchPluginArgs { revision?: string; id?: string; digest?: string; handler?: string; watchTask: WatchTaskArgs; }
export interface WatchCommand { action: string; plugin: WatchPluginArgs; }
interface WatchReply { ok: boolean; error: string; effect: string; plugin?: WatchView; }

const MAX_FRAMES: number = 64;
const FRAME_BYTES: number = 65536;
const CHANGES_PER_FRAME: number = 128;
const MAX_WIRE_BYTES: number = MAX_FRAMES * FRAME_BYTES;
let pendingSubmission: string = '';

export function watchPendingSubmission(): string { return pendingSubmission; }

export function watchChoices(plugins: PluginEntry[]): WatchChoice[] {
  const choices: WatchChoice[] = [];
  for (const entry of plugins) {
    const limit = entry.watch;
    if (!entry.enabled || !limit?.approved || !entry.approvedIo?.includes('file-list')) { continue; }
    for (const handler of limit.handlers) {
      choices.push({ key: entry.id + ':' + entry.digest + ':' + handler, entry, handler, limit });
    }
  }
  return choices;
}

export function prepareWatch(revision: string, choice: WatchChoice, folder: string, frames: string, bytes: string,
  window: string): WatchCommand {
  if (!positive(frames, choice.limit.maxFrames) || !positive(bytes, choice.limit.maxWireBytes) ||
    !positive(window, choice.limit.maxWindowMs)) {
    throw new FileTaskError('PluginWatchOptionsInvalid', false);
  }
  const submission = (util.generateRandomUUID(true) + util.generateRandomUUID(true)).replace(/-/g, '').toLowerCase();
  return { action: 'plugin_watch_start',
    plugin: { revision, id: choice.entry.id, digest: choice.entry.digest, handler: choice.handler,
      watchTask: { submission, folder, maxFrames: Number(frames), maxWireBytes: Number(bytes), windowMs: Number(window) } } };
}

function positive(text: string, max: number): boolean { return /^[1-9][0-9]{0,7}$/.test(text) && Number(text) <= max; }
function count(value: number, max: number): boolean { return Number.isInteger(value) && value >= 0 && value <= max; }

function validReceipt(receipt: WatchReceipt, history: boolean): boolean {
  if (!receipt || !/^[0-9a-f]{64}$/.test(receipt.submission) || typeof receipt.terminal !== 'boolean' ||
    typeof receipt.reviewed !== 'boolean' || typeof receipt.packageId !== 'string' ||
    typeof receipt.handler !== 'string' || typeof receipt.folder !== 'string' ||
    !count(receipt.frames, MAX_FRAMES) || !count(receipt.changes, receipt.frames * CHANGES_PER_FRAME) ||
    !count(receipt.chargedBytes, MAX_WIRE_BYTES) || (receipt.reviewed && !receipt.terminal)) { return false; }
  const phases = receipt.terminal ? ['completed', 'cancelled', 'revoked', 'expired', 'limited',
    'gap', 'openFailed', 'observationFailed', 'unknown'] : ['opening', 'observing', 'stopping'];
  if (!phases.includes(receipt.phase)) { return false; }
  if (history) { return receipt.terminal && receipt.reviewed && !receipt.batches; }
  if (!receipt.reviewed) { return !receipt.batches; }
  const batches = receipt.batches;
  if (!Array.isArray(batches) || batches.length !== receipt.frames) { return false; }
  let bytes = 0;
  let changes = 0;
  for (let index = 0; index < batches.length; index++) {
    const batch = batches[index];
    if (batch.sequence !== index + 1 || !count(batch.changes, CHANGES_PER_FRAME) ||
      !count(batch.bytes, FRAME_BYTES) || batch.bytes < 16 || !/^[0-9a-f]{64}$/.test(batch.digest)) { return false; }
    bytes += batch.bytes;
    changes += batch.changes;
  }
  return bytes <= receipt.chargedBytes && changes === receipt.changes;
}

async function call(command: WatchCommand, folder?: SelectedPluginFile): Promise<WatchView> {
  let reply: WatchReply;
  try {
    const wire = JSON.stringify(command);
    reply = JSON.parse(folder ? await workbench.importFd(wire, folder.fd) : await workbench.sendRaw(wire)) as WatchReply;
  } catch (_) {
    throw new FileTaskError('PluginWatchReplyUnavailable', true);
  }
  if (!reply?.ok) {
    throw new FileTaskError(reply?.error || 'PluginWatchReplyUnavailable', reply?.effect !== 'not_committed');
  }
  const view = reply.plugin;
  if (!view || typeof view.otherSession !== 'boolean' || (view.job !== null && !validReceipt(view.job!, false)) ||
    !Array.isArray(view.history) || view.history.length > 5 ||
    view.history.some((record: WatchReceipt): boolean => !validReceipt(record, true))) {
    throw new FileTaskError('PluginWatchReplyUnavailable', true);
  }
  return view;
}

export async function submitWatch(command: WatchCommand, folder: SelectedPluginFile): Promise<WatchView> {
  if (pendingSubmission) { throw new FileTaskError('PluginWatchJobActive', false); }
  pendingSubmission = command.plugin.watchTask.submission;
  try {
    const view = await call(command, folder);
    if (view.job?.submission !== pendingSubmission) { throw new FileTaskError('PluginWatchReplyUnavailable', true); }
    pendingSubmission = '';
    return view;
  } catch (error) {
    if (!(error as FileTaskError).uncertain) { pendingSubmission = ''; }
    throw error as FileTaskError;
  }
}

export async function controlWatch(action: string, submission: string = ''): Promise<WatchView> {
  const view = await call({ action: 'plugin_watch_' + action, plugin: { watchTask: { submission } } });
  if (((action === 'cancel' || action === 'read') && view.job?.submission !== submission) ||
    (action === 'read' && !view.job?.reviewed) ||
    (action === 'acknowledge' && (view.job !== null || view.history[0]?.submission !== submission))) {
    throw new FileTaskError('PluginWatchReplyUnavailable', true);
  }
  // Polling the serialized backend reconciles the original submission. It never starts a new one.
  if (action === 'status' && (!view.job || view.job.submission === pendingSubmission)) { pendingSubmission = ''; }
  return view;
}
