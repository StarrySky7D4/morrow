import { util } from '@kit.ArkTS';
import { EndpointRecord } from './PluginEndpoints';
import { PluginEntry } from './PluginWorkbench';
import { workbench } from './Workbench';

export interface HttpTaskReceipt {
  submission: string;
  state: string;
  origin: string;
  method: string;
  status: string | null;
  httpStatus: number;
  delivered: boolean;
}

export interface HttpTaskHeader {
  name: string;
  value: string;
  encoding: string;
}

export interface HttpTaskResult {
  headers: HttpTaskHeader[];
  body: string;
  encoding: string;
  bodyBytes: number;
}

interface RequestHeader { name: string; value: string; }
interface TaskArgs {
  submission?: string;
  reference?: string;
  expectedRevision?: string;
  method?: string;
  target?: string;
  headers?: RequestHeader[];
  body?: string;
  bodyBase64?: boolean;
  timeoutMs?: number;
}
interface PluginArgs { revision: string; id?: string; digest?: string; httpTask: TaskArgs; }
export interface HttpTaskCommand { action: string; plugin: PluginArgs; }
interface Reply { ok: boolean; error: string; effect: string; plugin?: HttpTaskView; }

export class HttpTaskView {
  job: HttpTaskReceipt | null = null;
  history: HttpTaskReceipt[] = [];
  result?: HttpTaskResult;
}

export class HttpTaskError extends Error {
  readonly uncertain: boolean;
  constructor(message: string, uncertain: boolean) {
    super(message);
    this.uncertain = uncertain;
  }
}

// Retain the identity across panel remounts if the bridge loses a submit reply.
let pendingSubmission: string = '';
export function httpPendingSubmission(): string { return pendingSubmission; }
export function clearHttpPendingSubmission(submission: string): void {
  if (pendingSubmission === submission) { pendingSubmission = ''; }
}

export function httpTaskPlugin(record: EndpointRecord, entries: PluginEntry[]): PluginEntry | undefined {
  if (record.disabled || record.expired || record.usesCredential || Number(record.expiresMs) <= Date.now()) {
    return undefined;
  }
  return entries.find((plugin: PluginEntry): boolean => plugin.enabled && plugin.supportsHttp === true &&
    plugin.approvedIo?.includes('http-request') === true && plugin.id === record.policy.packageId &&
    plugin.digest === record.policy.packageDigest);
}

function parseHeaders(text: string): RequestHeader[] {
  const result: RequestHeader[] = [];
  for (const line of text.split('\n')) {
    if (!line) { continue; }
    const boundary = line.indexOf(':');
    if (boundary <= 0 || result.length >= 64) { throw new HttpTaskError('PluginHttpRequestInvalid', false); }
    result.push({ name: line.slice(0, boundary), value: line.slice(boundary + 1).trim() });
  }
  return result;
}

export function prepareHttpTask(revision: string, entry: PluginEntry, endpoint: EndpointRecord,
  method: string, target: string, headers: string, body: string, encoded: boolean, timeout: string): HttpTaskCommand {
  if (!/^\/[\s\S]*$/.test(target) || target.startsWith('//') || target.includes('://') ||
    /[\s#\\]/.test(target) || !endpoint.policy.methods.includes(method) || !/^[1-9]\d{0,4}$/.test(timeout) ||
    Number(timeout) > endpoint.policy.timeoutMs) {
    throw new HttpTaskError('PluginHttpRequestInvalid', false);
  }
  const submission = (util.generateRandomUUID(true) + util.generateRandomUUID(true)).replace(/-/g, '').toLowerCase();
  return {
    action: 'plugin_http_start', plugin: { revision, id: entry.id, digest: entry.digest, httpTask: {
      submission, reference: endpoint.reference, expectedRevision: endpoint.revision, method, target,
      headers: parseHeaders(headers), body, bodyBase64: encoded, timeoutMs: Number(timeout)
    } }
  };
}

function validReceipt(receipt: HttpTaskReceipt): boolean {
  return !!receipt && /^[0-9a-f]{64}$/.test(receipt.submission) &&
    ['running', 'stopping', 'ready'].includes(receipt.state) && typeof receipt.delivered === 'boolean';
}

async function call(command: HttpTaskCommand): Promise<HttpTaskView> {
  let reply: Reply;
  try {
    reply = JSON.parse(await workbench.sendRaw(JSON.stringify(command))) as Reply;
  } catch (_) {
    throw new HttpTaskError('PluginHttpReplyUnavailable', true);
  }
  if (!reply?.ok) {
    throw new HttpTaskError(reply?.error || 'PluginHttpReplyUnavailable', reply?.effect !== 'not_committed');
  }
  const view = reply.plugin;
  if (!view || (view.job !== null && !validReceipt(view.job!)) ||
    !Array.isArray(view.history) || view.history.length > 5 ||
    view.history.some((receipt: HttpTaskReceipt): boolean => !validReceipt(receipt))) {
    throw new HttpTaskError('PluginHttpReplyUnavailable', true);
  }
  return view;
}

export async function submitHttpTask(command: HttpTaskCommand): Promise<HttpTaskView> {
  if (pendingSubmission) { throw new HttpTaskError('PluginHttpJobActive', false); }
  const submission = command.plugin.httpTask.submission!;
  pendingSubmission = submission;
  try {
    const view = await call(command);
    if (view.job?.submission !== submission) { throw new HttpTaskError('PluginHttpReplyUnavailable', true); }
    clearHttpPendingSubmission(submission);
    return view;
  } catch (error) {
    const failure = error as HttpTaskError;
    if (!failure.uncertain) { clearHttpPendingSubmission(submission); }
    throw failure;
  }
}

export async function controlHttpTask(action: string, submission: string = ''): Promise<HttpTaskView> {
  const view = await call({ action, plugin: { revision: '', httpTask: { submission } } });
  if (action === 'plugin_http_read' && (view.job?.submission !== submission || !view.job.delivered || !view.result)) {
    throw new HttpTaskError('PluginHttpReplyUnavailable', true);
  }
  if (pendingSubmission && view.job?.submission === pendingSubmission) { clearHttpPendingSubmission(pendingSubmission); }
  return view;
}
