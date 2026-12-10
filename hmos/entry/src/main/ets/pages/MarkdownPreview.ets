import { SelectionContainer, SelectionContainerAttribute, SelectionContainerController,
  SelectionContainerTextJoinStyle } from '@kit.ArkUI';
import { MarkdownDoc, MarkdownBlock, MarkdownQuote, MarkdownSection, MarkdownRun, MarkdownRow, MarkdownAttachment,
  MarkdownCellLayout, markdownRunGroups, markdownSections, markdownTableCells, markdownTableColumns, resolveMarkdownImage } from '../model/Markdown';
import { VerifiedImageView } from '../model/VerifiedImages';
import { alpha } from '../model/Appearance';
import { uiText } from '../model/UiStrings';

const listMarkerWidth: number = 24;
const listMarkerPadding: number = 4;
const listItemGutter: number = listMarkerWidth + listMarkerPadding;
const blockSpacing: number = 8;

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
  @State private layoutWidth: number = 320;
  @State private deepestList: number = 1;
  private imageEpoch: number = 0;
  private selection: SelectionContainerController = new SelectionContainerController();

  aboutToAppear(): void { this.updateSections(); }

  aboutToDisappear(): void { this.selection.clearTextSelection(); }

  private documentChanged(): void {
    this.selection.clearTextSelection();
    this.imageEpoch++;
    this.updateSections();
    this.requestedImages = [];
    this.failedImages = [];
    this.tableWidths = [];
  }

  private updateSections(): void {
    this.deepestList = Math.max(
      this.document.blocks.reduce((depth: number, block: MarkdownBlock): number => Math.max(depth, block.indent), 1),
      this.document.quotes?.reduce((depth: number, quote: MarkdownQuote): number => Math.max(depth, quote.indent), 1) ?? 1);
    this.sections = markdownSections(this.document);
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
          .decoration({ type: run.strike ? TextDecorationType.LineThrough : run.href || run.underline ?
            TextDecorationType.Underline : TextDecorationType.None })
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
              ForEach(markdownTableCells(row, columns.length), (cell: MarkdownCellLayout) => {
                Column({ space: 8 }) {
                  this.Content(cell.runs, 13, row.header, this.cellAlign(block.alignments[cell.column]))
                }.layoutWeight(cell.span).padding(9).alignItems(HorizontalAlign.Start).justifyContent(FlexAlign.Center)
                  .border({ width: { right: 1, bottom: 1 }, color: this.line })
                  .id('markdown-table-cell:' + rowIndex.toString() + ':' + cell.column.toString())
              }, (cell: MarkdownCellLayout): string => cell.column.toString())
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
  private measureLayout(area: Area): void {
    const width = Math.floor(Number(area.width));
    if (Number.isFinite(width) && width > 0 && width !== this.layoutWidth) { this.layoutWidth = width; }
  }
  private listInset(indent: number): number {
    // Fit deep lists in the editor's reading pane while preserving a separate level for every nested list.
    const available = Math.max(0, this.layoutWidth / 2 - listItemGutter);
    const step = Math.min(listItemGutter, available / Math.max(1, this.deepestList - 1));
    return Math.max(0, indent - 1) * step;
  }
  @Builder
  private ListMarker(marker: string, indent: number) {
    if (marker === '☑' || marker === '☐') {
      Text(String.fromCodePoint(marker === '☑' ? 0xe157 : 0xe158))
        .fontFamily('MorrowIcons').fontSize(14).lineHeight(23.4).fontColor(this.accent).width(listItemGutter)
        .padding({ right: listMarkerPadding }).textAlign(TextAlign.Center)
        .accessibilityText(marker).copyOption(CopyOptions.None)
    } else if (marker.length > 0) {
      Text(marker).fontSize(13).fontFamily(this.family).lineHeight(23.4).width(listItemGutter)
        .fontColor(this.ink).padding({ right: listMarkerPadding })
        .textAlign(marker.endsWith('.') ? TextAlign.End : TextAlign.Center).copyOption(CopyOptions.None)
    } else if (indent > 0) {
      Blank().width(listItemGutter)
    }
  }
  @Builder
  private Block(block: MarkdownBlock, index: number, indent: number, legacyQuote: number) {
    Row() {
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
            .width('100%').height(LayoutPolicy.wrapContent).align(Alignment.TopStart).id('markdown-code-scroll:' + index.toString())
        } else { this.Content(block.runs, this.blockFontSize(block), block.kind === 'heading', this.cellAlign(block.alignments[0])) }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        .padding(block.kind === 'code' ? 8 : legacyQuote > 0 ? 12 : 0)
        .backgroundColor(block.kind === 'code' ? alpha(this.ink, .045) : legacyQuote > 0 ? alpha(this.accent, .065) : Color.Transparent)
        .borderRadius(block.kind === 'code' ? 12 : 0)
        .border({ width: { left: legacyQuote > 0 ? 3 : 0 }, color: this.accent })
    }.width('100%').alignItems(VerticalAlign.Top).padding({ left: this.listInset(indent) + Math.max(0, legacyQuote - 1) * 12 })
      .id('markdown-block:' + index.toString() + ':' + block.kind)
  }
  @Builder
  private Quote(section: MarkdownSection, quote: MarkdownQuote, indent: number, depth: number) {
    Row() {
      this.ListMarker(quote.marker, indent)
      Column({ space: blockSpacing }) {
        ForEach(section.children, (child: MarkdownSection) => {
          this.Section(child, quote.indent, depth + 1)
        }, (child: MarkdownSection): string => (child.quote ? 'quote:' : 'block:') + child.index)
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        .padding({ left: depth < 4 ? 12 : 4, right: depth < 4 ? 12 : 0, top: 4, bottom: 4 })
        .backgroundColor(alpha(this.accent, .065)).border({ width: { left: 3 }, color: this.accent })
        .id('markdown-quote:' + section.index.toString())
    }.width('100%').alignItems(VerticalAlign.Top).padding({ left: this.listInset(indent) })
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
      Column({ space: blockSpacing }) {
        ForEach(this.sections, (section: MarkdownSection) => {
          this.Section(section, 0, 0)
        }, (section: MarkdownSection): string => this.imageEpoch + ':' + (section.quote ? 'quote:' : 'block:') + section.index)
      }.alignItems(HorizontalAlign.Start).width('100%')
    }.width('100%').id('markdown-selection')
      .onAreaChange((_, area: Area) => this.measureLayout(area))
      .copyOption(this.selectionEnabled ? CopyOptions.LocalDevice : CopyOptions.None)
      .textJoinStyle(SelectionContainerTextJoinStyle.NEWLINE)
      .caretColor(this.accent).selectedBackgroundColor(alpha(this.accent, .22))
      .onWillCopy((): boolean => this.selectionEnabled)
  }
}
