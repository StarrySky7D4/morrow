import { CardChangesPageView, CardChangesWatch, CardChangesWatchView, ChangesWatchSelection, reviewCards } from '../model/CardChangesWatch';
import { PluginEntry } from '../model/PluginWorkbench';
import { EditorTextField } from './EditorTextField';
import { PluginFormPalette } from './PluginForm';

@CustomDialog
struct WatchReview {
  controller?: CustomDialogController;
  selection?: ChangesWatchSelection;
  pageSize: number = 0;
  waitMs: number = 0;
  pluginLabel: string = '';
  locale: string = 'zh';
  surface: string = '#FFFFFF';
  palette: PluginFormPalette = new PluginFormPalette();
  onConfirm: () => void = (): void => {};

  private text(zh: string, en: string): string { return this.locale === 'zh' ? zh : en; }

  build() {
    Column({ space: 14 }) {
      Text(this.waitMs ? this.text('等待下一页变更并读取一次？', 'Wait for changes and read one page?') :
        this.pageSize ? this.text('允许插件读取一页变更？', 'Allow the plugin to read one page?') :
        this.text('持续观察这些卡片？', 'Watch these cards?')).fontFamily(this.palette.fontFamily)
        .fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.palette.ink).width('100%')
      if (this.selection) {
        Scroll() {
          Column({ space: 10 }) {
            Text(this.pluginLabel + '\n' + this.selection.digest)
              .fontSize(12).fontColor(this.palette.muted).width('100%').wordBreak(WordBreak.BREAK_ALL)
            Text(this.selection.reviewedChanges.cards.join('\n')).id('changes-reviewed-cards')
              .fontSize(14).fontColor(this.palette.ink).width('100%').wordBreak(WordBreak.BREAK_ALL)
            if (this.selection.reviewedChanges.bookmark) {
              Text(this.text('续读书签', 'Bookmark') + '\n' + this.selection.reviewedChanges.bookmark)
                .fontSize(12).fontColor(this.palette.muted).width('100%').wordBreak(WordBreak.BREAK_ALL)
            }
            if (this.pageSize) {
              Text(this.text('本次最多读取 ' + this.pageSize + ' 条。每条包含卡片 ID、操作 ID、修订号和卡片内容的 SHA-256。',
                'This run reads up to ' + this.pageSize + ' records. Each includes the card ID, operation ID, revision, and SHA-256 of the card content.'))
                .fontSize(13).fontColor(this.palette.ink).width('100%')
              if (this.waitMs) {
                Text(this.text('等待和读取合计最多 ' + this.waitMs / 1000 + ' 秒。等待期间可以返回同一资料库编辑卡片。',
                  'Waiting and reading share a ' + this.waitMs / 1000 + '-second limit. You can return to the same library to edit cards.'))
                  .fontSize(13).fontColor(this.palette.ink).width('100%')
              }
              if (!this.selection.reviewedChanges.bookmark) {
                Text(this.text('从最近确认的位置继续。首次读取从所选卡片的历史开头开始。',
                  'Resume after the latest confirmed record. A new selection starts at the beginning of its history.'))
                  .fontSize(12).fontColor(this.palette.muted).width('100%')
              }
            } else {
              Text(this.text('工作台将在一小时内核对游标及待读变更。关闭插件管理后仍可编辑卡片。插件每次读取一页都需要单独批准。',
                'The workbench will check the cursor and pending changes for up to one hour. You can close Plugins and edit cards. Each page needs separate approval.'))
                .fontSize(13).fontColor(this.palette.ink).width('100%')
            }
          }.width('100%').alignItems(HorizontalAlign.Start)
        }.width('100%').constraintSize({ maxHeight: '62%' }).scrollBar(BarState.Auto)
      }
      Row({ space: 8 }) {
        Blank()
        Button(this.text('取消', 'Cancel'), { type: ButtonType.Normal }).id('changes-review-cancel')
          .height(40).fontSize(13).fontColor(this.palette.muted).backgroundColor(Color.Transparent)
          .onClick((): void => this.controller?.close())
        Button(this.waitMs ? this.text('批准并等待', 'Approve and wait') :
          this.pageSize ? this.text('批准并读取一页', 'Approve one page') : this.text('开始观察', 'Start watching'),
          { type: ButtonType.Normal }).id('changes-review-confirm')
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
  @Prop retained: boolean = false;
  @Prop revision: string = '';
  @Prop available: boolean = false;
  @Prop useSystemKeyboard: boolean = true;
  @Prop locale: string = 'zh';
  @Prop surface: string = '#FFFFFF';
  @Prop palette: PluginFormPalette = new PluginFormPalette();
  watch?: CardChangesWatch;
  canReview: (selection: ChangesWatchSelection) => boolean = (): boolean => false;
  @State private view: CardChangesWatchView = new CardChangesWatchView();
  @State private page: CardChangesPageView = new CardChangesPageView();
  @State private expanded: boolean = false;
  @State private cards: string = '';
  @State private bookmark: string = '';
  @State private pageSize: string = '16';
  @State private softKeyboard: boolean = false;
  @State private waitForChanges: boolean = false;
  @State private problem: string = '';
  private unsubscribe?: () => void;
  private unsubscribePage?: () => void;
  private dialog?: CustomDialogController;
  private alive: boolean = false;

  aboutToAppear(): void {
    this.alive = true;
    this.pageSize = Math.min(16, this.entry?.maxChangesPageSize ?? 16).toString();
    this.unsubscribe = this.watch?.subscribe((view: CardChangesWatchView): void => { this.view = view; });
    this.unsubscribePage = this.watch?.pages.subscribe((view: CardChangesPageView): void => { this.page = view; });
    if (this.view.phase === 'watching' && this.here()) {
      this.cards = this.view.cardIds;
    } else if (this.pageHere() && this.page.phase === 'verified' && this.page.selection?.revision === this.revision) {
      this.cards = this.page.selection.reviewedChanges.cards.join('\n');
      this.bookmark = this.page.selection.reviewedChanges.bookmark ?? '';
    }
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.unsubscribe?.();
    this.unsubscribe = undefined;
    this.unsubscribePage?.();
    this.unsubscribePage = undefined;
    this.dialog?.close();
    this.dialog = undefined;
  }

  private text(zh: string, en: string): string { return this.locale === 'zh' ? zh : en; }
  private here(): boolean {
    return this.view.id === this.entry?.id && this.view.digest === this.entry?.digest && this.view.revision === this.revision;
  }
  private pageHere(): boolean {
    const selection = this.page.selection;
    return !!selection && selection.id === this.entry?.id && selection.digest === this.entry?.digest;
  }
  private waiting(): boolean {
    return this.page.phase === 'waitStarting' || this.page.phase === 'waiting' || this.page.phase === 'waitUnknown';
  }
  private busy(): boolean {
    return this.waiting() || this.page.phase === 'running' || this.page.phase === 'stopping' || this.page.phase === 'checking';
  }
  private requiresCheck(): boolean { return this.page.phase === 'unknown'; }
  private hardwareKeyboard(): boolean { return !this.useSystemKeyboard && !this.softKeyboard; }

  private originalSelection(recover: boolean = false): ChangesWatchSelection | undefined {
    const entry = this.entry;
    if (!entry?.enabled || !this.available) { return undefined; }
    this.problem = '';
    try {
      const selection: ChangesWatchSelection = { id: entry.id, digest: entry.digest, revision: this.revision,
        reviewedChanges: recover && this.pageHere() && this.page.selection ? this.page.selection.reviewedChanges :
          reviewCards(this.cards, this.bookmark) };
      return this.canReview(selection) ? selection : undefined;
    } catch (error) {
      this.problem = (error as Error).message;
      return undefined;
    }
  }

  private review(readPage: boolean): void {
    const entry = this.entry;
    const watch = this.watch;
    if (!entry || !watch || this.dialog || this.busy() ||
      (readPage ? this.requiresCheck() : this.view.phase === 'watching')) { return; }
    const selection = this.originalSelection();
    if (!selection) { return; }
    const pageSize = readPage ? Number(this.pageSize.trim()) : 0;
    if (readPage && (!/^\d{1,2}$/.test(this.pageSize.trim()) || pageSize < 1 || pageSize > (entry.maxChangesPageSize ?? 0))) {
      this.problem = 'ChangesPageLimit';
      return;
    }
    const stillReviewed = (): boolean => this.alive && this.watch === watch && this.canReview(selection);
    const waitMs = readPage && this.waitForChanges ? entry.maxChangesWaitMs ?? 0 : 0;
    const pluginLabel = entry.name === entry.id ? entry.id + ' ' + entry.version : entry.name + ' ' + entry.version + '\n' + entry.id;
    const dialog = new CustomDialogController({
      builder: WatchReview({
        selection, pageSize, waitMs, pluginLabel, locale: this.locale, surface: this.surface,
        palette: this.palette, onConfirm: (): void => {
          if (!stillReviewed()) { return; }
          if (waitMs) {
            watch.pages.startWait(selection, pageSize, waitMs, stillReviewed);
          } else if (readPage) {
            watch.pages.run(selection, pageSize, stillReviewed);
          } else if (watch.start(selection)) {
            this.expanded = false;
          }
        }
      }), alignment: DialogAlignment.Center, customStyle: true,
      onDidDisappear: (): void => { if (this.dialog === dialog) { this.dialog = undefined; } }
    });
    this.dialog = dialog;
    dialog.open();
  }

  private waitLabel(): string {
    switch (this.page.phase) {
      case 'waitStarting': return this.text('正在建立等待…', 'Preparing the wait…');
      case 'waiting': return this.text('正在等待下一页变更。', 'Waiting for the next changes.');
      case 'waitUnknown': return this.text('等待状态待核对。', 'Check the status of this wait.');
      case 'cancelled': return this.text('已取消等待。', 'The wait was cancelled.');
      case 'expired': return this.text('等待已到期。', 'The wait expired.');
      case 'changed': return this.text('插件选择或已确认游标发生变化，等待已结束。', 'The plugin selection or confirmed cursor changed, ending the wait.');
      case 'unconfirmed': return this.text('原资料库无法核实这次等待。', 'The original library could not confirm this wait.');
      default: return '';
    }
  }

  private check(): void {
    const watch = this.watch;
    const scope = this.originalSelection(this.requiresCheck());
    if (watch && scope) {
      watch.pages.check(scope, (): boolean => this.alive && this.watch === watch && this.canReview(scope));
    }
  }

  private editScope(field: string, value: string): void {
    if (field === 'changes-card-ids') { this.cards = value; }
    else if (field === 'changes-bookmark') { this.bookmark = value; }
    else { this.pageSize = value; }
    if (field !== 'changes-page-size' && this.entry) {
      this.watch?.pages.clearCheckpoint(this.entry.id, this.entry.digest);
    }
    this.problem = '';
  }

  private formProblem(): string {
    switch (this.problem) {
      case 'ChangesPageLimit':
        return this.text('每页请输入 1 至 ' + (this.entry?.maxChangesPageSize ?? 0) + ' 条。',
          'Enter 1 to ' + (this.entry?.maxChangesPageSize ?? 0) + ' records per page.');
      case 'ChangesBookmarkInvalid':
        return this.text('请输入有效的 146 位十六进制书签。', 'Enter a valid 146-character hexadecimal bookmark.');
      default:
        return this.text('请填写 1 至 32 个有效且互不重复的卡片 ID。', 'Enter 1 to 32 valid, unique card IDs.');
    }
  }

  private progress(pending?: boolean): string {
    if (pending === undefined) { return this.text('正在等待原资料库。', 'Waiting for the original library.'); }
    return pending ? this.text('这些卡片有待读取的变更。', 'Changes are available for these cards.') :
      this.text('上次核对时没有待读变更。', 'There were no pending changes at the last check.');
  }

  private bookmarkStatus(state?: string): string {
    switch (state) {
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

  @Builder
  PageStatus() {
    if (this.waitLabel()) {
      Text(this.waitLabel()).id('changes-wait-status').fontFamily(this.palette.fontFamily).fontSize(12)
        .fontColor(this.palette.muted).width('100%')
      if (this.waiting()) {
        if (this.page.phase === 'waitUnknown' || this.page.phase === 'waiting') {
          Button(this.text('核对等待', 'Check wait status'), { type: ButtonType.Normal })
            .id('changes-wait-check').height(38).fontSize(12).fontColor(this.palette.accent)
            .backgroundColor(Color.Transparent).onClick(() => this.watch?.pages.checkWait())
        }
        Button(this.text('取消等待', 'Cancel wait'), { type: ButtonType.Normal })
          .id('changes-wait-cancel').height(38).fontSize(12).fontColor(this.palette.accent)
          .backgroundColor(Color.Transparent).onClick(() => this.watch?.pages.checkWait(true))
      }
    } else if (this.page.phase === 'running' || this.page.phase === 'stopping') {
      Text(this.page.phase === 'running' ? this.text('正在读取已批准的一页…', 'Reading the approved page…') :
        this.text('正在停止读取…', 'Stopping the read…')).id('changes-page-status')
        .fontFamily(this.palette.fontFamily).fontSize(12).fontColor(this.palette.muted).width('100%')
      if (this.page.phase === 'running') {
        Button(this.text('停止读取', 'Stop reading'), { type: ButtonType.Normal })
          .id('changes-page-stop').height(38).fontSize(12).fontColor(this.palette.accent)
          .backgroundColor(Color.Transparent).onClick(() => this.watch?.pages.stop())
      }
    } else if (this.page.phase === 'checking') {
      this.Note(this.text('正在核对原资料库的游标…', 'Checking the cursor in the original library…'))
    } else if (this.page.phase === 'received' || this.page.phase === 'stopped') {
      if (this.page.phase === 'stopped') {
        Text(this.text('已停止读取。', 'The read was stopped.')).id('changes-page-stopped')
          .fontFamily(this.palette.fontFamily).fontSize(12).fontColor(this.palette.muted).width('100%')
      }
      if (this.page.receipt) {
        Text(this.text('已确认 ' + this.page.receipt.acknowledged + ' / ' + this.page.receipt.offered + ' 条',
          'Acknowledged ' + this.page.receipt.acknowledged + ' of ' + this.page.receipt.offered))
          .id('changes-page-receipt').fontFamily(this.palette.fontFamily).fontSize(13).fontColor(this.palette.ink).width('100%')
        if (this.page.phase === 'received' && !this.page.receipt.complete) {
          this.Note(this.text('插件未完成整页。', 'The plugin did not complete the page.'))
        }
        this.Note(this.page.receipt.pending ? this.text('还有待读变更。', 'More changes are available.') :
          this.text('所选卡片暂无待读变更。', 'The selected cards have no pending changes.'))
        if (this.page.receipt.latest) { this.PageCursor(this.page.receipt.latest) }
      }
    } else if (this.page.phase === 'verified' && this.page.checkpoint) {
      this.Note(this.page.checkpoint.pending ? this.text('原资料库仍有待读变更。', 'There are pending changes in the original library.') :
        this.text('原资料库暂无待读变更。', 'The original library has no pending changes.'))
      if (this.page.checkpoint.latest) { this.PageCursor(this.page.checkpoint.latest) }
      if (this.bookmarkStatus(this.page.checkpoint.bookmarkState)) {
        this.Note(this.bookmarkStatus(this.page.checkpoint.bookmarkState))
      }
    } else if (this.page.phase === 'unknown') {
      this.Note(this.text('本次读取结果待核对。', 'The result of this read needs to be checked.'))
      if (this.entry?.enabled) {
        Button(this.text('核对原范围', 'Check the original selection'), { type: ButtonType.Normal })
          .id('changes-page-recover').height(38).fontSize(12).fontColor(this.palette.accent)
          .backgroundColor(Color.Transparent).enabled(this.available).onClick(() => this.check())
      } else if (this.available) {
        this.Note(this.text('请加载并启用原版本的插件，再核对原范围。',
          'Load and enable the original plugin version to check its selection.'))
      }
    } else if (this.page.phase === 'rejected') {
      this.Note(this.page.problem === 'PluginChangesBookmarkChanged' ?
        this.text('书签已变更，请核对当前续读位置。', 'The bookmark changed. Check the current cursor.') :
        this.text('这次读取未完成，请核对插件与卡片。', 'The read did not finish. Check the plugin and card selection.'))
    }
  }

  @Builder
  PageCursor(cursor: string) {
    this.Note(this.text('已确认游标', 'Confirmed cursor'))
    Text(cursor).id('changes-page-cursor').fontSize(12).fontColor(this.palette.ink)
      .width('100%').wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.LocalDevice)
    Button(this.text('用此游标续读', 'Resume from this cursor'), { type: ButtonType.Normal })
      .id('changes-use-cursor').height(36).fontSize(12).fontColor(this.palette.accent).backgroundColor(Color.Transparent)
      .enabled(this.available && !this.busy()).onClick((): void => {
        if (this.page.selection) { this.cards = this.page.selection.reviewedChanges.cards.join('\n'); }
        this.editScope('changes-bookmark', cursor);
        this.expanded = true;
      })
  }

  @Builder
  HardwareField(field: string, label: string) {
    Column() {
      EditorTextField({
        value: field === 'changes-card-ids' ? this.cards : field === 'changes-bookmark' ? this.bookmark : this.pageSize,
        fieldId: field, label, singleLine: field !== 'changes-card-ids', minLines: 3, maxLines: 5,
        fontFamily: this.palette.fontFamily, ink: this.palette.ink, muted: this.palette.muted, accent: this.palette.accent,
        editingEnabled: this.available && !this.busy(), hardwareKeyboard: true,
        onText: (value: string, preview?: PreviewText): void => {
          if (preview) { return; }
          this.editScope(field, value);
        }
      })
    }.width(field === 'changes-page-size' ? 110 : '100%').borderRadius(this.palette.radius)
      .backgroundColor(this.palette.line)
  }

  build() {
    Column({ space: 8 }) {
      if (this.retained) {
        Text(this.page.selection?.id ?? '').id('changes-retained-package').fontFamily(this.palette.fontFamily)
          .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.ink).width('100%').wordBreak(WordBreak.BREAK_ALL)
      } else if (this.view.phase === 'watching') {
        if (this.here()) {
          Text(this.text('正在观察', 'Watching') + '\n' + this.view.cardIds).id('changes-active-cards')
            .fontFamily(this.palette.fontFamily).fontSize(13).fontColor(this.palette.ink)
            .width('100%').wordBreak(WordBreak.BREAK_ALL)
          Text(this.progress(this.view.pending)).id('changes-watch-progress').fontFamily(this.palette.fontFamily)
            .fontSize(12).fontColor(this.palette.muted).width('100%')
          if (this.bookmarkStatus(this.view.bookmarkState)) { this.Note(this.bookmarkStatus(this.view.bookmarkState)) }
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
      }
      if (this.entry?.enabled) {
          Button(this.expanded ? this.text('收起变更选项', 'Close changes options') :
            this.text('卡片变更…', 'Card changes…'), { type: ButtonType.Normal })
            .id('changes-options:' + this.entry.id).height(38).fontSize(12)
            .fontColor(this.palette.accent).backgroundColor(Color.Transparent).enabled(this.available)
            .onClick((): void => { this.expanded = !this.expanded; this.problem = ''; })
          if (this.expanded) {
            if (!this.useSystemKeyboard) {
              Button(this.softKeyboard ? this.text('使用键鼠输入', 'Use keyboard input') :
                this.text('启用软键盘', 'Enable on-screen keyboard'), { type: ButtonType.Normal })
                .id('changes-keyboard-mode').height(38).fontSize(12).fontColor(this.palette.accent)
                .backgroundColor(Color.Transparent).enabled(this.available && !this.busy())
                .onClick((): void => { this.softKeyboard = !this.softKeyboard; })
            }
            this.Note(this.text('卡片 ID，每行一个，可从卡片菜单复制。', 'Enter one card ID per line. Copy IDs from the card menu.'))
            if (this.hardwareKeyboard()) {
              this.HardwareField('changes-card-ids', this.text('卡片 ID', 'Card IDs'))
            } else {
              TextArea({ text: this.cards }).id('changes-card-ids').width('100%').height(96).maxLength(9000)
                .fontSize(13).fontColor(this.palette.ink).fontFamily(this.palette.fontFamily)
                .borderRadius(this.palette.radius).backgroundColor(this.palette.line).enabled(this.available && !this.busy())
                .onChange((value: string): void => this.editScope('changes-card-ids', value))
            }
            this.Note(this.text('续读书签（可选）', 'Bookmark (optional)'))
            if (this.hardwareKeyboard()) {
              this.HardwareField('changes-bookmark', this.text('续读书签', 'Bookmark'))
            } else {
              TextInput({ text: this.bookmark }).id('changes-bookmark').width('100%').height(40).maxLength(384)
                .fontSize(13).fontColor(this.palette.ink).fontFamily(this.palette.fontFamily)
                .borderRadius(this.palette.radius).backgroundColor(this.palette.line).enabled(this.available && !this.busy())
                .onChange((value: string): void => this.editScope('changes-bookmark', value))
            }
            if ((this.entry.maxChangesPageSize ?? 0) > 0) {
              this.Note(this.text('每页条数', 'Records per page'))
              if (this.hardwareKeyboard()) {
                this.HardwareField('changes-page-size', this.text('每页条数', 'Records per page'))
              } else {
                TextInput({ text: this.pageSize }).id('changes-page-size').type(InputType.Number).width(92).height(40).maxLength(2)
                  .fontSize(13).fontColor(this.palette.ink).fontFamily(this.palette.fontFamily)
                  .borderRadius(this.palette.radius).backgroundColor(this.palette.line)
                  .enabled(this.available && !this.busy())
                  .onChange((value: string): void => { this.pageSize = value; this.problem = ''; })
              }
              Button(this.text('核对续读位置', 'Check resume position'), { type: ButtonType.Normal })
                .id('changes-checkpoint').height(38).fontSize(12).fontColor(this.palette.accent)
                .backgroundColor(Color.Transparent).enabled(this.available && !this.busy() && !this.requiresCheck())
                .onClick(() => this.check())
              if ((this.entry.maxChangesWaitMs ?? 0) > 0) {
                Row({ space: 8 }) {
                  Checkbox({ name: 'once', group: 'changes-wait:' + this.entry.id }).id('changes-wait-once')
                    .width(22).height(22).select(this.waitForChanges).selectedColor(this.palette.accent)
                    .enabled(this.available && !this.busy()).onChange((checked: boolean): void => { this.waitForChanges = checked; })
                  Text(this.text('等待下一页变更并运行一次', 'Wait for changes and run one page'))
                    .fontFamily(this.palette.fontFamily).fontSize(12).fontColor(this.palette.ink).layoutWeight(1)
                }.width('100%').height(38)
              }
              Button(this.waitForChanges ? this.text('复核并等待下一页', 'Review and wait') :
                this.text('复核并读取一页', 'Review and read one page'), { type: ButtonType.Normal })
                .id('changes-review-page').height(38).fontSize(12).borderRadius(this.palette.radius)
                .fontColor(Color.White).backgroundColor(this.palette.accent)
                .enabled(this.available && !this.busy() && !this.requiresCheck())
                .onClick((): void => this.review(true))
            }
            if (this.problem) { this.Note(this.formProblem()) }
            Button(this.text('复核观察范围', 'Review watch selection'), { type: ButtonType.Normal })
              .id('changes-review-scope:' + this.entry.id).height(38).fontSize(12).fontColor(this.palette.accent)
              .backgroundColor(Color.Transparent).enabled(this.available && !this.busy() && this.view.phase !== 'watching')
              .onClick((): void => this.review(false))
          }
      }
      if (this.retained || this.pageHere()) { this.PageStatus() }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
