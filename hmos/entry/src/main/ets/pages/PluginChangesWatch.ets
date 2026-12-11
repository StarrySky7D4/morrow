import { CardChangesWatch, CardChangesWatchView, ChangesWatchSelection, reviewCards } from '../model/CardChangesWatch';
import { PluginEntry } from '../model/PluginWorkbench';
import { PluginFormPalette } from './PluginForm';

@CustomDialog
struct WatchReview {
  controller?: CustomDialogController;
  selection?: ChangesWatchSelection;
  pluginLabel: string = '';
  locale: string = 'zh';
  surface: string = '#FFFFFF';
  palette: PluginFormPalette = new PluginFormPalette();
  onConfirm: () => void = (): void => {};

  private text(zh: string, en: string): string { return this.locale === 'zh' ? zh : en; }

  build() {
    Column({ space: 14 }) {
      Text(this.text('持续观察这些卡片？', 'Watch these cards?')).fontFamily(this.palette.fontFamily)
        .fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.palette.ink).width('100%')
      if (this.selection) {
        Scroll() {
          Column({ space: 10 }) {
            Text(this.pluginLabel + '\n' + this.selection.id + '\n' + this.selection.digest)
              .fontSize(12).fontColor(this.palette.muted).width('100%').wordBreak(WordBreak.BREAK_ALL)
            Text(this.selection.reviewedChanges.cards.join('\n')).id('changes-reviewed-cards')
              .fontSize(14).fontColor(this.palette.ink).width('100%').wordBreak(WordBreak.BREAK_ALL)
            if (this.selection.reviewedChanges.bookmark) {
              Text(this.text('续读书签', 'Bookmark') + '\n' + this.selection.reviewedChanges.bookmark)
                .fontSize(12).fontColor(this.palette.muted).width('100%').wordBreak(WordBreak.BREAK_ALL)
            }
            Text(this.text('工作台将在一小时内核对游标及待读变更。关闭插件管理后仍可编辑卡片。',
              'The workbench will check the cursor and pending changes for up to one hour. You can close Plugins and edit cards.'))
              .fontSize(13).fontColor(this.palette.ink).width('100%')
          }.width('100%').alignItems(HorizontalAlign.Start)
        }.width('100%').constraintSize({ maxHeight: '62%' }).scrollBar(BarState.Auto)
      }
      Row({ space: 8 }) {
        Blank()
        Button(this.text('取消', 'Cancel'), { type: ButtonType.Normal }).id('changes-review-cancel')
          .height(40).fontSize(13).fontColor(this.palette.muted).backgroundColor(Color.Transparent)
          .onClick((): void => this.controller?.close())
        Button(this.text('开始观察', 'Start watching'), { type: ButtonType.Normal }).id('changes-review-confirm')
          .height(40).fontSize(13).fontColor(Color.White).backgroundColor(this.palette.accent)
          .borderRadius(this.palette.radius).onClick((): void => { this.controller?.close(); this.onConfirm(); })
      }.width('100%')
    }.id('changes-review').width('92%').constraintSize({ maxWidth: 500 }).padding(22)
      .alignItems(HorizontalAlign.Start).backgroundColor(this.surface).borderRadius(24)
  }
}

@Component
export struct PluginChangesWatch {
  @Prop entry: PluginEntry | undefined = undefined;
  @Prop revision: string = '';
  @Prop available: boolean = false;
  @Prop locale: string = 'zh';
  @Prop surface: string = '#FFFFFF';
  @Prop palette: PluginFormPalette = new PluginFormPalette();
  watch?: CardChangesWatch;
  canReview: (selection: ChangesWatchSelection) => boolean = (): boolean => false;
  @State private view: CardChangesWatchView = new CardChangesWatchView();
  @State private expanded: boolean = false;
  @State private cards: string = '';
  @State private bookmark: string = '';
  @State private problem: string = '';
  private unsubscribe?: () => void;
  private dialog?: CustomDialogController;
  private alive: boolean = false;

  aboutToAppear(): void {
    this.alive = true;
    this.unsubscribe = this.watch?.subscribe((view: CardChangesWatchView): void => { this.view = view; });
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.unsubscribe?.();
    this.unsubscribe = undefined;
    this.dialog?.close();
    this.dialog = undefined;
  }

  private text(zh: string, en: string): string { return this.locale === 'zh' ? zh : en; }
  private here(): boolean { return this.view.id === this.entry?.id && this.view.digest === this.entry?.digest; }

  private review(): void {
    const entry = this.entry;
    const watch = this.watch;
    if (!entry?.enabled || !this.available || !watch || this.dialog || this.view.phase === 'watching') { return; }
    this.problem = '';
    let selection: ChangesWatchSelection;
    try {
      selection = { id: entry.id, digest: entry.digest, revision: this.revision,
        reviewedChanges: reviewCards(this.cards, this.bookmark) };
    } catch (error) {
      this.problem = (error as Error).message;
      return;
    }
    if (!this.canReview(selection)) { return; }
    const dialog = new CustomDialogController({
      builder: WatchReview({
        selection, pluginLabel: entry.name + ' ' + entry.version, locale: this.locale, surface: this.surface,
        palette: this.palette, onConfirm: (): void => {
          if (this.alive && this.watch === watch && this.canReview(selection) && watch.start(selection)) {
            this.expanded = false;
          }
        }
      }), alignment: DialogAlignment.Center, customStyle: true,
      onDidDisappear: (): void => { if (this.dialog === dialog) { this.dialog = undefined; } }
    });
    this.dialog = dialog;
    dialog.open();
  }

  private progress(): string {
    if (this.view.pending === undefined) { return this.text('正在等待原资料库。', 'Waiting for the original library.'); }
    return this.view.pending ? this.text('这些卡片有待读取的变更。', 'Changes are available for these cards.') :
      this.text('上次核对时没有待读变更。', 'There were no pending changes at the last check.');
  }

  private bookmarkStatus(): string {
    switch (this.view.bookmarkState) {
      case 'current': return this.text('书签与当前游标一致。', 'The bookmark matches the current cursor.');
      case 'retained': return this.text('已核对原书签，当前游标已推进。', 'The original bookmark is retained and the current cursor has advanced.');
      case 'unavailable': return this.text('原资料库无法核对这条书签。', 'The original library could not verify this bookmark.');
      default: return '';
    }
  }

  @Builder
  Note(value: string) {
    Text(value).fontFamily(this.palette.fontFamily).fontSize(12).fontColor(this.palette.muted).width('100%')
  }

  build() {
    Column({ space: 8 }) {
      if (this.view.phase === 'watching') {
        if (this.here()) {
          Text(this.text('正在观察', 'Watching') + '\n' + this.view.cardIds).id('changes-active-cards')
            .fontFamily(this.palette.fontFamily).fontSize(13).fontColor(this.palette.ink)
            .width('100%').wordBreak(WordBreak.BREAK_ALL)
          this.Note(this.progress())
          if (this.bookmarkStatus()) { this.Note(this.bookmarkStatus()) }
          if (this.view.latest) {
            this.Note(this.text('已确认游标', 'Confirmed cursor'))
            Text(this.view.latest).id('changes-latest-cursor').fontSize(12).fontColor(this.palette.ink)
              .width('100%').wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.LocalDevice)
          }
        } else {
          this.Note(this.text('工作台正在观察另一组卡片。', 'The workbench is watching another selection.'))
        }
        Button(this.text('停止观察', 'Stop watching'), { type: ButtonType.Normal }).id('changes-stop:' + this.entry?.id)
          .height(38).fontSize(12).fontColor(this.palette.accent).backgroundColor(Color.Transparent)
          .onClick((): void => this.watch?.stop())
      } else {
        if (this.here() && this.view.phase === 'expired') {
          this.Note(this.text('一小时的观察已结束。', 'The one-hour watch ended.'))
        }
        if (this.here() && this.view.phase === 'failed') {
          this.Note(this.text('已无法核实原先选择的卡片。', 'The original selection could no longer be verified.'))
        }
        if (this.entry?.enabled) {
          Button(this.expanded ? this.text('收起观察选项', 'Close watch options') :
            this.text('持续观察这些卡片…', 'Watch these cards…'), { type: ButtonType.Normal })
            .id('changes-options:' + this.entry.id).height(38).fontSize(12)
            .fontColor(this.palette.accent).backgroundColor(Color.Transparent).enabled(this.available)
            .onClick((): void => { this.expanded = !this.expanded; this.problem = ''; })
          if (this.expanded) {
            this.Note(this.text('卡片 ID，每行一个，可从卡片菜单复制。', 'Enter one card ID per line. Copy IDs from the card menu.'))
            TextArea({ text: this.cards }).id('changes-card-ids').width('100%').height(96).maxLength(9000)
              .fontSize(13).fontColor(this.palette.ink).fontFamily(this.palette.fontFamily)
              .borderRadius(this.palette.radius).backgroundColor(this.palette.line).enabled(this.available)
              .onChange((value: string): void => { this.cards = value; this.problem = ''; })
            this.Note(this.text('续读书签（可选）', 'Bookmark (optional)'))
            TextInput({ text: this.bookmark }).id('changes-bookmark').width('100%').height(40).maxLength(384)
              .fontSize(13).fontColor(this.palette.ink).fontFamily(this.palette.fontFamily)
              .borderRadius(this.palette.radius).backgroundColor(this.palette.line).enabled(this.available)
              .onChange((value: string): void => { this.bookmark = value; this.problem = ''; })
            if (this.problem) {
              this.Note(this.problem === 'ChangesBookmarkInvalid' ? this.text('请输入有效的 146 位十六进制书签。',
                'Enter a valid 146-character hexadecimal bookmark.') : this.text('请填写 1 至 32 个有效且互不重复的卡片 ID。',
                'Enter 1 to 32 valid, unique card IDs.'))
            }
            Button(this.text('复核观察范围', 'Review watch selection'), { type: ButtonType.Normal })
              .id('changes-review-scope:' + this.entry.id).height(38).fontSize(12).borderRadius(this.palette.radius)
              .fontColor(Color.White).backgroundColor(this.palette.accent).enabled(this.available)
              .onClick((): void => this.review())
          }
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
