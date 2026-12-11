import { validCodexModelId } from '../model/CodexModels';
import { CodexHardwareKeyboard } from './CodexHardwareKeyboard';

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
  loadModels?: () => Promise<string[]>;
  onSelect: (model: string) => boolean = (): boolean => false;
  onClose: () => void = (): void => {};
  @State private custom: string = '';
  @State private models: string[] = [];
  @State private loading: boolean = false;
  @State private failed: boolean = false;
  @State private saveFailed: boolean = false;
  private live: boolean = false;

  aboutToAppear(): void { this.live = true; this.custom = this.current; this.refresh(); }
  aboutToDisappear(): void { this.live = false; }

  private t(zh: string, en: string): string { return this.locale.startsWith('zh') ? zh : en; }

  private options(): string[] {
    return Array.from(new Set<string>(this.models.concat([this.current], this.saved))).filter(validCodexModelId);
  }

  private async refresh(): Promise<void> {
    const load = this.loadModels;
    if (!load || this.loading) { return; }
    this.loading = true;
    this.failed = false;
    try {
      const models = await load();
      if (this.live) { this.models = models; }
    } catch (_) { if (this.live) { this.failed = true; } }
    finally { if (this.live) { this.loading = false; } }
  }

  private choose(value: string): void {
    const model = value.trim();
    if (this.live && validCodexModelId(model)) { this.saveFailed = !this.onSelect(model); }
  }

  build() {
    Column({ space: 12 }) {
      Text(this.t('选择模型', 'Choose model')).fontFamily(this.family).fontSize(20).fontColor(this.ink)
        .fontWeight(FontWeight.Medium)
      Text(this.origin).fontFamily(this.family).fontSize(12).fontColor(this.muted).width('100%')
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.loading) {
        Row({ space: 8 }) {
          LoadingProgress().width(18).height(18).color(this.accent)
          Text(this.t('正在读取模型…', 'Loading models…')).fontSize(13).fontColor(this.muted)
        }.id('codex-model-loading')
      } else if (this.failed) {
        Row({ space: 8 }) {
          Text(this.t('暂时无法读取模型列表。', 'The model list is temporarily unavailable.'))
            .fontSize(13).fontColor(this.muted).layoutWeight(1)
          Button(this.t('重试', 'Retry'), { type: ButtonType.Normal }).id('codex-model-retry')
            .fontSize(13).fontColor(this.accent).backgroundColor(Color.Transparent).onClick(() => { this.refresh(); })
        }.width('100%')
      }
      List() {
        ForEach(this.options(), (model: string) => {
          ListItem() {
            Button({ type: ButtonType.Normal }) {
              Row({ space: 8 }) {
                Text(model).fontFamily(this.family).fontSize(14).fontColor(this.ink).layoutWeight(1)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                if (model === this.current) { Text('✓').fontColor(this.accent).fontSize(14) }
              }.width('100%')
            }.id('codex-model-option:' + model).width('100%').height(42).padding({ left: 6, right: 6 })
              .backgroundColor(Color.Transparent).onClick(() => this.choose(model))
          }
        }, (model: string): string => model)
      }.id('codex-model-options').width('100%').constraintSize({ maxHeight: '45%' }).scrollBar(BarState.Auto)
      TextInput({ text: this.custom, placeholder: this.t('其他模型 ID', 'Other model ID') }).id('codex-model-custom')
        .fontFamily(this.family).fontSize(14).fontColor(this.ink).width('100%').height(46).enterKeyType(EnterKeyType.Done)
        .enableKeyboardOnFocus(this.openKeyboardOnFocus)
        .customKeyboard(this.openKeyboardOnFocus ? undefined : CodexHardwareKeyboard)
        .onChange((value: string): void => { this.custom = value; this.saveFailed = false; })
        .onSubmit(() => this.choose(this.custom))
      if (this.saveFailed) {
        Text(this.t('未能保存模型选择，请重试。', 'Could not save the model selection. Try again.'))
          .fontSize(13).fontColor(this.muted)
      }
      Row({ space: 8 }) {
        Blank()
        Button(this.t('取消', 'Cancel'), { type: ButtonType.Normal }).id('codex-model-cancel')
          .fontColor(this.muted).backgroundColor(Color.Transparent).onClick(() => this.onClose())
        Button(this.t('使用此模型', 'Use model')).id('codex-model-apply').backgroundColor(this.accent)
          .enabled(validCodexModelId(this.custom.trim())).onClick(() => this.choose(this.custom))
      }.width('100%')
    }.width('92%').constraintSize({ maxWidth: 420 }).padding(22)
      .alignItems(HorizontalAlign.Start).backgroundColor(this.surface).borderRadius(24).id('codex-model-dialog')
  }
}
