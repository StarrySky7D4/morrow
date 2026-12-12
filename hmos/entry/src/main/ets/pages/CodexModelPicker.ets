import { InputAppearance, defaultInputAppearance, onAccent } from '../model/Appearance';
import { validCodexModelId } from '../model/CodexModels';
import { uiText } from '../model/UiStrings';
import { HardwareKeyboard } from './HardwareKeyboard';
import { StyledInputFrame } from './StyledInputFrame';

class ModelOptions implements IDataSource {
  private ids: string[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number { return this.ids.length; }
  getData(index: number): string { return this.ids[index]; }
  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) { this.listeners.push(listener); }
  }
  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners = this.listeners.filter((entry: DataChangeListener): boolean => entry !== listener);
  }
  replace(remote: string[], current: string, saved: string[]): void {
    this.ids = Array.from(new Set<string>(remote.concat([current], saved))).filter(validCodexModelId);
    this.listeners.forEach((listener: DataChangeListener): void => listener.onDataReloaded());
  }
}

@CustomDialog
export struct CodexModelPicker {
  controller?: CustomDialogController;
  current: string = '';
  saved: string[] = [];
  origin: string = '';
  openKeyboardOnFocus: boolean = true;
  locale: string = 'zh';
  family: string = 'HarmonyOS Sans';
  surface: string = '#F8F7FC';
  ink: string = '#302D43';
  muted: string = '#6C667A';
  accent: string = '#7662BA';
  inputTheme: InputAppearance = defaultInputAppearance;
  loadModels?: () => Promise<string[]>;
  errorMessage?: (code: string) => string;
  onSelect: (model: string) => boolean = (): boolean => false;
  onClose: () => void = (): void => {};
  @State private custom: string = '';
  @State private composing: boolean = false;
  @State private focused: boolean = false;
  @State private loading: boolean = false;
  @State private loadError: string = '';
  @State private saveFailed: boolean = false;
  private options: ModelOptions = new ModelOptions();
  private generation: number = 0;
  private live: boolean = false;

  aboutToAppear(): void {
    if (this.live) { return; }
    this.live = true;
    this.generation++;
    this.custom = this.current;
    this.composing = false;
    this.focused = false;
    this.loading = false;
    this.loadError = '';
    this.saveFailed = false;
    this.options.replace([], this.current, this.saved);
    this.refresh();
  }
  aboutToDisappear(): void { this.live = false; }

  private failure(code: string): string {
    if (this.errorMessage && (code === 'CodexAuthenticationFailed' || code === 'CodexEndpointNotFound' ||
      code === 'CodexRateLimited' || code === 'CodexServiceUnavailable')) { return this.errorMessage(code); }
    return uiText('暂时无法读取模型列表。', this.locale);
  }

  private async refresh(): Promise<void> {
    const load = this.loadModels;
    if (!load || !this.live || this.loading) { return; }
    const generation = this.generation;
    this.loading = true;
    this.loadError = '';
    try {
      const models = await load();
      if (this.live && this.generation === generation) { this.options.replace(models, this.current, this.saved); }
    } catch (error) {
      if (this.live && this.generation === generation) {
        this.loadError = this.failure(error instanceof Error ? error.message : '');
      }
    } finally {
      if (this.live && this.generation === generation) { this.loading = false; }
    }
  }

  private choose(value: string): void {
    const model = value.trim();
    if (!this.live || this.composing || !validCodexModelId(model)) { return; }
    if (this.onSelect(model)) { this.live = false; }
    else { this.saveFailed = true; }
  }

  private edit(value: string, preview?: PreviewText): void {
    this.composing = !!preview?.value.length;
    if (!this.composing) { this.custom = value; this.saveFailed = false; }
  }

  @Builder
  private modelInput() {
    TextInput({ text: this.custom }).id('codex-model-custom')
      .fontFamily(this.family).fontSize(15).fontColor(this.ink).backgroundColor(Color.Transparent)
      .accessibilityText(uiText('其他模型 ID', this.locale)).width('100%').height(46).enterKeyType(EnterKeyType.Done)
      .enableKeyboardOnFocus(this.openKeyboardOnFocus)
      .customKeyboard(this.openKeyboardOnFocus ? undefined : HardwareKeyboard)
      .onChange((value: string, preview?: PreviewText): void => this.edit(value, preview))
      .onFocus(() => { this.focused = true; }).onBlur(() => { this.focused = false; })
      .onSubmit((_: EnterKeyType, event: SubmitEvent): void => {
        if (!this.composing) { this.edit(event.text); this.choose(event.text); }
      })
  }

  @Builder
  private discovery() {
    Column({ space: 6 }) {
      Text(this.origin).id('codex-model-origin').fontFamily(this.family).fontSize(12).fontColor(this.muted)
        .width('100%').wordBreak(WordBreak.BREAK_ALL)
      if (this.loading) {
        Row({ space: 8 }) {
          LoadingProgress().width(18).height(18).color(this.accent)
          Text(uiText('正在读取模型…', this.locale)).fontFamily(this.family).fontSize(13).fontColor(this.muted).layoutWeight(1)
        }.width('100%').id('codex-model-loading')
      } else if (this.loadError) {
        Row({ space: 8 }) {
          Text(this.loadError).id('codex-model-error').fontFamily(this.family).fontSize(13).fontColor(this.muted)
            .wordBreak(WordBreak.BREAK_WORD).layoutWeight(1)
          Button(uiText('重试', this.locale), { type: ButtonType.Normal }).id('codex-model-retry')
            .fontFamily(this.family).fontSize(13).fontColor(this.accent).backgroundColor(Color.Transparent)
            .onClick(() => { this.refresh(); })
        }.width('100%')
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  build() {
    Column({ space: 10 }) {
      Text(uiText('选择模型', this.locale)).id('codex-model-title').fontFamily(this.family).fontSize(20).fontColor(this.ink)
        .fontWeight(FontWeight.Medium).wordBreak(WordBreak.BREAK_WORD)
      List() {
        ListItem() { this.discovery() }
        LazyForEach(this.options, (model: string) => {
          ListItem() {
            Button({ type: ButtonType.Normal }) {
              Row({ space: 8 }) {
                Text(model).fontFamily(this.family).fontSize(16).fontColor(this.ink).layoutWeight(1)
                  .wordBreak(WordBreak.BREAK_ALL)
                if (model === this.current) {
                  Text(String.fromCodePoint(0xe156)).fontFamily('MorrowIcons').fontSize(24).fontColor(this.accent)
                    .width(24).height(24).textAlign(TextAlign.Center).accessibilityLevel('no')
                }
              }.width('100%')
            }.id('codex-model-option:' + model).width('100%').height(LayoutPolicy.wrapContent)
              .constraintSize({ minHeight: 48 }).padding({ left: 8, right: 8, top: 8, bottom: 8 })
              .accessibilityText(model).accessibilitySelected(model === this.current).enabled(!this.composing)
              .backgroundColor(Color.Transparent).onClick(() => this.choose(model))
          }
        }, (model: string): string => model)
      }.id('codex-model-options').width('100%').constraintSize({ maxHeight: '55%' }).flexShrink(1).scrollBar(BarState.Auto)
      Column({ space: 4 }) {
        Text(uiText('其他模型 ID', this.locale)).id('codex-model-label').fontFamily(this.family).fontSize(12)
          .fontColor(this.focused ? this.accent : this.muted).width('100%').wordBreak(WordBreak.BREAK_WORD)
        StyledInputFrame({ theme: this.inputTheme, focused: this.focused,
          content: (): void => { this.modelInput(); } }).width('100%')
      }.width('100%')
      if (this.saveFailed) {
        Text(uiText('未能保存模型选择，请重试。', this.locale)).id('codex-model-save-failed')
          .fontFamily(this.family).fontSize(13).fontColor(this.muted).width('100%').wordBreak(WordBreak.BREAK_WORD)
      }
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End }) {
        Button(uiText('取消', this.locale), { type: ButtonType.Normal }).id('codex-model-cancel')
          .fontFamily(this.family).fontSize(14).fontColor(this.accent).backgroundColor(Color.Transparent).margin({ right: 8 })
          .onClick(() => { if (this.live) { this.live = false; this.onClose(); } })
        Button(uiText('使用此模型', this.locale)).id('codex-model-apply').backgroundColor(this.accent)
          .fontFamily(this.family).fontSize(14).fontColor(onAccent(this.accent))
          .enabled(!this.composing && validCodexModelId(this.custom.trim())).onClick(() => this.choose(this.custom))
      }.width('100%').flexShrink(0)
    }.width('92%').height(LayoutPolicy.wrapContent).constraintSize({ maxWidth: 468, maxHeight: '92%' }).padding(24)
      .alignItems(HorizontalAlign.Start).backgroundColor(this.surface).borderRadius(24).id('codex-model-dialog')
  }
}
