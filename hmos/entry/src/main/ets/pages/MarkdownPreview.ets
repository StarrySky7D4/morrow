import { SelectionContainer, SelectionContainerAttribute, SelectionContainerController,
  SelectionContainerTextJoinStyle } from '@kit.ArkUI';
import { MarkdownDoc, MarkdownBlock, MarkdownQuote, MarkdownSection, MarkdownRun, MarkdownRow, MarkdownAttachment,
  MarkdownCellLayout, markdownRunGroups, markdownSections, markdownTableCells, markdownTableColumns, resolveMarkdownImage } from '../model/Markdown';
import { MarkdownTextStyle, markdownBlockStyle, markdownBody, markdownCellAlignment, markdownCellPadding, markdownCode,
  markdownCodeText, markdownImageOfferInsets, markdownTableHead, markdownTableWidth } from '../model/MarkdownPreviewStyle';
import { VerifiedImageView } from '../model/VerifiedImages';
import { alpha } from '../model/Appearance';
import { uiText } from '../model/UiStrings';

const listMarkerWidth: number = 24;
const listMarkerPadding: number = 4;
const listItemGutter: number = listMarkerWidth + listMarkerPadding;
const blockSpacing: number = 8;

@Component
struct MarkdownLinkedImage {
  @Prop @Watch('resetSource') href: string = '';
  @Prop alt: string = '';
  @Prop alignment: TextAlign = TextAlign.Start;
  @Prop locale: string = 'zh';
  @Prop family: string = 'HarmonyOS Sans';
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#81798F';
  @Prop accent: string = '#7662BA';
  @Prop line: string = '#227662BA';
  @State private phase: string = 'idle';
  @State private availableWidth: number = 0;
  private sourceGeneration: number = 0;

  aboutToDisappear(): void { this.sourceGeneration++; }

  private resetSource(): void {
    this.sourceGeneration++;
    this.phase = 'idle';
  }

  private load(): void {
    if (this.href && this.phase === 'idle') { this.phase = 'requested'; }
  }

  private fail(generation: number): () => void {
    return (): void => {
      if (generation === this.sourceGeneration && this.phase === 'requested') { this.phase = 'failed'; }
    };
  }

  private imageName(): string { return this.alt || uiText('图片', this.locale); }
  private caption(template: string): string {
    return uiText(template, this.locale).replace('{name}', (): string => this.imageName());
  }

  private offerCaption(): string { return this.caption(this.href ? '加载图片 · {name}' : '{name}（图片未导入）'); }

  private offerWidth(): number {
    const context = this.getUIContext();
    const textWidth = context.getMeasureUtils().measureText({
      textContent: this.offerCaption(), fontSize: 13, fontFamily: this.family
    });
    const naturalWidth = Math.ceil(context.px2vp(textWidth)) + markdownImageOfferInsets;
    return this.availableWidth > 0 ? Math.min(this.availableWidth, naturalWidth) : naturalWidth;
  }

  build() {
    if (this.phase === 'failed') {
      Text(this.caption('图片无法加载：{name}')).id('markdown-linked-image-error')
        .fontFamily(this.family).fontColor(this.ink).fontSize(13).width('100%').textAlign(this.alignment)
    } else if (this.phase === 'requested') {
      Image(this.href).width('100%').height(220).objectFit(ImageFit.Contain).id('markdown-linked-image')
        .accessibilityText(this.imageName()).onError(this.fail(this.sourceGeneration))
    } else {
      Column() {
        Button({ type: ButtonType.Normal }) {
          Row({ space: 6 }) {
            Text(String.fromCodePoint(0xf120)).fontFamily('MorrowIcons').fontSize(17).width(18)
              .fontColor(this.href ? this.accent : this.muted).copyOption(CopyOptions.None)
              .hitTestBehavior(HitTestMode.None)
            Text(this.offerCaption()).fontFamily(this.family).fontSize(13).wordBreak(WordBreak.BREAK_WORD)
              .fontColor(this.href ? this.accent : this.muted).layoutWeight(1)
              .copyOption(CopyOptions.None).hitTestBehavior(HitTestMode.None)
          }.width('100%').hitTestBehavior(HitTestMode.None)
        }.id('markdown-linked-image-load').backgroundColor(Color.Transparent)
          .width(this.offerWidth()).constraintSize({ maxWidth: '100%' }).height(LayoutPolicy.wrapContent)
          .padding({ left: 12, right: 12, top: 8, bottom: 8 }).borderRadius(20)
          .border({ width: 1, color: this.line }).enabled(!!this.href)
          .accessibilityText(this.offerCaption()).onClick(() => this.load())
      }.width('100%').alignItems(this.alignment === TextAlign.End ? HorizontalAlign.End :
        this.alignment === TextAlign.Center ? HorizontalAlign.Center : HorizontalAlign.Start)
        .onAreaChange((_, area: Area) => {
          const width = Math.floor(Number(area.width));
          if (width > 0 && this.availableWidth !== width) { this.availableWidth = width; }
        })
    }
  }
}

// A new draft generation requires a fresh read. Keep only the measured height
// of this occurrence while the old lease is released and the next image loads.
@Component
struct MarkdownPinnedImage {
  @Prop view: VerifiedImageView | undefined = undefined;
  @Prop assetId: string = '';
  @Prop label: string = '';
  @Prop locale: string = 'zh';
  @Prop muted: string = '#81798F';
  openImage: (id: string) => void = (): void => {};
  retryImage: (id: string) => void = (): void => {};
  imageError: (id: string, path: string) => void = (): void => {};
  @State private measuredId: string = '';
  @State private measuredHeight: number = 0;

  private remember(view: VerifiedImageView, height: number): void {
    if (this.view?.phase !== 'ready' || view.id !== this.view.id || view.path !== this.view.path ||
      !Number.isFinite(height) || height <= 0) { return; }
    this.measuredId = view.id;
    this.measuredHeight = Math.min(height, 300);
  }
  private reserved(): number {
    return this.view && this.view.id === this.measuredId && this.view.phase !== 'failed' ? this.measuredHeight : 0;
  }
  build() {
    Column() {
      if (this.view?.phase === 'ready') {
        ForEach([this.view!], (image: VerifiedImageView) => {
          Image(image.uri).objectFit(ImageFit.Contain).constraintSize({ maxHeight: 300 }).width('100%')
            .accessibilityText(this.label).id('markdown-attachment-image:' + image.id)
            .onAreaChange((_, area: Area): void => this.remember(image, Number(area.height)))
            .onError(() => this.imageError(image.id, image.path)).onClick(() => this.openImage(image.id))
        }, (image: VerifiedImageView): string => image.path)
      } else {
        Button(this.view?.phase === 'failed' ? uiText('图片读取失败', this.locale) + ' · ' + this.label :
          this.view ? uiText('正在读取图片…', this.locale) : uiText('图片未导入', this.locale) + ' · ' + this.label,
          { type: ButtonType.Normal })
          .fontSize(12).fontColor(this.muted).backgroundColor(Color.Transparent).padding(10).borderRadius(8)
          .id('markdown-attachment-status:' + this.assetId)
          .enabled(this.view?.phase === 'failed').onClick(() => { if (this.view) { this.retryImage(this.view.id); } })
        if (this.view?.error) {
          Text(this.view.error).fontSize(11).fontColor(this.muted).copyOption(CopyOptions.None)
        }
      }
    }.width('100%').constraintSize({ minHeight: this.reserved() }).justifyContent(FlexAlign.Center)
  }
}

@Component
export struct MarkdownPreview {
  @Prop @Watch('documentChanged') document: MarkdownDoc = new MarkdownDoc();
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#81798F';
  @Prop accent: string = '#7662BA';
  @Prop line: string = '#227662BA';
  @Prop family: string = 'HarmonyOS Sans';
  @Prop locale: string = 'zh';
  @Prop codeRadius: number = 12;
  @Prop @Watch('selectionVisibilityChanged') selectionEnabled: boolean = true;
  openLink: (href: string) => void = (): void => {};
  @Prop attachments: MarkdownAttachment[] = [];
  @Prop images: VerifiedImageView[] = [];
  openImage: (id: string) => void = (): void => {};
  retryImage: (id: string) => void = (): void => {};
  imageError: (id: string, path: string) => void = (): void => {};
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

  private remoteImageHref(run: MarkdownRun): string {
    const resolved = resolveMarkdownImage(run.href, this.attachments);
    return resolved.kind === 'remote' ? resolved.href : '';
  }
  private attachmentId(run: MarkdownRun): string { return resolveMarkdownImage(run.href, this.attachments).attachment_id; }
  private imageView(run: MarkdownRun): VerifiedImageView | undefined {
    return this.images.find((value: VerifiedImageView): boolean => value.id === this.attachmentId(run));
  }
  private cellAlign(value: string): TextAlign { return value === 'right' ? TextAlign.End : value === 'center' ? TextAlign.Center : TextAlign.Start; }
  private measureTable(index: number, area: Area): void {
    const width = Math.floor(Number(area.width));
    if (width <= 0 || !Number.isFinite(width) || this.tableWidths[index] === width) { return; }
    const widths = this.tableWidths.slice();
    widths[index] = width; this.tableWidths = widths;
  }
  private tableWidth(block: MarkdownBlock, columns: number, width: number): number {
    const context = this.getUIContext();
    return markdownTableWidth(block, columns, width, context.px2vp(context.fp2px(markdownBody.size)));
  }

  @Builder
  Runs(runs: MarkdownRun[], style: MarkdownTextStyle, alignment: TextAlign) {
    Text() {
      ForEach(runs, (run: MarkdownRun) => {
        Span(run.text)
          .fontFamily(run.code ? 'monospace' : this.family).fontSize(run.code ? markdownCode.size : style.size)
          .fontWeight(run.bold ? 700 : run.code ? markdownCode.weight : style.weight)
          .letterSpacing(run.code ? markdownCode.letterSpacing : style.letterSpacing)
          .fontStyle(run.italic ? FontStyle.Italic : FontStyle.Normal)
          .fontColor(run.href.length > 0 || run.code ? this.accent : this.ink)
          .decoration({ type: run.strike ? TextDecorationType.LineThrough : run.href || run.underline ?
            TextDecorationType.Underline : TextDecorationType.None })
          .onClick(() => { if (run.href && !run.href.startsWith('attachment:')) { this.openLink(run.href); } })
      })
    }.fontSize(style.size).lineHeight(style.lineHeight).width('100%').textAlign(alignment).wordBreak(WordBreak.BREAK_WORD)
  }
  @Builder
  ImageRun(run: MarkdownRun, alignment: TextAlign) {
    if (this.attachmentId(run)) {
      MarkdownPinnedImage({ view: this.imageView(run), assetId: this.attachmentId(run),
        label: run.text || this.t('图片'), locale: this.locale, muted: this.muted,
        openImage: this.openImage, retryImage: this.retryImage, imageError: this.imageError })
    } else {
      MarkdownLinkedImage({ href: this.remoteImageHref(run), alt: run.text, alignment: alignment, locale: this.locale, family: this.family,
        ink: this.ink, muted: this.muted, accent: this.accent, line: this.line })
    }
  }
  @Builder
  Content(runs: MarkdownRun[], style: MarkdownTextStyle, alignment: TextAlign) {
    ForEach(markdownRunGroups(runs), (group: MarkdownRun[]) => {
      if (group[0].image) { this.ImageRun(group[0], alignment) }
      else { this.Runs(group, style, alignment) }
    }, (_group: MarkdownRun[], index: number): string => index.toString())
  }
  @Builder
  Table(block: MarkdownBlock, index: number, columns: number[]) {
    if (columns.length > 0) {
      Scroll() {
        Column() {
          ForEach(block.rows, (row: MarkdownRow, rowIndex: number) => {
            Flex({ alignItems: ItemAlign.Stretch }) {
              ForEach(markdownTableCells(row, columns.length), (cell: MarkdownCellLayout) => {
                Column({ space: blockSpacing }) {
                  this.Content(cell.runs, row.header ? markdownTableHead : markdownBody,
                    this.cellAlign(markdownCellAlignment(block.alignments[cell.column], row.header)))
                }.layoutWeight(cell.span).padding(markdownCellPadding).alignItems(HorizontalAlign.Start).justifyContent(FlexAlign.Center)
                  .constraintSize({ minHeight: markdownBody.lineHeight + 2 * markdownCellPadding + 1 })
                  .border({ width: { right: 1, bottom: 1 }, color: this.line })
                  .id('markdown-table-cell:' + rowIndex.toString() + ':' + cell.column.toString())
              }, (cell: MarkdownCellLayout): string => cell.column.toString())
            }.width('100%').id('markdown-table-row:' + rowIndex.toString())
          })
        }.alignItems(HorizontalAlign.Start)
          .width(this.tableWidth(block, columns.length, this.tableWidths[index] ?? 0))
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
  private quotePadding(depth: number): Padding {
    return { left: depth < 4 ? 12 : 4, right: depth < 4 ? 12 : 0, top: 4, bottom: 4 };
  }
  @Builder
  private ListMarker(marker: string, indent: number, lineHeight: number) {
    if (marker === '☑' || marker === '☐') {
      Text(String.fromCodePoint(marker === '☑' ? 0xe157 : 0xe158))
        .fontFamily('MorrowIcons').fontSize(14).lineHeight(lineHeight).fontColor(this.accent).width(listItemGutter)
        .padding({ right: listMarkerPadding }).textAlign(TextAlign.Center)
        .accessibilityText(marker).copyOption(CopyOptions.None)
    } else if (marker.length > 0) {
      Text(marker).fontSize(markdownBody.size).fontFamily(this.family).lineHeight(lineHeight).width(listItemGutter)
        .fontColor(this.ink).padding({ right: listMarkerPadding })
        .textAlign(marker.endsWith('.') ? TextAlign.End : TextAlign.Center).copyOption(CopyOptions.None)
    } else if (indent > 0) {
      Blank().width(listItemGutter)
    }
  }
  @Builder
  private Block(block: MarkdownBlock, index: number, indent: number, legacyQuote: number) {
    Row() {
      this.ListMarker(block.marker, indent, markdownBlockStyle(block).lineHeight)
      Column({ space: blockSpacing }) {
        if (block.kind === 'rule') { Divider().color(this.line).strokeWidth(5).id('markdown-rule:' + index.toString()) }
        else if (block.kind === 'table') { this.Table(block, index, markdownTableColumns(block)) }
        else if (block.kind === 'code') {
          Scroll() {
            Text(markdownCodeText(block.runs)).fontFamily('monospace').fontSize(markdownCode.size)
              .fontColor(this.accent).lineHeight(markdownCode.lineHeight).letterSpacing(markdownCode.letterSpacing)
              .width(LayoutPolicy.wrapContent).accessibilityDescription(block.language)
              .id('markdown-code-text:' + index.toString())
          }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Auto).scrollBarColor(this.line)
            .width('100%').height(LayoutPolicy.wrapContent).align(Alignment.TopStart).id('markdown-code-scroll:' + index.toString())
        } else { this.Content(block.runs, markdownBlockStyle(block), this.cellAlign(block.alignments[0])) }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        .padding(block.kind === 'code' ? 8 : legacyQuote > 0 ? this.quotePadding(legacyQuote - 1) : 0)
        .backgroundColor(block.kind === 'code' ? alpha(this.ink, .045) : legacyQuote > 0 ? alpha(this.accent, .065) : Color.Transparent)
        .borderRadius(block.kind === 'code' ? this.codeRadius : 0)
        .border({ width: { left: legacyQuote > 0 ? 3 : 0 }, color: this.accent })
    }.width('100%').alignItems(VerticalAlign.Top).padding({ left: this.listInset(indent) + Math.max(0, legacyQuote - 1) * 12 })
      .id('markdown-block:' + index.toString() + ':' + block.kind)
  }
  @Builder
  private Quote(section: MarkdownSection, quote: MarkdownQuote, indent: number, depth: number) {
    Row() {
      this.ListMarker(quote.marker, indent, markdownBody.lineHeight)
      Column({ space: blockSpacing }) {
        ForEach(section.children, (child: MarkdownSection) => {
          this.Section(child, quote.indent, depth + 1)
        }, (child: MarkdownSection): string => (child.quote ? 'quote:' : 'block:') + child.index)
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        .padding(this.quotePadding(depth))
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
