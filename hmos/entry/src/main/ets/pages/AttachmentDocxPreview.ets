import { VerifiedPreview } from '../model/AttachmentFiles';
import { DocxPageView, docxPageText, readAttachmentDocx } from '../model/DocxAttachment';
import { writeLocalPlainText } from '../model/PlainClipboard';
import { uiText } from '../model/UiStrings';
import { MarkdownPreview } from './MarkdownPreview';

@Component
export struct AttachmentDocxPreview {
  @Prop @Watch('documentChanged') preview: VerifiedPreview | undefined = undefined;
  @Prop loading: boolean = false;
  @Prop failure: string = '';
  @Prop foreground: boolean = true;
  @Prop contentWidth: number = 620;
  @Prop contentHeight: number = 320;
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#81798F';
  @Prop accent: string = '#7662BA';
  @Prop line: string = '#227662BA';
  @Prop family: string = 'HarmonyOS Sans';
  @Prop locale: string = 'zh';
  @State private content: DocxPageView | undefined = undefined;
  @State private index: number = 0;
  @State private reading: boolean = false;
  @State private readFailed: boolean = false;
  @State private copyStatus: string = '';
  private offsets: number[] = [0];
  private scroller: Scroller = new Scroller();
  private alive: boolean = false;
  private generation: number = 0;
  private copyText: string = '';

  aboutToAppear(): void { this.alive = true; this.documentChanged(); }
  aboutToDisappear(): void { this.alive = false; this.generation++; }

  private t(key: string): string { return uiText(key, this.locale); }

  private documentChanged(): void {
    this.generation++;
    this.index = 0; this.offsets = [0]; this.content = undefined;
    this.reading = false; this.readFailed = false; this.copyStatus = ''; this.copyText = '';
    if (this.alive && this.preview) { this.show(0, 0); }
  }

  private async show(index: number, offset: number): Promise<void> {
    const file = this.preview;
    if (!this.alive || !file || this.reading) { return; }
    const generation = this.generation;
    this.reading = true; this.readFailed = false; this.copyStatus = '';
    try {
      const view = await readAttachmentDocx(file, offset);
      if (!this.alive || this.generation !== generation) { return; }
      const hadContent = !!this.content;
      this.offsets[index] = offset;
      this.copyText = docxPageText(view.document);
      this.index = index; this.content = view;
      if (hadContent) {
        try { this.scroller.scrollTo({ xOffset: 0, yOffset: 0 }); } catch (_) {}
      }
    } catch (_) {
      if (this.alive && this.generation === generation) { this.readFailed = true; }
    } finally {
      if (this.alive && this.generation === generation) { this.reading = false; }
    }
  }

  private canAct(): boolean { return this.alive && this.foreground && !this.reading && !!this.content; }

  private previous(): void {
    if (this.canAct() && this.index > 0) { this.show(this.index - 1, this.offsets[this.index - 1]); }
  }

  private next(): void {
    const offset = this.content?.nextOffset;
    if (this.canAct() && offset !== undefined && offset !== null) { this.show(this.index + 1, offset); }
  }

  private copy(): void {
    if (this.canAct() && this.copyText.trim()) {
      this.copyStatus = writeLocalPlainText(this.copyText) ? '已复制' : '复制失败';
    }
  }

  @Builder
  private Controls() {
    Row({ space: 8 }) {
      if (this.index > 0 || (this.content && this.content.nextOffset !== null)) {
        Button('‹', { type: ButtonType.Normal }).width(40).height(34).padding(0)
          .fontSize(22).fontColor(this.accent).backgroundColor(Color.Transparent)
          .accessibilityText(this.t('上一页')).id('attachment-docx-previous')
          .enabled(this.canAct() && this.index > 0).onClick((): void => this.previous())
        Text((this.index + 1).toString()).fontFamily(this.family).fontSize(12).fontColor(this.muted).id('attachment-docx-page')
        Button('›', { type: ButtonType.Normal }).width(40).height(34).padding(0)
          .fontSize(22).fontColor(this.accent).backgroundColor(Color.Transparent)
          .accessibilityText(this.t('下一页')).id('attachment-docx-next')
          .enabled(this.canAct() && this.content?.nextOffset !== null).onClick((): void => this.next())
      }
      if (this.content && this.copyText.trim()) {
        Button(this.t(this.copyStatus || '复制本页文字'), { type: ButtonType.Normal }).height(34)
          .fontFamily(this.family).fontSize(12).fontColor(this.accent).backgroundColor(Color.Transparent)
          .id('attachment-docx-copy').enabled(this.canAct()).onClick((): void => this.copy())
      }
    }.height(40)
  }

  @Builder
  private ReadFailure(inline: boolean) {
    Text(!inline && this.failure ? this.failure : this.t('暂时无法读取 Word 文档。'))
      .fontFamily(this.family).fontSize(inline ? 12 : 13).fontColor(this.muted)
      .width(inline ? '100%' : undefined).textAlign(inline ? TextAlign.Start : TextAlign.Center).id('attachment-docx-error')
  }

  @Builder
  private Body() {
    Scroll(this.scroller) {
      Column({ space: 8 }) {
        if (this.readFailed) {
          this.ReadFailure(true)
        }
        if (this.copyText.trim() || this.content!.images.length > 0) {
          MarkdownPreview({ document: this.content!.document, attachments: this.content!.attachments, images: this.content!.images,
            ink: this.ink, muted: this.muted, accent: this.accent, line: this.line, family: this.family, locale: this.locale,
            selectionEnabled: this.foreground && !this.reading })
        } else {
          Text(this.t('文档没有可预览内容。')).fontFamily(this.family).fontSize(13).fontColor(this.muted).width('100%')
        }
        if (this.content!.omitted) {
          Text(this.t('部分文档内容无法显示。')).fontFamily(this.family).fontSize(11).fontColor(this.muted).width('100%')
            .id('attachment-docx-partial')
        }
      }.width('100%').padding({ left: 12, right: 12, bottom: 8 }).alignItems(HorizontalAlign.Start)
    }.height(this.contentHeight).width(this.contentWidth).align(Alignment.TopStart).id('attachment-docx-scroll')
  }

  build() {
    Column() {
      if (this.content) {
        this.Body()
      } else {
        Stack() {
          if (this.failure || this.readFailed) {
            Column({ space: 8 }) {
              this.ReadFailure(false)
              if (this.readFailed) {
                Button(this.t('重试'), { type: ButtonType.Normal }).fontSize(12).fontColor(this.accent)
                  .backgroundColor(Color.Transparent).id('attachment-docx-retry')
                  .enabled(this.foreground).onClick((): void => { this.show(0, 0); })
              }
            }.padding(20)
          } else if (this.loading || this.reading || !this.preview) {
            LoadingProgress().width(32).height(32).color(this.accent).id('attachment-docx-loading')
          }
        }.width(this.contentWidth).height(this.contentHeight)
      }
      this.Controls()
    }.width(this.contentWidth).id('attachment-docx-preview')
  }
}
