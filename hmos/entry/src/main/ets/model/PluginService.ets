import { workbench } from './Workbench';

export interface ServiceScope {
  kind: number;
  cardId: string;
  attachmentId: string;
}

export interface ServicePrincipal {
  id: string;
  authenticationReference: string;
  scopes: ServiceScope[];
}

export interface ServiceConfiguration {
  id: string;
  digest: string;
  revision: string;
  namespace: string;
  retentionMs: string;
  service: string;
  handler: string;
  packageDigest: string;
  disabled: boolean;
  principals: ServicePrincipal[];
  approvalReferences: string[];
}

export interface ServicePublication {
  configId: string;
  configDigest: string;
  listenAddress: string;
  tlsRequired: boolean;
  method: string;
  path: string;
  queryPath: string;
}

export interface ServiceAuthority {
  reference: string;
  revision: string;
  createdMs: string;
  expiresMs: string;
  disabled: boolean;
  kind: string;
  principalId: string | null;
  publication: ServicePublication | null;
}

export interface ServiceArgs {
  after?: string;
  snapshot?: string;
  configId?: string;
  configDigest?: string;
  configRevision?: string;
  reference?: string;
  expectedRevision?: string;
  registryRevision?: string;
  packageId?: string;
  packageDigest?: string;
  service?: string;
  handler?: string;
  retentionMs?: string;
  principals?: ServicePrincipal[];
  principalId?: string;
  lifetimeDays?: number;
  listenAddress?: string;
  tlsRequired?: boolean;
  method?: string;
  path?: string;
  queryPath?: string;
}

interface ServiceInput { serviceAdmin: ServiceArgs; }
interface ServiceCommand { action: string; plugin: ServiceInput; }
interface ServiceBody {
  configurations?: ServiceConfiguration[];
  authorities?: ServiceAuthority[];
  configuration?: ServiceConfiguration;
  authority?: ServiceAuthority;
  snapshot?: string;
  after?: string | null;
  token?: string;
}
interface ServiceReply { ok: boolean; effect: string; plugin?: ServiceBody; }
interface ServicePage<T> { entries: T[]; snapshot?: string; after?: string | null; }

export interface ServiceDirectory { configurations: ServiceConfiguration[]; authorities: ServiceAuthority[]; }

export const serviceMethods: string[] = ['GET', 'HEAD', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'];

const digestPattern: RegExp = /^[0-9a-f]{64}$/;
const identityPattern: RegExp = /^[a-zA-Z0-9._-]{1,128}$/;
const revisionPattern: RegExp = /^[1-9][0-9]{0,18}$/;

export function activeServiceAuthority(value: ServiceAuthority): boolean {
  const now: number = Date.now();
  return !value.disabled && Number(value.createdMs) <= now && Number(value.expiresMs) > now;
}

function configurationValid(value: ServiceConfiguration): boolean {
  return !!value && typeof value.id === 'string' && !!value.id && digestPattern.test(value.digest) &&
    revisionPattern.test(value.revision) && digestPattern.test(value.packageDigest) && typeof value.disabled === 'boolean' &&
    Array.isArray(value.principals) && Array.isArray(value.approvalReferences);
}

function authorityValid(value: ServiceAuthority): boolean {
  return !!value && digestPattern.test(value.reference) && revisionPattern.test(value.revision) &&
    revisionPattern.test(value.createdMs) && revisionPattern.test(value.expiresMs) &&
    Number(value.expiresMs) > Number(value.createdMs) && typeof value.disabled === 'boolean' &&
    ((value.kind === 'authentication' && !!value.principalId && identityPattern.test(value.principalId) && !value.publication) ||
      (value.kind === 'publication' && !value.principalId && !!value.publication &&
        typeof value.publication.configId === 'string' && !!value.publication.configId &&
        digestPattern.test(value.publication.configDigest)));
}

async function request(action: string, args: ServiceArgs, write: boolean): Promise<ServiceBody> {
  const command: ServiceCommand = { action: 'plugin_service_' + action, plugin: { serviceAdmin: args } };
  const reply: ServiceReply = JSON.parse(await workbench.sendRaw(JSON.stringify(command))) as ServiceReply;
  if (!reply?.ok || !reply.plugin || (write && reply.effect !== 'committed')) {
    throw new Error('PluginServiceReplyUnavailable');
  }
  return reply.plugin;
}

async function collect<T>(maxEntries: number, pageSize: number, read: (args: ServiceArgs) => Promise<ServicePage<T>>,
  key: (item: T) => string, valid: (item: T) => boolean): Promise<T[]> {
  let after: string = '';
  let snapshot: string = '';
  const entries: T[] = [];
  const observed: Set<string> = new Set<string>();
  for (let page: number = 0; page <= maxEntries; page++) {
    const result: ServicePage<T> = await read({ after: after, snapshot: snapshot });
    if (!result.snapshot || !digestPattern.test(result.snapshot) || (snapshot && result.snapshot !== snapshot) ||
      !Array.isArray(result.entries) || result.entries.length > pageSize) {
      throw new Error('PluginServiceDirectoryChanged');
    }
    snapshot = result.snapshot;
    for (const entry of result.entries) {
      if (!valid(entry) || observed.has(key(entry)) || entries.length >= maxEntries) {
        throw new Error('PluginServicePageInvalid');
      }
      entries.push(entry);
      after = key(entry);
      observed.add(after);
    }
    if (result.after === null) { return entries; }
    if (!result.entries.length || result.after !== after) { throw new Error('PluginServiceCursorInvalid'); }
  }
  throw new Error('PluginServicePageLimit');
}

export async function readServiceDirectory(): Promise<ServiceDirectory> {
  const configurations: ServiceConfiguration[] = await collect<ServiceConfiguration>(128, 1,
    async (args: ServiceArgs): Promise<ServicePage<ServiceConfiguration>> => {
      const page = await request('configurations', args, false);
      if (!page.configurations) { throw new Error('PluginServicePageInvalid'); }
      return { entries: page.configurations, snapshot: page.snapshot, after: page.after };
    }, (entry: ServiceConfiguration): string => entry.id, configurationValid);
  const authorities: ServiceAuthority[] = await collect<ServiceAuthority>(512, 2,
    async (args: ServiceArgs): Promise<ServicePage<ServiceAuthority>> => {
      const page = await request('authorities', args, false);
      if (!page.authorities) { throw new Error('PluginServicePageInvalid'); }
      return { entries: page.authorities, snapshot: page.snapshot, after: page.after };
    }, (entry: ServiceAuthority): string => entry.reference, authorityValid);
  return { configurations: configurations, authorities: authorities };
}

export async function writeService(action: string, args: ServiceArgs): Promise<string> {
  const value = await request(action, args, true);
  const revision = (BigInt(args.expectedRevision ?? '0') + BigInt(1)).toString();
  if (action === 'save_configuration' || action === 'disable_configuration') {
    const saved = value.configuration;
    if (!saved || !configurationValid(saved) || (args.configId && saved.id !== args.configId) ||
      saved.revision !== revision || saved.disabled !== (action === 'disable_configuration') ||
      (action === 'save_configuration' && (saved.service !== args.service || saved.handler !== args.handler ||
        saved.packageDigest !== args.packageDigest || saved.retentionMs !== args.retentionMs))) {
      throw new Error('PluginServiceConfigurationReceiptInvalid');
    }
    return '';
  }
  const authority = value.authority;
  if (!authority || !authorityValid(authority) || (args.reference && authority.reference !== args.reference) ||
    authority.revision !== revision || authority.disabled !== (action === 'disable_authority')) {
    throw new Error('PluginServiceAuthorityReceiptInvalid');
  }
  if (action === 'issue_authentication') {
    if (authority.kind !== 'authentication' || authority.principalId !== args.principalId || !value.token ||
      !digestPattern.test(value.token)) { throw new Error('PluginServiceTokenReceiptInvalid'); }
    return value.token;
  }
  if (action === 'save_publication') {
    const p = authority.publication;
    if (!p || p.configId !== args.configId || p.configDigest !== args.configDigest || p.listenAddress !== args.listenAddress ||
      p.tlsRequired !== args.tlsRequired || p.method !== args.method || p.path !== args.path || p.queryPath !== args.queryPath) {
      throw new Error('PluginServicePublicationReceiptInvalid');
    }
  }
  return '';
}
