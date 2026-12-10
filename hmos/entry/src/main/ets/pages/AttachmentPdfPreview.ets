import { SelectionContainer, SelectionContainerAttribute, SelectionContainerTextJoinStyle } from '@kit.ArkUI';
import { VerifiedPreview } from '../model/AttachmentFiles';
import { PdfOpticalText, PdfTextHit, canRecognizePdfText, findOpticalPdfText, pdfSearchHitLimit,
  readAttachmentPdfPage, recognizeAttachmentPdfPage, searchAttachmentPdf } from '../model/CodexAttachment';
import { writeLocalPlainText } from '../model/PlainClipboard';
import { uiText } from '../model/UiStrings';
import { AttachmentImagePreview } from './AttachmentImagePreview';

export const pdfPageControlsHeight: number = 80;
const findBarHeight: number = 44;
const findStatusHeight: number = 32;
const recognizedCachePages: number = 64;

interface MatchedText {
  prefix: string;
  lineBefore: string;
  match: string;
  lineAfter: string;
  suffix: string;
  key: string;
  start: number;
}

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
  @State private pageText: string = '';
  @State private pageTextTruncated: boolean = false;
  @State private rendering: boolean = false;
  @State private readFailed: boolean = false;
  @State private textMode: boolean = false;
  @State private findOpen: boolean = false;
  @State private query: string = '';
  @State private searching: boolean = false;
  @State private searchFinished: boolean = false;
  @State private searchFailed: boolean = false;
  @State private hitListIncomplete: boolean = false;
  @State private scansRemaining: number = 0;
  @State private scanProgress: string = '';
  @State private recognizingPage: boolean = false;
  @State private pageOpticalStatus: string = '';
  @State private hits: PdfTextHit[] = [];
  @State private selectedHit: number = -1;
  @State private copyStatus: string = '';
  private textScroller: Scroller = new Scroller();
  private alive: boolean = false;
  private generation: number = 0;
  private recognizedPages: Map<number, PdfOpticalText> = new Map();
  private scanTextForHits: Map<number, PdfOpticalText> = new Map();

  aboutToAppear(): void { this.alive = true; this.documentChanged(); }
  aboutToDisappear(): void { this.alive = false; this.generation++; }

  private t(key: string): string { return uiText(key, this.locale); }

  private documentChanged(): void {
    this.generation++;
    this.recognizedPages.clear();
    this.page = 0; this.pages = 0; this.pageEntry = '1'; this.pageImage = '';
    this.rendering = false; this.readFailed = false; this.resetPageText();
    this.findOpen = false; this.textMode = false; this.query = ''; this.searching = false; this.clearHits();
    if (this.alive && this.preview) { this.showPage(0); }
  }

  private resetPageText(): void {
    this.pageText = ''; this.pageTextTruncated = false; this.copyStatus = '';
    this.recognizingPage = false; this.pageOpticalStatus = '';
  }

  private canNavigate(): boolean { return this.alive && this.foreground && !this.rendering && !this.searching && this.pages > 0; }

  private active(generation: number): boolean { return this.alive && this.foreground && this.generation === generation; }

  private async showPage(index: number): Promise<void> {
    const pdf = this.preview;
    if (!this.alive || !pdf || this.rendering || index < 0 || index >= Math.max(1, this.pages) ||
      (index === this.page && this.pageImage.length > 0)) { return; }
    const generation = ++this.generation;
    this.rendering = true; this.readFailed = false; this.pageImage = ''; this.resetPageText();
    this.page = index; this.pageEntry = (index + 1).toString();
    try {
      const result = await readAttachmentPdfPage(pdf, index);
      if (!this.alive || this.generation !== generation) { return; }
      this.pages = result.pages; this.pageImage = result.image;
      this.pageText = result.text; this.pageTextTruncated = result.text_preview_truncated;
      const recognized = this.scanTextForHits.get(index) ?? this.recognizedPages.get(index);
      if (!result.text && recognized) { this.setRecognizedText(recognized); }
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

  private clearHits(): void {
    this.hits = []; this.selectedHit = -1;
    this.searchFinished = false; this.searchFailed = false; this.hitListIncomplete = false;
    this.scansRemaining = 0; this.scanProgress = ''; this.scanTextForHits.clear();
  }

  private openFind(): void {
    if (!this.canNavigate()) { return; }
    this.findOpen = true;
    const generation = this.generation;
    setTimeout((): void => {
      if (!this.alive || !this.findOpen || !this.foreground || this.generation !== generation) { return; }
      try { this.getUIContext().getFocusController().requestFocus('attachment-pdf-search-input'); } catch (_) {}
    }, 16);
  }

  private toggleFind(): void {
    if (!this.findOpen) { this.openFind(); return; }
    if (this.searching) { this.generation++; this.searching = false; }
    this.findOpen = false; this.query = ''; this.clearHits();
  }

  private setRecognizedText(scan: PdfOpticalText): void {
    this.pageText = scan.text; this.pageTextTruncated = scan.truncated;
    this.pageOpticalStatus = scan.text ? '识别结果' : '未识别到文字';
  }

  private async readScan(pdf: VerifiedPreview, page: number, generation: number): Promise<PdfOpticalText | undefined> {
    try {
      let raster = this.page === page ? this.pageImage : '';
      if (!raster) {
        const frame = await readAttachmentPdfPage(pdf, page);
        if (frame.pages !== this.pages || frame.text) { return undefined; }
        raster = frame.image;
      }
      if (!this.active(generation)) { return undefined; }
      const scan = await recognizeAttachmentPdfPage(raster);
      if (!scan || !this.active(generation)) { return undefined; }
      this.recognizedPages.set(page, scan);
      if (this.recognizedPages.size > recognizedCachePages) {
        const oldest = this.recognizedPages.keys().next();
        if (!oldest.done) { this.recognizedPages.delete(oldest.value); }
      }
      if (this.page === page) { this.setRecognizedText(scan); }
      return scan;
    } catch (_) { return undefined; }
  }

  private async recognizeCurrentPage(): Promise<void> {
    const pdf = this.preview;
    if (!pdf || !this.canNavigate() || this.recognizingPage || !this.pageImage || this.pageText || !canRecognizePdfText()) { return; }
    const generation = this.generation;
    this.recognizingPage = true;
    this.pageOpticalStatus = '正在识别文字…';
    const scan = await this.readScan(pdf, this.page, generation);
    if (!this.alive || this.generation !== generation) { return; }
    this.recognizingPage = false;
    if (!this.foreground) { this.pageOpticalStatus = ''; return; }
    if (!scan) { this.pageOpticalStatus = '文字识别失败'; }
    if (scan?.text && this.searchFinished) { this.clearHits(); }
  }

  private async findText(includeScans: boolean = false): Promise<void> {
    const pdf = this.preview, query = this.query.trim();
    if (!this.canNavigate() || this.recognizingPage || !pdf || !query) { return; }
    const generation = this.generation;
    this.clearHits(); this.searching = true;
    try {
      const result = await searchAttachmentPdf(pdf, query);
      if (!this.active(generation)) { return; }
      if (result.pages !== this.pages) { this.searchFailed = true; return; }
      const hits = result.hits;
      const hitText = new Map<number, PdfOpticalText>();
      let remaining = 0, incomplete = result.incomplete;
      const scanPages = result.pages_without_text;
      const recognizeScans = includeScans && canRecognizePdfText();
      for (let index = 0; index < scanPages.length; index++) {
        const page = scanPages[index];
        let scan = this.recognizedPages.get(page);
        if (!scan && recognizeScans) {
          this.scanProgress = (index + 1) + ' / ' + scanPages.length;
          scan = await this.readScan(pdf, page, generation);
          if (!this.active(generation)) { return; }
        }
        if (!scan) { remaining++; continue; }
        incomplete = incomplete || scan.truncated;
        const matches = findOpticalPdfText(scan.text, query, page);
        if (!matches.length) { continue; }
        hits.push(...matches);
        hits.sort((left, right): number => left.page - right.page || left.start - right.start);
        if (hits.length > pdfSearchHitLimit) { hits.length = pdfSearchHitLimit; incomplete = true; }
        if (hits.some((hit: PdfTextHit): boolean => hit.page === page)) { hitText.set(page, scan); }
      }
      this.scanTextForHits = hitText;
      this.scansRemaining = remaining; this.hits = hits;
      this.hitListIncomplete = incomplete; this.searchFinished = true;
    } catch (_) {
      if (this.alive && this.generation === generation) { this.searchFailed = true; }
    } finally {
      if (this.alive && this.generation === generation) {
        this.searching = false; this.scanProgress = '';
        if (this.hits.length > 0) { this.selectHit(0); }
      }
    }
  }

  private selectHit(index: number): void {
    const hit = this.hits[index];
    if (!hit || !this.canNavigate()) { return; }
    this.selectedHit = index; this.textMode = true; this.copyStatus = '';
    if (hit.page !== this.page || !this.pageImage) { this.showPage(hit.page); }
  }

  private searchStatus(): string {
    if (this.scanProgress) { return this.t('正在识别文字…') + ' ' + this.scanProgress; }
    if (this.searching) { return this.t('正在查找…'); }
    if (this.searchFailed) { return this.t('查找失败'); }
    if (!this.searchFinished) { return ''; }
    const count = this.hits.length ? (this.selectedHit + 1) + ' / ' + this.hits.length : '';
    if (this.hitListIncomplete) { return (count ? count + ' · ' : '') + this.t('查找结果不完整'); }
    if (this.scansRemaining) { return (count ? count + ' · ' : '') + this.t('部分页面未查找'); }
    return count || this.t('未找到');
  }

  private matchedText(): MatchedText | undefined {
    const hit = this.hits[this.selectedHit];
    if (!hit || hit.page !== this.page || hit.end > this.pageText.length) { return undefined; }
    const first = hit.start > 0 ? this.pageText.lastIndexOf('\n', hit.start - 1) + 1 : 0;
    const lineEnd = this.pageText.indexOf('\n', hit.end);
    const last = lineEnd < 0 ? this.pageText.length : lineEnd;
    return { prefix: this.pageText.slice(0, Math.max(0, first - 1)), lineBefore: this.pageText.slice(first, hit.start),
      match: this.pageText.slice(hit.start, hit.end), lineAfter: this.pageText.slice(hit.end, last),
      suffix: this.pageText.slice(last + 1), key: hit.page + ':' + hit.start + ':' + hit.end, start: hit.start };
  }

  private scrollToMatch(fragment: MatchedText, location: number): void {
    const current = this.hits[this.selectedHit];
    if (this.alive && this.foreground && this.textMode && current?.page === this.page && current.start === fragment.start &&
      Number.isFinite(location)) { this.textScroller.scrollTo({ xOffset: 0, yOffset: location }); }
  }

  private copyPageText(): void {
    if (!this.alive || !this.foreground || this.rendering || !this.pageText) { return; }
    this.copyStatus = writeLocalPlainText(this.pageText) ? '已复制' : '复制失败';
  }

  private canvasHeight(): number {
    const reserved = this.findOpen ? findBarHeight + findStatusHeight : 0;
    return Math.max(1, this.contentHeight - reserved);
  }

  @Builder
  private PageNavigation() {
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
    }.height(44)
  }

  @Builder
  private SearchControls() {
    Row({ space: 4 }) {
      TextInput({ text: this.query, placeholder: this.t('查找 PDF 文字') })
        .id('attachment-pdf-search-input').accessibilityText(this.t('查找 PDF 文字')).layoutWeight(1).height(34)
        .fontSize(12).fontFamily(this.family).fontColor(this.ink).enterKeyType(EnterKeyType.Search)
        .maxLength(120).enableKeyboardOnFocus(false).enabled(this.canNavigate())
        .onChange((text: string): void => { this.query = text; this.clearHits(); })
        .onSubmit((): void => { this.findText(); })
      Button(this.t('查找'), { type: ButtonType.Normal }).fontSize(12).fontColor(this.accent).backgroundColor(Color.Transparent)
        .height(36).padding({ left: 5, right: 5 }).id('attachment-pdf-search-submit')
        .enabled(this.canNavigate() && !this.recognizingPage && !!this.query.trim()).onClick((): void => { this.findText(); })
      Button('‹', { type: ButtonType.Normal }).fontSize(21).fontColor(this.accent).backgroundColor(Color.Transparent)
        .width(32).height(36).padding(0).id('attachment-pdf-match-previous').accessibilityText(this.t('上一处匹配'))
        .enabled(this.canNavigate() && this.selectedHit > 0).onClick((): void => this.selectHit(this.selectedHit - 1))
      Button('›', { type: ButtonType.Normal }).fontSize(21).fontColor(this.accent).backgroundColor(Color.Transparent)
        .width(32).height(36).padding(0).id('attachment-pdf-match-next').accessibilityText(this.t('下一处匹配'))
        .enabled(this.canNavigate() && this.selectedHit + 1 < this.hits.length)
        .onClick((): void => this.selectHit(this.selectedHit + 1))
    }.height(findBarHeight).width('100%')
    Row({ space: 4 }) {
      Text(this.searchStatus()).fontSize(11).fontFamily(this.family).fontColor(this.muted).layoutWeight(1)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).id('attachment-pdf-search-status')
      if (this.scansRemaining > 0 && canRecognizePdfText()) {
        Button(this.t('识别扫描页'), { type: ButtonType.Normal }).fontFamily(this.family).fontSize(11).fontColor(this.accent)
          .backgroundColor(Color.Transparent).height(30).padding({ left: 6, right: 6 }).id('attachment-pdf-search-scans')
          .enabled(this.canNavigate() && !this.recognizingPage).onClick((): void => { this.findText(true); })
      }
    }.height(findStatusHeight).width('100%')
  }

  @Builder
  private ReaderTools() {
    Row({ space: 6 }) {
      Button(this.t(this.findOpen ? '关闭查找' : '查找'), { type: ButtonType.Normal }).fontSize(12).fontColor(this.accent)
        .backgroundColor(Color.Transparent).height(32).id('attachment-pdf-find')
        .enabled(this.canNavigate() || (this.findOpen && this.foreground && this.searching))
        .onClick((): void => this.toggleFind())
      Button(this.t(this.textMode ? '显示页面' : '本页文字'), { type: ButtonType.Normal }).fontSize(12).fontColor(this.accent)
        .backgroundColor(Color.Transparent).height(32).id('attachment-pdf-text-toggle').enabled(this.canNavigate())
        .onClick((): void => { this.textMode = !this.textMode; this.copyStatus = ''; })
      if (this.textMode) {
        Button(this.t(this.copyStatus || '复制本页文字'), { type: ButtonType.Normal })
          .fontSize(12).fontColor(this.accent).backgroundColor(Color.Transparent).height(32)
          .id('attachment-pdf-copy-text').enabled(this.foreground && !this.rendering && !!this.pageText)
          .onClick((): void => this.copyPageText())
      }
    }.height(36)
  }

  @Builder
  private MatchText(fragment: MatchedText) {
    if (fragment.prefix) {
      Text(fragment.prefix).fontFamily(this.family).fontSize(14).lineHeight(22).fontColor(this.ink).width('100%')
        .onAreaChange((_, area: Area): void => this.scrollToMatch(fragment, Number(area.height)))
    }
    Text() {
      Span(fragment.lineBefore)
      Span(fragment.match).fontWeight(FontWeight.Bold).textBackgroundStyle({ color: '#55F1B348', radius: 3 })
      Span(fragment.lineAfter)
    }.fontFamily(this.family).fontSize(14).lineHeight(22).fontColor(this.ink).width('100%').id('attachment-pdf-text-match')
      .onAppear((): void => { if (!fragment.prefix) { this.scrollToMatch(fragment, 0); } })
    if (fragment.suffix) {
      Text(fragment.suffix).fontFamily(this.family).fontSize(14).lineHeight(22).fontColor(this.ink).width('100%')
    }
  }

  @Builder
  private PageText(fragment?: MatchedText) {
    Scroll(this.textScroller) {
      Column({ space: 4 }) {
        if (this.pageOpticalStatus === '识别结果') {
          Text(this.t(this.pageOpticalStatus)).fontFamily(this.family).fontSize(11).fontColor(this.muted)
            .width('100%').id('attachment-pdf-ocr-source')
        }
        SelectionContainer() {
          Column() {
            if (fragment) {
              ForEach([fragment], (matched: MatchedText): void => { this.MatchText(matched); },
                (matched: MatchedText): string => matched.key)
            } else {
              Text(this.pageText || this.t(this.pageOpticalStatus || '本页没有可选文字'))
                .fontFamily(this.family).fontSize(14).lineHeight(22)
                .fontColor(this.pageText ? this.ink : this.muted).width('100%').id('attachment-pdf-text-content')
            }
          }.width('100%')
        }.copyOption(this.foreground && this.pageText ? CopyOptions.LocalDevice : CopyOptions.None)
          .textJoinStyle(SelectionContainerTextJoinStyle.NEWLINE)
          .onWillCopy((): boolean => this.alive && this.foreground && !!this.pageText)
        if (!this.pageText && this.pageOpticalStatus !== '未识别到文字' && canRecognizePdfText()) {
          Button(this.t('识别本页文字'), { type: ButtonType.Normal }).fontFamily(this.family).fontSize(12).fontColor(this.accent)
            .backgroundColor(Color.Transparent).height(34).id('attachment-pdf-recognize-page')
            .enabled(this.canNavigate() && !this.recognizingPage).onClick((): void => { this.recognizeCurrentPage(); })
        }
        if (this.pageTextTruncated) {
          Text(this.t('本页文字过多，已显示前段')).fontFamily(this.family).fontSize(11).fontColor(this.muted)
            .margin({ top: 8 }).width('100%')
        }
      }.padding({ left: 12, right: 12 }).width('100%')
    }.height(this.canvasHeight() + 40).width(this.contentWidth).align(Alignment.TopStart).id('attachment-pdf-text-panel')
  }

  build() {
    Column() {
      this.PageNavigation()
      this.ReaderTools()
      if (this.findOpen) { this.SearchControls() }
      if (this.textMode && !this.loading && !this.rendering && !this.readFailed && !this.failure && this.pageImage) {
        this.PageText(this.matchedText())
      } else {
        AttachmentImagePreview({ preview: this.preview, pageImage: this.pageImage,
          loading: this.loading || this.rendering, failure: this.readFailed ? this.t('PDF 页面无法读取。') : this.failure,
          foreground: this.foreground, motionEnabled: this.motionEnabled, contentWidth: this.contentWidth,
          contentHeight: this.canvasHeight(), ink: this.ink, muted: this.muted, accent: this.accent, family: this.family, locale: this.locale })
      }
    }.width(this.contentWidth).id('attachment-pdf-preview')
      .keyboardShortcut('f', [ModifierKey.CTRL], () => this.openFind())
  }
}
