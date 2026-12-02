import { util } from '@kit.ArkTS';
import { SavedServiceTlsIdentity, ServiceTlsChoice, validSavedTls } from './PluginServiceTls';
import { workbench } from './Workbench';

export interface ServiceRunOptions {
  lifetimeMs: number;
  maxJobs: number;
  maxBytes: number;
  maxCalls: number;
  maxJobBytes: number;
  maxTotalBytes: number;
  maxRequestBytes: number;
  maxResponseBytes: number;
  maxHeaderBytes: number;
  maxConcurrent: number;
  timeoutMs: number;
}

export interface ServiceRunArgs {
  submission?: string;
  configId?: string;
  configDigest?: string;
  configRevision?: string;
  publication?: string;
  publicationRevision?: string;
  packageId?: string;
  packageDigest?: string;
  registryRevision?: string;
  tlsIdentity?: string;
  protectedTls?: ServiceTlsChoice;
  outbound?: ServiceEndpointSelection[];
  options?: ServiceRunOptions;
}

export interface ServiceEndpointSelection {
  reference: string;
  revision: string;
}

export interface ServiceEndpointView extends ServiceEndpointSelection {
  origin: string;
  methods: string[];
  usesCredential: boolean;
}

export interface ServiceRun {
  phase: string;
  submission: string;
  address: string | null;
  fault: string | null;
  service: string;
  jobs: number;
  bytes: number;
  outbound: ServiceEndpointView[];
  protectedTls: SavedServiceTlsIdentity | null;
}

export interface ServiceRunState {
  run: ServiceRun | null;
  otherSession: boolean;
  certificate: string | null;
  tlsIdentity: string | null;
}

interface RunPlugin { serviceRun: ServiceRunArgs; }
interface RunCommand { action: string; plugin: RunPlugin; }
interface RunReply { ok: boolean; error: string; plugin?: ServiceRunState; }
const hexId: RegExp = /^[0-9a-f]{64}$/;
const revisionNumber: RegExp = /^[1-9][0-9]{0,19}$/;
export const serviceEndpointLimit: number = 8;

export function serviceSubmission(): string {
  return (util.generateRandomUUID(true) + util.generateRandomUUID(true)).replace(/-/g, '').toLowerCase();
}

export function serviceRunDefaults(): string[] {
  return ['60000', '64', '4194304', '4', '1048576', '4194304', '65536', '65536', '16384', '1', '10000'];
}

export function serviceRunOptions(fields: string[]): ServiceRunOptions | undefined {
  if (fields.length !== 11 || fields.some((value: string): boolean =>
    !/^[1-9][0-9]{0,12}$/.test(value) || !Number.isSafeInteger(Number(value)))) { return undefined; }
  const v = fields.map((value: string): number => Number(value));
  return {
    lifetimeMs: v[0], maxJobs: v[1], maxBytes: v[2], maxCalls: v[3], maxJobBytes: v[4], maxTotalBytes: v[5],
    maxRequestBytes: v[6], maxResponseBytes: v[7], maxHeaderBytes: v[8], maxConcurrent: v[9], timeoutMs: v[10]
  };
}

export async function serviceRunRequest(action: string, args: ServiceRunArgs = {}, fd?: number): Promise<ServiceRunState> {
  const command: RunCommand = { action: 'plugin_service_run_' + action, plugin: { serviceRun: args } };
  const wire: string = JSON.stringify(command);
  const raw: string = fd === undefined ? await workbench.sendRaw(wire) : await workbench.importFd(wire, fd);
  const reply = JSON.parse(raw) as RunReply;
  if (!reply?.ok || !reply.plugin) { throw new Error(reply?.error || 'PluginServiceRunReplyMissing'); }
  const state = reply.plugin;
  const run = state.run;
  if (typeof state.otherSession !== 'boolean' || (state.certificate !== null && !hexId.test(state.certificate)) ||
    (state.tlsIdentity !== null && !hexId.test(state.tlsIdentity)) || (run !== null &&
      (!run || !hexId.test(run.submission) || !['starting', 'running', 'stopping', 'exited'].includes(run.phase) ||
        !Number.isSafeInteger(run.jobs) || !Number.isSafeInteger(run.bytes) ||
        (run.protectedTls !== null && (!validSavedTls(run.protectedTls) || !run.protectedTls.available || run.protectedTls.disabled)) ||
        !Array.isArray(run.outbound) ||
        run.outbound.length > serviceEndpointLimit || run.outbound.some((entry: ServiceEndpointView): boolean =>
          !entry || !hexId.test(entry.reference) || !revisionNumber.test(entry.revision) || !entry.origin ||
          !Array.isArray(entry.methods) || typeof entry.usesCredential !== 'boolean')))) {
    throw new Error('PluginServiceRunReplyInvalid');
  }
  if (args.submission && action !== 'ack' && run?.submission !== args.submission) {
    throw new Error('PluginServiceRunChanged');
  }
  return state;
}

export function stopServiceOnBackground(): void {
  serviceRunRequest('suspend').catch((): void => {});
}
