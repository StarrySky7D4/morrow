import { common } from '@kit.AbilityKit';
import { choosePluginFileHandle } from '../model/PluginFiles';
import { EndpointRecord, readEndpointApprovals } from '../model/PluginEndpoints';
import { PluginEntry } from '../model/PluginWorkbench';
import { activeServiceAuthority, readServiceDirectory, ServiceAuthority, ServiceConfiguration, ServicePrincipal } from '../model/PluginService';
import { serviceEndpointLimit, serviceRunDefaults, serviceRunOptions, serviceRunRequest, serviceSubmission,
  ServiceEndpointSelection, ServiceEndpointView, ServiceRunArgs, ServiceRunState } from '../model/PluginServiceRun';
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
  @Prop @Watch('catalogChanged') endpointChanges: number = 0;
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
    if (!this.active) { this.stopPolling(); this.trusted = false; this.endpointsTrusted = false; this.epoch++; }
    else if (this.open) { this.refresh(); }
  }

  private catalogChanged(): void {
    this.trusted = false;
    this.endpointsTrusted = false;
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
    const epoch = this.epoch;
    try {
      const state = await serviceRunRequest('status');
      const directory = await readServiceDirectory();
      if (!this.alive || !this.open || !this.active || epoch !== this.epoch) { return; }
      this.state = state;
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
      if (!this.alive || !this.open || !this.active || epoch !== this.epoch) { return; }
      this.choices = choices;
      if (!this.choice()) {
        this.selected = choices[0]?.key ?? '';
        this.outbound = [];
      }
      this.endpoints = endpoints;
      this.endpointsTrusted = endpointsTrusted;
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
        (entry.declaredIo?.includes('credential-use') === true && entry.approvedIo?.includes('credential-use') === true)));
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
      (this.choice()?.authority.publication?.tlsRequired !== true || !!this.state.tlsIdentity);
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

  private confirm(summary: string): Promise<boolean> {
    return new Promise<boolean>((resolve) => {
      this.getUIContext().showAlertDialog({
        title: this.t('核对服务运行', 'Review service run'), message: summary, autoCancel: false,
        primaryButton: { value: this.t('取消', 'Cancel'), action: (): void => { resolve(false); } },
        secondaryButton: { value: this.t('启动', 'Start'), action: (): void => { resolve(true); } }
      });
    });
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
      tlsIdentity: p.tlsRequired ? this.state.tlsIdentity ?? '' : '',
      outbound: endpoints.map((endpoint: EndpointRecord): ServiceEndpointSelection =>
        ({ reference: endpoint.reference, revision: endpoint.revision }))
    };
    this.busy = true;
    this.notice = '';
    try {
      const fields = this.fieldLabels();
      const presented = this.fields.map((value: string, index: number): string => fields[index] + ' · ' + value).join('\n');
      const destinations = endpoints.length ? '\n' + this.t('出站 HTTP 端点', 'Outbound HTTP endpoints') + '\n' +
        endpoints.map((endpoint: EndpointRecord): string => this.endpointLabel(endpoint.policy.origin, endpoint.policy.methods,
          endpoint.usesCredential)).join('\n') : '';
      const target = [choice.config.service, choice.package.digest, p.listenAddress, p.method + ' ' + p.path, p.queryPath,
        p.tlsRequired ? args.tlsIdentity ?? '' : 'HTTP', presented].join('\n') + destinations;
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
    if (!this.outboundCurrent()) {
      Text(this.t('已选端点审批已变更，请清除后重新选择。', 'An endpoint approval changed. Clear the selection and choose again.'))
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
  editor() {
    Select(this.choices.map((choice: RunChoice): SelectOption =>
      ({ value: choice.config.service + ' · ' + (choice.authority.publication?.listenAddress ?? '') })))
      .id('service-run-choice').value((this.choice()?.config.service ?? '') + ' · ' + (this.choice()?.authority.publication?.listenAddress ?? ''))
      .enabled(!this.busy).width('100%').onSelect((index: number): void => {
        const key = this.choices[index].key;
        if (this.selected !== key) { this.selected = key; this.outbound = []; }
      })
    if (this.choice()?.authority.publication?.tlsRequired) {
      Text(this.tlsStatus()).id('service-run-tls-status').runNote(this.palette)
      Flex({ wrap: FlexWrap.Wrap }) {
        Button(this.t('选择证书', 'Select certificate'), { type: ButtonType.Normal }).id('service-run-tls-cert')
          .runButton(this.palette).enabled(!this.busy).onClick((): void => { this.chooseTls(true); })
        Button(this.t('选择私钥', 'Select private key'), { type: ButtonType.Normal }).id('service-run-tls-key')
          .runButton(this.palette).enabled(!this.busy && !!this.state.certificate).onClick((): void => { this.chooseTls(false); })
      }.width('100%')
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
