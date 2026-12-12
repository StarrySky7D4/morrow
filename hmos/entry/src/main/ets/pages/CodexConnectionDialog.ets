import { CodexConnection } from '../model/CodexAssist';
import { CodexFormat } from '../model/CodexResponse';
import { CodexConnectionPlan, customCodexAddress, parseCodexAddress, planCodexConnection, switchCodexApi } from '../model/CodexSetup';
import { shortCredential } from '../model/PluginCredentials';
import { EndpointRecord } from '../model/PluginEndpoints';
import { LengthMetrics } from '@kit.ArkUI';
import { InputAppearance, defaultInputAppearance, onAccent } from '../model/Appearance';
import { uiText } from '../model/UiStrings';
import { StyledInputFrame } from './StyledInputFrame';
import { StyledSelectField, StyledSelectOption } from './StyledSelectField';
import { StyledSwitch } from './StyledSwitch';
import { HardwareKeyboard } from './HardwareKeyboard';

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
  @State private composingInput: string = '';
  @State private menu: string = '';
  private readonly scroller: Scroller = new Scroller();
  @State private error: string = '';
  @State private working: boolean = false;
  @State private unconfirmed: boolean = false;
  @State private review: CodexConnectionPlan | null = null;
  @State private approved: CodexConnection | null = null;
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

  private t(zh: string): string { return uiText(zh, this.locale); }
  private apiLabel(api: CodexFormat): string { return api === 'responses' ? 'Responses' : 'Chat Completions'; }
  private canEdit(): boolean { return this.live && !this.review && !this.working && !this.unconfirmed && !this.approved; }
  private endpointLabel(item: EndpointRecord): string {
    const origin = item.policy.origin;
    return this.endpoints.some((record: EndpointRecord): boolean => record.policy.origin === origin && record.reference !== item.reference)
      ? origin + ' · ' + shortCredential(item.reference) : origin;
  }

  private endpointOptions(): StyledSelectOption[] {
    const options: StyledSelectOption[] = [{ optionKey: '', value: this.t('新建连接') }];
    return options.concat(this.endpoints.map((item: EndpointRecord): StyledSelectOption =>
      ({ optionKey: item.reference, value: this.endpointLabel(item) })));
  }

  private selectedEndpointLabel(): string {
    const selected = this.endpoints[this.index - 1];
    return selected ? this.endpointLabel(selected) : this.t('新建连接');
  }

  private changeMenu(id: string, visible: boolean): void {
    if (visible && this.canEdit()) { this.menu = id; }
    else if (this.menu === id) { this.menu = ''; }
  }

  private select(index: number): void {
    if (!this.canEdit() || index < 0 || index > this.endpoints.length) { return; }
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
    if (!this.canEdit() || this.composingInput) { return; }
    this.menu = '';
    this.getUIContext().getFocusController().clearFocus();
    // The approval scope and any validation message start at the top, even
    // when the user finished editing the last field above the keyboard.
    this.scroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false });
    let plan: CodexConnectionPlan;
    try {
      plan = planCodexConnection({ address: this.address, model: this.model, format: this.api,
        exactPath: this.exactPath && customCodexAddress(this.address, this.api) }, this.secret.trim(), this.endpoints[this.index - 1]);
    } catch (error) { this.error = (error as Error).message; return; }
    this.error = '';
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
    } finally {
      if (this.live) {
        this.working = false;
        if (this.error) { this.scroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false }); }
      }
    }
  }

  private errorText(): string {
    switch (this.error) {
      case 'CodexServiceAddress': return this.t('请输入服务基础地址或完整接口地址。');
      case 'CodexServiceHttps': return this.t('公网服务使用 HTTPS，本机服务可使用 HTTP。');
      case 'CodexServiceModel': return this.t('请填写服务提供的模型名称。');
      case 'CodexServiceKey': return this.t('请填入 API Key 本身。');
      case 'CodexServiceChanged': return this.t('所选端点已变更。请选择「新建连接」，或重新打开此窗口。');
      case 'CodexKeyUnavailable': return this.t('系统密钥库未能保存 API Key。');
      case 'CodexTransportUnavailable': return this.t('请在端点管理中检查 HTTP 转发插件及其权限。');
      case 'CodexApprovalUnconfirmed': return this.t('批准结果待核对。请打开端点管理查看。');
      case 'CodexHistoryUnavailable': return this.t('连接设置未能写入会话，请重试保存。');
      default: return this.t('连接保存失败，请检查服务地址和端点权限。');
    }
  }

  private errorColor(): string { return this.inputTheme.dark ? '#FFB4AB' : '#BA1A1A'; }

  private invalidField(id: string): boolean {
    if (this.error === 'CodexServiceKey') { return id === 'codex-api-key'; }
    if (this.error === 'CodexServiceModel') { return id === 'codex-model'; }
    return id === 'codex-service-url' && (this.error === 'CodexServiceAddress' || this.error === 'CodexServiceHttps');
  }

  @Builder
  private fieldLabel(label: string) {
    Text(label).fontFamily(this.family).fontSize(12).fontColor(this.muted).width('100%').wordBreak(WordBreak.BREAK_WORD)
  }

  @Builder
  private connectionInput(id: string, label: string, text: () => string, placeholder: string, next: string, changed: (value: string) => void) {
    TextInput({ text: text(), placeholder: placeholder }).id(id)
      .fontFamily(this.family).fontColor(this.ink).placeholderColor(this.muted).backgroundColor(Color.Transparent)
      .fontSize(14).height(48).width('100%').type(id === 'codex-api-key' ? InputType.Password : InputType.Normal)
      .enableKeyboardOnFocus(this.openKeyboardOnFocus).accessibilityDescription(label)
      .customKeyboard(this.openKeyboardOnFocus ? undefined : HardwareKeyboard)
      .showPasswordIcon(false).enableAutoFill(false).autoCapitalizationMode(AutoCapitalizationMode.NONE)
      .copyOption(id === 'codex-api-key' ? CopyOptions.None : CopyOptions.LocalDevice)
      .enterKeyType(next ? EnterKeyType.Next : EnterKeyType.Done)
      .onSubmit((_type: EnterKeyType, event: SubmitEvent): void => {
        if (next && this.canEdit() && !this.composingInput) {
          event.keepEditableState();
          this.getUIContext().getFocusController().requestFocus(next);
        }
      })
      .enabled(this.canEdit()).onChange((value: string, preview?: PreviewText): void => {
        if (!this.canEdit()) { return; }
        if (preview?.value.length) { this.composingInput = id; return; }
        if (this.composingInput === id) { this.composingInput = ''; }
        changed(value);
      })
      .onFocus(() => { this.focusedInput = id; })
      .onBlur(() => { if (this.focusedInput === id) { this.focusedInput = ''; } })
  }

  @Builder
  private connectionField(id: string, label: string, text: () => string, placeholder: string, next: string, changed: (value: string) => void) {
    Column({ space: 4 }) {
      Text(label).fontFamily(this.family).fontSize(12).width('100%').wordBreak(WordBreak.BREAK_WORD)
        .fontColor(this.invalidField(id) ? this.errorColor() : this.focusedInput === id ? this.accent : this.muted)
      StyledInputFrame({ theme: this.inputTheme, focused: this.focusedInput === id, controlEnabled: this.canEdit(),
        errorColor: this.invalidField(id) ? this.errorColor() : '',
        content: (): void => { this.connectionInput(id, label, text, placeholder, next, changed); } }).width('100%')
    }.width('100%')
  }

  @Builder
  private form() {
    if (this.endpoints.length > 0) {
      StyledSelectField({ theme: this.inputTheme, label: this.t('已批准的连接'), value: this.selectedEndpointLabel(),
        options: this.endpointOptions(), selectedKey: this.endpoints[this.index - 1]?.reference ?? '', fieldId: 'codex-endpoint',
        fontFamily: this.family, ink: this.ink, muted: this.muted, controlEnabled: this.canEdit(),
        menuOpen: this.menu === 'codex-endpoint', onMenuChanged: (visible: boolean): void => this.changeMenu('codex-endpoint', visible),
        onChoose: (index: number): void => this.select(index) })
    }
    this.connectionField('codex-service-url', this.t('服务地址'), () => this.address, 'https://…/v1', 'codex-model',
      (value: string): void => this.editAddress(value))
    if (customCodexAddress(this.address, this.api)) {
      StyledSwitch({ theme: this.inputTheme, title: this.t('按完整请求路径发送'), fontFamily: this.family, ink: this.ink,
        muted: this.muted, paletteBackground: this.surface, tile: true, dense: true, controlId: 'codex-exact-path',
        checked: this.exactPath, controlEnabled: this.canEdit(),
        onChange: (value: boolean): void => { if (this.canEdit()) { this.exactPath = value; } } })
    }
    StyledSelectField({ theme: this.inputTheme, label: this.t('接口格式'), value: this.apiLabel(this.api),
      options: [{ optionKey: 'responses', value: 'Responses' }, { optionKey: 'chat', value: 'Chat Completions' }],
      selectedKey: this.api, fieldId: 'codex-format', fontFamily: this.family, ink: this.ink, muted: this.muted,
      controlEnabled: this.canEdit(), menuOpen: this.menu === 'codex-format',
      onMenuChanged: (visible: boolean): void => this.changeMenu('codex-format', visible),
      onChoose: (index: number): void => {
        if (!this.canEdit()) { return; }
        this.api = index === 0 ? 'responses' : 'chat';
        this.address = switchCodexApi(this.address, this.api);
      } })
    this.connectionField('codex-model', this.t('模型名'), () => this.model, this.t('服务提供的模型 ID'), 'codex-api-key',
      (value: string): void => { this.model = value; this.error = ''; })
    this.connectionField('codex-api-key', 'API Key', () => this.secret, '', '',
      (value: string): void => { this.secret = value; this.error = ''; })
    Text(this.t(this.endpoints[this.index - 1]?.usesCredential ? '留空沿用已批准的凭据' : '免密服务可留空'))
      .id('codex-key-help').fontFamily(this.family).fontSize(12).fontColor(this.muted).width('100%').wordBreak(WordBreak.BREAK_WORD)
    Text(this.t('此连接用于选择模型，并在你发送时提交问题和引用。')).id('codex-connection-help')
      .fontFamily(this.family).fontSize(12).fontColor(this.muted).width('100%').wordBreak(WordBreak.BREAK_WORD)
  }

  @Builder
  private approval(plan: CodexConnectionPlan) {
    this.fieldLabel(this.t('服务地址'))
    Text(plan.address.origin + plan.address.target).id('codex-connection-scope').fontFamily(this.family).fontSize(14)
      .fontColor(this.ink).wordBreak(WordBreak.BREAK_ALL).width('100%')
    Text(this.apiLabel(plan.address.format) + ' · ' + plan.model).id('codex-connection-model')
      .fontFamily(this.family).fontSize(13).fontColor(this.ink).wordBreak(WordBreak.BREAK_ALL).width('100%')
    if (!this.approved && plan.draft) {
      this.fieldLabel(this.t('授权 HTTP 转发插件访问此端点'))
      Text(plan.draft.methods.join(', ') + ' · ' + this.t('{days} 天').replace('{days}', plan.draft.lifetimeDays))
        .id('codex-connection-methods').fontFamily(this.family).fontSize(13).fontColor(this.ink)
      if (plan.withKey) { this.fieldLabel(this.t('API Key 由系统密钥库保护，并用于此端点。')) }
    }
  }

  @Builder
  private action(id: string, label: () => string, primary: boolean, enabled: () => boolean, activate: () => void) {
    Button({ type: ButtonType.Normal }) {
      Text(label()).fontFamily(this.family).fontSize(14).fontWeight(FontWeight.Medium).textAlign(TextAlign.Center)
        .fontColor(primary ? onAccent(this.accent) : this.accent).wordBreak(WordBreak.BREAK_WORD)
    }.id(id).enabled(enabled()).accessibilityText(label()).height(LayoutPolicy.wrapContent)
      .constraintSize({ minHeight: 44, maxWidth: '100%' })
      .padding({ left: 14, right: 14, top: 8, bottom: 8 }).borderRadius(24)
      .backgroundColor(primary ? this.accent : Color.Transparent).onClick(activate)
  }

  build() {
    Column({ space: 12 }) {
      Text(this.t(this.review && !this.approved ? '批准模型连接' : '模型连接')).id('codex-connection-title')
        .fontFamily(this.family).fontSize(20).fontColor(this.ink).fontWeight(FontWeight.Medium)
        .wordBreak(WordBreak.BREAK_WORD).width('100%').flexShrink(0)
      Scroll(this.scroller) {
        Column({ space: 10 }) {
          if (this.error) {
            Text(this.errorText()).id('codex-connection-error').fontFamily(this.family).fontSize(13)
              .fontColor(this.errorColor()).wordBreak(WordBreak.BREAK_WORD).width('100%')
          }
          if (this.review) { this.approval(this.review) } else { this.form() }
          if (!this.review || this.unconfirmed) {
            this.action('codex-setup', () => this.t('管理端点'), false, () => !this.working, (): void => this.onManage())
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.id('codex-connection-scroll').width('100%').height(LayoutPolicy.wrapContent).flexShrink(1)
        .align(Alignment.TopStart).scrollBar(BarState.Off)
      if (this.working) {
        Progress({ value: 0, type: ProgressType.Linear }).id('codex-connection-progress')
          .width('100%').height(3).color(this.accent).style({ enableScanEffect: true })
      }
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(4) } }) {
        this.action('codex-connection-cancel', () => this.t(this.review && !this.unconfirmed && !this.approved ? '返回修改' : '取消'),
          false, () => !this.working, (): void => {
            if (this.review && !this.unconfirmed && !this.approved) { this.review = null; }
            else { this.onClose(); }
          })
        if (!this.unconfirmed) {
          if (this.review) {
            this.action('codex-approve-connection', () => this.t(this.approved ? '重试保存' : '批准并保存'), true, () => !this.working,
              (): void => { if (this.review) { this.apply(this.review); } })
          } else {
            this.action('codex-save-connection', () => this.t('保存连接'), true, () => this.canEdit() && !this.composingInput,
              (): void => { this.preview(); })
          }
        }
      }.width('100%').flexShrink(0)
    }.id('codex-connection-dialog').width('92%').height(LayoutPolicy.wrapContent)
      .constraintSize({ maxWidth: 498, maxHeight: 'calc(100% - 48vp)' }).padding(24)
      .alignItems(HorizontalAlign.Start).backgroundColor(this.surface).borderRadius(24)
  }
}
