import { VerifiedPreview } from '../model/AttachmentFiles';
import { readAttachmentPdfPage } from '../model/CodexAttachment';
import { uiText } from '../model/UiStrings';
import { AttachmentImagePreview } from './AttachmentImagePreview';

export const pdfPageControlsHeight: number = 44;

@Component
export struct AttachmentPdfPreview {
  @Prop @Watch('documentChanged') preview: VerifiedPreview | undefined = undefined;
  @Prop loading: boolean = false;
  @Prop failure: string = '';
  @Prop foreground: boolean = true;
  @Prop motionEnabled: boolean = true;
  @Prop contentWidth: number = 620;
  @Prop contentHeight: number = 320;
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#81798F';
  @Prop accent: string = '#7662BA';
  @Prop family: string = 'HarmonyOS Sans';
  @Prop locale: string = 'zh';
  @State private page: number = 0;
  @State private pages: number = 0;
  @State private pageEntry: string = '1';
  @State private pageImage: string = '';
  @State private rendering: boolean = false;
  @State private readFailed: boolean = false;
  private alive: boolean = false;
  private generation: number = 0;

  aboutToAppear(): void { this.alive = true; this.documentChanged(); }
  aboutToDisappear(): void { this.alive = false; this.generation++; }

  private t(key: string): string { return uiText(key, this.locale); }

  private documentChanged(): void {
    this.generation++;
    this.page = 0; this.pages = 0; this.pageEntry = '1'; this.pageImage = '';
    this.rendering = false; this.readFailed = false;
    if (this.alive && this.preview) { this.showPage(0); }
  }

  private canNavigate(): boolean { return this.foreground && !this.rendering && this.pages > 0; }

  private async showPage(index: number): Promise<void> {
    const pdf = this.preview;
    if (!this.alive || !pdf || this.rendering || index < 0 || index >= Math.max(1, this.pages) ||
      (index === this.page && this.pageImage.length > 0)) { return; }
    const generation = ++this.generation;
    this.rendering = true; this.readFailed = false; this.pageImage = '';
    this.page = index; this.pageEntry = (index + 1).toString();
    try {
      const result = await readAttachmentPdfPage(pdf, index);
      if (!this.alive || this.generation !== generation) { return; }
      this.pages = result.pages; this.pageImage = result.image;
    } catch (_) {
      if (this.alive && this.generation === generation) { this.readFailed = true; }
    } finally {
      if (this.alive && this.generation === generation) { this.rendering = false; }
    }
  }

  private jumpToPage(): void {
    if (!this.canNavigate()) { return; }
    const number = Number(this.pageEntry);
    if (!Number.isSafeInteger(number) || number < 1 || number > this.pages) {
      this.pageEntry = (this.page + 1).toString();
      return;
    }
    this.showPage(number - 1);
  }

  build() {
    Column() {
      Row({ space: 6 }) {
        Button('‹', { type: ButtonType.Normal }).fontSize(22).fontColor(this.accent).backgroundColor(Color.Transparent)
          .width(40).height(36).padding(0).id('attachment-pdf-previous').accessibilityText(this.t('上一页'))
          .enabled(this.canNavigate() && this.page > 0).onClick((): void => { this.showPage(this.page - 1); })
        TextInput({ text: this.pageEntry }).type(InputType.Number).maxLength(7)
          .width(56).height(34).padding(4).textAlign(TextAlign.Center).backgroundColor(Color.Transparent)
          .fontFamily(this.family).fontSize(13).fontColor(this.ink).caretColor(this.accent)
          .id('attachment-pdf-page-input').accessibilityText(this.t('页码')).enabled(this.canNavigate())
          .enterKeyType(EnterKeyType.Go).enableKeyboardOnFocus(false)
          .onChange((text: string): void => { this.pageEntry = text; }).onSubmit((): void => this.jumpToPage())
        Text('/ ' + (this.pages || '–')).fontFamily(this.family).fontSize(13).fontColor(this.muted)
          .id('attachment-pdf-page-count')
        Button(this.t('跳转'), { type: ButtonType.Normal }).fontFamily(this.family).fontSize(11)
          .fontColor(this.accent).backgroundColor(Color.Transparent).height(36).padding({ left: 7, right: 7 })
          .id('attachment-pdf-jump').enabled(this.canNavigate()).onClick((): void => this.jumpToPage())
        Button('›', { type: ButtonType.Normal }).fontSize(22).fontColor(this.accent).backgroundColor(Color.Transparent)
          .width(40).height(36).padding(0).id('attachment-pdf-next').accessibilityText(this.t('下一页'))
          .enabled(this.canNavigate() && this.page + 1 < this.pages).onClick((): void => { this.showPage(this.page + 1); })
      }.height(pdfPageControlsHeight)
      AttachmentImagePreview({ preview: this.preview, pageImage: this.pageImage,
        loading: this.loading || this.rendering, failure: this.readFailed ? this.t('PDF 页面无法读取。') : this.failure,
        foreground: this.foreground, motionEnabled: this.motionEnabled, contentWidth: this.contentWidth,
        contentHeight: this.contentHeight, ink: this.ink, muted: this.muted, accent: this.accent, family: this.family, locale: this.locale })
    }.width(this.contentWidth).id('attachment-pdf-preview')
  }
}
