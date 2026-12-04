import { SelectionContainer, SelectionContainerAttribute, SelectionContainerController,
  SelectionContainerTextJoinStyle } from '@kit.ArkUI';
import { MarkdownDoc, MarkdownBlock, MarkdownQuote, MarkdownSection, MarkdownRun, MarkdownRow, MarkdownAttachment,
  markdownRunGroups, markdownSections, markdownTableColumns, resolveMarkdownImage } from '../model/Markdown';
import { VerifiedImageView } from '../model/VerifiedImages';
import { alpha } from '../model/Appearance';
import { uiText } from '../model/UiStrings';

@Component
export struct MarkdownPreview {
  @Prop @Watch('documentChanged') document: MarkdownDoc = new MarkdownDoc();
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#81798F';
  @Prop accent: string = '#7662BA';
  @Prop line: string = '#227662BA';
  @Prop family: string = 'HarmonyOS Sans';
  @Prop locale: string = 'zh';
  @Prop @Watch('selectionVisibilityChanged') selectionEnabled: boolean = true;
  openLink: (href: string) => void = (): void => {};
  @Prop attachments: MarkdownAttachment[] = [];
  @Prop images: VerifiedImageView[] = [];
  openImage: (id: string) => void = (): void => {};
  retryImage: (id: string) => void = (): void => {};
  imageError: (id: string, path: string) => void = (): void => {};
  @State requestedImages: string[] = [];
  @State failedImages: string[] = [];
  @State tableWidths: number[] = [];
  @State private sections: MarkdownSection[] = [];
  private imageEpoch: number = 0;
  private selection: SelectionContainerController = new SelectionContainerController();

  aboutToAppear(): void { this.sections = markdownSections(this.document); }

  aboutToDisappear(): void { this.selection.clearTextSelection(); }

  private documentChanged(): void {
    this.selection.clearTextSelection();
    this.imageEpoch++;
    this.sections = markdownSections(this.document);
    this.requestedImages = [];
    this.failedImages = [];
    this.tableWidths = [];
  }

  private selectionVisibilityChanged(): void {
    if (!this.selectionEnabled) { this.selection.clearTextSelection(); }
  }

  private imageFailure(run: MarkdownRun, epoch: number): () => void {
    return (): void => {
      if (epoch === this.imageEpoch && this.requestedImages.includes(run.href)) { this.failedImages = this.failedImages.concat([run.href]); }
    };
  }
  private canLoadImage(run: MarkdownRun): boolean { return resolveMarkdownImage(run.href, this.attachments).kind === 'remote'; }
  private attachmentId(run: MarkdownRun): string { return resolveMarkdownImage(run.href, this.attachments).attachment_id; }
  private imageView(run: MarkdownRun): VerifiedImageView | undefined {
    return this.images.find((value: VerifiedImageView): boolean => value.id === this.attachmentId(run));
  }
  private localImageFailure(id: string, path: string): () => void { return (): void => this.imageError(id, path); }
  private blockFontSize(block: MarkdownBlock): number { return block.kind === 'heading' ? [25, 21, 18, 16, 14, 13][Math.max(0, Math.min(5, block.level - 1))] : 13; }
  private cellAlign(value: string): TextAlign { return value === 'right' ? TextAlign.End : value === 'center' ? TextAlign.Center : TextAlign.Start; }
  private measureTable(index: number, area: Area): void {
    const width = Math.floor(Number(area.width));
    if (width <= 0 || !Number.isFinite(width) || this.tableWidths[index] === width) { return; }
    const widths = this.tableWidths.slice();
    widths[index] = width; this.tableWidths = widths;
  }

  @Builder
  Runs(runs: MarkdownRun[], size: number = 13, strong: boolean = false, alignment: TextAlign = TextAlign.Start) {
    Text() {
      ForEach(runs, (run: MarkdownRun) => {
        Span(run.text)
          .fontFamily(run.code ? 'monospace' : this.family).fontSize(run.code ? 12 : size)
          .fontWeight(run.bold || strong ? FontWeight.Bold : FontWeight.Normal)
          .fontStyle(run.italic ? FontStyle.Italic : FontStyle.Normal)
          .fontColor(run.href.length > 0 || run.code ? this.accent : this.ink)
          .textBackgroundStyle({ color: run.code ? alpha(this.ink, .045) : Color.Transparent, radius: 3 })
          .decoration({ type: run.strike ? TextDecorationType.LineThrough : run.href ? TextDecorationType.Underline : TextDecorationType.None })
          .onClick(() => { if (run.href && !run.href.startsWith('attachment:')) { this.openLink(run.href); } })
      })
    }.fontSize(size).lineHeight(size * 1.8).width('100%').textAlign(alignment)
  }
  @Builder
  ImageRun(run: MarkdownRun) {
    if (this.attachmentId(run)) {
      if (this.imageView(run)?.phase === 'ready') {
        ForEach([this.imageView(run)!], (view: VerifiedImageView) => {
          Image(view.uri).objectFit(ImageFit.Contain).constraintSize({ maxHeight: 300 }).width('100%')
            .accessibilityText(run.text || this.t('图片')).id('markdown-attachment-image:' + view.id)
            .onError(this.localImageFailure(view.id, view.path)).onClick(() => this.openImage(view.id))
        }, (view: VerifiedImageView): string => view.path)
      } else {
        Button(this.imageView(run)?.phase === 'failed' ? this.t('图片读取失败') + ' · ' + (run.text || this.t('图片')) :
          this.imageView(run) ? this.t('正在读取图片…') : this.t('图片未导入') + ' · ' + (run.text || this.t('图片')), { type: ButtonType.Normal })
          .fontSize(12).fontColor(this.muted).backgroundColor(Color.Transparent).padding(10).borderRadius(8)
          .id('markdown-attachment-status:' + this.attachmentId(run))
          .enabled(this.imageView(run)?.phase === 'failed').onClick(() => this.retryImage(this.attachmentId(run)))
        if (this.imageView(run)?.error) {
          Text(this.imageView(run)!.error).fontSize(11).fontColor(this.muted).copyOption(CopyOptions.None)
        }
      }
    } else if (this.canLoadImage(run) && this.requestedImages.includes(run.href) && !this.failedImages.includes(run.href)) {
      Image(resolveMarkdownImage(run.href, this.attachments).href).objectFit(ImageFit.Contain).constraintSize({ maxHeight: 220 }).width('100%')
        .accessibilityText(run.text || this.t('图片'))
        .onError(this.imageFailure(run, this.imageEpoch))
    } else {
      Button(this.failedImages.includes(run.href) ? this.t('图片读取失败') : this.canLoadImage(run) ? this.t('读取图片') + ' · ' + (run.text || this.t('图片')) : this.t('图片未导入') + ' · ' + (run.text || this.t('图片')), { type: ButtonType.Normal })
        .fontSize(12).fontColor(this.muted).backgroundColor(Color.Transparent).border({ width: 1, color: this.line })
        .padding(10).borderRadius(8).enabled(this.canLoadImage(run) && !this.failedImages.includes(run.href))
        .onClick(() => { if (this.canLoadImage(run)) { this.requestedImages = this.requestedImages.concat([run.href]); } })
    }
  }
  @Builder
  Content(runs: MarkdownRun[], size: number, strong: boolean, alignment: TextAlign = TextAlign.Start) {
    ForEach(markdownRunGroups(runs), (group: MarkdownRun[]) => {
      if (group[0].image) { this.ImageRun(group[0]) }
      else { this.Runs(group, size, strong, alignment) }
    })
  }
  @Builder
  Table(block: MarkdownBlock, index: number, columns: number[]) {
    if (columns.length > 0) {
      Scroll() {
        Column() {
          ForEach(block.rows, (row: MarkdownRow, rowIndex: number) => {
            Flex({ alignItems: ItemAlign.Stretch }) {
              ForEach(columns, (column: number) => {
                Column({ space: 8 }) {
                  this.Content(row.cells[column]?.runs ?? [], 13, row.header, this.cellAlign(block.alignments[column]))
                }.layoutWeight(1).padding(9).alignItems(HorizontalAlign.Start).justifyContent(FlexAlign.Center)
                  .border({ width: { right: 1, bottom: 1 }, color: this.line })
                  .id('markdown-table-cell:' + rowIndex.toString() + ':' + column.toString())
              }, (column: number): string => column.toString())
            }.width('100%').id('markdown-table-row:' + rowIndex.toString())
          })
        }.alignItems(HorizontalAlign.Start)
          .width(Math.max(this.tableWidths[index] ?? 0, columns.length * 96 + 1))
          .border({ width: { top: 1, left: 1 }, color: this.line })
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').id('markdown-table')
        .onAreaChange((_, area: Area) => this.measureTable(index, area))
    }
  }
  private t(text: string): string { return uiText(text, this.locale); }
  @Builder
  private ListMarker(marker: string, indent: number) {
    if (marker.length > 0) {
      Text(marker).fontSize(13).fontColor(this.ink).width(30).padding({ top: 2 }).copyOption(CopyOptions.None)
    } else if (indent > 0) {
      Blank().width(30)
    }
  }
  @Builder
  private Block(block: MarkdownBlock, index: number, indent: number, legacyQuote: number) {
    Row({ space: 8 }) {
      this.ListMarker(block.marker, indent)
      Column({ space: 8 }) {
        if (block.kind === 'rule') { Divider().color(this.line).margin({ top: 6, bottom: 6 }) }
        else if (block.kind === 'table') { this.Table(block, index, markdownTableColumns(block)) }
        else if (block.kind === 'code') {
          if (block.language) { Text(block.language).fontSize(10).fontColor(this.muted).copyOption(CopyOptions.None) }
          Scroll() {
            Text(block.runs.map((run: MarkdownRun) => run.text).join('')).fontFamily('monospace').fontSize(12)
              .fontColor(this.accent).lineHeight(20).width(LayoutPolicy.wrapContent)
              .id('markdown-code-text:' + index.toString())
          }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Auto).scrollBarColor(this.line)
            .width('100%').height(LayoutPolicy.wrapContent).id('markdown-code-scroll:' + index.toString())
        } else { this.Content(block.runs, this.blockFontSize(block), block.kind === 'heading') }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        .padding(block.kind === 'code' || legacyQuote > 0 ? 12 : 0)
        .backgroundColor(block.kind === 'code' ? alpha(this.ink, .045) : legacyQuote > 0 ? alpha(this.accent, .065) : Color.Transparent)
        .borderRadius(block.kind === 'code' ? 12 : 0)
        .border({ width: { left: legacyQuote > 0 ? 3 : 0 }, color: this.accent })
    }.width('100%').alignItems(VerticalAlign.Top).padding({ left: indent * 16 + Math.max(0, legacyQuote - 1) * 12 })
      .id('markdown-block:' + index.toString() + ':' + block.kind)
  }
  @Builder
  private Quote(section: MarkdownSection, quote: MarkdownQuote, indent: number, depth: number) {
    Row({ space: 8 }) {
      this.ListMarker(quote.marker, indent)
      Column({ space: 12 }) {
        ForEach(section.children, (child: MarkdownSection) => {
          this.Section(child, quote.indent, depth + 1)
        }, (child: MarkdownSection): string => (child.quote ? 'quote:' : 'block:') + child.index)
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        .padding({ left: depth < 4 ? 12 : 4, right: depth < 4 ? 12 : 0, top: 4, bottom: 4 })
        .backgroundColor(alpha(this.accent, .065)).border({ width: { left: 3 }, color: this.accent })
        .id('markdown-quote:' + section.index.toString())
    }.width('100%').alignItems(VerticalAlign.Top).padding({ left: indent * 16 })
  }
  @Builder
  private Section(section: MarkdownSection, inheritedIndent: number, depth: number) {
    if (section.quote) {
      this.Quote(section, section.quote, Math.max(0, section.quote.indent - inheritedIndent), depth)
    } else if (section.block) {
      this.Block(section.block, section.index,
        Math.max(0, section.block.indent - inheritedIndent), Math.max(0, section.block.quote - depth))
    }
  }

  build() {
    SelectionContainer({ controller: this.selection }) {
      Column({ space: 12 }) {
        ForEach(this.sections, (section: MarkdownSection) => {
          this.Section(section, 0, 0)
        }, (section: MarkdownSection): string => this.imageEpoch + ':' + (section.quote ? 'quote:' : 'block:') + section.index)
      }.alignItems(HorizontalAlign.Start).width('100%')
    }.width('100%').id('markdown-selection')
      .copyOption(this.selectionEnabled ? CopyOptions.LocalDevice : CopyOptions.None)
      .textJoinStyle(SelectionContainerTextJoinStyle.NEWLINE)
      .caretColor(this.accent).selectedBackgroundColor(alpha(this.accent, .22))
      .onWillCopy((): boolean => this.selectionEnabled)
  }
}
