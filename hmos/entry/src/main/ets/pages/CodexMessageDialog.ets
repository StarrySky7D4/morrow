import { InputAppearance, defaultInputAppearance } from '../model/Appearance';
import { StyledInputFrame } from './StyledInputFrame';
import { CodexHardwareKeyboard } from './CodexHardwareKeyboard';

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

  private t(zh: string, en: string): string { return this.locale.startsWith('zh') ? zh : en; }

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
    TextArea({ text: this.draft, placeholder: this.t('输入问题…', 'Ask a question…') })
      .id('codex-long-field').defaultFocus(true).enableKeyboardOnFocus(this.openKeyboardOnFocus).width('100%').height('100%')
      .customKeyboard(this.openKeyboardOnFocus ? undefined : CodexHardwareKeyboard)
      .fontFamily(this.family).fontSize(15).fontColor(this.ink).placeholderColor(this.muted).textAlign(TextAlign.Start)
      .backgroundColor(Color.Transparent).copyOption(CopyOptions.LocalDevice)
      .onChange((value: string, preview?: PreviewText): void => this.editDraft(value, preview))
      .onFocus(() => { this.focused = true; }).onBlur(() => { this.focused = false; })
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        Text(this.edit ? this.t('编辑长文', 'Edit long message') : this.t('完整问题', 'Full question'))
          .fontFamily(this.family).fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.ink).layoutWeight(1)
        Button(this.t('完成', 'Done'), { type: ButtonType.Normal }).id('codex-long-close').fontSize(13).height(38)
          .fontColor(this.accent).backgroundColor(Color.Transparent).enabled(!this.composing)
          .onClick(() => { this.saveFailed = !this.onDone(); })
      }.width('100%')
      if (this.saveFailed) {
        Text(this.t('草稿未能保存，请重试。', 'Could not save the draft. Try again.'))
          .fontFamily(this.family).fontSize(13).fontColor(this.muted).width('100%')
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
    }.width('92%').height('76%').constraintSize({ maxWidth: 860, maxHeight: 650 }).padding(18)
      .alignItems(HorizontalAlign.Start).backgroundColor(this.surface).borderRadius(24).id('codex-long-dialog')
  }
}
