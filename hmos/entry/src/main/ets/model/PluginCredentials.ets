import { workbench } from './Workbench';

export interface CredentialRecord {
  reference: string;
  revision: string;
  createdMs: string;
  expiresMs: string;
  disabled: boolean;
  expired: boolean;
}

interface CredentialArgs {
  after?: string;
  snapshot?: string;
  reference?: string;
  expectedRevision?: string;
  headerName?: string;
  headerValue?: string;
  lifetimeDays?: number;
}
interface CredentialPluginArgs { credential: CredentialArgs; }
interface CredentialCommand { action: string; plugin: CredentialPluginArgs; }
interface CredentialBody {
  available?: boolean;
  record?: CredentialRecord;
  entries?: CredentialRecord[];
  snapshot?: string;
  after?: string | null;
}
interface CredentialWireReply { ok: boolean; error: string; effect: string; plugin?: CredentialBody; }
export interface CredentialCatalog { available: boolean; entries: CredentialRecord[]; }

export class CredentialRequestError extends Error {
  readonly uncertain: boolean;
  constructor(message: string, uncertain: boolean) {
    super(message);
    this.uncertain = uncertain;
  }
}

const referencePattern: RegExp = /^[0-9a-f]{64}$/;
const dayMs: number = 86400000;

export function activeCredential(record: CredentialRecord): boolean {
  return !record.disabled && !record.expired && Number(record.expiresMs) > Date.now();
}

export function credentialDays(record: CredentialRecord): number {
  return Math.max(0, Math.min(30, Math.floor((Number(record.expiresMs) - Date.now()) / dayMs)));
}

export function shortCredential(reference: string): string {
  return reference.slice(0, 8) + '…' + reference.slice(-8);
}

function isRecord(record?: CredentialRecord): boolean {
  return !!record && referencePattern.test(record.reference) && /^[1-9]\d{0,18}$/.test(record.revision) &&
    /^[1-9]\d{0,15}$/.test(record.createdMs) && /^[1-9]\d{0,15}$/.test(record.expiresMs) &&
    Number(record.expiresMs) > Number(record.createdMs) && typeof record.disabled === 'boolean' &&
    typeof record.expired === 'boolean';
}

async function call(action: string, credential: CredentialArgs, write: boolean): Promise<CredentialBody> {
  const command: CredentialCommand = { action, plugin: { credential } };
  let reply: CredentialWireReply;
  try {
    reply = JSON.parse(await workbench.sendRaw(JSON.stringify(command))) as CredentialWireReply;
  } catch (_) {
    throw new CredentialRequestError('PluginCredentialReplyUnavailable', write);
  }
  if (!reply?.ok || !reply.plugin || (write && reply.effect !== 'committed')) {
    throw new CredentialRequestError(reply?.error || 'PluginCredentialReplyUnavailable',
      write && reply?.effect !== 'not_committed');
  }
  return reply.plugin;
}

export async function readCredentialCatalog(): Promise<CredentialCatalog> {
  let after = '';
  let snapshot = '';
  const entries: CredentialRecord[] = [];
  for (let page = 0; page < 32; page++) {
    const result = await call('plugin_credential_list', { after, snapshot }, false);
    if (result.available === false) { return { available: false, entries: [] }; }
    if (result.available !== true || !result.snapshot || !referencePattern.test(result.snapshot) ||
      (snapshot && snapshot !== result.snapshot) || !Array.isArray(result.entries)) {
      throw new CredentialRequestError('PluginCredentialSnapshotChanged', false);
    }
    let previous = after;
    for (const record of result.entries) {
      if (!isRecord(record) || record.reference <= previous) {
        throw new CredentialRequestError('PluginCredentialSnapshotChanged', false);
      }
      entries.push(record);
      previous = record.reference;
    }
    if (!result.after) { return { available: true, entries }; }
    if (!referencePattern.test(result.after) || result.after < previous || result.after <= after) {
      throw new CredentialRequestError('PluginCredentialSnapshotChanged', false);
    }
    after = result.after;
    snapshot = result.snapshot;
  }
  throw new CredentialRequestError('PluginCredentialSnapshotChanged', false);
}

export async function saveCredential(headerName: string, headerValue: string, lifetimeDays: number,
  previous?: CredentialRecord): Promise<CredentialRecord> {
  const expectedRevision = previous?.revision ?? '0';
  const reply = await call('plugin_credential_save', {
    reference: previous?.reference ?? '', expectedRevision, headerName, headerValue, lifetimeDays
  }, true);
  const saved = reply.record;
  if (!saved || !isRecord(saved) || saved.disabled || (previous && saved.reference !== previous.reference) ||
    saved.revision !== (BigInt(expectedRevision) + BigInt(1)).toString() ||
    Number(saved.expiresMs) - Number(saved.createdMs) !== dayMs * lifetimeDays) {
    throw new CredentialRequestError('PluginCredentialWriteUnknown', true);
  }
  return saved;
}

export async function disableCredential(previous: CredentialRecord): Promise<CredentialRecord> {
  const reply = await call('plugin_credential_disable', {
    reference: previous.reference, expectedRevision: previous.revision
  }, true);
  const saved = reply.record;
  if (!saved || !isRecord(saved) || !saved.disabled || saved.reference !== previous.reference ||
    saved.revision !== (BigInt(previous.revision) + BigInt(1)).toString() ||
    saved.createdMs !== previous.createdMs || saved.expiresMs !== previous.expiresMs) {
    throw new CredentialRequestError('PluginCredentialWriteUnknown', true);
  }
  return saved;
}
