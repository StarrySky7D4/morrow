import { util } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { CardTaskLookup, CardTaskReceipt } from './PluginCardWorkbench';
import { PluginEntry } from './PluginWorkbench';
import { workbench } from './Workbench';

export type ContentKind = 'create' | 'edit' | 'read' | 'lookup';

export interface ContentInput {
  kind: ContentKind;
  card: string;
  typeId: string;
  title: string;
  body: string;
  preview: string;
  revision: string;
  offset: string;
  lookup: string;
}

interface ContentRequest extends ContentInput { operation: string; }
export interface ContentIdentity { card: string; operation: string; }
interface ContentArgs {
  id?: string;
  digest?: string;
  revision?: string;
  contentTask?: ContentRequest;
  contentReview?: string;
  cardTask?: ContentIdentity;
}
interface ContentCommand { action: string; plugin: ContentArgs; }
interface ContentBody extends ContentIdentity {
  token?: string;
  result?: ContentResult;
  lookup?: CardTaskLookup;
}
interface ContentReply { ok: boolean; effect: string; error: string; plugin?: ContentBody; }

export interface ContentReview {
  request: ContentRequest;
  token: string;
  revision: string;
  id: string;
  digest: string;
}
export interface ContentResult {
  status: string;
  receipt?: CardTaskReceipt;
  revision?: string;
  digest?: string;
  offset?: string;
  total?: string;
  bytes?: string;
  lookup?: string;
  failure?: string;
}
const READ_LENGTH: number = 32768;
const MAX_BODY: number = 8 * 1024 * 1024;
const MAX_U64: bigint = BigInt('18446744073709551615');
const pendingWrites: Map<string, ContentIdentity> = new Map();

export function contentKinds(entry: PluginEntry): ContentKind[] {
  const kinds: ContentKind[] = [];
  if (!entry.supportsContentTask) { return kinds; }
  if (entry.approved.includes('create-content')) { kinds.push('create'); }
  if (entry.approved.includes('edit-content')) { kinds.push('edit'); }
  if (entry.approved.includes('read-content')) { kinds.push('read'); }
  if (entry.approved.includes('operation')) { kinds.push('lookup'); }
  return kinds;
}

export function isContentWrite(kind: ContentKind): boolean { return kind === 'create' || kind === 'edit'; }

function utf8Length(value: string): number { return new util.TextEncoder().encodeInto(value).byteLength; }

function identity(value: string): boolean {
  return value.length > 0 && utf8Length(value) <= 256 && !/[\u0000-\u001f\u007f-\u009f/\\:]/.test(value);
}

function counter(value: string): boolean { return /^[0-9]{1,20}$/.test(value) && BigInt(value) <= MAX_U64; }

async function call(action: string, plugin: ContentArgs): Promise<ContentReply> {
  const command: ContentCommand = { action, plugin };
  return JSON.parse(await workbench.sendRaw(JSON.stringify(command))) as ContentReply;
}

export async function reviewContentTask(entry: PluginEntry, revision: string, input: ContentInput): Promise<ContentReview> {
  if (!contentKinds(entry).includes(input.kind)) { throw new Error('PluginCardPermissionRequired'); }
  const writes = isContentWrite(input.kind);
  if (writes && pendingContentWrite(entry.id)) { throw new Error('PluginCardCheckReceipt'); }
  const usesRevision = input.kind === 'edit' || input.kind === 'read';
  if (!identity(input.card) || (input.kind === 'create' && !identity(input.typeId)) ||
    (input.kind === 'lookup' && !identity(input.lookup)) ||
    (usesRevision && (!counter(input.revision) || BigInt(input.revision) === BigInt(0))) ||
    (input.kind === 'read' && (!counter(input.offset) || Number(input.offset) > MAX_BODY)) ||
    (writes && (utf8Length(input.title) > 16384 || utf8Length(input.body) > READ_LENGTH)) ||
    (input.kind === 'edit' && utf8Length(input.preview) > 16384)) {
    throw new Error('PluginContentInputInvalid');
  }
  const operation = 'query-' + util.generateRandomUUID(true).replace(/-/g, '');
  const request: ContentRequest = {
    kind: input.kind, card: input.card, operation, typeId: input.kind === 'create' ? input.typeId : '',
    title: writes ? input.title : '', body: writes ? input.body : '', preview: input.kind === 'edit' ? input.preview : '',
    revision: usesRevision ? BigInt(input.revision).toString() : '',
    offset: input.kind === 'read' ? BigInt(input.offset).toString() : '', lookup: input.kind === 'lookup' ? input.lookup : '',
  };
  const reply = await call('plugin_content_review', { id: entry.id, digest: entry.digest, revision, contentTask: request });
  const body = reply.plugin;
  if (!reply.ok || body?.card !== input.card || body.operation !== operation || !/^[a-f0-9]{32}$/.test(body.token ?? '')) {
    throw new Error(reply.error || 'PluginCardTaskReplyInvalid');
  }
  return { request, token: body.token ?? '', revision, id: entry.id, digest: entry.digest };
}

export async function cancelContentTask(review: ContentReview): Promise<void> {
  await call('plugin_content_cancel', { contentReview: review.token });
}

function validReceipt(receipt: CardTaskReceipt | undefined, card: string, operation: string): boolean {
  return !!receipt && receipt.card === card && receipt.operation === operation &&
    counter(receipt.revision) && BigInt(receipt.revision) > BigInt(0) && !!receipt.event;
}

async function verifyContentChunk(request: ContentRequest, result: ContentResult): Promise<void> {
  if (request.kind !== 'read' || result.revision !== request.revision || result.offset !== request.offset ||
    !counter(result.total ?? '') || typeof result.bytes !== 'string' || !/^[a-f0-9]{64}$/.test(result.digest ?? '')) {
    throw new Error('PluginCardTaskReplyInvalid');
  }
  const total = Number(result.total);
  const offset = Number(result.offset);
  const bytes = result.bytes ? new util.Base64Helper().decodeSync(result.bytes) : new Uint8Array(0);
  if (total > MAX_BODY || offset > total || bytes.byteLength !== Math.min(READ_LENGTH, total - offset)) {
    throw new Error('PluginCardTaskReplyInvalid');
  }
  if (offset === 0 && bytes.byteLength === total) {
    const md = cryptoFramework.createMd('SHA256');
    if (bytes.byteLength > 0) { await md.update({ data: bytes }); }
    const digest = (await md.digest()).data;
    let hex = '';
    for (let i = 0; i < digest.length; i++) { hex += digest[i].toString(16).padStart(2, '0'); }
    if (hex !== result.digest) { throw new Error('PluginCardTaskReplyInvalid'); }
  }
}

export async function runContentTask(review: ContentReview): Promise<ContentResult> {
  const request = review.request;
  const writes = isContentWrite(request.kind);
  if (writes) {
    if (pendingContentWrite(review.id)) { throw new Error('PluginCardCheckReceipt'); }
    pendingWrites.set(review.id, { card: request.card, operation: request.operation });
  }
  const reply = await call('plugin_content_run', {
    id: review.id, digest: review.digest, revision: review.revision, contentReview: review.token,
  });
  if (!reply.ok) {
    if (writes && reply.effect === 'not_committed' && reply.error !== 'PluginCardCheckReceipt') {
      pendingWrites.delete(review.id);
    }
    throw new Error(reply.error || 'PluginCardTaskExecutionFailed');
  }
  const body = reply.plugin;
  const result = body?.result;
  if (!result || body?.card !== request.card || body.operation !== request.operation) {
    throw new Error('PluginCardTaskReplyInvalid');
  }
  if (result.status === 'committed' && (writes || request.kind === 'lookup') &&
    validReceipt(result.receipt, request.card, writes ? request.operation : request.lookup) &&
    /^[a-f0-9]{64}$/.test(result.digest ?? '') && (!writes || reply.effect === 'committed')) {
    const pending = pendingContentWrite(review.id);
    if (writes || (pending?.card === request.card && pending.operation === request.lookup)) {
      pendingWrites.delete(review.id);
    }
  } else if (result.status === 'rejected' && result.failure && reply.effect === 'not_committed') {
    if (writes) { pendingWrites.delete(review.id); }
  } else if (result.status === 'chunk') {
    await verifyContentChunk(request, result);
  } else if (result.status !== 'absent' || request.kind !== 'lookup' || result.lookup !== request.lookup) {
    throw new Error('PluginCardTaskReplyInvalid');
  }
  return result;
}

export function pendingContentWrite(pluginId: string): ContentIdentity | undefined {
  return pendingWrites.get(pluginId);
}

export async function checkContentWrite(pluginId: string): Promise<ContentResult> {
  const pending = pendingContentWrite(pluginId);
  if (!pending) { throw new Error('PluginCardCheckReceipt'); }
  const reply = await call('plugin_card_status', { cardTask: pending });
  const lookup = reply.plugin?.lookup;
  if (!reply.ok || reply.plugin?.card !== pending.card || reply.plugin.operation !== pending.operation ||
    (lookup?.status !== 'absent' && (lookup?.status !== 'committed' || !validReceipt(lookup.receipt, pending.card, pending.operation)))) {
    throw new Error(reply.error || 'PluginCardTaskReplyInvalid');
  }
  pendingWrites.delete(pluginId);
  return { status: lookup.status, receipt: lookup.receipt, lookup: pending.operation };
}

export function displayContentChunk(base64: string): string {
  if (!base64) { return ''; }
  try {
    const bytes = new util.Base64Helper().decodeSync(base64);
    return util.TextDecoder.create('utf-8', { fatal: true }).decodeToString(bytes);
  } catch (_) {
    return 'Base64\n' + base64;
  }
}
