import { alpha } from '../model/Appearance';
import { CodexTurn, canReviewCodexOriginal } from '../model/CodexAssist';
import { codexInlineQuestionLimit, codexQuestionPreview } from '../model/CodexText';
import { MarkdownDoc, validMarkdownDoc } from '../model/Markdown';
import { uiText } from '../model/UiStrings';
import { Command, workbench } from '../model/Workbench';
import { MarkdownPreview } from './MarkdownPreview';

class CodexTurnSource implements IDataSource {
  private turns: CodexTurn[] = [];
  private keys: string[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number { return this.turns.length; }
  getData(index: number): CodexTurn { return this.turns[index]; }
  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) { this.listeners.push(listener); }
  }
  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners = this.listeners.filter((entry: DataChangeListener): boolean => entry !== listener);
  }

  replace(turns: CodexTurn[]): void {
    const previous = this.keys;
    this.turns = turns;
    this.keys = turns.map((turn: CodexTurn): string => turn.number + ':' + turn.state);
    if (previous.length !== this.keys.length) {
      this.listeners.forEach((listener: DataChangeListener): void => listener.onDataReloaded());
    } else {
      this.keys.forEach((key: string, index: number): void => {
        if (key !== previous[index]) {
          this.listeners.forEach((listener: DataChangeListener): void => listener.onDataChange(index));
        }
      });
    }
  }
}

@Component
struct CodexCompletedReply {
  @Prop @Watch('project') text: string = '';
  @Prop turn: number = 0;
  @Prop locale: string = 'zh';
  @Prop family: string = 'HarmonyOS Sans';
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#6C667A';
  @Prop accent: string = '#7662BA';
  @Prop line: string = '#237662BA';
  @Prop codeRadius: number = 12;
  onOpenLink: (url: string) => void = (): void => {};
  @State private document: MarkdownDoc | null = null;
  private generation: number = 0;

  aboutToAppear(): void { this.project(); }
  aboutToDisappear(): void { this.generation++; }

  private async project(): Promise<void> {
    const generation = ++this.generation;
    this.document = null;
    const command = new Command(); command.action = 'codex_reply_markdown'; command.text = this.text;
    try {
      const result = await workbench.send(JSON.stringify(command));
      if (generation === this.generation && result.ok && validMarkdownDoc(result.markdown) && result.markdown.blocks.length) {
        this.document = result.markdown;
      }
    } catch (_) { /* The complete original text remains available for reading and copying. */ }
  }

  build() {
    if (this.document) {
      Column() {
        MarkdownPreview({ document: this.document, ink: this.ink, muted: this.muted, accent: this.accent,
          line: this.line, family: this.family, locale: this.locale, codeRadius: this.codeRadius, openLink: this.onOpenLink })
      }.id('codex-answer:' + this.turn).width('100%')
    } else {
      Text(this.text).id('codex-answer:' + this.turn).copyOption(CopyOptions.LocalDevice).wordBreak(WordBreak.BREAK_WORD)
        .fontFamily(this.family).fontSize(14).lineHeight(20).fontColor(this.ink).width('100%')
    }
  }
}

@Component
export struct CodexTranscript {
  @Prop @Watch('turnsChanged') turns: CodexTurn[] = [];
  @Prop @Watch('keepLatestInView') preview: string = '';
  @Prop busy: boolean = false;
  @Prop locale: string = 'zh';
  @Prop family: string = 'HarmonyOS Sans';
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#6C667A';
  @Prop accent: string = '#7662BA';
  @Prop line: string = '#237662BA';
  @Prop codeRadius: number = 12;
  onReadQuestion: (turn: CodexTurn) => void = (): void => {};
  onCopyAnswer: (text: string) => void = (): void => {};
  onOpenLink: (url: string) => void = (): void => {};
  onReview: (turn: CodexTurn, create: boolean) => void = (): void => {};
  errorMessage: (error: string) => string = (error: string): string => error;
  private readonly data: CodexTurnSource = new CodexTurnSource();
  private readonly scroller: Scroller = new Scroller();
  private live: boolean = false;
  private following: boolean = true;
  private followTimer: number = -1;
  private viewportHeight: number = 0;
  private userScrollPending: boolean = false;

  aboutToAppear(): void { this.live = true; this.turnsChanged(); }
  aboutToDisappear(): void {
    this.live = false;
    this.userScrollPending = false;
    if (this.followTimer >= 0) { clearTimeout(this.followTimer); this.followTimer = -1; }
  }

  private answer(turn: CodexTurn): string { return turn.state === 'sending' ? this.preview : turn.answer; }

  private status(turn: CodexTurn): string {
    if (turn.state === 'sending') {
      return uiText(this.preview ? '正在回答' : '等待回答…', this.locale);
    }
    if (turn.state === 'stopped') { return uiText('已停止', this.locale); }
    if (turn.state === 'interrupted') {
      const label = uiText('上次生成已中断', this.locale);
      return turn.error ? label + ' · ' + this.errorMessage(turn.error) : label;
    }
    return turn.error ? this.errorMessage(turn.error) : uiText('请求失败', this.locale);
  }

  private turnsChanged(): void {
    const count = this.turns.length;
    if (count > this.data.totalCount() && this.turns[count - 1]?.state === 'sending') { this.following = true; }
    this.data.replace(this.turns);
    this.keepLatestInView();
  }

  private keepLatestInView(): void {
    if (!this.live || !this.following || this.followTimer >= 0) { return; }
    this.followTimer = setTimeout((): void => {
      this.followTimer = -1;
      const last = this.data.totalCount() - 1;
      if (this.live && this.following && !this.userScrollPending && this.viewportHeight > 0 && last >= 0) {
        this.scroller.scrollToIndex(last, false, ScrollAlign.END);
      }
    }, 16);
  }

  private willScroll(offset: number, source: ScrollSource): void {
    this.userScrollPending = offset !== 0 && (source === ScrollSource.DRAG || source === ScrollSource.FLING ||
      source === ScrollSource.OTHER_USER_INPUT || source === ScrollSource.SCROLL_BAR || source === ScrollSource.SCROLL_BAR_FLING);
  }

  private resizeViewport(height: number): void {
    if (height === this.viewportHeight) { return; }
    this.viewportHeight = height;
    // The prompt or reference picker can shrink the viewport without resizing
    // any message. Match the bottom anchor of Flutter's reversed ListView.
    if (height > 0) { this.keepLatestInView(); }
  }

  private didScroll(): void {
    if (!this.userScrollPending) { return; }
    this.userScrollPending = false;
    if (this.scroller.isAtEnd()) {
      this.following = true;
      return;
    }
    this.following = false;
    const last = this.data.totalCount() - 1;
    if (last < 0 || this.viewportHeight <= 0) { return; }
    // getItemRect reports visible rows in vp. A last row outside the viewport
    // cannot be within Flutter's 40 logical pixel follow distance.
    try {
      const row = this.scroller.getItemRect(last);
      this.following = row.height > 0 && row.y + row.height - this.viewportHeight < 40;
    } catch (_) {
      // A virtualized last row has no usable bounds yet.
    }
  }

  @Builder
  Turn(turn: CodexTurn) {
    Column() {
      Column() {
        Text(codexQuestionPreview(turn.question)).id('codex-question:' + turn.number).fontFamily(this.family)
          .fontSize(14).lineHeight(20).fontColor(this.ink).copyOption(CopyOptions.LocalDevice).wordBreak(WordBreak.BREAK_WORD)
        if (turn.question.length > codexInlineQuestionLimit) {
          Button(uiText('查看完整问题', this.locale), { type: ButtonType.Normal }).id('codex-full-question:' + turn.number)
            .fontFamily(this.family).fontSize(14).fontColor(this.accent).backgroundColor(Color.Transparent)
            .padding({ left: 12, right: 12 }).height(48).borderRadius(24)
            .onClick(() => this.onReadQuestion(turn))
        }
      }.alignSelf(ItemAlign.End).alignItems(HorizontalAlign.Start).constraintSize({ maxWidth: '100%' })
        .padding({ left: 12, right: 12, top: 9, bottom: 9 }).borderRadius(14).backgroundColor(alpha(this.accent, .12))
        .margin({ bottom: turn.references.length > 0 ? 0 : 9 })
      if (turn.references.length > 0) {
        Text(turn.references.map(link => link.title).join(' · ')).id('codex-turn-references:' + turn.number)
          .alignSelf(ItemAlign.End).fontSize(11).lineHeight(16).fontColor(this.muted).fontFamily(this.family)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).margin({ bottom: 9 })
      }
      if (turn.state === 'complete' && turn.answer) {
        CodexCompletedReply({ text: turn.answer, turn: turn.number, locale: this.locale, family: this.family,
          ink: this.ink, muted: this.muted, accent: this.accent, line: this.line, codeRadius: this.codeRadius,
          onOpenLink: this.onOpenLink })
      } else if (this.answer(turn)) {
        Text(this.answer(turn)).id('codex-answer:' + turn.number).copyOption(CopyOptions.LocalDevice)
          .wordBreak(WordBreak.BREAK_WORD).fontFamily(this.family).fontSize(14).lineHeight(20).fontColor(this.ink).width('100%')
      }
      if (turn.state !== 'complete') {
        Text(this.status(turn)).id('codex-turn-status:' + turn.number).margin({ top: 4 })
          .fontFamily(this.family).fontSize(11).lineHeight(16).fontColor(this.muted).width('100%')
      }
      if (this.answer(turn)) {
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
          Button({ type: ButtonType.Normal }) {
            Text(String.fromCodePoint(0xef7f)).fontFamily('MorrowIcons').fontSize(15).fontColor(this.muted)
              .width(15).height(15).textAlign(TextAlign.Center).accessibilityLevel('no')
          }.id('codex-copy-answer:' + turn.number).width(40).height(40).padding(0).borderRadius(20)
            .accessibilityText(uiText('复制回答', this.locale)).bindTips(uiText('复制回答', this.locale))
            .backgroundColor(Color.Transparent).onClick(() => this.onCopyAnswer(this.answer(turn)))
          if (turn.state === 'complete') {
            Button(uiText('存为新卡', this.locale), { type: ButtonType.Normal }).id('codex-draft:' + turn.number)
              .fontFamily(this.family).fontSize(14).fontColor(this.accent).backgroundColor(Color.Transparent)
              .padding({ left: 12, right: 12 }).height(48).borderRadius(24).enabled(!this.busy)
              .onClick(() => this.onReview(turn, true))
            if (canReviewCodexOriginal(turn)) {
              Button(uiText('审阅原卡修改', this.locale), { type: ButtonType.Normal }).id('codex-review-original:' + turn.number)
                .fontFamily(this.family).fontSize(14).fontColor(this.accent).backgroundColor(Color.Transparent)
                .padding({ left: 12, right: 12 }).height(48).borderRadius(24).enabled(!this.busy)
                .onClick(() => this.onReview(turn, false))
            }
          }
        }.width('100%')
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ top: 8, bottom: 10 })
  }

  build() {
    List({ scroller: this.scroller }) {
      LazyForEach(this.data, (turn: CodexTurn) => {
        ListItem() { this.Turn(turn); }.width('100%').id('codex-turn:' + turn.number)
          .onAreaChange((previous: Area, current: Area): void => {
            if (previous.height !== current.height) { this.keepLatestInView(); }
          })
      }, (turn: CodexTurn): string => turn.number + ':' + turn.state)
    }.width('100%').layoutWeight(1).cachedCount(1).scrollBar(BarState.Auto).edgeEffect(EdgeEffect.None)
      .stackFromEnd(true).maintainVisibleContentPosition(true).id('codex-transcript')
      .onAppear(() => this.keepLatestInView())
      .onAreaChange((_previous: Area, current: Area): void => this.resizeViewport(Number(current.height)))
      .onWillScroll((offset: number, _state: ScrollState, source: ScrollSource): void => this.willScroll(offset, source))
      .onDidScroll((): void => this.didScroll())
  }
}
