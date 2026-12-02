import { ContentIdentity, ContentInput, ContentKind, ContentResult, ContentReview,
  cancelContentTask, checkContentWrite, contentKinds, displayContentChunk, isContentWrite,
  pendingContentWrite, reviewContentTask, runContentTask } from '../model/PluginContentWorkbench';
import { PluginEntry } from '../model/PluginWorkbench';
import { PluginFormPalette } from './PluginForm';

@Builder
function ContentValue(id: string, label: string, value: string, palette: PluginFormPalette) {
  Column({ space: 4 }) {
    if (label) { Text(label).fontSize(12).fontColor(palette.muted).fontFamily(palette.fontFamily) }
    Text(value).id(id).fontSize(14).fontColor(palette.ink).fontFamily(palette.fontFamily)
      .width('100%').wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.LocalDevice)
  }.width('100%').alignItems(HorizontalAlign.Start)
}

@Component
struct ContentTaskField {
  @Link value: string;
  @Prop locked: boolean = false;
  label: string = '';
  fieldId: string = '';
  multiline: boolean = false;
  palette: PluginFormPalette = new PluginFormPalette();

  build() {
    Column({ space: 5 }) {
      Text(this.label).fontSize(12).fontColor(this.palette.muted).fontFamily(this.palette.fontFamily)
      if (this.multiline) {
        TextArea({ text: this.value }).id(this.fieldId).height(92).fontSize(14).fontColor(this.palette.ink)
          .fontFamily(this.palette.fontFamily).backgroundColor(this.palette.line).enableKeyboardOnFocus(false)
          .borderRadius(this.palette.radius).enabled(!this.locked).onChange((next: string): void => {
            if (!this.locked) { this.value = next; }
          })
      } else {
        TextInput({ text: this.value }).id(this.fieldId).height(40).fontSize(14).fontColor(this.palette.ink)
          .fontFamily(this.palette.fontFamily).backgroundColor(this.palette.line).enableKeyboardOnFocus(false)
          .borderRadius(this.palette.radius).enabled(!this.locked).onChange((next: string): void => {
            if (!this.locked) { this.value = next; }
          })
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}

@CustomDialog
export struct PluginContentDialog {
  controller?: CustomDialogController;
  entry?: PluginEntry;
  catalogRevision: string = '';
  locale: string = 'zh';
  surface: string = '#FFFFFF';
  palette: PluginFormPalette = new PluginFormPalette();
  isCurrent: () => boolean = (): boolean => false;
  onBusy: (busy: boolean) => void = (): void => {};
  onClose: () => void = (): void => {};
  @State private kinds: ContentKind[] = [];
  @State private kind: ContentKind = 'create';
  @State private card: string = '';
  @State private typeId: string = 'org.morrow.sdk.text';
  @State private revision: string = '1';
  @State private title: string = '';
  @State private body: string = '';
  @State private preview: string = '';
  @State private readOffset: string = '0';
  @State private lookup: string = '';
  @State private pending: ContentIdentity | undefined = undefined;
  @State private result: ContentResult | undefined = undefined;
  @State private resultCard: string = '';
  @State private error: string = '';
  @State private busy: boolean = false;
  private alive: boolean = false;
  private review?: ContentReview;
  private reviewDialog: CustomDialogController | undefined = undefined;

  aboutToAppear(): void {
    this.alive = true;
    if (!this.entry) { return; }
    this.kinds = contentKinds(this.entry);
    this.kind = this.kinds[0] ?? 'create';
    this.pending = pendingContentWrite(this.entry.id);
    if (this.pending) {
      this.card = this.pending.card;
      this.lookup = this.pending.operation;
    }
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.discardReview();
    this.reviewDialog?.close();
  }

  private text(zh: string, en: string): string { return this.locale === 'zh' ? zh : en; }

  private label(kind: ContentKind): string {
    switch (kind) {
      case 'create': return this.text('新建内容', 'Create content');
      case 'edit': return this.text('编辑内容', 'Edit content');
      case 'read': return this.text('读取内容', 'Read content');
      case 'lookup': return this.text('查询操作结果', 'Query operation results');
    }
  }

  private options(): SelectOption[] {
    return this.kinds.map((kind: ContentKind): SelectOption => ({ value: this.label(kind) }));
  }

  private setBusy(busy: boolean): void {
    this.busy = busy;
    this.onBusy(busy);
  }

  private discardReview(): void {
    const review = this.review;
    this.review = undefined;
    if (review) { cancelContentTask(review).catch((): void => {}); }
  }

  private showReview(review: ContentReview, plugin: PluginEntry): void {
    this.review = review;
    const dialog = new CustomDialogController({
      builder: PluginContentReviewDialog({
        review, pluginName: plugin.name, operationLabel: this.label(review.request.kind),
        locale: this.locale, surface: this.surface, palette: this.palette,
        onCancel: (): void => {
          this.discardReview();
          this.setBusy(false);
          dialog.close();
        },
        onConfirm: (): void => {
          if (!this.alive || this.review !== review) { return; }
          this.review = undefined;
          dialog.close();
          this.run(review);
        }
      }),
      autoCancel: false, alignment: DialogAlignment.Center, customStyle: true,
      onDidDisappear: (): void => {
        if (this.reviewDialog !== dialog) { return; }
        this.reviewDialog = undefined;
        if (this.review) {
          this.discardReview();
          if (this.alive) { this.setBusy(false); }
        }
      }
    });
    this.reviewDialog = dialog;
    dialog.open();
  }

  private async prepare(): Promise<void> {
    const entry = this.entry;
    if (!this.alive || !entry || this.busy) { return; }
    if (!this.isCurrent()) { this.error = 'PluginLibraryRevisionChanged'; return; }
    const input: ContentInput = { kind: this.kind, card: this.card, typeId: this.typeId, revision: this.revision,
      title: this.title, body: this.body, preview: this.preview, offset: this.readOffset, lookup: this.lookup };
    this.setBusy(true);
    this.error = '';
    try {
      const review = await reviewContentTask(entry, this.catalogRevision, input);
      if (this.alive && this.isCurrent()) {
        this.showReview(review, entry);
      } else {
        await cancelContentTask(review);
      }
    } catch (error) {
      if (this.alive) { this.error = (error as Error).message; }
    } finally {
      if (this.alive && !this.reviewDialog) { this.setBusy(false); }
    }
  }

  private showResult(card: string, result: ContentResult): void {
    this.result = result;
    this.resultCard = card;
    if (result.receipt) { this.revision = result.receipt.revision; }
  }

  private async run(review: ContentReview): Promise<void> {
    if (!this.isCurrent()) {
      cancelContentTask(review).catch((): void => {});
      this.error = 'PluginLibraryRevisionChanged';
      this.setBusy(false);
      return;
    }
    this.error = '';
    this.result = undefined;
    if (isContentWrite(review.request.kind)) { this.lookup = review.request.operation; }
    try {
      const result = await runContentTask(review);
      if (this.alive) { this.showResult(review.request.card, result); }
    } catch (error) {
      if (this.alive) { this.error = (error as Error).message; }
    } finally {
      if (this.alive) {
        this.pending = pendingContentWrite(review.id);
        this.setBusy(false);
      }
    }
  }

  private async check(): Promise<void> {
    const pending = this.pending;
    const entry = this.entry;
    if (!this.alive || !entry || !pending || this.busy) { return; }
    this.setBusy(true);
    this.error = '';
    try {
      const result = await checkContentWrite(entry.id);
      if (this.alive) { this.showResult(pending.card, result); }
    } catch (error) {
      if (this.alive) { this.error = (error as Error).message; }
    } finally {
      if (this.alive) {
        this.pending = pendingContentWrite(entry.id);
        this.setBusy(false);
      }
    }
  }

  private problem(): string {
    switch (this.error) {
      case 'PluginContentInputInvalid':
      case 'InvalidDraftInteger':
        return this.text('请检查卡片 ID、修订号和内容长度。', 'Check the card ID, revision, and content limits.');
      case 'PluginContentHostOwned':
        return this.text('此内容类型由工作台管理。请在原编辑器中修改。', 'Edit this Workbench content in its original editor.');
      case 'PluginLibraryRevisionChanged':
      case 'PluginSelectionChanged':
      case 'PluginContentReviewChanged':
        return this.text('插件状态已变化，请关闭后重新打开任务。', 'The plugin changed. Close and reopen the task.');
      case 'PluginCardPermissionRequired':
        return this.text('请在插件管理核对所需权限。', 'Review the required permission in Plugin Management.');
      default: return this.error;
    }
  }

  private summary(result: ContentResult): string {
    const card = this.resultCard + '\n';
    const operation = this.text('操作 ID', 'Operation ID');
    if (result.receipt) {
      return card + this.text('已核对提交', 'Commit verified') + '\n' +
        this.text('修订号', 'Revision') + '  ' + result.receipt.revision + '\n' +
        operation + '\n' + result.receipt.operation + '\n' + this.text('事件 ID', 'Event ID') + '\n' + result.receipt.event;
    }
    if (result.status === 'chunk') {
      const size = Math.min(32768, Number(result.total) - Number(result.offset));
      return card + this.text('读取内容', 'Read content') + '  ' + result.offset + ' + ' + size + ' / ' + result.total +
        '\n' + displayContentChunk(result.bytes ?? '');
    }
    if (result.status === 'absent') {
      return card + this.text('尚未查到此卡片和操作的提交记录。', 'No commit was found for this card and operation.') +
        '\n' + result.lookup;
    }
    return card + this.text('任务被拒绝', 'Task rejected') + '  ' + result.failure;
  }

  @Builder
  EditFields() {
    ContentValue('plugin-content-name', '', this.entry?.name ?? '', this.palette)
    Select(this.options()).id('plugin-content-action').selected(this.kinds.indexOf(this.kind)).value(this.label(this.kind))
      .fontColor(this.palette.ink).enabled(!this.busy).onSelect((index: number): void => {
        if (index >= 0 && index < this.kinds.length) { this.kind = this.kinds[index]; this.error = ''; }
      })
    ContentTaskField({ value: $card, fieldId: 'plugin-content-card', label: this.text('精确卡片标识', 'Exact card ID'),
      locked: this.busy, palette: this.palette })
    if (this.kind === 'create') {
      ContentTaskField({ value: $typeId, fieldId: 'plugin-content-type', label: this.text('卡片类型', 'Card type'),
        locked: this.busy, palette: this.palette })
    }
    if (this.kind === 'edit' || this.kind === 'read') {
      ContentTaskField({ value: $revision, fieldId: 'plugin-content-revision', label: this.text('修订号', 'Revision'),
        locked: this.busy, palette: this.palette })
    }
    if (isContentWrite(this.kind)) {
      ContentTaskField({ value: $title, fieldId: 'plugin-content-title', label: this.text('标题', 'Title'),
        locked: this.busy, palette: this.palette })
      ContentTaskField({ value: $body, fieldId: 'plugin-content-body', label: this.text('正文（UTF-8）', 'Body (UTF-8)'),
        locked: this.busy, palette: this.palette, multiline: true })
    }
    if (this.kind === 'edit') {
      ContentTaskField({ value: $preview, fieldId: 'plugin-content-preview', label: this.text('预览文字', 'Preview text'),
        locked: this.busy, palette: this.palette })
    }
    if (this.kind === 'read') {
      ContentTaskField({ value: $readOffset, fieldId: 'plugin-content-offset', label: this.text('读取偏移（字节）', 'Read offset (bytes)'),
        locked: this.busy, palette: this.palette })
    }
    if (this.kind === 'lookup') {
      ContentTaskField({ value: $lookup, fieldId: 'plugin-content-operation', label: this.text('操作 ID', 'Operation ID'),
        locked: this.busy, palette: this.palette })
    }
    if (this.pending) {
      Text(this.text('结果未确认。再次写入前，请先核对提交。', 'Check this commit before writing again.') +
        '\n' + this.pending.card + '\n' + this.pending.operation).id('plugin-content-unknown')
        .fontSize(14).fontColor(this.palette.ink).fontFamily(this.palette.fontFamily).width('100%')
        .wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.LocalDevice)
      Button(this.text('核对上次写入', 'Check last write'), { type: ButtonType.Normal }).id('plugin-content-check')
        .height(36).borderRadius(this.palette.radius).fontColor(this.palette.accent).backgroundColor(Color.Transparent)
        .enabled(!this.busy).onClick((): void => { this.check(); })
    }
    if (this.error) {
      Text(this.problem()).id('plugin-content-error').fontSize(14).fontColor(this.palette.ink)
        .fontFamily(this.palette.fontFamily).width('100%').wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.LocalDevice)
    }
    if (this.result) {
      Text(this.summary(this.result)).id('plugin-content-result').fontSize(14).fontColor(this.palette.ink)
        .fontFamily(this.palette.fontFamily).width('100%').wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.LocalDevice)
    }
  }

  build() {
    Column({ space: 16 }) {
      Text(this.text('卡片任务', 'Card task'))
        .fontFamily(this.palette.fontFamily).fontSize(20).fontColor(this.palette.ink).fontWeight(FontWeight.Medium)
      Scroll() {
        Column({ space: 12 }) { this.EditFields() }.width('100%').alignItems(HorizontalAlign.Start)
      }.id('plugin-content-edit-scroll').width('100%').constraintSize({ maxHeight: '64%' }).scrollBar(BarState.Auto)
      Row({ space: 8 }) {
        Blank()
        if (this.busy) { LoadingProgress().width(20).height(20).color(this.palette.accent) }
        Button(this.text('关闭', 'Close'), { type: ButtonType.Normal }).id('plugin-content-close')
          .height(40).fontSize(13).fontColor(this.palette.muted).backgroundColor(Color.Transparent)
          .enabled(!this.busy).onClick((): void => { this.onClose(); })
        Button(this.text('复核卡片任务', 'Review card task'), { type: ButtonType.Normal })
          .id('plugin-content-review').height(40).fontSize(13).borderRadius(this.palette.radius)
          .fontColor(Color.White).backgroundColor(this.palette.accent)
          .enabled(!this.busy && this.kinds.length > 0 && (!this.pending || !isContentWrite(this.kind)))
          .onClick((): void => { this.prepare(); })
      }.width('100%')
    }.id('plugin-content-dialog').width('92%').constraintSize({ maxWidth: 500 }).padding(22)
      .alignItems(HorizontalAlign.Start).backgroundColor(this.surface).borderRadius(24)
  }
}

@CustomDialog
struct PluginContentReviewDialog {
  controller?: CustomDialogController;
  review?: ContentReview;
  pluginName: string = '';
  operationLabel: string = '';
  locale: string = 'zh';
  surface: string = '#FFFFFF';
  palette: PluginFormPalette = new PluginFormPalette();
  onCancel: () => void = (): void => {};
  onConfirm: () => void = (): void => {};

  private text(zh: string, en: string): string { return this.locale === 'zh' ? zh : en; }

  @Builder
  ReviewedFields(review: ContentReview) {
    ContentValue('plugin-content-reviewed-plugin', this.operationLabel,
      this.pluginName && this.pluginName !== review.id ? this.pluginName + '\n' + review.id : review.id, this.palette)
    ContentValue('plugin-content-reviewed-digest', this.text('插件包摘要', 'Package digest'), review.digest, this.palette)
    ContentValue('plugin-content-reviewed-card', this.text('精确卡片标识', 'Exact card ID'), review.request.card, this.palette)
    if (review.request.kind === 'create') {
      ContentValue('plugin-content-reviewed-type', this.text('卡片类型', 'Card type'), review.request.typeId, this.palette)
    }
    if (review.request.kind === 'edit' || review.request.kind === 'read') {
      ContentValue('plugin-content-reviewed-revision', this.text('修订号', 'Revision'), review.request.revision, this.palette)
    }
    if (review.request.kind === 'read') {
      ContentValue('plugin-content-reviewed-offset', this.text('读取偏移（字节）', 'Read offset (bytes)'),
        review.request.offset + ' (+32768)', this.palette)
    }
    if (isContentWrite(review.request.kind)) {
      ContentValue('plugin-content-reviewed-title', this.text('标题', 'Title'), review.request.title, this.palette)
      ContentValue('plugin-content-reviewed-body', this.text('正文（UTF-8）', 'Body (UTF-8)'), review.request.body, this.palette)
    }
    if (review.request.kind === 'edit') {
      ContentValue('plugin-content-reviewed-preview', this.text('预览文字', 'Preview text'), review.request.preview, this.palette)
    }
    ContentValue('plugin-content-reviewed-operation', this.text('操作 ID', 'Operation ID'),
      review.request.kind === 'lookup' ? review.request.lookup : review.request.operation, this.palette)
  }

  build() {
    Column({ space: 16 }) {
      Text(this.text('复核卡片任务', 'Review card task'))
        .fontFamily(this.palette.fontFamily).fontSize(20).fontColor(this.palette.ink).fontWeight(FontWeight.Medium)
      if (this.review) {
        Scroll() {
          Column({ space: 12 }) { this.ReviewedFields(this.review) }.width('100%').alignItems(HorizontalAlign.Start)
        }.id('plugin-content-review-scroll').width('100%').constraintSize({ maxHeight: '64%' }).scrollBar(BarState.Auto)
      }
      Row({ space: 8 }) {
        Blank()
        Button(this.text('取消', 'Cancel'), { type: ButtonType.Normal })
          .id('plugin-content-cancel').height(40).fontSize(13).fontColor(this.palette.muted).backgroundColor(Color.Transparent)
          .onClick((): void => { this.onCancel(); })
        Button(this.text('批准并运行一次', 'Approve once and run'), { type: ButtonType.Normal })
          .id('plugin-content-confirm').height(40).fontSize(13).borderRadius(this.palette.radius)
          .fontColor(Color.White).backgroundColor(this.palette.accent).onClick((): void => { this.onConfirm(); })
      }.width('100%')
    }.id('plugin-content-confirmation').width('92%').constraintSize({ maxWidth: 500 }).padding(22)
      .alignItems(HorizontalAlign.Start).backgroundColor(this.surface).borderRadius(24)
  }
}
