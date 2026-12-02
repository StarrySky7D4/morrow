import { workbench } from './Workbench';

export interface ServiceTlsChoice {
  reference: string;
  revision: string;
  certificateSha256: string;
}

export interface SavedServiceTlsIdentity extends ServiceTlsChoice {
  available: boolean;
  disabled: boolean;
}

interface ServiceTlsAdmin {
  after?: string;
  snapshot?: string;
  reference?: string;
  expectedRevision?: string;
  certificateSha256?: string;
}

interface TlsAdminArgs { tlsAdmin: ServiceTlsAdmin; tlsIdentity?: string; }
interface TlsPlugin { serviceRun: TlsAdminArgs; }
interface TlsCommand { action: string; plugin: TlsPlugin; }
interface TlsPage { entries: SavedServiceTlsIdentity[]; snapshot: string; next: string | null; }
interface TlsPageReply { ok: boolean; plugin?: TlsPage; }
interface TlsWriteReply { ok: boolean; error: string; effect: string; plugin?: SavedServiceTlsIdentity; }

interface TlsWrite {
  expected: ServiceTlsChoice;
  disabled: boolean;
}

// Keep an unresolved write with the Workbench even if the settings view is reopened.
let unresolved: TlsWrite | null = null;
let writing: boolean = false;
const digest: RegExp = /^(?!0{64})[0-9a-f]{64}$/;
const revision: RegExp = /^[1-9][0-9]{0,18}$/;

export function validSavedTls(value: SavedServiceTlsIdentity): boolean {
  return !!value && digest.test(value.reference) && digest.test(value.certificateSha256) &&
    revision.test(value.revision) && BigInt(value.revision) <= BigInt('9223372036854775807') &&
    typeof value.disabled === 'boolean' && typeof value.available === 'boolean';
}

export function sameTlsChoice(left: ServiceTlsChoice, right: ServiceTlsChoice): boolean {
  return left.reference === right.reference && left.revision === right.revision && left.certificateSha256 === right.certificateSha256;
}

export function currentSavedTls(entries: SavedServiceTlsIdentity[], choice: ServiceTlsChoice): boolean {
  return entries.some((entry: SavedServiceTlsIdentity): boolean => entry.available && !entry.disabled && sameTlsChoice(entry, choice));
}

function command(action: string, args: TlsAdminArgs): string {
  const value: TlsCommand = { action: 'plugin_service_run_tls_' + action, plugin: { serviceRun: args } };
  return JSON.stringify(value);
}

export async function readSavedTls(): Promise<SavedServiceTlsIdentity[]> {
  const entries: SavedServiceTlsIdentity[] = [];
  let after = '';
  let snapshot = '';
  for (let page = 0; page < 8; page++) {
    const raw = await workbench.sendRaw(command('list', { tlsAdmin: { after, snapshot } }));
    const reply = JSON.parse(raw) as TlsPageReply;
    const body = reply?.plugin;
    if (!reply?.ok || !body || !digest.test(body.snapshot) || (snapshot && snapshot !== body.snapshot) ||
      !Array.isArray(body.entries) || body.entries.length > 16) { throw new Error('PluginServiceSavedTlsReadFailed'); }
    let last = after;
    for (const entry of body.entries) {
      if (!validSavedTls(entry) || entry.reference <= last) { throw new Error('PluginServiceSavedTlsReadFailed'); }
      entries.push(entry);
      last = entry.reference;
    }
    if (body.next === null) { return entries; }
    if (!digest.test(body.next) || body.next !== last || body.next <= after) { throw new Error('PluginServiceSavedTlsReadFailed'); }
    snapshot = body.snapshot;
    after = body.next;
  }
  throw new Error('PluginServiceSavedTlsReadFailed');
}

export function savedTlsWritePending(): boolean { return unresolved !== null; }

export function acknowledgeSavedTlsWrite(entries: SavedServiceTlsIdentity[]): boolean {
  if (writing || !unresolved) { return false; }
  const expected = unresolved;
  const observed = entries.some((entry: SavedServiceTlsIdentity): boolean => entry.available &&
    entry.disabled === expected.disabled && sameTlsChoice(entry, expected.expected));
  unresolved = null;
  return observed;
}

export async function writeSavedTls(reference: string, fingerprint: string,
  previous: SavedServiceTlsIdentity | null, disabled: boolean): Promise<SavedServiceTlsIdentity> {
  if (writing || unresolved) { throw new Error('PluginServiceTlsWriteUnknown'); }
  const prior = previous?.revision ?? '0';
  const expected: ServiceTlsChoice = { reference, revision: (BigInt(prior) + BigInt(1)).toString(), certificateSha256: fingerprint };
  const args: TlsAdminArgs = { tlsAdmin: {
    reference, expectedRevision: prior, certificateSha256: previous?.certificateSha256 ?? ''
  } };
  if (!disabled) { args.tlsIdentity = fingerprint; }
  writing = true;
  unresolved = { expected, disabled };
  try {
    const raw = await workbench.sendRaw(command(disabled ? 'disable' : 'save', args));
    const reply = JSON.parse(raw) as TlsWriteReply;
    const record = reply?.plugin;
    if (reply?.effect === 'not_committed') {
      unresolved = null;
      throw new Error(reply.error || 'PluginServiceTlsNotSaved');
    }
    if (!reply?.ok || reply.effect !== 'committed' || !record || !validSavedTls(record) ||
      !record.available || record.disabled !== disabled || !sameTlsChoice(record, expected)) {
      throw new Error('PluginServiceTlsWriteUnknown');
    }
    unresolved = null;
    return record;
  } finally { writing = false; }
}
