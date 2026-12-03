import { url } from '@kit.ArkTS';
import { CodexConnection, codexTransport, codexTransportId } from './CodexAssist';
import { codexModelsTarget, validCodexModelId, validCodexTarget } from './CodexModels';
import { CodexFormat } from './CodexResponse';
import { CredentialRecord, CredentialRequestError, disableCredential, readCredentialCatalog, saveCredential } from './PluginCredentials';
import { EndpointDraft, EndpointRecord, EndpointRequestError, draftFromEndpoint,
  matchesEndpointDraft, readEndpointApprovals, saveEndpointApproval } from './PluginEndpoints';
import { PluginEntry } from './PluginWorkbench';

export const codexHttpBundle: string = 'codex-http-forward.morrowplugin';
export const codexHttpDigest: string = '91bb36d60896870932787b6f00ef05b90c5920317f3cb105bd91d241847b7139';

export interface CodexAddress { origin: string; target: string; format: CodexFormat; profile: number; }
export interface CodexConnectionFields { address: string; model: string; format: CodexFormat; exactPath: boolean; }
export interface CodexConnectionPlan {
  address: CodexAddress; model: string; previous?: EndpointRecord; draft?: EndpointDraft; withKey: boolean;
}

const suffixes: RegExp = /\/(responses|chat\/completions)\/?$/;

export function parseCodexAddress(value: string, format: CodexFormat, exactPath: boolean = false): CodexAddress {
  const raw = value.trim();
  const match = /^(https?:\/\/[^/?#]+)(\/[^?#]*)?$/i.exec(raw);
  if (!match || /[\s\\%@\x00-\x1f\x7f]/.test(raw) || /\/\.{1,2}(?:\/|$)/.test(match[2] ?? '')) {
    throw new Error('CodexServiceAddress');
  }
  let parsed: url.URL;
  try { parsed = url.URL.parseURL(match[1]); }
  catch (_) { throw new Error('CodexServiceAddress'); }
  if (!parsed.hostname || parsed.port === '0' || parsed.origin.length > 2048) { throw new Error('CodexServiceAddress'); }
  const host = parsed.hostname.toLowerCase();
  const local = host === 'localhost' || host === '[::1]' || host === '::1' || /^127(?:\.\d{1,3}){3}$/.test(host);
  const https = parsed.protocol === 'https:';
  if (!local && !https) { throw new Error('CodexServiceHttps'); }
  const path = (match[2] ?? '').replace(/\/$/, '');
  const fixed = suffixes.exec(path);
  const selected: CodexFormat = fixed && !exactPath ? (fixed[1] === 'responses' ? 'responses' : 'chat') : format;
  const target = fixed || exactPath ? path : (path || '/v1') + (selected === 'responses' ? '/responses' : '/chat/completions');
  if (!validCodexTarget(target)) { throw new Error('CodexServiceAddress'); }
  return { origin: parsed.origin, target, format: selected, profile: local ? (https ? 3 : 2) : 1 };
}

export function switchCodexApi(value: string, format: CodexFormat): string {
  const match = /^(https?:\/\/[^/?#]+)(\/[^?#]*)$/i.exec(value.trim());
  return match && suffixes.test(match[2])
    ? match[1] + match[2].replace(suffixes, format === 'responses' ? '/responses' : '/chat/completions') : value;
}

export function customCodexAddress(value: string, format: CodexFormat): boolean {
  try {
    const address = parseCodexAddress(value, format, true);
    return !codexModelsTarget(address.target, address.format);
  } catch (_) { return false; }
}

export function planCodexConnection(fields: CodexConnectionFields, apiKey: string, previous?: EndpointRecord): CodexConnectionPlan {
  const address = parseCodexAddress(fields.address, fields.format, fields.exactPath);
  const model = fields.model.trim();
  const withKey = !!apiKey;
  if (!validCodexModelId(model)) { throw new Error('CodexServiceModel'); }
  if (apiKey.length > 2048 || /[^\x21-\x7e]/.test(apiKey)) { throw new Error('CodexServiceKey'); }
  if (previous && (previous.policy.origin !== address.origin || previous.policy.profile !== address.profile)) {
    throw new Error('CodexServiceChanged');
  }
  if (previous && !withKey) { return { address, model, previous, withKey }; }
  const draft = draftFromEndpoint(previous);
  draft.packageId = codexTransportId;
  draft.origin = address.origin;
  draft.profile = address.profile;
  draft.methods = previous?.policy.methods.includes('GET') === false ? ['POST'] : ['GET', 'POST'];
  draft.lifetimeDays = withKey ? '29' : '30';
  draft.credentialReference = '';
  if (!previous) { draft.limits[4] = '30000'; }
  return { address, model, previous, draft, withKey };
}

export function codexConnectionFromPlan(plan: CodexConnectionPlan, endpoint: EndpointRecord): CodexConnection {
  return { reference: endpoint.reference, revision: endpoint.revision, target: plan.address.target,
    format: plan.address.format, model: plan.model };
}

export function codexTransportReady(entry: PluginEntry | undefined, withKey: boolean): boolean {
  return entry?.id === codexTransportId && entry.enabled && entry.supportsHttp === true &&
    entry.approvedIo?.includes('http-request') === true && (!withKey || entry.approvedIo?.includes('credential-use') === true);
}

export async function saveCodexApproval(plan: CodexConnectionPlan, apiKey: string, revision: string, transport: PluginEntry,
  before: EndpointRecord[], current: () => boolean): Promise<EndpointRecord> {
  const draft = plan.draft;
  if (!draft || !!apiKey !== plan.withKey || !codexTransportReady(transport, plan.withKey) || !current()) {
    throw new Error('CodexServiceChanged');
  }
  const matches = (record: EndpointRecord): boolean => !!codexTransport(record, [transport]) && matchesEndpointDraft(record, draft, transport);
  if (!apiKey) {
    const existing = before.find(matches);
    if (existing) { return existing; }
  }
  let credential: CredentialRecord | undefined;
  if (apiKey) {
    const catalog = await readCredentialCatalog();
    if (!catalog.available) { throw new Error('CodexKeyUnavailable'); }
    if (!current()) { throw new Error('CodexServiceChanged'); }
    try { credential = await saveCredential('authorization', 'Bearer ' + apiKey, 30); }
    catch (error) {
      if ((error as CredentialRequestError).uncertain) { throw new Error('CodexApprovalUnconfirmed'); }
      throw new Error('CodexKeyUnavailable');
    }
    draft.credentialReference = credential.reference;
  }
  let saved: EndpointRecord;
  try {
    if (!current()) { throw new EndpointRequestError('CodexServiceChanged', false); }
    saved = await saveEndpointApproval(revision, transport, draft);
  } catch (error) {
    if ((error as EndpointRequestError).uncertain) {
      let found: EndpointRecord[] = [];
      try {
        if (current()) {
          const known = new Set<string>(before.map((item: EndpointRecord): string => item.reference));
          found = (await readEndpointApprovals(revision)).filter((record: EndpointRecord): boolean =>
            !known.has(record.reference) && matches(record) && record.revision === '1' &&
            Number(record.expiresMs) - Number(record.createdMs) === Number(draft.lifetimeDays) * 86400000);
        }
      } catch (_) { /* retain the credential until the approval can be checked */ }
      if (current() && found.length === 1) { return found[0]; }
      throw new Error('CodexApprovalUnconfirmed');
    }
    if (credential) {
      if (!current()) { throw new Error('CodexApprovalUnconfirmed'); }
      try { await disableCredential(credential); }
      catch (_) { throw new Error('CodexApprovalUnconfirmed'); }
    }
    throw new Error((error as Error).message || 'CodexServiceChanged');
  }
  if (!current() || !matches(saved)) { throw new Error('CodexApprovalUnconfirmed'); }
  return saved;
}
