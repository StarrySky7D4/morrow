import { util } from '@kit.ArkTS';
import { workbench } from './Workbench';

export type CardTaskKind = 'summary' | 'rename' | 'operation' | 'attachment' | 'content' | 'edit';

export interface CardTaskPlugin {
  id: string;
  name: string;
  version: string;
  digest: string;
  commands: CardTaskKind[];
  editHandlers: string[];
}

export interface CardTaskPage { revision: string; entries: CardTaskPlugin[]; after?: string | null; }
export interface CardTaskReceipt { card: string; operation: string; revision: string; event: string; }
export interface CardTaskLookup { status: string; receipt?: CardTaskReceipt; }
export interface CardTaskResult {
  title?: string;
  preview?: string;
  bytes?: string;
  offset?: string;
  next?: string;
  total?: string;
  status?: string;
  failure?: string;
  receipt?: CardTaskReceipt;
  guestConfirmed?: boolean;
  editSaved?: boolean;
}

export interface CardTaskInput {
  card: string;
  revision?: string;
  operation: string;
  kind?: CardTaskKind;
  title?: string;
  attachment?: string;
  offset?: string;
  lookup?: string;
}

interface TaskArgs {
  id?: string;
  digest?: string;
  revision?: string;
  after?: string;
  cardTask?: CardTaskInput;
  handler?: string;
  editProof?: string;
}
interface TaskCommand { action: string; plugin: TaskArgs; }
interface TaskBody extends CardTaskPage {
  card?: string;
  operation?: string;
  kind?: string;
  result?: CardTaskResult;
  lookup?: CardTaskLookup;
  handler?: string;
  proof?: string;
  before?: string;
}
interface TaskReply { ok: boolean; effect: string; error: string; plugin?: TaskBody; }

export interface CardTaskIntent { card: string; title: string; operation: string; kind: CardTaskKind; wire: string; }
export interface ReviewedCardEdit {
  task: CardTaskIntent;
  revision: string;
  handler: string;
  before: string;
  after: string;
  cancelWire: string;
}
const pendingWrites: Map<string, CardTaskIntent> = new Map();
let lastWrite: CardTaskResult | undefined;

function wire(action: string, plugin: TaskArgs): string {
  const command: TaskCommand = { action, plugin };
  return JSON.stringify(command);
}

async function send(command: string): Promise<TaskReply> {
  return JSON.parse(await workbench.sendRaw(command)) as TaskReply;
}

export async function readCardTaskPlugins(revision: string, after: string): Promise<CardTaskPage> {
  const reply = await send(wire('plugin_card_catalog', { revision, after }));
  const body = reply.plugin;
  if (!reply.ok || !body || !Array.isArray(body.entries) || !/^\d{1,20}$/.test(body.revision) ||
    (after && body.revision !== revision)) { throw new Error(reply.error || 'PluginCardTaskCatalogChanged'); }
  return body;
}

export function createCardTask(plugin: CardTaskPlugin, revision: string, input: CardTaskInput, kind: CardTaskKind): CardTaskIntent {
  const operation = util.generateRandomUUID(true);
  input.operation = operation;
  input.kind = kind;
  return { card: input.card, title: input.title ?? '', operation, kind,
    wire: wire('plugin_card_run', { id: plugin.id, digest: plugin.digest, revision, cardTask: input }) };
}

export async function previewCardEdit(plugin: CardTaskPlugin, revision: string, card: string, cardRevision: string,
  title: string, handler: string): Promise<ReviewedCardEdit> {
  if (pendingCardTask(card)) { throw new Error('PluginCardCheckReceipt'); }
  if (!plugin.editHandlers.includes(handler)) { throw new Error('PluginCardEditHandlerRequired'); }
  const operation = util.generateRandomUUID(true);
  const cardTask: CardTaskInput = { card, revision: cardRevision, operation };
  const args: TaskArgs = { id: plugin.id, digest: plugin.digest, revision, cardTask, handler };
  const reply = await send(wire('plugin_card_edit_preview', args));
  const body = reply.plugin;
  if (!reply.ok || !body || body.card !== card || body.operation !== operation || body.revision !== cardRevision ||
    body.handler !== handler || typeof body.before !== 'string' || typeof body.after !== 'string' ||
    typeof body.proof !== 'string' || !/^[a-f0-9]{64}$/.test(body.proof)) {
    throw new Error(reply.error || 'PluginCardTaskReplyInvalid');
  }
  args.editProof = body.proof;
  return { before: body.before, after: body.after, handler, revision: cardRevision,
    task: { card, title, operation, kind: 'edit', wire: wire('plugin_card_edit_commit', args) },
    cancelWire: wire('plugin_card_edit_cancel', { cardTask, editProof: body.proof }) };
}

export async function cancelCardEdit(edit: ReviewedCardEdit): Promise<void> { await send(edit.cancelWire); }

export function pendingCardTask(card: string): CardTaskIntent | undefined { return pendingWrites.get(card); }

export function cardSavedResult(card: string, revision: string): CardTaskResult | undefined {
  const result = lastWrite;
  return result?.receipt?.card === card && result.receipt.revision === revision ? result : undefined;
}

export async function runCardTask(intent: CardTaskIntent): Promise<CardTaskResult> {
  const previous = pendingCardTask(intent.card);
  if (previous && previous.wire !== intent.wire) { throw new Error('PluginCardCheckReceipt'); }
  const writes = intent.kind === 'rename' || intent.kind === 'edit';
  if (writes) { pendingWrites.set(intent.card, intent); }
  const reply = await send(intent.wire);
  if (!reply.ok) {
    if (writes && reply.effect === 'not_committed' && reply.error !== 'PluginCardCheckReceipt') {
      pendingWrites.delete(intent.card);
    }
    throw new Error(reply.error || 'PluginCardTaskExecutionFailed');
  }
  const body = reply.plugin;
  if (body?.card !== intent.card || body.operation !== intent.operation || body.kind !== intent.kind || !body.result) {
    throw new Error('PluginCardTaskReplyInvalid');
  }
  if (writes) {
    if (reply.effect === 'committed' && body.result.receipt?.card === intent.card && body.result.receipt.operation === intent.operation) {
      body.result.editSaved = intent.kind === 'edit';
      lastWrite = body.result;
      pendingWrites.delete(intent.card);
    } else if (body.result.failure && reply.effect === 'not_committed') {
      pendingWrites.delete(intent.card);
    } else {
      throw new Error('PluginCardCheckReceipt');
    }
  }
  return body.result;
}

export async function checkCardTask(intent: CardTaskIntent): Promise<CardTaskLookup> {
  const reply = await send(wire('plugin_card_status', { cardTask: { card: intent.card, operation: intent.operation } }));
  const body = reply.plugin;
  if (!reply.ok || body?.card !== intent.card || body.operation !== intent.operation || !body.lookup) {
    throw new Error(reply.error || 'PluginCardTaskReplyInvalid');
  }
  if (body.lookup.status === 'committed') {
    if (body.lookup.receipt?.card !== intent.card || body.lookup.receipt.operation !== intent.operation) {
      throw new Error('PluginCardTaskReplyInvalid');
    }
    lastWrite = { receipt: body.lookup.receipt, editSaved: intent.kind === 'edit' };
    pendingWrites.delete(intent.card);
  } else if (body.lookup.status !== 'absent') {
    throw new Error('PluginCardTaskReplyInvalid');
  }
  return body.lookup;
}
