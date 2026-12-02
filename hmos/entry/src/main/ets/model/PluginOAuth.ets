import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { activeCredential, CredentialRecord, CredentialRequestError } from './PluginCredentials';
import { workbench } from './Workbench';

export interface OAuthScope {
  id: string;
  digest: string;
  revision: string;
}

export class OAuthConfig {
  name: string = '';
  issuer: string = '';
  authorize: string = '';
  token: string = '';
  resource: string = '';
  clientId: string = '';
  scopes: string = '';
}

export interface OAuthService {
  key: string;
  name: string;
  issuer: string;
  authorize: string;
  token: string;
  resource: string;
  clientId: string;
  scopes: string;
}

export interface OAuthAccount {
  reference: string;
  revision: string;
  state: string;
  accessExpiresMs: string | null;
}

export interface OAuthEndpointCredential extends CredentialRecord {
  oauthName: string;
  packageDigest: string;
  origin: string;
  accessExpiresMs: string;
}

export function activeOAuthCredential(record: OAuthEndpointCredential, packageDigest: string, origin: string): boolean {
  return record.packageDigest === packageDigest && record.origin === origin &&
    Number(record.accessExpiresMs) > Date.now() && activeCredential(record);
}

export interface OAuthJob {
  submission: string;
  service: string;
  phase: string;
  account?: OAuthAccount | null;
}

export interface OAuthArgs {
  service?: string;
  account?: string;
  submission?: string;
  expectedRevision?: string;
  name?: string;
  issuer?: string;
  authorize?: string;
  token?: string;
  resource?: string;
  clientId?: string;
  scopes?: string;
  lifetimeDays?: number;
}

interface OAuthPlugin {
  id?: string;
  digest?: string;
  revision?: string;
  oauth: OAuthArgs;
}

interface OAuthCommand { action: string; plugin: OAuthPlugin; }

export interface OAuthBody {
  services?: OAuthService[];
  accounts?: OAuthAccount[];
  choices?: OAuthEndpointCredential[];
  job?: OAuthJob | null;
  account?: OAuthAccount | null;
  submission?: string;
  phase?: string;
  browserUrl?: string;
  revision?: string;
  key?: string;
  available?: boolean;
}

interface OAuthReply { ok: boolean; effect: string; error: string; plugin?: OAuthBody; }

export async function oauthRequest(action: string, scope: OAuthScope | undefined,
  args: OAuthArgs, write: boolean = false): Promise<OAuthBody> {
  const plugin: OAuthPlugin = scope
    ? { id: scope.id, digest: scope.digest, revision: scope.revision, oauth: args }
    : { oauth: args };
  const command: OAuthCommand = { action: 'plugin_oauth_' + action, plugin: plugin };
  let reply: OAuthReply;
  try {
    reply = JSON.parse(await workbench.sendRaw(JSON.stringify(command))) as OAuthReply;
  } catch (_) {
    throw new CredentialRequestError('PluginOAuthReplyUnavailable', write);
  }
  if (!reply?.ok || !reply.plugin || (write && reply.effect !== 'committed')) {
    throw new CredentialRequestError(reply?.error || 'PluginOAuthReplyUnavailable',
      write && reply?.effect !== 'not_committed');
  }
  return reply.plugin;
}

export function oauthSubmission(): string {
  return (util.generateRandomUUID(true) + util.generateRandomUUID(true)).replace(/-/g, '').toLowerCase();
}

export class PendingOAuth {
  readonly scope: OAuthScope;
  readonly service: string;
  readonly submission: string;
  readonly action: string;
  constructor(scope: OAuthScope, service: string, submission: string, action: string) {
    this.scope = scope;
    this.service = service;
    this.submission = submission;
    this.action = action;
  }
}

let pending: PendingOAuth | undefined = undefined;
let delayId: number = -1;

export function pendingOAuth(): PendingOAuth | undefined { return pending; }
export function rememberOAuth(job?: PendingOAuth): void { pending = job; }

export function releaseOAuthBrowserDelay(): void {
  if (delayId < 0) { return; }
  const id = delayId;
  delayId = -1;
  try {
    backgroundTaskManager.cancelSuspendDelay(id);
  } catch (_) {
    // The system may already have expired the short background task.
  }
}

export async function launchOAuthBrowser(context: common.UIAbilityContext, link: string): Promise<void> {
  if (!link.startsWith('https://')) { throw new Error('Invalid authorization link'); }
  releaseOAuthBrowserDelay();
  try {
    if (canIUse('SystemCapability.ResourceSchedule.BackgroundTaskManager.TransientTask')) {
      delayId = backgroundTaskManager.requestSuspendDelay('Finish OAuth sign-in', (): void => {
        releaseOAuthBrowserDelay();
      }).requestId;
    }
  } catch (_) {
    // The callback listener still has a bounded lifetime if no delay is granted.
  }
  try {
    await context.openLink(link, { appLinkingOnly: false });
  } catch (error) {
    releaseOAuthBrowserDelay();
    throw error as Error;
  }
}

export async function readOAuthEndpointChoices(): Promise<OAuthEndpointCredential[]> {
  const reply = await oauthRequest('credentials', undefined, {});
  if (!Array.isArray(reply.choices) || reply.choices.length > 512) {
    throw new Error('Invalid OAuth credential catalog');
  }
  return reply.choices;
}
