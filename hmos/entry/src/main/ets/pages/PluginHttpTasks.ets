import { pasteboard } from '@kit.BasicServicesKit';
import { EndpointRecord } from '../model/PluginEndpoints';
import { activeCredential, CredentialRecord } from '../model/PluginCredentials';
import { activeOAuthCredential, OAuthEndpointCredential } from '../model/PluginOAuth';
import { HttpStreamPreview, HttpTaskCommand, HttpTaskError, HttpTaskHeader, HttpTaskReceipt, HttpTaskResult, HttpTaskView,
  clearHttpPendingSubmission, controlHttpTask, httpPendingSubmission, httpTaskPlugin, prepareHttpTask,
  submitHttpTask } from '../model/PluginHttpTasks';
import { PluginEntry } from '../model/PluginWorkbench';
import { uiText } from '../model/UiStrings';
import { PluginFormPalette } from './PluginForm';

@Extend(Button)
function httpAction(palette: PluginFormPalette) {
  .height(38).fontSize(12).fontColor(palette.accent).backgroundColor(Color.Transparent)
}

@Component
export struct PluginHttpTasks {
  @Prop @Watch('visibilityChanged') active: boolean = true;
  @Prop endpointsReady: boolean = false;
  @Prop endpoints: EndpointRecord[] = [];
  @Prop credentials: CredentialRecord[] = [];
  @Prop credentialsTrusted: boolean = false;
  @Prop oauthCredentials: OAuthEndpointCredential[] = [];
  @Prop plugins: PluginEntry[] = [];
  @Prop catalogRevision: string = '';
  @Prop locale: string = 'zh';
  @Prop palette: PluginFormPalette = new PluginFormPalette();
  @State private open: boolean = false;
  @State private ready: boolean = false;
  @State private busy: boolean = false;
  @State private endpointKey: string = '';
  @State private method: string = '';
  @State private target: string = '/';
  @State private requestHeaders: string = '';
  @State private body: string = '';
  @State private encoded: boolean = false;
  @State private timeout: string = '';
  @State private pending: string = '';
  @State private notice: string = '';
  @State private view: HttpTaskView = new HttpTaskView();
  @State private result: HttpTaskResult | undefined = undefined;
  @State private previewText: string = '';
  private readonly streamPreview: HttpStreamPreview = new HttpStreamPreview();
  private alive: boolean = false;
  private timer: number = -1;

  aboutToAppear(): void { this.alive = true; }
  aboutToDisappear(): void { this.alive = false; this.stopTimer(); }

  private t(text: string): string { return uiText(text, this.locale); }

  private stopTimer(): void {
    if (this.timer >= 0) { clearTimeout(this.timer); this.timer = -1; }
  }

  private visibilityChanged(): void {
    this.stopTimer();
    if (!this.active || !this.open) { this.clearPreview(); }
    if (this.alive && this.active && this.open) { this.control('plugin_http_status'); }
  }

  private toggle(): void {
    this.open = !this.open;
    this.visibilityChanged();
  }

  private schedule(): void {
    this.stopTimer();
    if (this.alive && this.active && this.open && this.ready &&
      (this.view.job?.state === 'running' || this.view.job?.state === 'stopping' || this.view.otherSession)) {
      this.timer = setTimeout((): void => { this.control('plugin_http_status'); }, 750);
    }
  }

  private apply(view: HttpTaskView): void {
    if (!this.open || !this.active || !view.previewOpen || view.job?.submission !== this.view.job?.submission) {
      this.clearPreview();
    } else {
      this.previewText = this.streamPreview.append(view.preview);
    }
    view.preview = undefined;
    if (view.job?.submission !== this.view.job?.submission || view.job?.status !== 'completed') {
      this.result = undefined;
    }
    if (view.result) { this.result = view.result; view.result = undefined; }
    this.view = view;
    this.pending = httpPendingSubmission();
    this.ready = true;
  }

  private canControl(): boolean { return this.active && this.open && !this.busy; }

  private clearPreview(): void {
    if (this.streamPreview.offset() !== 0) { this.streamPreview.reset(); }
    this.previewText = '';
  }

  private async control(action: string): Promise<void> {
    if (!this.canControl()) { return; }
    this.stopTimer();
    this.busy = true;
    const submission = this.view.job?.submission ?? '';
    try {
      const offset = action === 'plugin_http_status' && submission ? this.streamPreview.offset() : undefined;
      const next = await controlHttpTask(action, submission, offset);
      if (this.alive) {
        const recovering = !this.ready;
        this.apply(next);
        if (recovering || action !== 'plugin_http_status') { this.notice = ''; }
      }
    } catch (_) {
      if (this.alive) {
        this.clearPreview();
        this.ready = false;
        this.notice = action === 'plugin_http_read'
          ? '无法确认读取结果，结果可能已被消费。不会再次读取，仍可核对状态及退出情况。'
          : '无法确认任务状态。请刷新状态，请求未被重发。';
      }
    } finally {
      if (this.alive) { this.busy = false; this.schedule(); }
    }
  }

  private choices(): EndpointRecord[] {
    return this.endpoints.filter((record: EndpointRecord): boolean => !!httpTaskPlugin(record, this.plugins) &&
      (!record.usesCredential || this.credentialAvailable(record)));
  }

  private credentialAvailable(record: EndpointRecord): boolean {
    const policy = record.policy;
    return (this.credentialsTrusted && this.credentials.some((credential: CredentialRecord): boolean =>
      credential.reference === policy.credentialReference && activeCredential(credential))) ||
      this.oauthCredentials.some((credential: OAuthEndpointCredential): boolean =>
        credential.reference === policy.credentialReference && activeOAuthCredential(credential, policy.packageDigest, policy.origin));
  }

  private endpointIdentity(record: EndpointRecord): string { return record.reference + ':' + record.revision; }

  private selected(): EndpointRecord | undefined {
    return this.choices().find((record: EndpointRecord): boolean => this.endpointIdentity(record) === this.endpointKey);
  }

  private endpointLabel(record: EndpointRecord): string {
    const plugin = httpTaskPlugin(record, this.plugins);
    return record.policy.origin + ' · ' + (plugin?.name ?? record.policy.packageId);
  }

  private pick(record: EndpointRecord): void {
    this.endpointKey = this.endpointIdentity(record);
    this.method = record.policy.methods[0];
    this.timeout = record.policy.timeoutMs.toString();
    this.notice = '';
  }

  private ask(): void {
    const endpoint = this.selected();
    const plugin = endpoint ? httpTaskPlugin(endpoint, this.plugins) : undefined;
    if (!endpoint || !plugin || !this.canControl() || !this.ready || this.pending || this.view.job || this.view.otherSession ||
      !this.endpointsReady) { return; }
    try {
      const revision = this.catalogRevision;
      const command = prepareHttpTask(revision, plugin, endpoint, this.method, this.target,
        this.requestHeaders, this.body, this.encoded, this.timeout);
      this.getUIContext().showAlertDialog({
        title: this.t('提交新请求'),
        message: this.method + ' ' + endpoint.policy.origin + this.target,
        primaryButton: { value: this.t('取消'), action: (): void => {} },
        secondaryButton: { value: this.t('确认执行'), action: (): void => {
          if (this.alive && this.canControl() && this.ready && this.endpointsReady && !this.view.job && !this.view.otherSession &&
            revision === this.catalogRevision && this.selected()?.revision === endpoint.revision &&
            this.selected()?.reference === endpoint.reference) {
            this.submit(command);
          }
        } }
      });
    } catch (_) { this.notice = '请根据批准额度检查所选端点、方法、相对目标、普通请求头、正文编码与超时。'; }
  }

  private async submit(command: HttpTaskCommand): Promise<void> {
    this.busy = true;
    this.notice = '';
    this.result = undefined;
    try {
      const next = await submitHttpTask(command);
      if (this.alive) { this.apply(next); this.requestHeaders = ''; this.body = ''; }
    } catch (error) {
      if (this.alive) {
        this.pending = httpPendingSubmission();
        if ((error as HttpTaskError).uncertain) {
          this.ready = false;
          this.notice = '提交结果未知，已保留本次身份。请查询状态核对同一任务，请求不会再次发送。';
        } else if ((error as HttpTaskError).message === 'PluginIoOtherSession') {
          this.view.otherSession = true;
          this.notice = '';
        } else {
          this.notice = '请根据批准额度检查所选端点、方法、相对目标、普通请求头、正文编码与超时。';
        }
      }
    } finally {
      if (this.alive) { this.busy = false; this.schedule(); }
    }
  }

  private statusText(job: HttpTaskReceipt): string {
    if (job.state === 'running') { return this.t('结果待定'); }
    if (job.state === 'stopping') { return this.t('正在停止，等待后台线程实际退出'); }
    switch (job.status) {
      case 'completed': return 'HTTP ' + job.httpStatus.toString();
      case 'outcome-unknown': return this.t('远端结果未知，不应假定已回滚或再次发送');
      case 'revoked': return this.t('批准已撤销');
      case 'expired': return this.t('超过期限');
      case 'quota': return this.t('达到额度或限制');
      case 'denied': return this.t('已拒绝');
      case 'cancelled': return this.t('已取消');
      default: return this.t('失败');
    }
  }

  private async copyBody(): Promise<void> {
    if (!this.result || !this.canControl()) { return; }
    try {
      await pasteboard.getSystemPasteboard().setData(
        pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.result.body));
    } catch (_) {
      if (this.alive) { this.notice = '复制失败'; }
    }
  }

  @Builder
  label(text: string) {
    Text(this.t(text)).fontSize(12).fontColor(this.palette.muted).fontFamily(this.palette.fontFamily)
      .wordBreak(WordBreak.BREAK_ALL).width('100%')
  }

  @Builder
  requestForm() {
    this.label('已批准端点')
    Select(this.choices().map((record: EndpointRecord): SelectOption => { return { value: this.endpointLabel(record) }; }))
      .id('http-task-endpoint').value(this.selected() ? this.endpointLabel(this.selected()!) : this.t('已批准端点'))
      .backgroundColor(Color.Transparent).width('100%').enabled(this.canControl())
      .onSelect((index: number): void => {
        const record = this.choices()[index];
        if (record) { this.pick(record); }
      })
    if (this.selected()) {
      this.label('HTTP 方法')
      Select(this.selected()!.policy.methods.map((method: string): SelectOption => { return { value: method }; }))
        .id('http-task-method').value(this.method).backgroundColor(Color.Transparent).width('100%')
        .enabled(this.canControl()).onSelect((index: number): void => { this.method = this.selected()!.policy.methods[index]; })
      this.label('相对目标，例如 /v1/items?limit=10')
      TextInput({ text: this.target }).id('http-task-target').maxLength(2048).fontSize(13)
        .fontColor(this.palette.ink).backgroundColor(Color.Transparent).height(40).width('100%')
        .enabled(this.canControl()).onChange((value: string): void => { this.target = value; })
      this.label('普通请求头，每行 Name: value')
      TextArea({ text: this.requestHeaders }).id('http-task-headers').maxLength(16384)
        .backgroundColor(Color.Transparent).fontColor(this.palette.ink).fontSize(13).height(72).width('100%')
        .enabled(this.canControl()).onChange((value: string): void => { this.requestHeaders = value; })
      this.label('请求正文编码')
      Select([{ value: this.t('UTF-8 文本') }, { value: this.t('Base64') }]).id('http-task-encoding')
        .value(this.t(this.encoded ? 'Base64' : 'UTF-8 文本')).backgroundColor(Color.Transparent).width('100%')
        .enabled(this.canControl()).onSelect((index: number): void => { this.encoded = index === 1; })
      this.label('请求正文')
      TextArea({ text: this.body }).id('http-task-body').maxLength(87384)
        .backgroundColor(Color.Transparent).fontColor(this.palette.ink).fontSize(13).height(72).width('100%')
        .enabled(this.canControl()).onChange((value: string): void => { this.body = value; })
      this.label('超时毫秒数（1–30000，且不超过端点批准）')
      TextInput({ text: this.timeout }).id('http-task-timeout').type(InputType.Number).maxLength(5)
        .fontSize(13).fontColor(this.palette.ink).backgroundColor(Color.Transparent).height(40).width('100%')
        .enabled(this.canControl()).onChange((value: string): void => { this.timeout = value; })
      Button(this.t('提交新请求'), { type: ButtonType.Normal }).id('http-task-submit').httpAction(this.palette)
        .enabled(this.canControl() && this.endpointsReady && !!this.target && !!this.timeout)
        .onClick((): void => { this.ask(); })
    }
  }

  @Builder
  receipt() {
    this.label(this.view.job!.method + ' ' + this.view.job!.origin)
    Text(this.statusText(this.view.job!)).id('http-task-state').fontSize(13).fontColor(this.palette.ink).width('100%')
    Flex({ wrap: FlexWrap.Wrap }) {
      if (this.view.job!.state === 'running') {
        Button(this.t('请求取消'), { type: ButtonType.Normal }).id('http-task-cancel').httpAction(this.palette)
          .enabled(this.canControl() && this.ready).onClick((): void => { this.control('plugin_http_cancel'); })
      }
      if (this.view.job!.state === 'ready') {
        if (this.view.job!.status === 'completed' && !this.view.job!.delivered) {
          Button(this.t('读取一次结果'), { type: ButtonType.Normal }).id('http-task-read').httpAction(this.palette)
            .enabled(this.canControl() && this.ready).onClick((): void => { this.control('plugin_http_read'); })
        }
        Button(this.t('确认任务结束'), { type: ButtonType.Normal }).id('http-task-acknowledge').httpAction(this.palette)
          .enabled(this.canControl() && this.ready).onClick((): void => { this.control('plugin_http_acknowledge'); })
      }
    }.width('100%')
  }

  @Builder
  output() {
    this.label('响应头（保留重复项，二进制值使用 Base64）')
    ForEach(this.result!.headers, (header: HttpTaskHeader) => {
      this.label(header.name + ' · ' + (header.encoding === 'base64' ? 'Base64 ' : '') + header.value.slice(0, 512))
    })
    this.label(this.t(this.result!.encoding === 'base64' ? 'Base64' : '响应正文：纯文本预览') + ' · ' + this.result!.bodyBytes + ' B')
    Text(this.result!.body.slice(0, 2048) + (this.result!.body.length > 2048 ? '…' : '')).id('http-task-result')
      .fontSize(12).fontColor(this.palette.ink).wordBreak(WordBreak.BREAK_ALL).width('100%')
    Button(this.t('复制'), { type: ButtonType.Normal }).id('http-task-copy').httpAction(this.palette)
      .enabled(this.canControl()).onClick((): void => { this.copyBody(); })
  }

  build() {
    Column({ space: 8 }) {
      Divider().color(this.palette.line)
      Button(this.t('HTTP 任务') + (this.open ? ' ▾' : ' ›'), { type: ButtonType.Normal }).id('plugin-http-tasks')
        .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.ink).height(40)
        .padding({ left: 0, right: 12 }).backgroundColor(Color.Transparent).alignSelf(ItemAlign.Start)
        .onClick((): void => { this.toggle(); })
      if (this.open) {
        if (this.notice) {
          Text(this.t(this.notice)).id('http-task-notice').fontSize(12).fontColor(this.palette.muted).width('100%')
        }
        Button(this.t('刷新任务状态'), { type: ButtonType.Normal }).id('http-task-refresh').httpAction(this.palette)
          .enabled(this.canControl()).onClick((): void => { this.control('plugin_http_status'); })
        if (this.busy) { LoadingProgress().height(18).width(18).color(this.palette.accent) }
        if (this.view.job) {
          this.receipt()
          if (this.previewText) {
            this.label(this.t('响应正文：纯文本预览') + ' · SSE')
            Text(this.previewText).id('http-task-stream-preview').fontSize(12).fontColor(this.palette.ink)
              .wordBreak(WordBreak.BREAK_ALL).maxLines(24).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          }
          if (this.result) { this.output() }
        } else if (this.pending) {
          this.label('提交结果未知，已保留本次身份。请查询状态核对同一任务，请求不会再次发送。')
          Button(this.t('确认任务结束'), { type: ButtonType.Normal }).id('http-task-clear-unknown').httpAction(this.palette)
            .enabled(this.canControl() && this.ready).onClick((): void => {
              clearHttpPendingSubmission(this.pending);
              this.pending = '';
              this.notice = '用户已结束观察。此前远端效果仍未确认，本次尝试未被重发。';
            })
        } else if (this.view.otherSession) {
          this.label(this.t('忙碌') + ' · ' + this.t('确认任务结束'))
        } else if (this.ready && this.endpointsReady) {
          if (this.choices().length) { this.requestForm() }
          else { this.label('没有端点匹配当前已启用、已批准的 HTTP 转发插件。') }
        }
        if (this.view.history.length) {
          this.label('此前任务记录（最多 5 项）')
          ForEach(this.view.history, (receipt: HttpTaskReceipt) => {
            this.label(receipt.method + ' ' + receipt.origin + ' · ' + this.statusText(receipt))
          }, (receipt: HttpTaskReceipt): string => receipt.submission)
        }
      }
    }.id('http-task-panel').width('100%').alignItems(HorizontalAlign.Start)
  }
}
