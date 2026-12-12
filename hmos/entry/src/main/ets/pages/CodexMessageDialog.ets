import { InputAppearance, defaultInputAppearance } from '../model/Appearance';
import { uiText } from '../model/UiStrings';
import { StyledInputFrame } from './StyledInputFrame';
import { HardwareKeyboard } from './HardwareKeyboard';

@CustomDialog
export struct CodexMessageDialog {
  controller?: CustomDialogController;
  edit: boolean = false;
  openKeyboardOnFocus: boolean = true;
  text: string = '';
  locale: string = 'zh';
  family: string = 'HarmonyOS Sans';
  surface: string = '#F8F7FC';
  ink: string = '#302D43';
  muted: string = '#6C667A';
  accent: string = '#7662BA';
  inputTheme: InputAppearance = defaultInputAppearance;
  onEdit: (text: string) => void = (): void => {};
  onDone: () => boolean = (): boolean => true;
  @State private draft: string = '';
  @State private composing: boolean = false;
  @State private saveFailed: boolean = false;
  @State private focused: boolean = false;

  aboutToAppear(): void { this.draft = this.text; }

  private editDraft(text: string, preview?: PreviewText): void {
    this.composing = !!preview?.value.length;
    if (!this.composing && this.draft !== text) {
      this.draft = text;
      this.saveFailed = false;
      this.onEdit(text);
    }
  }

  @Builder
  private messageInput() {
    TextArea({ text: this.draft, placeholder: uiText('输入问题…', this.locale) })
      .id('codex-long-field').defaultFocus(true).enableKeyboardOnFocus(this.openKeyboardOnFocus).width('100%').height('100%')
      .customKeyboard(this.openKeyboardOnFocus ? undefined : HardwareKeyboard)
      .fontFamily(this.family).fontSize(15).fontColor(this.ink).placeholderColor(this.muted).textAlign(TextAlign.Start)
      .backgroundColor(Color.Transparent).copyOption(CopyOptions.LocalDevice)
      .onChange((value: string, preview?: PreviewText): void => this.editDraft(value, preview))
      .onFocus(() => { this.focused = true; }).onBlur(() => { this.focused = false; })
  }

  build() {
    Column() {
      Row() {
        Text(uiText(this.edit ? '编辑长文' : '完整问题', this.locale)).id('codex-long-title')
          .fontFamily(this.family).fontSize(16).lineHeight(24).fontWeight(FontWeight.Medium).fontColor(this.ink).layoutWeight(1)
        Button({ type: ButtonType.Normal }) {
          Text(String.fromCodePoint(0xe156)).fontFamily('MorrowIcons').fontSize(24).fontColor(this.ink)
            .width(24).height(24).textAlign(TextAlign.Center).accessibilityLevel('no')
        }.id('codex-long-close').width(48).height(48).padding(0).borderRadius(24)
          .accessibilityText(uiText('完成', this.locale)).bindTips(uiText('完成', this.locale))
          .backgroundColor(Color.Transparent).enabled(!this.composing)
          .onClick(() => { if (!this.composing) { this.saveFailed = !this.onDone(); } })
      }.width('100%')
      if (this.saveFailed) {
        Text(uiText('草稿未能保存，请重试。', this.locale)).id('codex-long-save-failed')
          .fontFamily(this.family).fontSize(13).fontColor(this.muted).width('100%').margin({ bottom: 8 })
      }
      if (this.edit) {
        StyledInputFrame({ theme: this.inputTheme, focused: this.focused,
          content: (): void => { this.messageInput(); } }).width('100%').layoutWeight(1)
      } else {
        Scroll() {
          Text(this.text).id('codex-long-question').fontFamily(this.family).fontSize(15).lineHeight(23)
            .fontColor(this.ink).width('100%').wordBreak(WordBreak.BREAK_WORD).copyOption(CopyOptions.LocalDevice)
        }.id('codex-long-scroll').width('100%').layoutWeight(1).align(Alignment.TopStart).scrollBar(BarState.Auto)
      }
    }.width('calc(100% - 80vp)').height('calc(100% - 48vp)').constraintSize({ maxWidth: 860, maxHeight: 650 }).padding(18)
      .alignItems(HorizontalAlign.Start).backgroundColor(this.surface).borderRadius(24).id('codex-long-dialog')
  }
}
