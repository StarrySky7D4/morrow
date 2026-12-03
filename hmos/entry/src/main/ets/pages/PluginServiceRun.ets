import { common } from '@kit.AbilityKit';
import { choosePluginFileHandle } from '../model/PluginFiles';
import { EndpointRecord, readEndpointApprovals } from '../model/PluginEndpoints';
import { PluginEntry } from '../model/PluginWorkbench';
import { activeServiceAuthority, readServiceDirectory, ServiceAuthority, ServiceConfiguration, ServicePrincipal } from '../model/PluginService';
import { serviceEndpointLimit, serviceRunDefaults, serviceRunOptions, serviceRunRequest, serviceSubmission,
  ServiceEndpointSelection, ServiceEndpointView, ServiceRunArgs, ServiceRunState } from '../model/PluginServiceRun';
import { acknowledgeSavedTlsWrite, currentSavedTls, readSavedTls, sameTlsChoice, SavedServiceTlsIdentity,
  savedTlsWritePending, ServiceTlsChoice, writeSavedTls } from '../model/PluginServiceTls';
import { shortCredential } from '../model/PluginCredentials';
import { PluginFormPalette } from './PluginForm';

interface RunChoice {
  key: string;
  config: ServiceConfiguration;
  authority: ServiceAuthority;
  package: PluginEntry;
}

@Extend(Button)
function runButton(palette: PluginFormPalette) {
  .height(38).fontSize(12).fontColor(palette.accent).fontFamily(palette.fontFamily).backgroundColor(Color.Transparent)
}

@Extend(Text)
function runNote(palette: PluginFormPalette) {
  .fontSize(11).fontColor(palette.muted).fontFamily(palette.fontFamily).wordBreak(WordBreak.BREAK_ALL).width('100%')
}

@Component
export struct PluginServiceRun {
  @Prop @Watch('visibilityChanged') active: boolean = true;
  @Prop @Watch('catalogChanged') catalogRevision: string = '';
  @Prop @Watch('catalogChanged') approvalChanges: number = 0;
  @Prop locale: string = 'zh';
  @Prop palette: PluginFormPalette = new PluginFormPalette();
  @Prop plugins: PluginEntry[] = [];
  @State private open: boolean = false;
  @State private busy: boolean = false;
  @State private trusted: boolean = false;
  @State private choices: RunChoice[] = [];
  @State private selected: string = '';
  @State private endpoints: EndpointRecord[] = [];
  @State private endpointsTrusted: boolean = false;
  @State private outbound: ServiceEndpointSelection[] = [];
  @State private vaultOpen: boolean = false;
  @State private vaultTrusted: boolean = false;
  @State private vaultUncertain: boolean = savedTlsWritePending();
  @State private vaultRows: SavedServiceTlsIdentity[] = [];
  @State private savedTls: ServiceTlsChoice | null = null;
  @State private fields: string[] = serviceRunDefaults();
  @State private state: ServiceRunState = { run: null, otherSession: false, certificate: null, tlsIdentity: null };
  @State private notice: string = '';
  private alive: boolean = false;
  private timer: number = -1;
  private epoch: number = 0;

  aboutToAppear(): void { this.alive = true; }
  aboutToDisappear(): void { this.alive = false; this.stopPolling(); }
  private t(zh: string, en: string): string { return this.locale === 'zh' ? zh : en; }

  private visibilityChanged(): void {
    if (!this.active) { this.stopPolling(); this.trusted = false; this.endpointsTrusted = false; this.vaultTrusted = false; this.epoch++; }
    else if (this.open) { this.refresh(); }
  }

  private catalogChanged(): void {
    this.trusted = false;
    this.endpointsTrusted = false;
    this.vaultTrusted = false;
    this.epoch++;
    if (this.open && this.active) { this.refresh(); }
  }

  private stopPolling(): void {
    if (this.timer >= 0) { clearTimeout(this.timer); this.timer = -1; }
  }

  private schedule(): void {
    this.stopPolling();
    if (this.alive && this.open && this.active && this.state.run && this.state.run.phase !== 'exited') {
      this.timer = setTimeout((): void => { this.timer = -1; this.poll(); }, 500);
    }
  }

  private async poll(): Promise<void> {
    if (!this.alive || !this.open || !this.active || this.busy) { return; }
    this.busy = true;
    try {
      const state = await serviceRunRequest('status');
      if (this.alive) { this.state = state; }
    } catch (_) {
      if (this.alive) { this.notice = this.t('无法读取原服务状态，请刷新。', 'Could not read the service state. Refresh to try again.'); }
    } finally {
      if (this.alive) { this.busy = false; this.schedule(); }
    }
  }

  private async refresh(): Promise<void> {
    if (!this.alive || !this.open || !this.active || this.busy) { return; }
    this.stopPolling();
    this.busy = true;
    this.trusted = false;
    this.endpointsTrusted = false;
    this.vaultTrusted = false;
    const epoch = this.epoch;
    try {
      const state = await serviceRunRequest('status');
      if (!this.alive || !this.open || !this.active || epoch !== this.epoch) { return; }
      this.state = state;
      const directory = await readServiceDirectory();
      if (!this.alive || !this.open || !this.active || epoch !== this.epoch) { return; }
      const choices: RunChoice[] = [];
      for (const config of directory.configurations) {
        if (config.disabled || !config.principals.length || config.principals.some((principal: ServicePrincipal): boolean =>
          !directory.authorities.some((authority: ServiceAuthority): boolean =>
            authority.reference === principal.authenticationReference && authority.principalId === principal.id &&
            authority.kind === 'authentication' && activeServiceAuthority(authority)))) { continue; }
        const pkg = this.plugins.find((entry: PluginEntry): boolean => entry.enabled && entry.supportsServiceRun === true &&
          entry.digest === config.packageDigest && entry.serviceHandlers?.includes(config.handler) === true &&
          entry.approvedIo?.includes('http-listen') === true && entry.approvedIo?.includes('http-publish') === true);
        if (!pkg) { continue; }
        for (const authority of directory.authorities) {
          if (authority.kind !== 'publication' || authority.publication?.configId !== config.id ||
            authority.publication?.configDigest !== config.digest || !config.approvalReferences.includes(authority.reference) ||
            !activeServiceAuthority(authority)) { continue; }
          choices.push({ key: config.digest + ':' + authority.reference + ':' + authority.revision,
            config: config, authority: authority, package: pkg });
        }
      }
      let endpoints: EndpointRecord[] = [];
      let endpointsTrusted = true;
      if (!state.run && choices.some((item: RunChoice): boolean => this.canUseEndpoints(item.package))) {
        try { endpoints = await readEndpointApprovals(this.catalogRevision); }
        catch (_) { endpointsTrusted = false; }
      }
      let vaultRows: SavedServiceTlsIdentity[] = [];
      let vaultTrusted = false;
      if (this.vaultOpen || this.savedTls) {
        try { vaultRows = await readSavedTls(); vaultTrusted = true; }
        catch (_) {}
      }
      if (!this.alive || !this.open || !this.active || epoch !== this.epoch) { return; }
      this.choices = choices;
      if (!this.choice()) {
        this.selected = choices[0]?.key ?? '';
        this.outbound = [];
        this.savedTls = null;
      }
      this.endpoints = endpoints;
      this.endpointsTrusted = endpointsTrusted;
      this.vaultRows = vaultRows;
      this.vaultTrusted = vaultTrusted;
      this.vaultUncertain = savedTlsWritePending();
      this.trusted = true;
    } catch (_) {
      if (this.alive) { this.notice = this.t('无法读取服务审批，请刷新。', 'Could not load service approvals. Refresh to try again.'); }
    } finally {
      if (this.alive) {
        this.busy = false;
        if (this.open && this.active && epoch !== this.epoch) { this.refresh(); }
        else { this.schedule(); }
      }
    }
  }

  private choice(): RunChoice | undefined {
    return this.choices.find((value: RunChoice): boolean => value.key === this.selected);
  }

  private canUseEndpoints(entry: PluginEntry): boolean {
    return entry.declaredIo?.includes('http-request') === true && entry.approvedIo?.includes('http-request') === true;
  }

  private endpointLimit(): number {
    return Math.min(serviceEndpointLimit, this.choice()?.package.serviceEndpointLimit ?? 0);
  }

  private availableEndpoints(): EndpointRecord[] {
    const entry = this.choice()?.package;
    if (!entry || !this.endpointsTrusted || !this.canUseEndpoints(entry)) { return []; }
    const now = Date.now();
    return this.endpoints.filter((endpoint: EndpointRecord): boolean => !endpoint.disabled && !endpoint.expired &&
      Number(endpoint.expiresMs) > now && Number(endpoint.createdMs) <= now && endpoint.policy.packageId === entry.id &&
      endpoint.policy.packageDigest === entry.digest && (!endpoint.usesCredential ||
        (entry.declaredIo?.includes('credential-use') === true && entry.approvedIo?.includes('credential-use') === true &&
          endpoint.credentialExpiresMs !== null && Number(endpoint.credentialExpiresMs) > now)));
  }

  private endpointSelected(endpoint: EndpointRecord): boolean {
    return this.outbound.some((item: ServiceEndpointSelection): boolean => item.reference === endpoint.reference &&
      item.revision === endpoint.revision);
  }

  private outboundCurrent(): boolean {
    return !this.outbound.length || this.availableEndpoints().filter((endpoint: EndpointRecord): boolean =>
      this.endpointSelected(endpoint)).length === this.outbound.length;
  }

  private toggleEndpoint(endpoint: EndpointRecord, selected: boolean): void {
    if (!this.active || !this.trusted || this.busy) { return; }
    const other = this.outbound.filter((item: ServiceEndpointSelection): boolean => item.reference !== endpoint.reference);
    if (selected) {
      if (other.length >= this.endpointLimit() || !this.availableEndpoints().some((item: EndpointRecord): boolean =>
        item.reference === endpoint.reference && item.revision === endpoint.revision)) { return; }
      other.push({ reference: endpoint.reference, revision: endpoint.revision });
    }
    this.outbound = other;
  }

  private canStart(): boolean {
    return this.active && this.trusted && !this.busy && !this.state.run && !this.state.otherSession && !!this.choice() &&
      this.outboundCurrent() && !!serviceRunOptions(this.fields) &&
      (this.choice()?.authority.publication?.tlsRequired !== true || this.readyTls());
  }

  private readyTls(): boolean {
    if (this.vaultUncertain || savedTlsWritePending()) { return false; }
    return this.savedTls ? this.vaultTrusted && currentSavedTls(this.vaultRows, this.savedTls) : !!this.state.tlsIdentity;
  }

  private clearFileTls(): void {
    if (!this.active || this.busy || this.state.run) { return; }
    this.busy = true;
    serviceRunRequest('clear_tls').then((state: ServiceRunState): void => {
      if (this.alive) { this.state = state; }
    }).catch((): void => {
      if (this.alive) { this.notice = this.t('无法清除当前文件，请刷新。', 'Could not clear the current files. Refresh to check.'); }
    }).finally((): void => {
      if (this.alive) { this.busy = false; this.refresh(); }
    });
  }

  private async chooseTls(certificate: boolean): Promise<void> {
    if (!this.active || this.busy || this.state.run || (!certificate && !this.state.certificate)) { return; }
    const fingerprint = this.state.certificate ?? '';
    this.busy = true;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const file = await choosePluginFileHandle(context);
      if (!file) { return; }
      try {
        const state = await serviceRunRequest(certificate ? 'certificate' : 'private_key', { tlsIdentity: fingerprint }, file.fd);
        if (this.alive) { this.state = state; this.notice = ''; }
      } finally { await file.close(); }
    } catch (_) {
      if (this.alive) { this.notice = this.t('无法读取或匹配所选 TLS 文件。', 'Could not read or match the selected TLS files.'); }
    } finally {
      if (this.alive) { this.busy = false; this.refresh(); }
    }
  }

  private confirm(summary: string, title?: string, action?: string): Promise<boolean> {
    return new Promise<boolean>((resolve) => {
      this.getUIContext().showAlertDialog({
        title: title ?? this.t('核对服务运行', 'Review service run'), message: summary, autoCancel: false,
        primaryButton: { value: this.t('取消', 'Cancel'), action: (): void => { resolve(false); } },
        secondaryButton: { value: action ?? this.t('启动', 'Start'), action: (): void => { resolve(true); } }
      });
    });
  }

  private vaultWritable(): boolean {
    return this.active && this.vaultTrusted && !this.busy && !this.vaultUncertain;
  }

  private pickSavedTls(entry: SavedServiceTlsIdentity): void {
    if (!this.vaultWritable() || this.state.run || !currentSavedTls(this.vaultRows, entry)) { return; }
    this.savedTls = { reference: entry.reference, revision: entry.revision, certificateSha256: entry.certificateSha256 };
  }

  private async updateSavedTls(previous: SavedServiceTlsIdentity | null, disabled: boolean): Promise<void> {
    const fingerprint = disabled ? previous?.certificateSha256 : this.state.tlsIdentity;
    if (!fingerprint || !this.vaultWritable() || (!disabled && !!this.state.run) ||
      (previous && (!previous.available || (disabled && previous.disabled)))) { return; }
    const reference = previous?.reference ?? serviceSubmission();
    const label = disabled ? this.t('停用身份', 'Disable identity') : this.t('保存身份', 'Save identity');
    const summary = [reference, fingerprint];
    if (disabled) { summary.push(this.t('若正在使用此身份，服务将停止。', 'A service using this identity will stop.')); }
    if (previous) { summary.push(this.t('当前修订', 'Current revision') + ' ' + previous.revision); }
    const epoch = this.epoch;
    this.stopPolling();
    this.busy = true;
    this.notice = '';
    try {
      if (!await this.confirm(summary.join('\n'), label, disabled ? this.t('停用', 'Disable') : this.t('保存', 'Save')) ||
        !this.alive || !this.active || !this.vaultTrusted || this.epoch !== epoch) { return; }
      await writeSavedTls(reference, fingerprint, previous, disabled);
      if (this.alive) {
        this.notice = disabled ? this.t('TLS 身份已停用。', 'TLS identity disabled.') :
          this.t('TLS 身份已保存，可在列表中选择。', 'TLS identity saved. Select it from the list.');
      }
    } catch (_) {
      if (this.alive) {
        this.notice = savedTlsWritePending() ? this.t('未确认身份写入结果，请重读列表。', 'Identity write unconfirmed. Refresh the list.') :
          this.t('无法修改 TLS 身份。请核对文件、修订和设备密钥。', 'Could not update the TLS identity. Check the files, revision, and device key.');
      }
    } finally {
      if (this.alive) { this.busy = false; this.refresh(); }
    }
  }

  private async start(): Promise<void> {
    const choice = this.choice();
    const p = choice?.authority.publication;
    const options = serviceRunOptions(this.fields);
    if (!choice || !p || !options || !this.canStart()) { return; }
    const endpoints = this.availableEndpoints().filter((endpoint: EndpointRecord): boolean => this.endpointSelected(endpoint));
    const epoch = this.epoch;
    const args: ServiceRunArgs = {
      submission: serviceSubmission(), configId: choice.config.id, configDigest: choice.config.digest, configRevision: choice.config.revision,
      publication: choice.authority.reference, publicationRevision: choice.authority.revision, packageId: choice.package.id,
      packageDigest: choice.package.digest, registryRevision: this.catalogRevision, options: options,
      tlsIdentity: p.tlsRequired && !this.savedTls ? this.state.tlsIdentity ?? '' : '',
      outbound: endpoints.map((endpoint: EndpointRecord): ServiceEndpointSelection =>
        ({ reference: endpoint.reference, revision: endpoint.revision }))
    };
    if (p.tlsRequired && this.savedTls) { args.protectedTls = this.savedTls; }
    this.busy = true;
    this.notice = '';
    try {
      const fields = this.fieldLabels();
      const presented = this.fields.map((value: string, index: number): string => fields[index] + ' · ' + value).join('\n');
      const destinations = endpoints.length ? '\n' + this.t('出站 HTTP 端点', 'Outbound HTTP endpoints') + '\n' +
        endpoints.map((endpoint: EndpointRecord): string => this.endpointLabel(endpoint.policy.origin, endpoint.policy.methods,
          endpoint.usesCredential)).join('\n') : '';
      const tls = args.protectedTls ? this.t('受保护的 TLS 身份', 'Protected TLS identity') + '\n' +
        args.protectedTls.reference + ' · r' + args.protectedTls.revision + '\n' + args.protectedTls.certificateSha256 :
        (p.tlsRequired ? args.tlsIdentity ?? '' : 'HTTP');
      const target = [choice.config.service, choice.package.digest, p.listenAddress, p.method + ' ' + p.path, p.queryPath,
        tls, presented].join('\n') + destinations;
      if (!await this.confirm(target) || !this.alive || !this.open || !this.active || !this.trusted ||
        this.epoch !== epoch || this.catalogRevision !== args.registryRevision || !this.outboundCurrent()) { return; }
      const state = await serviceRunRequest('start', args);
      if (this.alive) { this.state = state; }
    } catch (_) {
      if (this.alive) { this.notice = this.t('启动未确认。请核对审批、配额及当前服务状态。', 'Start unconfirmed. Check approvals, limits, and the current run.'); }
    } finally {
      if (this.alive) { this.busy = false; this.refresh(); }
    }
  }

  private async control(action: string): Promise<void> {
    const submission = this.state.run?.submission;
    if (this.busy || !submission) { return; }
    this.stopPolling();
    this.busy = true;
    try {
      const state = await serviceRunRequest(action, { submission: submission });
      if (this.alive) { this.state = state; this.notice = ''; }
    } catch (_) {
      if (this.alive) { this.notice = this.t('服务状态待核对，请刷新。', 'Service state unconfirmed. Refresh to check.'); }
    } finally {
      if (this.alive) {
        this.busy = false;
        if (action === 'ack') { this.refresh(); } else { this.schedule(); }
      }
    }
  }

  private fieldLabels(): string[] {
    return [this.t('运行时长（毫秒）', 'Run duration (ms)'), this.t('总任务数', 'Run job limit'),
      this.t('总运行字节数', 'Run bytes'), this.t('单任务宿主调用数', 'Host calls per job'),
      this.t('单任务字节数', 'Bytes per job'), this.t('排队和运行字节数', 'Total queued and running bytes'),
      this.t('请求正文上限（字节）', 'Request body limit (bytes)'),
      this.t('响应正文上限（字节）', 'Response body limit (bytes)'), this.t('请求头上限（字节）', 'Header limit (bytes)'),
      this.t('并发连接配额', 'Concurrent request limit'), this.t('请求超时（毫秒）', 'Request timeout (ms)')];
  }

  private phase(): string {
    switch (this.state.run?.phase) {
      case 'starting': return this.t('正在绑定监听地址', 'Binding listener');
      case 'running': return this.t('正在监听', 'Listening');
      case 'stopping': return this.t('正在停止', 'Stopping');
      default: return this.t('已停止', 'Stopped');
    }
  }

  private tlsStatus(): string {
    if (this.state.tlsIdentity) {
      return this.t('TLS 证书与私钥已匹配', 'TLS certificate and key matched') + ' · ' + shortCredential(this.state.tlsIdentity);
    }
    if (this.state.certificate) {
      return this.t('已选择证书，请选择对应的私钥。', 'Certificate selected. Choose its private key.');
    }
    return this.t('请选择 TLS 证书。', 'Select a TLS certificate.');
  }

  private endpointLabel(origin: string, methods: string[], credential: boolean): string {
    return origin + ' · ' + methods.join(', ') + (credential ? this.t(' · 使用已批准凭据', ' · Uses approved credential') : '');
  }

  private isSelectedTls(entry: SavedServiceTlsIdentity): boolean {
    return this.savedTls !== null && sameTlsChoice(this.savedTls, entry);
  }

  @Builder
  note(value: string) {
    Text(value).runNote(this.palette)
  }

  @Builder
  outboundOptions() {
    Text(this.t('出站 HTTP 端点', 'Outbound HTTP endpoints')).fontSize(13).fontColor(this.palette.ink).width('100%')
    if (!this.endpointsTrusted) {
      this.note(this.t('无法读取端点审批，请刷新。', 'Could not read endpoint approvals. Refresh to try again.'))
    } else if (!this.availableEndpoints().length) {
      this.note(this.t('当前插件没有可用的已批准端点。', 'This plugin has no active endpoint approvals.'))
    }
    if (this.endpointsTrusted && !this.outboundCurrent()) {
      Text(this.t('已选端点或凭据已失效，请清除后重新选择。', 'An endpoint or its credential is no longer active. Clear the selection and choose again.'))
        .id('service-run-outbound-stale').runNote(this.palette)
    }
    ForEach(this.availableEndpoints(), (endpoint: EndpointRecord) => {
      Row({ space: 8 }) {
        Checkbox({ name: endpoint.reference, group: 'service-outbound' }).id('service-run-outbound:' + endpoint.reference)
          .select(this.endpointSelected(endpoint)).selectedColor(this.palette.accent)
          .enabled(this.active && this.trusted && !this.busy &&
            (this.outbound.length < this.endpointLimit() || this.endpointSelected(endpoint)))
          .onChange((selected: boolean): void => { if (selected !== this.endpointSelected(endpoint)) this.toggleEndpoint(endpoint, selected); })
        Text(this.endpointLabel(endpoint.policy.origin, endpoint.policy.methods, endpoint.usesCredential))
          .fontSize(12).fontColor(this.palette.ink).fontFamily(this.palette.fontFamily).layoutWeight(1)
      }.width('100%').constraintSize({ minHeight: 38 })
    }, (endpoint: EndpointRecord): string => endpoint.reference + ':' + endpoint.revision)
    if (this.outbound.length) {
      Button(this.t('清除端点选择', 'Clear endpoint selection'), { type: ButtonType.Normal }).id('service-run-outbound-clear')
        .runButton(this.palette).enabled(!this.busy && this.active).onClick((): void => { this.outbound = []; })
    }
  }

  @Builder
  tlsVault() {
    Button(this.vaultOpen ? this.t('受保护的 TLS 身份', 'Protected TLS identities') :
      this.t('受保护的 TLS 身份 ›', 'Protected TLS identities ›'), { type: ButtonType.Normal }).id('service-tls-vault-open')
      .runButton(this.palette).enabled(!this.busy && this.active).onClick((): void => {
        this.vaultOpen = !this.vaultOpen;
        if (this.vaultOpen) { this.refresh(); }
      })
    if (this.vaultOpen) {
      if (!this.vaultTrusted && !this.busy) {
        this.note(this.t('无法读取身份列表，请刷新。', 'Could not read identities. Refresh to try again.'))
      }
      if (this.vaultUncertain) {
        this.note(this.t('上一次身份写入需要核对。刷新列表后可确认处理。', 'Review the previous identity write after refreshing the list.'))
        Button(this.t('确认已核对列表', 'Acknowledge identity list'), { type: ButtonType.Normal }).id('service-tls-vault-ack')
          .runButton(this.palette).enabled(this.vaultTrusted && !this.busy && this.active).onClick((): void => {
            const observed = acknowledgeSavedTlsWrite(this.vaultRows);
            this.vaultUncertain = savedTlsWritePending();
            if (observed) { this.notice = this.t('身份记录已核对。', 'Identity record verified.'); }
          })
      }
      if (this.vaultTrusted && !this.vaultRows.length) { this.note(this.t('暂无保存的身份。', 'No saved TLS identities.')) }
      if (!this.state.run && this.state.tlsIdentity) {
        Button(this.t('保存为新身份', 'Save as new identity'), { type: ButtonType.Normal }).id('service-tls-vault-save')
          .runButton(this.palette).enabled(this.vaultWritable()).onClick((): void => { this.updateSavedTls(null, false); })
      }
      ForEach(this.vaultRows, (entry: SavedServiceTlsIdentity) => {
        Column({ space: 4 }) {
          Text(shortCredential(entry.reference) + ' · r' + entry.revision +
            (entry.disabled ? this.t(' · 已停用', ' · Disabled') : '') +
            (!entry.available ? this.t(' · 其他平台', ' · Other platform') : '') +
            (this.isSelectedTls(entry) ? this.t(' · 已选', ' · Selected') : ''))
            .id('service-tls-vault-record:' + entry.reference).fontSize(12).fontColor(this.palette.ink).width('100%')
          Text(entry.certificateSha256).runNote(this.palette)
          Row({ space: 4 }) {
            Button(this.t('使用', 'Use'), { type: ButtonType.Normal }).id('service-tls-vault-select:' + entry.reference)
              .runButton(this.palette).enabled(this.vaultWritable() && !this.state.run && !entry.disabled && entry.available)
              .onClick((): void => { this.pickSavedTls(entry); })
            Button(this.t('替换', 'Replace'), { type: ButtonType.Normal }).id('service-tls-vault-replace:' + entry.reference)
              .runButton(this.palette).enabled(this.vaultWritable() && !this.state.run && !!this.state.tlsIdentity && entry.available)
              .onClick((): void => { this.updateSavedTls(entry, false); })
            Button(this.t('停用', 'Disable'), { type: ButtonType.Normal }).id('service-tls-vault-disable:' + entry.reference)
              .runButton(this.palette).enabled(this.vaultWritable() && !entry.disabled && entry.available)
              .onClick((): void => { this.updateSavedTls(entry, true); })
          }.width('100%')
        }.width('100%').alignItems(HorizontalAlign.Start)
      }, (entry: SavedServiceTlsIdentity): string => entry.reference + ':' + entry.revision)
    }
  }

  @Builder
  editor() {
    Select(this.choices.map((choice: RunChoice): SelectOption =>
      ({ value: choice.config.service + ' · ' + (choice.authority.publication?.listenAddress ?? '') })))
      .id('service-run-choice').value((this.choice()?.config.service ?? '') + ' · ' + (this.choice()?.authority.publication?.listenAddress ?? ''))
      .enabled(!this.busy).width('100%').onSelect((index: number): void => {
        const key = this.choices[index].key;
        if (this.selected !== key) { this.selected = key; this.outbound = []; this.savedTls = null; }
      })
    if (this.choice()?.authority.publication?.tlsRequired) {
      if (this.savedTls) {
        Text(this.t('已保存身份', 'Saved identity') + ' · ' + shortCredential(this.savedTls.reference) + ' · r' + this.savedTls.revision)
          .id('service-tls-vault-selection').runNote(this.palette)
        if (this.vaultTrusted && !currentSavedTls(this.vaultRows, this.savedTls)) {
          this.note(this.t('已选身份发生变化，请重新选择。', 'The selected identity changed. Choose it again.'))
        }
        Button(this.t('使用本次文件', 'Use files for this run'), { type: ButtonType.Normal }).id('service-tls-vault-use-file')
          .runButton(this.palette).enabled(!this.busy && this.active).onClick((): void => { this.savedTls = null; })
      }
      Text(this.tlsStatus()).id('service-run-tls-status').runNote(this.palette)
      Flex({ wrap: FlexWrap.Wrap }) {
        Button(this.t('选择证书', 'Select certificate'), { type: ButtonType.Normal }).id('service-run-tls-cert')
          .runButton(this.palette).enabled(!this.busy).onClick((): void => { this.chooseTls(true); })
        Button(this.t('选择私钥', 'Select private key'), { type: ButtonType.Normal }).id('service-run-tls-key')
          .runButton(this.palette).enabled(!this.busy && !!this.state.certificate).onClick((): void => { this.chooseTls(false); })
        if (this.state.certificate) {
          Button(this.t('清除本次文件', 'Clear selected files'), { type: ButtonType.Normal }).id('service-run-tls-clear')
            .runButton(this.palette).enabled(!this.busy && this.active).onClick((): void => { this.clearFileTls(); })
        }
      }.width('100%')
      this.tlsVault()
    }
    if (this.choice()?.package.approvedIo?.includes('http-request') === true || this.outbound.length) { this.outboundOptions() }
    ForEach(this.fieldLabels(), (label: string, index: number) => {
      Column({ space: 4 }) {
        this.note(label)
        TextInput({ text: this.fields[index] }).id('service-run-limit:' + index.toString())
          .type(InputType.Number).maxLength(13).fontSize(12).width('100%').enabled(!this.busy)
          .onChange((value: string): void => {
            this.fields = this.fields.map((old: string, position: number): string => position === index ? value : old);
          })
      }.width('100%')
    }, (_label: string, index: number): string => index.toString())
    Button(this.t('核对并启动', 'Review and start'), { type: ButtonType.Normal }).id('service-run-start')
      .runButton(this.palette).enabled(this.canStart()).onClick((): void => { this.start(); })
  }

  @Builder
  running() {
    Text(this.phase()).id('service-run-phase').fontSize(13).fontColor(this.palette.ink).width('100%')
    if (this.state.run?.address) {
      Text(this.state.run?.address).id('service-run-address').fontSize(12).fontColor(this.palette.ink).width('100%')
    }
    Text(this.t('任务数', 'Jobs') + ' ' + (this.state.run?.jobs ?? 0) + ' · ' +
      this.t('字节数', 'Bytes') + ' ' + (this.state.run?.bytes ?? 0)).id('service-run-counts').runNote(this.palette)
    if (this.state.run?.protectedTls) {
      Text(this.t('受保护的 TLS 身份', 'Protected TLS identity') + ' · ' + shortCredential(this.state.run!.protectedTls!.reference) +
        ' · r' + this.state.run!.protectedTls!.revision).id('service-run-protected-tls').runNote(this.palette)
    }
    ForEach(this.state.run?.outbound ?? [], (endpoint: ServiceEndpointView) => {
      Text(this.endpointLabel(endpoint.origin, endpoint.methods, endpoint.usesCredential))
        .id('service-run-active-endpoint:' + endpoint.reference).runNote(this.palette)
    }, (endpoint: ServiceEndpointView): string => endpoint.reference + ':' + endpoint.revision)
    if (this.state.run?.fault) { this.note(this.t('监听地址绑定或关闭失败。', 'The listener could not bind or close cleanly.')) }
    if (this.state.run?.phase === 'exited') {
      Button(this.t('确认结束', 'Acknowledge'), { type: ButtonType.Normal }).id('service-run-ack')
        .runButton(this.palette).enabled(!this.busy).onClick((): void => { this.control('ack'); })
    } else {
      Button(this.t('停止服务', 'Stop service'), { type: ButtonType.Normal }).id('service-run-stop')
        .runButton(this.palette).enabled(!this.busy && this.state.run?.phase !== 'stopping').onClick((): void => { this.control('stop'); })
    }
    if (this.state.run?.protectedTls) { this.tlsVault() }
  }

  build() {
    Column({ space: 8 }) {
      Button(this.open ? this.t('服务运行', 'Service run') : this.t('服务运行 ›', 'Service run ›'),
        { type: ButtonType.Normal }).id('service-run-open').runButton(this.palette).enabled(!this.busy)
        .onClick((): void => {
          this.open = !this.open;
          if (this.open) { this.refresh(); } else { this.stopPolling(); }
        })
      if (this.open) {
        if (this.notice) {
          Text(this.notice).id('service-run-notice').runNote(this.palette)
        }
        if (this.state.run) { this.running() }
        else if (this.state.otherSession) { this.note(this.t('请先结束当前文件或 HTTP 任务。', 'Finish the current file or HTTP task first.')) }
        else if (this.choice()) { this.editor() }
        else if (this.trusted) { this.note(this.t('请选择已启用的服务插件并保存发布审批。', 'Enable a service plugin and save a publication approval.')) }
        Button(this.t('刷新服务状态', 'Refresh service state'), { type: ButtonType.Normal })
          .id('service-run-refresh').runButton(this.palette).enabled(!this.busy && this.active)
          .onClick((): void => { this.notice = ''; this.refresh(); })
      }
    }.id('service-run-manager').width('100%').alignItems(HorizontalAlign.Start)
  }
}
