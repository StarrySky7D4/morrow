import { CodexConnection } from '../model/CodexAssist';
import { CodexFormat } from '../model/CodexResponse';
import { CodexConnectionPlan, customCodexAddress, parseCodexAddress, planCodexConnection, switchCodexApi } from '../model/CodexSetup';
import { shortCredential } from '../model/PluginCredentials';
import { EndpointRecord } from '../model/PluginEndpoints';
import { InputAppearance, defaultInputAppearance } from '../model/Appearance';
import { StyledInputFrame } from './StyledInputFrame';
import { CodexHardwareKeyboard } from './CodexHardwareKeyboard';

@CustomDialog
export struct CodexConnectionDialog {
  controller?: CustomDialogController;
  endpoints: EndpointRecord[] = [];
  initial?: CodexConnection;
  initialAddress: string = '';
  openKeyboardOnFocus: boolean = true;
  locale: string = 'zh';
  family: string = 'HarmonyOS Sans';
  surface: string = '#F8F7FC';
  ink: string = '#302D43';
  muted: string = '#6C667A';
  accent: string = '#7662BA';
  inputTheme: InputAppearance = defaultInputAppearance;
  onApprove: (plan: CodexConnectionPlan, key: string) => Promise<CodexConnection> = (): Promise<CodexConnection> =>
    Promise.reject(new Error('CodexServiceChanged'));
  onSave: (connection: CodexConnection) => boolean = (): boolean => false;
  onManage: () => void = (): void => {};
  onClose: () => void = (): void => {};

  @State private index: number = 0;
  @State private address: string = '';
  @State private model: string = '';
  @State private api: CodexFormat = 'responses';
  @State private exactPath: boolean = false;
  @State private secret: string = '';
  @State private focusedInput: string = '';
  @State private error: string = '';
  @State private working: boolean = false;
  @State private unconfirmed: boolean = false;
  @State private review: CodexConnectionPlan | null = null;
  private approved?: CodexConnection;
  private live: boolean = false;

  aboutToAppear(): void {
    this.live = true;
    const initial = this.initial;
    if (initial) {
      this.index = this.endpoints.findIndex((item: EndpointRecord): boolean => item.reference === initial.reference &&
        item.revision === initial.revision) + 1;
      this.address = this.initialAddress;
      this.api = initial.format;
      this.model = initial.model;
      this.exactPath = customCodexAddress(this.address, this.api);
    }
  }

  aboutToDisappear(): void { this.live = false; this.secret = ''; }

  private t(zh: string, en: string): string { return this.locale.startsWith('zh') ? zh : en; }
  private apiLabel(api: CodexFormat): string { return api === 'responses' ? 'Responses' : 'Chat Completions'; }
  private canEdit(): boolean { return !this.working && !this.unconfirmed && !this.approved; }
  private endpointLabel(item: EndpointRecord): string {
    const origin = item.policy.origin;
    return this.endpoints.some((record: EndpointRecord): boolean => record.policy.origin === origin && record.reference !== item.reference)
      ? origin + ' · ' + shortCredential(item.reference) : origin;
  }

  private endpointOptions(): SelectOption[] {
    const options: SelectOption[] = [{ value: this.t('新建连接', 'New connection') }];
    return options.concat(this.endpoints.map((item: EndpointRecord): SelectOption => ({ value: this.endpointLabel(item) })));
  }

  private selectedEndpointLabel(): string {
    const selected = this.endpoints[this.index - 1];
    return selected ? this.endpointLabel(selected) : this.t('新建连接', 'New connection');
  }

  private select(index: number): void {
    this.index = index;
    this.error = '';
    this.secret = '';
    const item = this.endpoints[index - 1];
    const restore = !!item && item.reference === this.initial?.reference && item.revision === this.initial?.revision;
    this.address = restore ? this.initialAddress : item?.policy.origin ?? '';
    if (restore && this.initial) { this.api = this.initial.format; }
    this.exactPath = restore && customCodexAddress(this.address, this.api);
  }

  private editAddress(value: string): void {
    this.address = value;
    this.error = '';
    try { this.api = parseCodexAddress(value, this.api, this.exactPath).format; } catch (_) {}
  }

  private async preview(): Promise<void> {
    if (!this.canEdit()) { return; }
    let plan: CodexConnectionPlan;
    try {
      plan = planCodexConnection({ address: this.address, model: this.model, format: this.api,
        exactPath: this.exactPath && customCodexAddress(this.address, this.api) }, this.secret.trim(), this.endpoints[this.index - 1]);
    } catch (error) { this.error = (error as Error).message; return; }
    this.error = '';
    this.getUIContext().getFocusController().clearFocus();
    if (plan.draft) { this.review = plan; }
    else { await this.apply(plan); }
  }

  private async apply(plan: CodexConnectionPlan): Promise<void> {
    if (!this.live || this.working || this.unconfirmed) { return; }
    this.working = true;
    this.error = '';
    const key = this.secret.trim();
    this.secret = '';
    try {
      if (!this.approved) { this.approved = await this.onApprove(plan, key); }
      if (this.live && !this.onSave(this.approved)) { this.review = plan; this.error = 'CodexHistoryUnavailable'; }
    } catch (error) {
      if (this.live) {
        this.error = (error as Error).message;
        this.unconfirmed = this.error === 'CodexApprovalUnconfirmed';
        if (!this.unconfirmed) { this.review = null; }
      }
    } finally { if (this.live) { this.working = false; } }
  }

  private errorText(): string {
    switch (this.error) {
      case 'CodexServiceAddress': return this.t('请输入服务基础地址或完整接口地址。', 'Enter a base URL or a complete API endpoint.');
      case 'CodexServiceHttps': return this.t('公网服务使用 HTTPS，本机服务可使用 HTTP。', 'Use HTTPS for online services. Local services can use HTTP.');
      case 'CodexServiceModel': return this.t('请填写服务提供的模型名称。', 'Enter the model name from your provider.');
      case 'CodexServiceKey': return this.t('请填入 API Key 本身。', 'Enter the API key without a prefix.');
      case 'CodexServiceChanged': return this.t('所选端点已变更。请选择「新建连接」，或重新打开此窗口。',
        'The approved endpoint changed. Choose New connection or reopen this dialog.');
      case 'CodexKeyUnavailable': return this.t('系统密钥库未能保存 API Key。', 'The system key store could not save the API key.');
      case 'CodexTransportUnavailable': return this.t('请在端点管理中检查 HTTP 转发插件及其权限。',
        'Check the HTTP forward plugin and its permissions in Manage endpoints.');
      case 'CodexApprovalUnconfirmed': return this.t('批准结果待核对。请打开端点管理查看。', 'Open Manage endpoints to check the approval result.');
      case 'CodexHistoryUnavailable': return this.t('连接设置未能写入会话，请重试保存。', 'Could not write the connection to the conversation. Retry saving.');
      default: return this.t('连接保存失败，请检查服务地址和端点权限。', 'Could not save the connection. Check the service URL and endpoint approval.');
    }
  }

  @Builder
  private fieldLabel(label: string) {
    Text(label).fontFamily(this.family).fontSize(12).fontColor(this.muted)
  }

  @Builder
  private connectionInput(id: string, text: string, placeholder: string, changed: (value: string) => void) {
    TextInput({ text: text, placeholder: placeholder }).id(id)
      .fontFamily(this.family).fontColor(this.ink).placeholderColor(this.muted).backgroundColor(Color.Transparent)
      .fontSize(14).height(44).width('100%').type(id === 'codex-api-key' ? InputType.Password : InputType.Normal)
      .enableKeyboardOnFocus(this.openKeyboardOnFocus)
      .customKeyboard(this.openKeyboardOnFocus ? undefined : CodexHardwareKeyboard)
      .showPasswordIcon(false).enableAutoFill(id === 'codex-model').enabled(this.canEdit()).onChange(changed)
      .onFocus(() => { this.focusedInput = id; })
      .onBlur(() => { if (this.focusedInput === id) { this.focusedInput = ''; } })
  }

  @Builder
  private connectionField(id: string, text: string, placeholder: string, changed: (value: string) => void) {
    StyledInputFrame({ theme: this.inputTheme, focused: this.focusedInput === id, controlEnabled: this.canEdit(),
      content: (): void => { this.connectionInput(id, text, placeholder, changed); } }).width('100%')
  }

  @Builder
  private form() {
    if (this.endpoints.length > 0) {
      this.fieldLabel(this.t('已批准的连接', 'Approved connection'))
      Select(this.endpointOptions()).id('codex-endpoint').selected(this.index).value(this.selectedEndpointLabel())
        .width('100%').enabled(this.canEdit()).onSelect((index: number): void => this.select(index))
    }
    this.fieldLabel(this.t('服务地址', 'Service URL'))
    this.connectionField('codex-service-url', this.address, 'https://…/v1', (value: string): void => this.editAddress(value))
    if (customCodexAddress(this.address, this.api)) {
      Row({ space: 8 }) {
        this.fieldLabel(this.t('按完整请求路径发送', 'Use this exact request path'))
        Toggle({ type: ToggleType.Switch, isOn: this.exactPath }).id('codex-exact-path').selectedColor(this.accent)
          .enabled(this.canEdit()).onChange((value: boolean): void => { this.exactPath = value; })
      }.width('100%').justifyContent(FlexAlign.SpaceBetween)
    }
    this.fieldLabel(this.t('接口格式', 'API format'))
    Select([{ value: 'Responses' }, { value: 'Chat Completions' }]).id('codex-format')
      .value(this.apiLabel(this.api)).width('100%').enabled(this.canEdit()).onSelect((index: number): void => {
        this.api = index === 0 ? 'responses' : 'chat'; this.address = switchCodexApi(this.address, this.api);
      })
    this.fieldLabel(this.t('模型名', 'Model name'))
    this.connectionField('codex-model', this.model, this.t('服务提供的模型 ID', 'Model ID from your provider'),
      (value: string): void => { this.model = value; this.error = ''; })
    this.fieldLabel('API Key')
    this.connectionField('codex-api-key', this.secret, this.endpoints[this.index - 1]?.usesCredential
      ? this.t('留空沿用已批准的凭据', 'Leave blank to keep the approved credential')
      : this.t('免密服务可留空', 'Optional for services without authentication'),
      (value: string): void => { this.secret = value; this.error = ''; })
  }

  @Builder
  private approval(plan: CodexConnectionPlan) {
    Text(this.t('服务地址', 'Service URL')).fontFamily(this.family).fontSize(12).fontColor(this.muted)
    Text(plan.address.origin + plan.address.target).id('codex-connection-scope').fontFamily(this.family).fontSize(14)
      .fontColor(this.ink).wordBreak(WordBreak.BREAK_ALL).width('100%')
    Text(this.apiLabel(plan.address.format) + ' · ' + plan.model).id('codex-connection-model')
      .fontFamily(this.family).fontSize(13).fontColor(this.ink).wordBreak(WordBreak.BREAK_ALL).width('100%')
    if (!this.approved && plan.draft) {
      this.fieldLabel(this.t('授权 HTTP 转发插件访问此端点', 'Approve the HTTP forward plugin for this endpoint'))
      Text(plan.draft.methods.join(', ') + ' · ' + plan.draft.lifetimeDays + this.t(' 天', ' days'))
        .id('codex-connection-methods').fontFamily(this.family).fontSize(13).fontColor(this.ink)
      if (plan.withKey) { this.fieldLabel(this.t('API Key 由系统密钥库保护，并用于此端点。', 'The system key store protects the API key for this endpoint.')) }
    }
  }

  build() {
    Column({ space: 13 }) {
      Text(this.review && !this.approved ? this.t('批准模型连接', 'Approve model connection') : this.t('模型连接', 'Model connection'))
        .fontFamily(this.family).fontSize(20).fontColor(this.ink).fontWeight(FontWeight.Medium)
      Scroll() {
        Column({ space: 8 }) {
          if (this.review) { this.approval(this.review) } else { this.form() }
          if (this.error) {
            Text(this.errorText()).id('codex-connection-error').fontFamily(this.family).fontSize(13).fontColor(this.muted).width('100%')
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.width('100%').constraintSize({ maxHeight: '66%' }).align(Alignment.TopStart).scrollBar(BarState.Auto)
      if (this.working) { LoadingProgress().width(20).height(20).color(this.accent) }
      Row({ space: 5 }) {
        if (!this.review || this.unconfirmed) {
          Button(this.t('管理端点', 'Manage endpoints'), { type: ButtonType.Normal }).id('codex-setup')
            .fontSize(12).fontColor(this.accent).backgroundColor(Color.Transparent).enabled(!this.working).onClick(() => this.onManage())
        }
        Blank()
        Button(this.review && !this.unconfirmed && !this.approved ? this.t('返回修改', 'Edit') : this.t('取消', 'Cancel'), { type: ButtonType.Normal })
          .id('codex-connection-cancel').fontSize(13).fontColor(this.muted).backgroundColor(Color.Transparent).enabled(!this.working)
          .onClick(() => {
            if (this.review && !this.unconfirmed && !this.approved) { this.review = null; }
            else { this.onClose(); }
          })
        if (!this.unconfirmed) {
          if (this.review) {
            Button(this.approved ? this.t('重试保存', 'Retry save') : this.t('批准并保存', 'Approve and save')).id('codex-approve-connection')
              .fontSize(13).backgroundColor(this.accent).enabled(!this.working).onClick(() => { if (this.review) { this.apply(this.review); } })
          } else {
            Button(this.t('保存连接', 'Save connection')).id('codex-save-connection').fontSize(13).backgroundColor(this.accent)
              .enabled(this.canEdit()).onClick(() => this.preview())
          }
        }
      }.width('100%')
    }.id('codex-connection-dialog').width('92%').constraintSize({ maxWidth: 500 }).padding(20)
      .alignItems(HorizontalAlign.Start).backgroundColor(this.surface).borderRadius(24)
  }
}
