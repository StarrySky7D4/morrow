import { common } from '@kit.AbilityKit';
import { CredentialRequestError, shortCredential } from '../model/PluginCredentials';
import { OAuthAccount, OAuthArgs, OAuthBody, OAuthConfig, OAuthJob, OAuthScope, OAuthService, PendingOAuth,
  launchOAuthBrowser, oauthRequest, oauthSubmission, pendingOAuth, releaseOAuthBrowserDelay,
  rememberOAuth } from '../model/PluginOAuth';
import { PluginEntry } from '../model/PluginWorkbench';
import { PluginFormPalette } from './PluginForm';

@Extend(Button)
function oauthAction(palette: PluginFormPalette) {
  .height(38).fontSize(12).fontColor(palette.accent).backgroundColor(Color.Transparent)
}

@Component
export struct PluginOAuthAccounts {
  @Prop @Watch('activityChanged') active: boolean = true;
  @Prop locale: string = 'zh';
  @Prop palette: PluginFormPalette = new PluginFormPalette();
  @Prop plugins: PluginEntry[] = [];
  @Prop @Watch('catalogChanged') catalogRevision: string = '';

  onCatalogChanged: () => void = (): void => {};
  onAccountsChanged: () => void = (): void => {};

  @State private open: boolean = false;
  @State private busy: boolean = false;
  @State private editing: boolean = false;
  @State private available: boolean = false;
  @State private notice: string = '';
  @State private packageId: string = '';
  @State private serviceKey: string = '';
  @State private localRevision: string = '';
  @State private services: OAuthService[] = [];
  @State private accounts: OAuthAccount[] = [];
  @State private config: OAuthConfig = new OAuthConfig();
  @State private job: OAuthJob | undefined = undefined;
  @State private pendingSubmission: string = '';
  @State private days: string = '7';

  private alive: boolean = false;
  private timer: number = -1;

  aboutToAppear(): void {
    this.alive = true;
    const original = pendingOAuth();
    if (original) {
      this.pendingSubmission = original.submission;
      this.open = true;
      this.packageId = original.scope.id;
      this.serviceKey = original.service;
      this.poll();
    }
  }

  aboutToDisappear(): void { this.alive = false; this.stopPolling(); }

  private t(zh: string, en: string): string { return this.locale === 'zh' ? zh : en; }

  private choices(): PluginEntry[] {
    return this.plugins.filter((item: PluginEntry): boolean =>
      item.declaredIo?.includes('http-request') === true && item.declaredIo?.includes('credential-use') === true);
  }

  private entry(): PluginEntry | undefined {
    return this.choices().find((entry: PluginEntry): boolean => entry.id === this.packageId);
  }

  private scope(): OAuthScope | undefined {
    const entry = this.entry();
    const revision = this.localRevision || this.catalogRevision;
    if (!entry || !revision) { return undefined; }
    return { id: entry.id, digest: entry.digest, revision: revision };
  }

  private allowed(): boolean {
    const entry = this.entry();
    return this.active && this.available && !this.busy && !this.pendingSubmission && entry?.enabled === true &&
      entry.approvedIo?.includes('http-request') === true && entry.approvedIo?.includes('credential-use') === true;
  }

  private service(): OAuthService | undefined {
    return this.services.find((service: OAuthService): boolean => service.key === this.serviceKey);
  }

  private stopPolling(): void {
    if (this.timer >= 0) { clearTimeout(this.timer); this.timer = -1; }
  }

  private schedule(): void {
    this.stopPolling();
    if (this.alive && this.active && this.open && pendingOAuth() &&
      (!this.job || this.job.phase === 'waiting' || this.job.phase === 'stopping')) {
      this.timer = setTimeout((): void => { this.timer = -1; this.poll(); }, 1000);
    }
  }

  private activityChanged(): void {
    if (this.active && this.open && pendingOAuth()) { this.poll(); }
    else { this.schedule(); }
  }

  private catalogChanged(): void {
    this.localRevision = '';
    if (this.alive && this.open && !pendingOAuth()) { this.refresh(); }
  }

  private toggle(): void {
    this.open = !this.open;
    this.editing = false;
    if (!this.open) { this.stopPolling(); return; }
    if (pendingOAuth()) { this.poll(); } else { this.refresh(); }
  }

  private async refresh(): Promise<void> {
    if (!this.open || this.busy) { return; }
    if (!this.entry()) { this.packageId = this.choices()[0]?.id ?? ''; }
    const scope = this.scope();
    this.services = [];
    this.accounts = [];
    if (!scope) { return; }
    this.busy = true;
    try {
      const result = await oauthRequest('services', scope, {});
      if (!this.alive || !this.open || this.scope()?.digest !== scope.digest) { return; }
      this.available = result.available === true;
      this.services = result.services ?? [];
      if (!this.service()) { this.serviceKey = this.services[0]?.key ?? ''; }
      if (this.serviceKey) {
        const data = await oauthRequest('accounts', scope, { service: this.serviceKey });
        if (this.alive && this.scope()?.digest === scope.digest) { this.accounts = data.accounts ?? []; }
      }
    } catch (_) {
      if (this.alive) { this.notice = this.t('账号目录读取失败，请刷新。', 'Could not read accounts. Refresh to try again.'); }
    } finally { if (this.alive) { this.busy = false; this.schedule(); } }
  }

  private review(title: string, message: string, action: string): Promise<boolean> {
    return new Promise<boolean>((resolve) => {
      this.getUIContext().showAlertDialog({
        title: title, message: message, autoCancel: false,
        primaryButton: { value: this.t('取消', 'Cancel'), action: (): void => { resolve(false); } },
        secondaryButton: { value: action, action: (): void => { resolve(true); } }
      });
    });
  }

  private async editService(remove?: OAuthService): Promise<void> {
    const scope = this.scope();
    if (!scope || this.busy || pendingOAuth() || (!remove && !this.allowed())) { return; }
    const input = this.config;
    const fields: OAuthArgs = remove ? { service: remove.key } : {
      name: input.name, issuer: input.issuer, authorize: input.authorize, token: input.token,
      resource: input.resource, clientId: input.clientId, scopes: input.scopes
    };
    this.busy = true;
    this.notice = '';
    try {
      const review = remove ? remove.name + '\n' + remove.issuer :
        [input.name, input.issuer, input.authorize, input.token, input.resource, input.clientId, input.scopes].join('\n');
      if (!await this.review(remove ? this.t('移除服务批准', 'Remove service approval') :
        this.t('核对 OAuth 服务', 'Review OAuth service'), scope.id + '\n' + scope.digest + '\n' + review,
        remove ? this.t('移除', 'Remove') : this.t('批准', 'Approve')) || !this.alive) { return; }
      const result = await oauthRequest(remove ? 'remove' : 'approve', scope, fields, true);
      this.localRevision = result.revision ?? this.catalogRevision;
      this.serviceKey = result.key ?? '';
      this.editing = false;
      this.onCatalogChanged();
      this.onAccountsChanged();
    } catch (_) {
      if (this.alive) {
        this.notice = this.t('服务批准操作未确认。请核对配置和账号状态。', 'Could not confirm the service change. Check its settings and accounts.');
      }
    } finally { if (this.alive) { this.busy = false; this.refresh(); } }
  }

  private jobFrom(reply: OAuthBody, original: PendingOAuth): OAuthJob {
    if (reply.submission !== original.submission || reply.phase === undefined) {
      throw new CredentialRequestError('PluginOAuthJobChanged', true);
    }
    return { submission: original.submission, service: original.service, phase: reply.phase, account: reply.account };
  }

  private acceptJob(reply: OAuthBody, original: PendingOAuth): void {
    const previous = this.job?.phase;
    this.job = this.jobFrom(reply, original);
    if (this.job.phase !== 'waiting' && this.job.phase !== 'stopping') {
      releaseOAuthBrowserDelay();
      if (previous !== this.job.phase) { this.onAccountsChanged(); }
    }
  }

  private async start(action: string, account?: OAuthAccount): Promise<void> {
    const scope = this.scope();
    const service = this.service();
    if (!scope || !service || !this.allowed()) { return; }
    this.busy = true;
    this.notice = '';
    let original: PendingOAuth | undefined;
    try {
      const accepted = await this.review(action === 'start' ? this.t('核对账号授权', 'Review account sign-in') :
        this.t('刷新账号', 'Refresh account'), scope.id + '\n' + service.name + '\n' + service.issuer +
        '\n' + service.resource + '\n' + service.scopes, action === 'start' ? this.t('打开浏览器', 'Open browser') :
        this.t('刷新', 'Refresh'));
      if (!accepted || !this.alive || this.scope()?.revision !== scope.revision) { return; }
      original = new PendingOAuth(scope, service.key, oauthSubmission(), action);
      rememberOAuth(original);
      this.pendingSubmission = original.submission;
      const result = await oauthRequest(action, scope, { service: service.key, submission: original.submission,
        account: account?.reference ?? '', expectedRevision: account?.revision ?? '', lifetimeDays: Number(this.days) }, true);
      this.acceptJob(result, original);
      if (result.browserUrl) {
        if (!this.alive) { return; }
        try {
          const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
          await launchOAuthBrowser(context, result.browserUrl);
        } catch (_) {
          this.notice = this.t('系统浏览器未能打开。请取消这次授权后重试。', 'The browser did not open. Cancel this sign-in before trying again.');
        }
      }
    } catch (error) {
      if (original && (error as CredentialRequestError).uncertain === false) {
        rememberOAuth();
        this.pendingSubmission = '';
      }
      if (this.alive) {
        this.notice = this.t('账号操作未确认。请检查状态。', 'The account action could not be confirmed. Check its status.');
      }
    } finally { if (this.alive) { this.busy = false; this.schedule(); } }
  }

  private async poll(action: string = 'poll'): Promise<void> {
    const original = pendingOAuth();
    if (!this.alive || !this.open || !this.active || this.busy || !original) { return; }
    this.busy = true;
    try {
      const result = await oauthRequest(action, original.scope, { submission: original.submission });
      if (action === 'ack' && result.phase === 'idle') {
        releaseOAuthBrowserDelay();
        rememberOAuth();
        this.pendingSubmission = '';
        this.job = undefined;
        this.notice = '';
      } else {
        this.acceptJob(result, original);
      }
    } catch (error) {
      if ((error as CredentialRequestError).message === 'PluginOAuthJobChanged') {
        releaseOAuthBrowserDelay();
        rememberOAuth();
        this.pendingSubmission = '';
        this.job = undefined;
      }
      this.notice = this.t('无法读取原账号操作。请核对账号状态。', 'Could not read the original action. Check the account state.');
    } finally {
      if (this.alive) {
        this.busy = false;
        if (pendingOAuth()) { this.schedule(); } else { this.refresh(); }
      }
    }
  }

  private async signout(account: OAuthAccount): Promise<void> {
    const scope = this.scope();
    const service = this.service();
    if (!scope || !service || this.busy || pendingOAuth() || !this.active) { return; }
    this.busy = true;
    try {
      if (!await this.review(this.t('退出本机登录', 'Sign out on this device'),
        service.name + '\n' + account.reference, this.t('退出登录', 'Sign out')) || !this.alive) { return; }
      await oauthRequest('signout', scope, { service: service.key, account: account.reference,
        expectedRevision: account.revision }, true);
      this.onAccountsChanged();
    } catch (_) {
      this.notice = this.t('退出登录未确认。请刷新账号状态。', 'Could not confirm sign-out. Refresh the account state.');
    } finally { if (this.alive) { this.busy = false; this.refresh(); } }
  }

  private stateLabel(account: OAuthAccount): string {
    switch (account.state) {
      case 'ready': return Number(account.accessExpiresMs) > Date.now()
        ? this.t('可用', 'Ready') : this.t('需要刷新', 'Refresh required');
      case 'refreshing': return this.t('正在刷新', 'Refreshing');
      case 'signed-out': return this.t('已退出', 'Signed out');
      default: return this.t('需要重新登录', 'Sign-in required');
    }
  }

  private jobLabel(): string {
    switch (this.job?.phase) {
      case 'done': return this.t('账号授权已保存。', 'Account authorization saved.');
      case 'cancelled': return this.t('账号操作已取消。', 'Account action cancelled.');
      case 'sign-in-required': return this.t('需要重新登录。', 'Sign-in required.');
      case 'unknown': return this.t('账号操作结果未确认。', 'Account action unconfirmed.');
      case 'stopping': return this.t('正在取消账号操作。', 'Cancelling account action.');
      default: return pendingOAuth()?.action === 'refresh'
        ? this.t('正在刷新访问令牌。', 'Refreshing the access token.')
        : this.t('等待浏览器授权。完成后返回 Morrow。', 'Waiting for browser authorization. Return to Morrow when finished.');
    }
  }

  @Builder
  private input(label: string, id: string, value: string, limit: number, changed: (text: string) => void) {
    TextInput({ placeholder: label, text: value }).id(id).maxLength(limit).fontSize(12)
      .fontColor(this.palette.ink).width('100%').enabled(!this.busy)
      .onChange((text: string): void => { changed(text); })
  }

  @Builder
  private form() {
    Column({ space: 6 }) {
      this.input(this.t('服务名称', 'Service name'), 'oauth-name', this.config.name, 100,
        (v: string): void => { this.config.name = v; })
      this.input(this.t('签发方 URL', 'Issuer URL'), 'oauth-issuer', this.config.issuer, 2048,
        (v: string): void => { this.config.issuer = v; })
      this.input(this.t('授权端点', 'Authorization endpoint'), 'oauth-authorize', this.config.authorize, 2048,
        (v: string): void => { this.config.authorize = v; })
      this.input(this.t('令牌端点', 'Token endpoint'), 'oauth-token', this.config.token, 2048,
        (v: string): void => { this.config.token = v; })
      this.input(this.t('资源源地址', 'Resource origin'), 'oauth-resource', this.config.resource, 2048,
        (v: string): void => { this.config.resource = v; })
      this.input(this.t('公共客户端 ID', 'Public client ID'), 'oauth-client-id', this.config.clientId, 256,
        (v: string): void => { this.config.clientId = v; })
      this.input(this.t('权限范围（空格分隔）', 'Scopes (space separated)'), 'oauth-scopes', this.config.scopes, 512,
        (v: string): void => { this.config.scopes = v; })
      Row({ space: 6 }) {
        Button(this.t('核对并批准', 'Review and approve'), { type: ButtonType.Normal }).id('oauth-approve')
          .oauthAction(this.palette).enabled(this.allowed()).onClick((): void => { this.editService(); })
        Button(this.t('取消', 'Cancel'), { type: ButtonType.Normal }).oauthAction(this.palette)
          .onClick((): void => { this.editing = false; })
      }.width('100%')
    }.width('100%')
  }

  build() {
    Column({ space: 8 }) {
      Button(this.open ? this.t('OAuth 账号', 'OAuth accounts') : this.t('OAuth 账号 ›', 'OAuth accounts ›'),
        { type: ButtonType.Normal }).id('oauth-open').oauthAction(this.palette)
        .onClick((): void => { this.toggle(); })
      if (this.open) {
        if (this.choices().length > 0) {
          Select(this.choices().map((entry: PluginEntry): SelectOption => ({ value: entry.name })))
            .id('oauth-package').width('100%').value(this.entry()?.name ?? this.t('选择插件', 'Choose plugin'))
            .enabled(this.active && !this.busy && !this.pendingSubmission).onSelect((index: number): void => {
              this.packageId = this.choices()[index].id; this.serviceKey = ''; this.editing = false; this.refresh();
            })
        } else {
          Text(this.t('需要插件声明 HTTP 和凭据权限。', 'An installed plugin must declare HTTP and credential permissions.'))
            .fontSize(11).fontColor(this.palette.muted).width('100%')
        }
        if (this.services.length > 0) {
          Select(this.services.map((service: OAuthService): SelectOption => ({ value: service.name })))
            .id('oauth-service').width('100%').value(this.service()?.name ?? this.t('选择服务', 'Choose service'))
            .enabled(this.active && !this.busy && !this.pendingSubmission).onSelect((index: number): void => {
              this.serviceKey = this.services[index].key; this.refresh();
            })
        }
        if (this.editing) { this.form() } else if (!this.pendingSubmission) {
          Row({ space: 6 }) {
            Button(this.t('批准服务', 'Approve service'), { type: ButtonType.Normal }).id('oauth-new-service')
              .oauthAction(this.palette).enabled(this.allowed()).onClick((): void => {
                this.config = new OAuthConfig(); this.editing = true;
              })
            if (this.service()) {
              Button(this.t('移除批准', 'Remove approval'), { type: ButtonType.Normal }).id('oauth-remove')
                .oauthAction(this.palette).enabled(this.active && !this.busy).onClick((): void => { this.editService(this.service()); })
            }
          }.width('100%')
        }
        if (this.pendingSubmission) {
          Text(this.jobLabel()).id('oauth-phase').fontSize(12).fontColor(this.palette.ink).width('100%')
          Row({ space: 6 }) {
            if (!this.job || this.job.phase === 'waiting' || this.job.phase === 'stopping') {
              Button(this.t('检查状态', 'Check status'), { type: ButtonType.Normal }).id('oauth-poll')
                .oauthAction(this.palette).enabled(!this.busy).onClick((): void => { this.poll(); })
              Button(this.t('取消授权', 'Cancel authorization'), { type: ButtonType.Normal }).id('oauth-cancel')
                .oauthAction(this.palette).enabled(!this.busy).onClick((): void => { this.poll('cancel'); })
            } else {
              Button(this.t('确认结束', 'Done'), { type: ButtonType.Normal }).id('oauth-ack')
                .oauthAction(this.palette).enabled(!this.busy).onClick((): void => { this.poll('ack'); })
            }
          }.width('100%')
        } else if (this.service() && !this.editing) {
          Row({ space: 6 }) {
            TextInput({ text: this.days, placeholder: this.t('有效天数', 'Lifetime in days') })
              .id('oauth-days').type(InputType.Number).width(110).enabled(this.allowed())
              .onChange((v: string): void => { this.days = v; })
            Button(this.t('登录', 'Sign in'), { type: ButtonType.Normal }).id('oauth-login')
              .oauthAction(this.palette).enabled(this.allowed() && Number(this.days) >= 1 && Number(this.days) <= 30)
              .onClick((): void => { this.start('start'); })
          }.width('100%')
          ForEach(this.accounts, (account: OAuthAccount) => {
            Row({ space: 6 }) {
              Text(shortCredential(account.reference) + ' · ' + this.stateLabel(account))
                .fontSize(11).fontColor(this.palette.muted).layoutWeight(1)
              if (account.state === 'ready') {
                Button(this.t('刷新令牌', 'Refresh token'), { type: ButtonType.Normal }).id('oauth-refresh:' + account.reference)
                  .oauthAction(this.palette).enabled(this.allowed()).onClick((): void => { this.start('refresh', account); })
              }
              if (account.state !== 'signed-out') {
                Button(this.t('退出', 'Sign out'), { type: ButtonType.Normal }).id('oauth-signout:' + account.reference)
                  .oauthAction(this.palette).enabled(this.active && !this.busy).onClick((): void => { this.signout(account); })
              }
            }.width('100%')
          }, (account: OAuthAccount): string => account.reference + ':' + account.revision)
        }
        if (this.notice) { Text(this.notice).id('oauth-notice').fontSize(11).fontColor(this.palette.muted).width('100%') }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
