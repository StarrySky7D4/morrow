import { PluginEntry } from './PluginWorkbench';
import { workbench } from './Workbench';

export interface EndpointPolicy {
  packageId: string;
  packageDigest: string;
  origin: string;
  profile: number;
  methods: string[];
  rootCertificate: string;
  credentialReference?: string;
  maxRequestBytes: number;
  maxResponseBytes: number;
  maxHeaderBytes: number;
  maxConcurrent: number;
  timeoutMs: number;
  maxFrameBytes: number;
}

export interface EndpointRecord {
  reference: string;
  revision: string;
  createdMs: string;
  expiresMs: string;
  disabled: boolean;
  expired: boolean;
  usesCredential: boolean;
  credentialExpiresMs: string | null;
  policy: EndpointPolicy;
}

interface EndpointArgs {
  after?: string;
  snapshot?: string;
  reference?: string;
  expectedRevision?: string;
  lifetimeDays?: number;
  policy?: EndpointPolicy;
}
interface EndpointCommand { action: string; plugin: EndpointPluginArgs; }
interface EndpointPluginArgs { revision: string; endpoint: EndpointArgs; }
interface EndpointReply { ok: boolean; effect: string; error: string; plugin?: EndpointBody; }
interface EndpointBody { revision: string; snapshot?: string; after?: string | null; entries?: EndpointRecord[]; record?: EndpointRecord; }

export interface EndpointLimit { label: string; value: number; max: number; }
export const endpointLimits: EndpointLimit[] = [
  { label: '请求上限（1–65536 字节）', value: 65536, max: 65536 },
  { label: '响应上限（1–65536 字节）', value: 65536, max: 65536 },
  { label: '请求头上限（1–16384 字节）', value: 16384, max: 16384 },
  { label: '并发请求（1–128）', value: 1, max: 128 },
  { label: '超时（1–30000 毫秒）', value: 10000, max: 30000 },
  { label: '帧预算（1–131072 字节）', value: 131072, max: 131072 }
];
export const endpointProfiles: string[] = ['公网 HTTPS', '本机 HTTP', '本机 HTTPS'];
export const endpointMethods: string[] = ['GET', 'HEAD', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'];
export const endpointCertificateLimit: number = 32 * 1024;

export class EndpointDraft {
  packageId: string = '';
  origin: string = '';
  profile: number = 1;
  methods: string[] = ['GET'];
  lifetimeDays: string = '7';
  limits: string[] = endpointLimits.map((item: EndpointLimit): string => item.value.toString());
  rootCertificate: string = '';
  credentialReference: string = '';
}

export class EndpointRequestError extends Error {
  readonly uncertain: boolean;
  constructor(message: string, uncertain: boolean) {
    super(message);
    this.uncertain = uncertain;
  }
}

function policyLimits(policy: EndpointPolicy): number[] {
  return [policy.maxRequestBytes, policy.maxResponseBytes, policy.maxHeaderBytes, policy.maxConcurrent,
    policy.timeoutMs, policy.maxFrameBytes];
}

export function draftFromEndpoint(record?: EndpointRecord): EndpointDraft {
  const draft = new EndpointDraft();
  if (record) {
    const p = record.policy;
    draft.packageId = p.packageId;
    draft.origin = p.origin;
    draft.profile = p.profile;
    draft.methods = p.methods.slice();
    draft.rootCertificate = p.rootCertificate;
    draft.credentialReference = p.credentialReference ?? '';
    draft.limits = policyLimits(p).map((value: number): string => value.toString());
  }
  return draft;
}

function decimal(value: string, max: number): number {
  if (!/^[1-9]\d{0,5}$/.test(value)) { return 0; }
  const result = Number(value);
  return result <= max ? result : 0;
}

export function endpointChoices(entries: PluginEntry[]): PluginEntry[] {
  return entries.filter((entry: PluginEntry): boolean => entry.declaredIo?.includes('http-request') === true &&
    entry.approvedIo?.includes('http-request') === true);
}

function policyFor(draft: EndpointDraft, selection: PluginEntry): EndpointPolicy {
  const limits = draft.limits.map((value: string, index: number): number => decimal(value, endpointLimits[index].max));
  if (draft.packageId !== selection.id || !draft.origin.trim() || limits.length !== endpointLimits.length ||
    limits.includes(0) || !draft.methods.length || ![1, 2, 3].includes(draft.profile)) {
    throw new EndpointRequestError('PluginEndpointLimitsInvalid', false);
  }
  return { packageId: selection.id, packageDigest: selection.digest, origin: draft.origin.trim(),
    profile: draft.profile, methods: draft.methods.slice().sort(), rootCertificate: draft.rootCertificate,
    credentialReference: draft.credentialReference,
    maxRequestBytes: limits[0], maxResponseBytes: limits[1], maxHeaderBytes: limits[2],
    maxConcurrent: limits[3], timeoutMs: limits[4], maxFrameBytes: limits[5] };
}

async function call(action: string, revision: string, endpoint: EndpointArgs, write: boolean): Promise<EndpointBody> {
  const command: EndpointCommand = { action, plugin: { revision, endpoint } };
  let reply: EndpointReply;
  try {
    reply = JSON.parse(await workbench.sendRaw(JSON.stringify(command))) as EndpointReply;
  } catch (_) {
    throw new EndpointRequestError(write ? 'PluginEndpointWriteUnknown' : 'PluginEndpointReadFailed', write);
  }
  if (!reply?.ok || !reply.plugin || (write && reply.effect !== 'committed')) {
    throw new EndpointRequestError(reply?.error || 'PluginEndpointReplyInvalid', write && reply?.effect !== 'not_committed');
  }
  if (revision !== '' && reply.plugin.revision !== revision) {
    throw new EndpointRequestError('PluginLibraryRevisionChanged', write);
  }
  return reply.plugin;
}

function isRecord(record?: EndpointRecord): boolean {
  return !!record && /^[a-f0-9]{64}$/.test(record.reference) && /^[1-9]\d{0,18}$/.test(record.revision) &&
    /^[1-9]\d{0,15}$/.test(record.createdMs) && /^[1-9]\d{0,15}$/.test(record.expiresMs) &&
    typeof record.disabled === 'boolean' && typeof record.expired === 'boolean' && typeof record.usesCredential === 'boolean' &&
    (record.credentialExpiresMs === null || (record.usesCredential && /^[1-9]\d{0,15}$/.test(record.credentialExpiresMs))) &&
    !!record.policy && typeof record.policy.packageId === 'string' && /^[a-f0-9]{64}$/.test(record.policy.packageDigest) &&
    typeof record.policy.origin === 'string' && Array.isArray(record.policy.methods) && typeof record.policy.rootCertificate === 'string' &&
    (record.usesCredential ? /^[a-f0-9]{64}$/.test(record.policy.credentialReference ?? '') : !record.policy.credentialReference);
}

export async function readEndpointApprovals(revision: string): Promise<EndpointRecord[]> {
  const entries: EndpointRecord[] = [];
  let after = '';
  let snapshot = '';
  // The Store bounds all authority records to 512 and reads two at a time.
  for (let page = 0; page < 256; page++) {
    const result = await call('plugin_endpoint_list', revision, { after, snapshot }, false);
    if (!result.snapshot || !/^[a-f0-9]{64}$/.test(result.snapshot) || (snapshot && snapshot !== result.snapshot) ||
      !Array.isArray(result.entries)) { throw new EndpointRequestError('PluginEndpointSnapshotChanged', false); }
    let previous = after;
    for (const record of result.entries) {
      if (!isRecord(record) || record.reference <= previous) { throw new EndpointRequestError('PluginEndpointReplyInvalid', false); }
      entries.push(record);
      previous = record.reference;
    }
    snapshot = result.snapshot;
    if (!result.after) { return entries; }
    if (!/^[a-f0-9]{64}$/.test(result.after) || result.after < previous || result.after <= after) {
      throw new EndpointRequestError('PluginEndpointSnapshotChanged', false);
    }
    after = result.after;
  }
  throw new EndpointRequestError('PluginEndpointSnapshotChanged', false);
}

function matchesPolicy(actual: EndpointPolicy, expected: EndpointPolicy, matchOrigin: boolean): boolean {
  return actual.packageId === expected.packageId && actual.packageDigest === expected.packageDigest &&
    (!matchOrigin || actual.origin === expected.origin) && actual.profile === expected.profile &&
    actual.methods.join(',') === expected.methods.join(',') && actual.rootCertificate === expected.rootCertificate &&
    (actual.credentialReference ?? '') === (expected.credentialReference ?? '') &&
    policyLimits(actual).join(',') === policyLimits(expected).join(',');
}

export function matchesEndpointDraft(record: EndpointRecord, draft: EndpointDraft, selection: PluginEntry): boolean {
  return matchesPolicy(record.policy, policyFor(draft, selection), true);
}

export async function saveEndpointApproval(revision: string, selection: PluginEntry, draft: EndpointDraft,
  previous?: EndpointRecord): Promise<EndpointRecord> {
  const policy = policyFor(draft, selection);
  const lifetimeDays = decimal(draft.lifetimeDays, 30);
  if (lifetimeDays === 0) { throw new EndpointRequestError('PluginEndpointLifetimeInvalid', false); }
  const expectedRevision = previous?.revision ?? '0';
  const reply = await call('plugin_endpoint_save', revision, {
    reference: previous?.reference ?? '', expectedRevision, lifetimeDays, policy
  }, true);
  const record = reply.record;
  if (!record || !isRecord(record) || record.disabled || record.usesCredential !== !!policy.credentialReference ||
    (previous && record.reference !== previous.reference) ||
    record.revision !== (BigInt(expectedRevision) + BigInt(1)).toString() ||
    Number(record.expiresMs) - Number(record.createdMs) !== lifetimeDays * 86400000 ||
    !matchesPolicy(record.policy, policy, false)) {
    throw new EndpointRequestError('PluginEndpointWriteUnknown', true);
  }
  return record;
}

export async function disableEndpointApproval(previous: EndpointRecord): Promise<EndpointRecord> {
  const reply = await call('plugin_endpoint_disable', '', {
    reference: previous.reference, expectedRevision: previous.revision
  }, true);
  const record = reply.record;
  if (!record || !isRecord(record) || !record.disabled || record.reference !== previous.reference ||
    record.revision !== (BigInt(previous.revision) + BigInt(1)).toString() ||
    record.createdMs !== previous.createdMs || record.expiresMs !== previous.expiresMs ||
    record.usesCredential !== previous.usesCredential || !matchesPolicy(record.policy, previous.policy, true)) {
    throw new EndpointRequestError('PluginEndpointWriteUnknown', true);
  }
  return record;
}
