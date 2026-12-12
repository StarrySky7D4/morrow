import { BuiltinPluginView, BuiltinPluginWorkbench, BuiltinToolLabels, builtinToolLabels } from '../model/BuiltinPluginWorkbench';
import { PluginFormView } from '../model/PluginFormWorkbench';
import { uiText } from '../model/UiStrings';
import { PluginFormControl, PluginFormInput, PluginFormPalette } from './PluginForm';

@Component
export struct BuiltinPluginTools {
  @Prop @Watch('reset') foreground: boolean = true;
  @Prop @Watch('reset') libraryScope: string = '';
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#777184';
  @Prop accent: string = '#7662BA';
  @Prop line: string = '#332D2543';
  @Prop radius: number = 11;
  @Prop fontFamily: string = 'HarmonyOS Sans';
  @Prop locale: string = 'zh';
  @Prop useSystemKeyboard: boolean = true;
  onWritable: (value: boolean) => void = (): void => {};
  onConfiguring: (busy: boolean) => void = (): void => {};
  @State private view: BuiltinPluginView = new BuiltinPluginView();
  @State private softKeyboard: boolean = false;
  private controller?: BuiltinPluginWorkbench;

  aboutToAppear(): void { this.reset(); }

  aboutToDisappear(): void {
    this.controller?.dispose();
    this.controller = undefined;
  }

  private reset(): void {
    this.controller?.dispose();
    this.controller = undefined;
    this.view = new BuiltinPluginView();
    this.softKeyboard = false;
    if (!this.foreground) { return; }
    this.controller = new BuiltinPluginWorkbench(this.libraryScope,
      (view: BuiltinPluginView): void => { this.view = view; },
      (value: boolean): void => this.onWritable(value), (busy: boolean): void => this.onConfiguring(busy));
    this.controller.refresh();
  }

  private palette(): PluginFormPalette {
    const colors = new PluginFormPalette();
    colors.ink = this.ink;
    colors.muted = this.muted;
    colors.accent = this.accent;
    colors.line = this.line;
    colors.radius = this.radius;
    colors.fontFamily = this.fontFamily;
    return colors;
  }

  private problem(form: PluginFormView): string {
    switch (form.problem) {
      case 'plugin': return form.message;
      case 'inputLimit': return uiText('输入内容已超过此界面的容量，请缩短后重试。', this.locale);
      case 'connectionLost': return uiText('连接已中断，请重新打开此插件界面。', this.locale);
      case 'execution': return uiText('插件执行未完成，请重新打开界面后重试。', this.locale);
      case 'rejected': return uiText('插件操作未被接受，请检查输入与当前权限。', this.locale);
      default: return uiText('插件已不可用，请检查状态并重新打开界面。', this.locale);
    }
  }

  private actionLabel(id: string): string {
    if (id === 'plugin-enable') {
      return uiText(this.view.state?.enabled ? '停用工作台插件' : '允许读取与编辑，并启用', this.locale);
    }
    return uiText(this.view.tool ? '收起文字工具' : '打开文字工具', this.locale);
  }

  private labels(): BuiltinToolLabels | undefined {
    const root = this.view.tool?.root;
    return root ? builtinToolLabels(root, this.locale) : undefined;
  }

  @Builder
  private Action(id: string, gap: number) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 8 }) {
        Text(String.fromCodePoint(id === 'plugin-enable' ? (this.view.state?.enabled ? 0xe47f : 0xe15a) : 0xe649))
          .fontFamily('MorrowIcons').fontSize(16).fontColor(this.ink)
        Text(this.actionLabel(id)).fontFamily(this.fontFamily).fontSize(11).fontColor(this.ink)
          .textAlign(TextAlign.Center).flexShrink(1)
      }.constraintSize({ maxWidth: '100%' }).justifyContent(FlexAlign.Center)
    }.id(id).accessibilityText(this.actionLabel(id)).width('100%').height(LayoutPolicy.wrapContent)
      .constraintSize({ minHeight: 38 }).margin({ top: gap }).padding({ top: 8, bottom: 8, left: 12, right: 12 })
      .backgroundColor(Color.Transparent).border({ width: 1, radius: this.radius, color: this.line })
      .enabled(this.foreground && !this.view.busy).onClick((): void => {
        if (id === 'plugin-enable') { this.controller?.configure(); }
        else { this.controller?.toggleTool(); }
      })
  }

  @Builder
  private KeyboardToggle() {
    Button({ type: ButtonType.Normal }) {
      Text(String.fromCodePoint(this.softKeyboard ? 0xe359 : 0xe351)).fontFamily('MorrowIcons')
        .fontSize(19).fontColor(this.softKeyboard ? this.accent : this.muted)
    }.id('builtin-tool-soft-keyboard').width(40).height(40).padding(0).borderRadius(20)
      .accessibilityText(uiText(this.softKeyboard ? '停用软键盘' : '启用软键盘', this.locale))
      .backgroundColor(Color.Transparent).enabled(this.foreground && !this.view.busy)
      .onClick((): void => {
        this.getUIContext().getFocusController().clearFocus();
        this.softKeyboard = !this.softKeyboard;
      })
  }

  @Builder
  private Document() {
    if (this.view.tool?.root && this.labels()) {
      Row({ space: 8 }) {
        Text(this.labels()?.heading ?? '').fontFamily(this.fontFamily).fontSize(16).fontWeight(600)
          .fontColor(this.accent).layoutWeight(1)
        if (!this.useSystemKeyboard) { this.KeyboardToggle() }
      }.width('100%')
      PluginFormInput({ node: this.view.tool.root.children[1], palette: this.palette(), fieldId: 'builtin-tool-input',
        displayLabel: this.labels()?.input ?? '', hardwareKeyboard: !this.useSystemKeyboard && !this.softKeyboard,
        canEdit: this.foreground && !this.view.busy && this.view.tool?.canEdit === true,
        onIntent: (id: string, action: string, kind: string, text: string, checked: boolean): void => {
          this.controller?.submit(id, action, kind, text, checked);
        }, onLimit: (): void => { this.controller?.rejectInput(); } })
      Text(this.labels()?.count ?? '').id('builtin-tool-count').fontFamily(this.fontFamily).fontSize(16)
        .fontColor(this.muted).width('100%')
      Text(this.labels()?.preview ?? '').id('builtin-tool-preview').fontFamily(this.fontFamily).fontSize(16)
        .fontColor(this.ink).width('100%').wordBreak(WordBreak.BREAK_ALL)
    } else if (this.view.tool?.root) {
      PluginFormControl({ node: this.view.tool.root, palette: this.palette(),
        canEdit: this.foreground && !this.view.busy && this.view.tool?.canEdit === true,
        actionsEnabled: this.foreground && !this.view.busy && this.view.tool?.actionsEnabled === true,
        onIntent: (id: string, action: string, kind: string, text: string, checked: boolean): void => {
          this.controller?.submit(id, action, kind, text, checked);
        }, onLimit: (): void => { this.controller?.rejectInput(); } })
    }
  }

  @Builder
  private Tool() {
    Column({ space: 12 }) {
      if (this.view.tool?.root) {
        this.Document()
        if (this.view.tool.busy) {
          Text(uiText('正在更新预览…', this.locale)).fontFamily(this.fontFamily).fontSize(12).fontColor(this.muted)
        }
      } else {
        Text(uiText(this.view.tool?.busy ? '正在打开插件界面…' : '插件界面暂不可用', this.locale))
          .fontFamily(this.fontFamily).fontSize(14).fontColor(this.ink).padding(16)
      }
      if (this.view.tool?.problem) {
        Text(this.problem(this.view.tool)).id('builtin-tool-error').fontFamily(this.fontFamily).fontSize(12).fontColor(this.muted)
      }
    }.width('100%').alignItems(HorizontalAlign.Start).margin({ top: 12 })
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        Text(String.fromCodePoint(0xf03f)).fontFamily('MorrowIcons').fontSize(16).fontColor(this.ink)
        Text(uiText('工作台插件', this.locale)).fontFamily(this.fontFamily).fontSize(13)
          .fontWeight(600).fontColor(this.ink).layoutWeight(1)
      }.width('100%')
      Text(uiText(this.view.status(), this.locale)).id('builtin-plugin-status').fontFamily(this.fontFamily)
        .fontSize(11).lineHeight(17.6).lineBreakStrategy(LineBreakStrategy.BALANCED)
        .fontColor(this.muted).width('100%').margin({ top: 12 })
      if (this.view.state?.available) {
        this.Action('plugin-enable', 12)
      }
      if (this.view.state?.enabled) {
        this.Action('plugin-text-tool', 8)
      }
      if (this.view.tool) { this.Tool() }
      if (this.view.message) {
        Text(uiText(this.view.message, this.locale)).id('builtin-plugin-message').fontFamily(this.fontFamily)
          .fontSize(11).fontColor(this.muted).margin({ top: 10 }).width('100%')
      }
      Button(uiText('刷新状态', this.locale), { type: ButtonType.Normal }).id('plugin-refresh-state')
        .fontFamily(this.fontFamily).fontSize(14).fontColor(this.accent).backgroundColor(Color.Transparent)
        .height(40).padding({ left: 12, right: 12 }).borderRadius(this.radius)
        .enabled(this.foreground && !this.view.busy).onClick((): void => { this.controller?.refresh(); })
    }.id('builtin-plugin-tools').width('100%').alignItems(HorizontalAlign.Start)
  }
}
