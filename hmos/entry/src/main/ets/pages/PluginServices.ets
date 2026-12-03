import { pasteboard } from '@kit.BasicServicesKit';
import { shortCredential } from '../model/PluginCredentials';
import { activeServiceAuthority, readServiceDirectory, serviceMethods, writeService, ServiceArgs,
  ServiceAuthority, ServiceConfiguration, ServicePrincipal, ServiceScope } from '../model/PluginService';
import { PluginEntry } from '../model/PluginWorkbench';
import { PluginFormPalette } from './PluginForm';

@Extend(Button)
function serviceButton(palette: PluginFormPalette) {
  .height(38).fontSize(12).fontColor(palette.accent).fontFamily(palette.fontFamily).backgroundColor(Color.Transparent)
}

@Observed
class ConfigurationDraft {
  original?: ServiceConfiguration;
  packageId: string = '';
  packageDigest: string = '';
  registryRevision: string = '';
  service: string = '';
  handler: string = '';
  retentionMs: string = '86400000';
  principals: ServicePrincipal[] = [];
}

@Observed
class PublicationDraft {
  config?: ServiceConfiguration;
  reference: string = '';
  revision: string = '0';
  registryRevision: string = '';
  address: string = '127.0.0.1:8080';
  method: string = 'POST';
  path: string = '/invoke';
  query: string = '/result';
  days: string = '1';
  tls: boolean = false;
}

@Component
export struct PluginServices {
  @Prop @Watch('activityChanged') active: boolean = true;
  @Prop locale: string = 'zh';
  @Prop palette: PluginFormPalette = new PluginFormPalette();
  @Prop @Watch('catalogChanged') catalogRevision: string = '';
  @Prop plugins: PluginEntry[] = [];
  onApprovalsChanged: () => void = (): void => {};
  @State private open: boolean = false;
  @State private mode: string = '';
  @State private busy: boolean = false;
  @State private trusted: boolean = false;
  @State private configurations: ServiceConfiguration[] = [];
  @State private authorities: ServiceAuthority[] = [];
  @State private config: ConfigurationDraft = new ConfigurationDraft();
  @State private publication: PublicationDraft = new PublicationDraft();
  @State private rotating: ServiceAuthority | undefined = undefined;
  @State private principalId: string = '';
  @State private authDays: string = '7';
  @State private token: string = '';
  @State private notice: string = '';
  private alive: boolean = false;
  private catalogEpoch: number = 0;

  aboutToAppear(): void { this.alive = true; }
  aboutToDisappear(): void { this.alive = false; this.token = ''; }
  private t(zh: string, en: string): string { return this.locale === 'zh' ? zh : en; }

  private activityChanged(): void {
    if (!this.active) { this.token = ''; this.trusted = false; this.catalogEpoch++; }
    else if (this.open) { this.refresh(); }
  }

  private catalogChanged(): void {
    this.catalogEpoch++;
    this.trusted = false;
    if (this.open && this.active) { this.refresh(); }
  }

  private toggle(): void {
    this.open = !this.open;
    if (this.open) { this.refresh(); }
    else { this.token = ''; this.mode = ''; }
  }

  private canWrite(): boolean { return this.active && this.trusted && !this.busy && !!this.catalogRevision; }

  private async refresh(): Promise<void> {
    if (!this.alive || !this.active || !this.open || this.busy) { return; }
    const epoch = this.catalogEpoch;
    this.busy = true;
    this.trusted = false;
    try {
      const directory = await readServiceDirectory();
      if (this.alive && this.open && this.active && epoch === this.catalogEpoch) {
        this.configurations = directory.configurations;
        this.authorities = directory.authorities;
        this.trusted = true;
      }
    } catch (_) {
      if (this.alive) { this.notice = this.t('读取服务设置失败，请刷新。', 'Could not load service settings. Refresh to try again.'); }
    } finally {
      if (this.alive) {
        this.busy = false;
        if (this.open && this.active && epoch !== this.catalogEpoch) { this.refresh(); }
      }
    }
  }

  private packageChoices(digest: string = ''): PluginEntry[] {
    return this.plugins.filter((entry: PluginEntry): boolean =>
      (entry.serviceHandlers?.length ?? 0) > 0 && (!digest || entry.digest === digest) &&
      entry.approvedIo?.includes('http-listen') === true && entry.approvedIo?.includes('http-publish') === true);
  }

  private selectedPackage(): PluginEntry | undefined {
    return this.packageChoices(this.config.original?.packageDigest).find((entry: PluginEntry): boolean =>
      entry.id === this.config.packageId && entry.digest === this.config.packageDigest);
  }

  private configuration(id: string): ServiceConfiguration | undefined {
    return this.configurations.find((value: ServiceConfiguration): boolean => value.id === id);
  }

  private authority(reference: string): ServiceAuthority | undefined {
    return this.authorities.find((value: ServiceAuthority): boolean => value.reference === reference);
  }

  private availableAuth(): ServiceAuthority[] {
    return this.authorities.filter((value: ServiceAuthority): boolean =>
      value.kind === 'authentication' && activeServiceAuthority(value));
  }

  private principalsCurrent(principals: ServicePrincipal[]): boolean {
    return principals.length > 0 && principals.every((principal: ServicePrincipal): boolean => {
      const record = this.authority(principal.authenticationReference);
      return !!record && record.kind === 'authentication' && record.principalId === principal.id &&
        activeServiceAuthority(record);
    });
  }

  private publicationCurrent(draft: PublicationDraft): boolean {
    const original = draft.config;
    if (!original) { return false; }
    const current = this.configuration(original.id);
    const record = this.authority(draft.reference);
    return current?.digest === original.digest && current.revision === original.revision && !current.disabled &&
      (record?.revision ?? '0') === draft.revision && this.principalsCurrent(original.principals);
  }

  private editAuthentication(record?: ServiceAuthority): void {
    this.rotating = record;
    this.principalId = record?.principalId ?? '';
    this.authDays = '7';
    this.mode = 'authentication';
    this.notice = '';
  }

  private editConfiguration(original?: ServiceConfiguration): void {
    const draft = new ConfigurationDraft();
    draft.original = original;
    draft.registryRevision = this.catalogRevision;
    draft.service = original?.service ?? '';
    draft.retentionMs = original?.retentionMs ?? '86400000';
    draft.principals = original?.principals.map((p: ServicePrincipal): ServicePrincipal => ({
      id: p.id, authenticationReference: p.authenticationReference,
      scopes: p.scopes.map((s: ServiceScope): ServiceScope => ({ kind: s.kind, cardId: s.cardId, attachmentId: s.attachmentId })),
    })) ?? [];
    const entry = this.packageChoices(original?.packageDigest)[0];
    draft.packageId = entry?.id ?? '';
    draft.packageDigest = entry?.digest ?? '';
    draft.handler = original?.handler ?? entry?.serviceHandlers?.[0] ?? '';
    this.config = draft;
    this.mode = 'configuration';
    this.notice = '';
  }

  private editPublication(config: ServiceConfiguration, reference: string): void {
    const draft = new PublicationDraft();
    const old = this.authority(reference);
    draft.config = config;
    draft.reference = reference;
    draft.revision = old?.revision ?? '0';
    draft.registryRevision = this.catalogRevision;
    draft.address = old?.publication?.listenAddress ?? draft.address;
    draft.method = old?.publication?.method ?? draft.method;
    draft.path = old?.publication?.path ?? draft.path;
    draft.query = old?.publication?.queryPath ?? draft.query;
    draft.tls = old?.publication?.tlsRequired ?? false;
    this.publication = draft;
    this.mode = 'publication';
    this.notice = '';
  }

  private togglePrincipal(record: ServiceAuthority, checked: boolean): void {
    const id = record.principalId;
    if (!id) { return; }
    const old = this.config.principals.find((p: ServicePrincipal): boolean => p.id === id);
    const next = this.config.principals.filter((p: ServicePrincipal): boolean => p.id !== id);
    if (checked) { next.push({ id: id, authenticationReference: record.reference, scopes: old?.scopes ?? [] }); }
    this.config.principals = next;
  }

  private scopes(id: string): ServiceScope[] {
    return this.config.principals.find((principal: ServicePrincipal): boolean => principal.id === id)?.scopes ?? [];
  }

  private updateScopes(id: string, scopes: ServiceScope[]): void {
    this.config.principals = this.config.principals.map((current: ServicePrincipal): ServicePrincipal =>
      current.id === id ? { id: current.id, authenticationReference: current.authenticationReference, scopes: scopes } : current);
  }

  private updateScope(id: string, index: number, change: (scope: ServiceScope) => ServiceScope): void {
    this.updateScopes(id, this.scopes(id).map((old: ServiceScope, i: number): ServiceScope => index === i ? change(old) : old));
  }

  private review(title: string, message: string, action: string): Promise<boolean> {
    return new Promise<boolean>((resolve) => {
      this.getUIContext().showAlertDialog({
        title: title, message: message, autoCancel: false,
        primaryButton: { value: this.t('取消', 'Cancel'), action: (): void => { resolve(false); } },
        secondaryButton: { value: action, action: (): void => { resolve(true); } },
      });
    });
  }

  private async submit(action: string, args: ServiceArgs, title: string, message: string, confirm: string): Promise<void> {
    if (!this.canWrite() || this.token) { return; }
    this.busy = true;
    this.notice = '';
    let submitted = false;
    try {
      if (!await this.review(title, message, confirm) || !this.alive || !this.active || !this.open || !this.trusted) { return; }
      submitted = true;
      const token = await writeService(action, args);
      if (!this.alive) { return; }
      this.mode = '';
      this.notice = this.t('已保存。', 'Saved.');
      if (this.active && this.open) { this.token = token; }
    } catch (_) {
      if (this.alive) {
        this.notice = this.t('操作结果未确认。请核对记录后再试。', 'Operation unconfirmed. Review the records before trying again.');
      }
    } finally {
      if (this.alive) {
        this.busy = false;
        if (submitted) { this.onApprovalsChanged(); }
        this.refresh();
      }
    }
  }

  private saveAuthentication(): void {
    const old = this.rotating;
    if ((old && this.authority(old.reference)?.revision !== old.revision) || !/^[a-zA-Z0-9._-]{1,128}$/.test(this.principalId)) { return; }
    this.submit('issue_authentication', { reference: old?.reference ?? '', expectedRevision: old?.revision ?? '0',
      principalId: this.principalId, lifetimeDays: Number(this.authDays) },
      old ? this.t('轮换访问令牌', 'Rotate access token') : this.t('签发访问令牌', 'Issue access token'),
      this.principalId + '\n' + this.t('有效天数', 'Days valid') + ' · ' + this.authDays,
      old ? this.t('轮换', 'Rotate') : this.t('签发', 'Issue'));
  }

  private saveConfiguration(): void {
    const draft = this.config;
    const entry = this.selectedPackage();
    if (!entry || !this.configurationReady()) { return; }
    const scopes = draft.principals.map((principal: ServicePrincipal): string =>
      principal.id + ' · ' + shortCredential(principal.authenticationReference) +
        principal.scopes.map((scope: ServiceScope): string => '\n' + this.scopeName(scope.kind) + ' · ' +
          scope.cardId + (scope.attachmentId ? ' · ' + scope.attachmentId : '')).join('')).join('\n');
    this.submit('save_configuration', { configId: draft.original?.id ?? '', expectedRevision: draft.original?.revision ?? '0',
      registryRevision: draft.registryRevision, packageId: entry.id, packageDigest: entry.digest, service: draft.service,
      handler: draft.handler, retentionMs: draft.retentionMs, principals: draft.principals },
      this.t('核对服务配置', 'Review service configuration'),
      [draft.service, entry.id, entry.digest, draft.handler, draft.retentionMs + ' ms', scopes].join('\n'),
      this.t('保存', 'Save'));
  }

  private configurationReady(): boolean {
    const draft = this.config;
    const original = draft.original;
    return this.canWrite() && draft.registryRevision === this.catalogRevision &&
      this.selectedPackage()?.serviceHandlers?.includes(draft.handler) === true && !!draft.service && /^[1-9][0-9]*$/.test(draft.retentionMs) &&
      (!original || this.configuration(original.id)?.digest === original.digest) && this.principalsCurrent(draft.principals) &&
      draft.principals.every((principal: ServicePrincipal): boolean => principal.scopes.every((scope: ServiceScope): boolean =>
        !!scope.cardId && (scope.kind !== 4 || !!scope.attachmentId)));
  }

  private approvePublication(): void {
    const draft = this.publication;
    const config = draft.config;
    const entry = this.packageChoices(config?.packageDigest)[0];
    if (!config || !entry || !this.publicationReady()) { return; }
    this.submit('save_publication', { configId: config.id, configDigest: config.digest,
      configRevision: config.revision, reference: draft.reference, expectedRevision: draft.revision,
      registryRevision: draft.registryRevision, packageId: entry.id, lifetimeDays: Number(draft.days),
      listenAddress: draft.address, tlsRequired: draft.tls, method: draft.method, path: draft.path, queryPath: draft.query },
      this.t('核对发布审批', 'Review publication approval'),
      [config.service, config.digest, draft.address, draft.method + ' ' + draft.path, draft.query,
        draft.tls ? this.t('要求 TLS', 'TLS required') : this.t('允许本机 HTTP', 'Local HTTP allowed'),
        this.t('最长有效天数', 'Maximum days valid') + ' · ' + draft.days].join('\n'),
      this.t('批准', 'Approve'));
  }

  private publicationReady(): boolean {
    const draft = this.publication;
    return this.canWrite() && draft.registryRevision === this.catalogRevision && this.publicationCurrent(draft) &&
      !!draft.config && this.packageChoices(draft.config.packageDigest).length > 0 && !!draft.address &&
      draft.path.startsWith('/') && (!draft.query || draft.query.startsWith('/')) &&
      Number(draft.days) >= 1 && Number(draft.days) <= 30;
  }

  private async copyToken(): Promise<void> {
    if (!this.active || !this.token) { return; }
    try {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.token));
      if (this.alive && this.active) { this.notice = this.t('令牌已复制。', 'Token copied.'); }
    } catch (_) {
      if (this.alive) { this.notice = this.t('复制失败。', 'Could not copy token.'); }
    }
  }

  private scopeName(kind: number): string {
    switch (kind) {
      case 1: return this.t('重命名卡片', 'Rename card');
      case 2: return this.t('读取摘要', 'Read summary');
      case 3: return this.t('查询操作', 'Query operation');
      case 4: return this.t('读取附件', 'Read attachment');
      case 5: return this.t('创建正文', 'Create content');
      case 6: return this.t('编辑正文', 'Edit content');
      default: return this.t('读取正文', 'Read content');
    }
  }

  @Builder
  note(value: string) {
    Text(value).fontSize(11).fontColor(this.palette.muted).fontFamily(this.palette.fontFamily)
      .wordBreak(WordBreak.BREAK_ALL).width('100%')
  }

  @Builder
  field(label: string, id: string, value: () => string, max: number, editable: boolean, change: (value: string) => void) {
    Column({ space: 4 }) {
      this.note(label)
      TextInput({ text: value() }).id(id).maxLength(max).fontSize(12).fontColor(this.palette.ink)
        .enabled(editable && !this.busy).width('100%').onChange(change)
    }.width('100%')
  }

  @Builder
  authEditor() {
    this.field(this.t('访问身份', 'Principal ID'), 'service-auth-principal', (): string => this.principalId, 128,
      !this.rotating, (value: string): void => { this.principalId = value; })
    this.field(this.t('有效天数（1–30）', 'Days valid (1–30)'), 'service-auth-days', (): string => this.authDays, 2, true,
      (value: string): void => { this.authDays = value; })
    Button(this.rotating ? this.t('核对并轮换', 'Review and rotate') : this.t('核对并签发', 'Review and issue'),
      { type: ButtonType.Normal }).id('service-auth-save').serviceButton(this.palette)
      .enabled(this.canWrite() && /^[a-zA-Z0-9._-]{1,128}$/.test(this.principalId) && /^[1-9][0-9]?$/.test(this.authDays) &&
        Number(this.authDays) <= 30 && (!this.rotating || this.authority(this.rotating.reference)?.revision === this.rotating.revision))
      .onClick((): void => { this.saveAuthentication(); })
  }

  @Builder
  scopeEditor(id: string, index: number) {
    Select([1, 2, 3, 4, 5, 6, 7].map((kind: number): SelectOption => ({ value: this.scopeName(kind) })))
      .id('service-scope-kind:' + id + ':' + index).value(this.scopeName(this.scopes(id)[index]?.kind ?? 2))
      .width('100%').enabled(!this.busy)
      .onSelect((item: number): void => {
        this.updateScope(id, index, (old: ServiceScope): ServiceScope =>
          ({ kind: item + 1, cardId: old.cardId, attachmentId: item === 3 ? old.attachmentId : '' }));
      })
    this.field(this.t('卡片 ID', 'Card ID'), 'service-scope-card:' + id + ':' + index,
      (): string => this.scopes(id)[index]?.cardId ?? '', 256, true, (value: string): void => {
        this.updateScope(id, index, (old: ServiceScope): ServiceScope =>
          ({ kind: old.kind, cardId: value, attachmentId: old.attachmentId }));
      })
    if (this.scopes(id)[index]?.kind === 4) {
      this.field(this.t('附件 ID', 'Attachment ID'), 'service-scope-attachment:' + id + ':' + index,
        (): string => this.scopes(id)[index]?.attachmentId ?? '', 256, true, (value: string): void => {
          this.updateScope(id, index, (old: ServiceScope): ServiceScope =>
            ({ kind: old.kind, cardId: old.cardId, attachmentId: value }));
        })
    }
    Button(this.t('移除范围', 'Remove scope'), { type: ButtonType.Normal })
      .id('service-scope-remove:' + id + ':' + index).serviceButton(this.palette).enabled(!this.busy)
      .onClick((): void => {
        this.updateScopes(id, this.scopes(id).filter((_scope: ServiceScope, i: number): boolean => index !== i));
      })
  }

  @Builder
  configEditor() {
    this.note(this.t('服务插件', 'Service plugin'))
    if (this.packageChoices(this.config.original?.packageDigest).length > 0) {
      Select(this.packageChoices(this.config.original?.packageDigest)
        .map((entry: PluginEntry): SelectOption => ({ value: entry.name })))
        .id('service-config-package').value(this.selectedPackage()?.name ?? this.t('选择插件', 'Choose plugin'))
        .width('100%').enabled(!this.busy).onSelect((index: number): void => {
          const entry = this.packageChoices(this.config.original?.packageDigest)[index];
          this.config.packageId = entry.id;
          this.config.packageDigest = entry.digest;
          this.config.handler = entry.serviceHandlers?.[0] ?? '';
          this.config.registryRevision = this.catalogRevision;
        })
      this.note(this.config.packageDigest)
      if (this.selectedPackage()) {
        this.note(this.t('服务处理器', 'Service handler'))
        Select((this.selectedPackage()?.serviceHandlers ?? []).map((handler: string): SelectOption => ({ value: handler })))
          .id('service-config-handler').value(this.config.handler).width('100%').enabled(!this.busy)
          .onSelect((index: number): void => { this.config.handler = this.selectedPackage()?.serviceHandlers?.[index] ?? ''; })
      }
    } else {
      this.note(this.t('请先为声明服务处理器的插件批准监听和发布。', 'Approve listening and publication for a plugin with a service handler.'))
    }
    this.field(this.t('服务标识', 'Service ID'), 'service-config-name', (): string => this.config.service, 256, !this.config.original,
      (value: string): void => { this.config.service = value; })
    this.field(this.t('结果保留毫秒数', 'Result retention in milliseconds'), 'service-config-retention', (): string => this.config.retentionMs,
      12, true, (value: string): void => { this.config.retentionMs = value; })
    this.note(this.t('访问身份与卡片范围', 'Principals and card scopes'))
    if (this.availableAuth().length === 0) { this.note(this.t('请先签发访问令牌。', 'Issue an access token first.')) }
    ForEach(this.availableAuth(), (record: ServiceAuthority) => {
      Row({ space: 8 }) {
        Checkbox({ name: record.reference, group: 'service-principals' })
          .id('service-principal:' + record.reference).select(this.config.principals.some((p: ServicePrincipal): boolean =>
            p.authenticationReference === record.reference)).enabled(!this.busy)
          .onChange((checked: boolean): void => { this.togglePrincipal(record, checked); })
        Text((record.principalId ?? '') + ' · ' + shortCredential(record.reference)).fontSize(12)
          .fontColor(this.palette.ink).layoutWeight(1)
      }.width('100%')
    }, (record: ServiceAuthority): string => record.reference + ':' + record.revision)
    ForEach(this.config.principals, (p: ServicePrincipal) => {
      Column({ space: 4 }) {
        this.note(p.id)
        ForEach(this.scopes(p.id), (_scope: ServiceScope, i: number) => { this.scopeEditor(p.id, i) },
          (_scope: ServiceScope, i: number): string => i.toString())
        Flex({ wrap: FlexWrap.Wrap }) {
          Button(this.t('添加范围', 'Add scope'), { type: ButtonType.Normal }).id('service-scope-add:' + p.id)
            .serviceButton(this.palette).enabled(!this.busy && this.config.principals.reduce((sum: number, entry: ServicePrincipal): number =>
              sum + entry.scopes.length, 0) < 128)
            .onClick((): void => { this.updateScopes(p.id, [...this.scopes(p.id), { kind: 2, cardId: '', attachmentId: '' }]); })
          Button(this.t('移除身份', 'Remove principal'), { type: ButtonType.Normal }).serviceButton(this.palette)
            .enabled(!this.busy).onClick((): void => {
              this.config.principals = this.config.principals.filter((value: ServicePrincipal): boolean => value.id !== p.id);
            })
        }.width('100%')
      }.width('100%').alignItems(HorizontalAlign.Start)
    }, (p: ServicePrincipal): string => p.id)
    if (this.config.registryRevision !== this.catalogRevision) {
      Button(this.t('重新核对插件', 'Recheck plugin'), { type: ButtonType.Normal }).id('service-config-rebind')
        .serviceButton(this.palette).enabled(this.canWrite() && !!this.selectedPackage())
        .onClick((): void => { this.config.registryRevision = this.catalogRevision; })
    }
    Button(this.t('核对并保存配置', 'Review and save configuration'), { type: ButtonType.Normal })
      .id('service-config-save').serviceButton(this.palette).enabled(this.configurationReady())
      .onClick((): void => { this.saveConfiguration(); })
  }

  @Builder
  publicationEditor() {
    this.note(this.publication.config?.service ?? '')
    if ((this.publication.config?.approvalReferences.length ?? 0) > 1) {
      Select((this.publication.config?.approvalReferences ?? [])
        .map((ref: string): SelectOption => ({ value: shortCredential(ref) })))
        .id('service-publication-reference').value(shortCredential(this.publication.reference)).width('100%').enabled(!this.busy)
        .onSelect((index: number): void => {
          const config = this.publication.config;
          if (config) { this.editPublication(config, config.approvalReferences[index]); }
        })
    }
    this.field(this.t('监听地址', 'Listen address'), 'service-publication-address', (): string => this.publication.address, 64, true,
      (value: string): void => { this.publication.address = value; })
    Select(serviceMethods.map((method: string): SelectOption => ({ value: method })))
      .id('service-publication-method').value(this.publication.method).width('100%').enabled(!this.busy)
      .onSelect((index: number): void => { this.publication.method = serviceMethods[index]; })
    this.field(this.t('调用路径', 'Invocation path'), 'service-publication-path', (): string => this.publication.path, 8192, true,
      (value: string): void => { this.publication.path = value; })
    this.field(this.t('结果查询路径', 'Result query path'), 'service-publication-query', (): string => this.publication.query, 8192, true,
      (value: string): void => { this.publication.query = value; })
    this.field(this.t('最长有效天数（1–30）', 'Maximum days valid (1–30)'), 'service-publication-days',
      (): string => this.publication.days, 2, true, (value: string): void => { this.publication.days = value; })
    Row({ space: 8 }) {
      Checkbox({ name: 'tls', group: 'service-publication' }).id('service-publication-tls').enabled(!this.busy)
        .select(this.publication.tls).onChange((value: boolean): void => { this.publication.tls = value; })
      Text(this.t('要求 TLS', 'Require TLS')).fontSize(12).fontColor(this.palette.ink).layoutWeight(1)
    }.width('100%')
    if (this.publication.registryRevision !== this.catalogRevision) {
      Button(this.t('重新核对插件', 'Recheck plugin'), { type: ButtonType.Normal }).id('service-publication-rebind')
        .serviceButton(this.palette).enabled(this.canWrite() && this.publicationCurrent(this.publication))
        .onClick((): void => { this.publication.registryRevision = this.catalogRevision; })
    }
    Button(this.t('核对并批准发布', 'Review and approve publication'), { type: ButtonType.Normal })
      .id('service-publication-save').serviceButton(this.palette).enabled(this.publicationReady())
      .onClick((): void => { this.approvePublication(); })
  }

  @Builder
  configRow(config: ServiceConfiguration) {
    Column({ space: 4 }) {
      Text(config.service).id('service-configuration:' + config.id)
        .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.ink).wordBreak(WordBreak.BREAK_ALL).width('100%')
      this.note(config.handler + ' · ' + this.t('修订', 'Revision') + ' ' + config.revision +
        (config.disabled ? ' · ' + this.t('已停用', 'Disabled') : ''))
      Flex({ wrap: FlexWrap.Wrap }) {
        Button(this.t('编辑', 'Edit'), { type: ButtonType.Normal }).id('service-config-edit:' + config.id)
          .serviceButton(this.palette).enabled(this.canWrite()).onClick((): void => { this.editConfiguration(config); })
        Button(this.t('发布审批', 'Publication approval'), { type: ButtonType.Normal }).id('service-publication-edit:' + config.id)
          .serviceButton(this.palette).enabled(this.canWrite() && !config.disabled && config.approvalReferences.length > 0)
          .onClick((): void => { this.editPublication(config, config.approvalReferences[0]); })
        if (!config.disabled) {
          Button(this.t('停用', 'Disable'), { type: ButtonType.Normal }).id('service-config-disable:' + config.id)
            .serviceButton(this.palette).enabled(this.canWrite()).onClick((): void => {
              this.submit('disable_configuration', { configId: config.id, expectedRevision: config.revision },
                this.t('停用服务配置', 'Disable service configuration'), config.service, this.t('停用', 'Disable'));
            })
        }
      }.width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  authorityRow(record: ServiceAuthority) {
    Column({ space: 4 }) {
      Text(record.principalId ?? (record.publication?.method ?? '') + ' ' + (record.publication?.path ?? ''))
        .id('service-authority:' + record.reference).fontSize(13).fontColor(this.palette.ink)
        .wordBreak(WordBreak.BREAK_ALL).width('100%')
      this.note((record.publication?.listenAddress ?? shortCredential(record.reference)) + ' · ' +
        (record.disabled ? this.t('已停用', 'Disabled') : new Date(Number(record.expiresMs)).toLocaleString()))
      if (record.publication && this.configuration(record.publication.configId)?.digest !== record.publication.configDigest) {
        this.note(this.t('原配置已更新，请重新审批。', 'Configuration changed. Review its publication again.'))
      }
      Flex({ wrap: FlexWrap.Wrap }) {
        if (record.kind === 'authentication') {
          Button(this.t('轮换', 'Rotate'), { type: ButtonType.Normal }).id('service-auth-rotate:' + record.reference)
            .serviceButton(this.palette).enabled(this.canWrite()).onClick((): void => { this.editAuthentication(record); })
        }
        if (!record.disabled) {
          Button(this.t('停用授权', 'Disable approval'), { type: ButtonType.Normal }).id('service-authority-disable:' + record.reference)
            .serviceButton(this.palette).enabled(this.canWrite()).onClick((): void => {
              this.submit('disable_authority', { reference: record.reference, expectedRevision: record.revision },
                this.t('停用授权', 'Disable approval'), record.principalId ?? record.publication?.listenAddress ?? '',
                this.t('停用', 'Disable'));
            })
        }
      }.width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  build() {
    Column({ space: 8 }) {
      Button(this.open ? this.t('服务管理', 'Service management') : this.t('服务管理 ›', 'Service management ›'),
        { type: ButtonType.Normal }).id('service-open').serviceButton(this.palette)
        .enabled(!this.busy).onClick((): void => { this.toggle(); })
      if (this.open) {
        this.note(this.t('发布审批保存服务的监听地址、请求方法和路径。', 'Publication approval saves the listen address, HTTP method, and routes.'))
        if (this.token) {
          Text(this.token).id('service-issued-token').fontSize(12).fontColor(this.palette.ink)
            .fontFamily(this.palette.fontFamily).wordBreak(WordBreak.BREAK_ALL).width('100%')
          this.note(this.t('请保存令牌。关闭后只能重新轮换。', 'Save this token. Once closed, it can only be rotated.'))
          Flex({ wrap: FlexWrap.Wrap }) {
            Button(this.t('复制令牌', 'Copy token'), { type: ButtonType.Normal }).id('service-token-copy')
              .serviceButton(this.palette).enabled(this.active).onClick((): void => { this.copyToken(); })
            Button(this.t('关闭令牌', 'Close token'), { type: ButtonType.Normal }).id('service-token-close')
              .serviceButton(this.palette).onClick((): void => { this.token = ''; })
          }.width('100%')
        } else if (this.mode) {
          if (this.mode === 'authentication') { this.authEditor() }
          if (this.mode === 'configuration') { this.configEditor() }
          if (this.mode === 'publication') { this.publicationEditor() }
          Button(this.t('关闭编辑', 'Close editor'), { type: ButtonType.Normal }).id('service-editor-close')
            .serviceButton(this.palette).enabled(!this.busy).onClick((): void => { this.mode = ''; this.notice = ''; })
        } else {
          Flex({ wrap: FlexWrap.Wrap }) {
            Button(this.t('新建服务配置', 'New service configuration'), { type: ButtonType.Normal }).id('service-new-config')
              .serviceButton(this.palette).enabled(this.canWrite()).onClick((): void => { this.editConfiguration(); })
            Button(this.t('新建访问令牌', 'New access token'), { type: ButtonType.Normal }).id('service-new-auth')
              .serviceButton(this.palette).enabled(this.canWrite()).onClick((): void => { this.editAuthentication(); })
          }.width('100%')
          if (this.configurations.length > 0) { this.note(this.t('服务配置', 'Service configurations')) }
          ForEach(this.configurations, (value: ServiceConfiguration) => { this.configRow(value) },
            (value: ServiceConfiguration): string => value.id + ':' + value.revision)
          if (this.authorities.length > 0) { this.note(this.t('访问与发布授权', 'Access and publication approvals')) }
          ForEach(this.authorities, (value: ServiceAuthority) => { this.authorityRow(value) },
            (value: ServiceAuthority): string => value.reference + ':' + value.revision)
        }
        Button(this.t('刷新服务记录', 'Refresh service records'), { type: ButtonType.Normal }).id('service-refresh')
          .serviceButton(this.palette).enabled(this.active && !this.busy).onClick((): void => { this.notice = ''; this.refresh(); })
        if (this.notice) { Text(this.notice).id('service-notice').fontSize(11).fontColor(this.palette.muted).width('100%') }
      }
    }.id('plugin-service-manager').width('100%').alignItems(HorizontalAlign.Start)
  }
}
