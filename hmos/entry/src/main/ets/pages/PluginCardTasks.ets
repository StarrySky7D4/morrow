import { util } from '@kit.ArkTS';
import { AssetView } from '../model/Attachments';
import { CardTaskKind, CardTaskPlugin, CardTaskIntent, CardTaskResult, ReviewedCardEdit, cancelCardEdit, cardSavedResult,
  checkCardTask, createCardTask, pendingCardTask, previewCardEdit, readCardTaskPlugins, runCardTask } from '../model/PluginCardWorkbench';
import { formatResult, PluginOutput } from '../model/PluginWorkbench';
import { PluginFormPalette } from './PluginForm';

@Component
export struct PluginCardTasks {
  @Prop cardId: string = '';
  @Prop cardRevision: string = '';
  @Prop cardTitle: string = '';
  @Prop assets: AssetView[] = [];
  @Prop locale: string = 'zh';
  @Prop palette: PluginFormPalette = new PluginFormPalette();
  @Prop active: boolean = true;
  onCommitted: (card: string) => Promise<void> = async (): Promise<void> => {};
  @State private entries: CardTaskPlugin[] = [];
  @State private pluginIndex: number = -1;
  @State private commandIndex: number = -1;
  @State private assetIndex: number = -1;
  @State private handlerIndex: number = -1;
  @State private title: string = '';
  @State private lookup: string = '';
  @State private busy: boolean = true;
  @State private loaded: boolean = false;
  @State private after: string = '';
  @State private error: string = '';
  @State private result: CardTaskResult | undefined = undefined;
  @State private pending: CardTaskIntent | undefined = undefined;
  @State private edit: ReviewedCardEdit | undefined = undefined;
  @State private wideReview: boolean = false;
  @State private lookupAbsent: boolean = false;
  private revision: string = '';
  private alive: boolean = false;

  aboutToAppear(): void {
    this.alive = true;
    this.title = this.cardTitle;
    this.pending = pendingCardTask(this.cardId);
    this.result = cardSavedResult(this.cardId, this.cardRevision);
    this.load(false);
  }

  aboutToDisappear(): void { this.alive = false; this.discardEdit(); }

  private text(zh: string, en: string): string { return this.locale === 'zh' ? zh : en; }

  private label(kind: CardTaskKind): string {
    switch (kind) {
      case 'summary': return this.text('读取摘要', 'Read summary');
      case 'rename': return this.text('改名', 'Rename');
      case 'operation': return this.text('查询操作', 'Look up operation');
      case 'attachment': return this.text('读取附件', 'Read attachment');
      case 'content': return this.text('读取内容字节', 'Read content bytes');
      case 'edit': return this.text('转换正文', 'Transform body');
    }
  }

  private pluginLabel(plugin: CardTaskPlugin): string { return plugin.name + ' · ' + plugin.version; }

  private commands(): CardTaskKind[] {
    const plugin = this.entries[this.pluginIndex];
    if (!plugin) { return []; }
    return plugin.editHandlers.length ? plugin.commands.concat('edit') : plugin.commands;
  }

  private kind(): CardTaskKind | undefined { return this.commands()[this.commandIndex]; }

  private handler(): string {
    const handlers = this.entries[this.pluginIndex]?.editHandlers;
    return (handlers?.length === 1 ? handlers[0] : handlers?.[this.handlerIndex]) ?? '';
  }

  private canRun(): boolean {
    if (!this.active || this.busy || this.pending || this.edit) { return false; }
    switch (this.kind()) {
      case 'rename': return this.title !== this.cardTitle;
      case 'operation': return this.lookup.trim().length > 0;
      case 'attachment': return !!this.assets[this.assetIndex];
      case 'edit': return this.handler().length > 0;
      case 'summary':
      case 'content': return true;
      default: return false;
    }
  }

  private async load(more: boolean): Promise<void> {
    this.busy = true;
    this.error = '';
    try {
      const page = await readCardTaskPlugins(more ? this.revision : '', more ? this.after : '');
      if (!this.alive) { return; }
      this.entries = more ? this.entries.concat(page.entries) : page.entries;
      this.after = page.after ?? '';
      this.revision = page.revision;
      this.loaded = true;
      if (!more) {
        this.pluginIndex = -1;
        this.commandIndex = -1;
        this.handlerIndex = -1;
      }
    } catch (error) {
      if (this.alive) { this.error = (error as Error).message; }
    } finally {
      if (this.alive) { this.busy = false; }
    }
  }

  private ask(offset: string): void {
    const plugin = this.entries[this.pluginIndex];
    const kind = this.kind();
    if (!plugin || !kind || !this.canRun()) { return; }
    if (kind === 'edit') {
      const handler = this.handler();
      const revision = this.cardRevision;
      this.getUIContext().showAlertDialog({
        title: this.label(kind) + ' · ' + this.pluginLabel(plugin),
        message: this.cardTitle + '\n' + this.text('允许此插件读取当前卡片的正文，生成替换预览。',
          'Allow this plugin to read the body of this card and preview a replacement.'),
        primaryButton: { value: this.text('取消', 'Cancel'), action: (): void => {} },
        secondaryButton: { value: this.text('生成预览', 'Preview'), action: (): void => {
          if (this.alive && this.canRun() && this.cardRevision === revision && this.handler() === handler &&
            this.entries[this.pluginIndex]?.digest === plugin.digest && this.kind() === 'edit') {
            this.reviewEdit(plugin, handler);
          }
        } }
      });
      return;
    }
    const attachment = kind === 'attachment' ? this.assets[this.assetIndex] : undefined;
    const intent = createCardTask(plugin, this.revision, {
      card: this.cardId, revision: this.cardRevision, operation: '', title: kind === 'rename' ? this.title : undefined,
      attachment: attachment?.id, offset, lookup: kind === 'operation' ? this.lookup.trim() : undefined
    }, kind);
    const caption = kind === 'rename' ? this.cardTitle + ' → ' + intent.title : attachment ? attachment.name : this.cardTitle;
    const snapshot = this.cardRevision;
    this.getUIContext().showAlertDialog({
      title: this.label(kind) + ' · ' + this.pluginLabel(plugin), message: caption,
      primaryButton: { value: this.text('取消', 'Cancel'), action: (): void => {} },
      secondaryButton: { value: this.text('确认执行', 'Run task'), action: (): void => {
        if (this.alive && this.active && !this.busy && this.cardRevision === snapshot &&
          this.entries[this.pluginIndex]?.digest === plugin.digest && this.kind() === kind) { this.run(intent); }
      } }
    });
  }

  private async reviewEdit(plugin: CardTaskPlugin, handler: string): Promise<void> {
    this.busy = true;
    this.result = undefined;
    this.error = '';
    try {
      const edit = await previewCardEdit(plugin, this.revision, this.cardId, this.cardRevision, this.cardTitle, handler);
      if (this.alive && this.active && this.cardId === edit.task.card && this.cardRevision === edit.revision) {
        this.edit = edit;
      } else {
        await cancelCardEdit(edit);
      }
    } catch (error) {
      if (this.alive) { this.error = (error as Error).message; }
    } finally {
      if (this.alive) { this.busy = false; }
    }
  }

  private discardEdit(): void {
    const edit = this.edit;
    this.edit = undefined;
    if (edit) { cancelCardEdit(edit).catch((): void => {}); }
  }

  private applyEdit(edit: ReviewedCardEdit): void {
    if (!this.alive || !this.active || this.busy || this.pending || !this.edit ||
      this.edit.task.operation !== edit.task.operation || this.cardId !== edit.task.card || this.cardRevision !== edit.revision) { return; }
    this.edit = undefined;
    this.run(edit.task);
  }

  private async run(intent: CardTaskIntent): Promise<void> {
    if (!this.active || this.busy) { return; }
    this.busy = true;
    this.lookupAbsent = false;
    this.error = '';
    this.result = undefined;
    try {
      const result = await runCardTask(intent);
      if (this.alive) { this.result = result; }
      if (result.receipt && (intent.kind === 'rename' || intent.kind === 'edit')) { await this.onCommitted(intent.card); }
    } catch (error) {
      if (this.alive) { this.error = (error as Error).message; }
    } finally {
      if (this.alive) {
        this.pending = pendingCardTask(this.cardId);
        this.busy = false;
      }
    }
  }

  private async check(): Promise<void> {
    const intent = this.pending;
    if (!intent || !this.active || this.busy) { return; }
    this.busy = true;
    this.error = '';
    try {
      const lookup = await checkCardTask(intent);
      if (this.alive) {
        this.lookupAbsent = lookup.status === 'absent';
        if (lookup.receipt) { this.result = cardSavedResult(intent.card, lookup.receipt.revision); }
      }
      if (lookup.receipt) { await this.onCommitted(intent.card); }
    } catch (error) {
      if (this.alive) { this.error = (error as Error).message; }
    } finally {
      if (this.alive) {
        this.pending = pendingCardTask(this.cardId);
        this.busy = false;
      }
    }
  }

  private problem(): string {
    switch (this.error) {
      case 'PluginCardChanged': return this.text('卡片已更新，请返回详情重新打开任务。', 'The card changed. Return to details and reopen the task.');
      case 'PluginCardPermissionRequired': return this.text('请在插件管理核对所需权限。', 'Review the required permission in Plugin Management.');
      case 'PluginCardTitleInvalid': return this.text('标题不符合这张卡片的要求。', 'The title is invalid for this card.');
      case 'PluginCardEditUnchanged': return this.text('转换后的正文与当前正文相同。', 'The transformed body matches the current body.');
      case 'PluginCardEditOutputInvalid': return this.text('插件结果无法用作卡片正文。', 'The plugin result cannot be used as a card body.');
      case 'PluginCardEditChanged': return this.text('请重新生成预览，再确认替换。', 'Generate a new preview before replacing the body.');
      case 'PluginLibraryRevisionChanged':
      case 'PluginSelectionChanged': return this.text('插件已更新，请刷新列表。', 'The plugin changed. Refresh the list.');
      case 'PluginCardRefreshFailed': return this.text('修改已保存，请重新打开卡片查看。', 'The change was saved. Reopen the card to view it.');
      default: return this.text('任务未完成，请核对当前状态。', 'The task is incomplete. Check its current state.');
    }
  }

  private preview(encoded?: string): PluginOutput {
    try {
      return formatResult(encoded ? new util.Base64Helper().decodeSync(encoded) : new Uint8Array(0));
    } catch (_) { return { bytes: 0, text: this.text('无法显示结果', 'Could not display the result'), binary: false, truncated: false }; }
  }

  private resultText(result: CardTaskResult, output: PluginOutput): string {
    if (result.failure) {
      return this.text('工作台未执行请求 · ', 'Workbench rejected the request · ') + result.failure;
    }
    if (result.receipt) {
      if (result.status) { return this.text('已找到操作记录', 'Operation found'); }
      return result.editSaved ? this.text('正文已替换', 'Body replaced') : this.text('改名已保存', 'Rename saved');
    }
    if (result.status === 'absent') { return this.text('尚未查到操作记录。', 'No operation record was found.'); }
    return result.bytes === undefined ? result.title ?? '' : output.text || this.text('空片段', 'Empty chunk');
  }

  @Builder
  EditText(label: string, value: string, id: string) {
    Column({ space: 6 }) {
      Text(label).fontSize(11).fontColor(this.palette.muted).width('100%')
      Text(value.length ? value : this.text('空正文', 'Empty body')).id(id)
        .fontFamily(this.palette.fontFamily).fontSize(13).fontColor(this.palette.ink).width('100%')
        .wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.LocalDevice)
    }.alignItems(HorizontalAlign.Start).width('100%')
  }

  @Builder
  EditReview(edit: ReviewedCardEdit) {
    Column({ space: 12 }) {
      Text(this.text('核对正文修改', 'Review body changes')).id('plugin-card-edit-review')
        .fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.ink).width('100%')
      Text(this.pluginLabel(this.entries[this.pluginIndex]) + ' · ' + edit.handler)
        .fontSize(11).fontColor(this.palette.muted).width('100%')
      if (this.wideReview) {
        Row({ space: 16 }) {
          Column() { this.EditText(this.text('当前正文', 'Current body'), edit.before, 'plugin-card-edit-before') }.layoutWeight(1)
          Column() { this.EditText(this.text('转换结果', 'Transformed body'), edit.after, 'plugin-card-edit-after') }.layoutWeight(1)
        }.alignItems(VerticalAlign.Top).width('100%')
      } else {
        this.EditText(this.text('当前正文', 'Current body'), edit.before, 'plugin-card-edit-before')
        this.EditText(this.text('转换结果', 'Transformed body'), edit.after, 'plugin-card-edit-after')
      }
      Row({ space: 12 }) {
        Button(this.text('取消', 'Cancel'), { type: ButtonType.Normal }).id('plugin-card-edit-cancel')
          .layoutWeight(1).height(38).fontColor(this.palette.ink).backgroundColor(Color.Transparent)
          .onClick((): void => this.discardEdit())
        Button(this.text('替换正文', 'Replace body'), { type: ButtonType.Normal }).id('plugin-card-edit-apply')
          .layoutWeight(1).height(38).fontColor(this.palette.accent).backgroundColor(Color.Transparent)
          .enabled(this.active && !this.busy && this.cardRevision === edit.revision)
          .onClick((): void => this.applyEdit(edit))
      }.width('100%')
    }.width('100%')
  }

  @Builder
  Result(result: CardTaskResult, output: PluginOutput) {
    if (result.bytes !== undefined) {
      Text((result.offset ?? '0') + '–' + (result.next ?? '0') + ' / ' + (result.total ?? '0') + this.text(' 字节', ' bytes') +
        (output.binary ? this.text(' · 十六进制', ' · hexadecimal') : ''))
        .fontColor(this.palette.muted).fontSize(11).width('100%')
    }
    Text(this.resultText(result, output)).id('plugin-card-result').fontSize(13).fontColor(this.palette.ink)
      .width('100%').wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.LocalDevice)
    if (result.receipt) {
      if (result.guestConfirmed === false) {
        Text(this.text('工作台已核对保存记录，插件回执未确认。', 'The workbench verified the save. The plugin receipt is unconfirmed.'))
          .fontColor(this.palette.muted).fontSize(11).width('100%')
      }
      Text(result.receipt.operation).id('plugin-card-receipt-operation').fontFamily('monospace').fontColor(this.palette.muted).fontSize(10)
        .wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.LocalDevice).width('100%')
    } else if (result.bytes !== undefined) {
      if (output.truncated) {
        Text(this.text('预览已截断', 'Preview truncated')).fontColor(this.palette.muted).fontSize(11).width('100%')
      }
      if (Number(result.next) < Number(result.total)) {
        Button(this.text('读取下一段', 'Read next chunk'), { type: ButtonType.Normal }).id('plugin-card-next')
          .width('100%').height(36).fontSize(11).fontColor(this.palette.accent).backgroundColor(Color.Transparent)
          .enabled(this.canRun()).onClick((): void => this.ask(result.next ?? '0'))
      }
    } else if (result.preview) {
      Text(result.preview).fontSize(12).fontColor(this.palette.muted).width('100%').copyOption(CopyOptions.LocalDevice)
    }
  }

  @Builder
  Inputs() {
    if (this.kind() === 'edit' && this.entries[this.pluginIndex].editHandlers.length > 1) {
      Select(this.entries[this.pluginIndex].editHandlers.map((handler: string): SelectOption => { return { value: handler }; }))
        .id('plugin-card-edit-handler').selected(this.handlerIndex).width('100%').backgroundColor(Color.Transparent)
        .value(this.handler() || this.text('选择转换器', 'Choose transform'))
        .enabled(this.active && !this.busy).onSelect((index: number): void => { this.handlerIndex = index; this.result = undefined; })
    } else if (this.kind() === 'rename') {
      TextInput({ text: this.title, placeholder: this.text('新标题', 'New title') }).id('plugin-card-title')
        .maxLength(16384).width('100%').fontSize(13).fontColor(this.palette.ink).backgroundColor(Color.Transparent)
        .border({ width: 1, color: this.palette.line, radius: this.palette.radius }).enabled(this.active && !this.busy)
        .onChange((value: string): void => { this.title = value; this.result = undefined; })
    } else if (this.kind() === 'operation') {
      TextInput({ text: this.lookup, placeholder: this.text('操作 ID', 'Operation ID') }).id('plugin-card-operation')
        .width('100%').fontSize(13).fontColor(this.palette.ink).backgroundColor(Color.Transparent)
        .border({ width: 1, color: this.palette.line, radius: this.palette.radius }).enabled(this.active && !this.busy)
        .onChange((value: string): void => { this.lookup = value; this.result = undefined; })
    } else if (this.kind() === 'attachment') {
      if (this.assets.length > 0) {
        Select(this.assets.map((asset: AssetView): SelectOption => { return { value: asset.name }; }))
          .id('plugin-card-attachment').selected(this.assetIndex).width('100%').backgroundColor(Color.Transparent)
          .value(this.assets[this.assetIndex]?.name ?? this.text('选择附件', 'Choose attachment'))
          .enabled(this.active && !this.busy).onSelect((index: number): void => { this.assetIndex = index; this.result = undefined; })
      } else {
        Text(this.text('此卡片没有附件。', 'This card has no attachments.')).fontColor(this.palette.muted).fontSize(11).width('100%')
      }
    }
  }

  build() {
    Column({ space: 10 }) {
      if (this.pending) {
        Text((this.pending.kind === 'edit' ? this.text('待核对正文修改 · ', 'Body edit to check · ') :
          this.text('待核对改名 · ', 'Rename to check · ')) + this.pending.title)
          .fontSize(12).fontColor(this.palette.ink).width('100%')
        if (this.lookupAbsent) {
          Text(this.text('尚未查到提交，可以重试原请求。', 'The save was not found. You can retry the original request.'))
            .fontSize(11).fontColor(this.palette.muted).width('100%')
        }
        Button(this.pending.kind === 'edit' ? this.text('核对正文修改', 'Check body edit') : this.text('核对改名', 'Check rename'), { type: ButtonType.Normal })
          .id('plugin-card-check').height(38).width('100%').fontColor(this.palette.accent).backgroundColor(Color.Transparent)
          .enabled(this.active && !this.busy).onClick((): void => { this.check(); })
        if (this.lookupAbsent) {
          Button(this.text('重试原请求', 'Retry original request'), { type: ButtonType.Normal }).height(38).width('100%')
            .fontColor(this.palette.accent).backgroundColor(Color.Transparent).enabled(this.active && !this.busy)
            .onClick((): void => { if (this.pending) { this.run(this.pending); } })
        }
      } else if (this.edit) {
        this.EditReview(this.edit)
      } else if (this.entries.length > 0) {
        Select(this.entries.map((plugin: CardTaskPlugin): SelectOption => { return { value: this.pluginLabel(plugin) }; }))
          .id('plugin-card-package').selected(this.pluginIndex)
          .value(this.entries[this.pluginIndex] ? this.pluginLabel(this.entries[this.pluginIndex]) : this.text('选择插件', 'Choose plugin'))
          .width('100%').backgroundColor(Color.Transparent).enabled(this.active && !this.busy)
          .onSelect((index: number): void => { this.pluginIndex = index; this.commandIndex = -1; this.handlerIndex = -1; this.result = undefined; })
        if (this.entries[this.pluginIndex]) {
          Select(this.commands().map((kind: CardTaskKind): SelectOption => { return { value: this.label(kind) }; }))
            .id('plugin-card-kind').selected(this.commandIndex)
            .value(this.kind() ? this.label(this.commands()[this.commandIndex]) : this.text('选择任务', 'Choose task'))
            .width('100%').backgroundColor(Color.Transparent).enabled(this.active && !this.busy)
            .onSelect((index: number): void => { this.commandIndex = index; this.result = undefined; })
          this.Inputs()
          Button(this.kind() === 'edit' ? this.text('预览修改', 'Preview change') : this.text('运行任务', 'Run task'),
            { type: ButtonType.Normal }).id('plugin-card-run').width('100%')
            .height(38).fontColor(this.palette.accent).backgroundColor(Color.Transparent)
            .border({ width: 1, color: this.palette.line, radius: this.palette.radius }).enabled(this.canRun())
            .onClick((): void => this.ask('0'))
        }
      } else if (this.loaded && !this.after) {
        Text(this.text('请在插件管理启用支持卡片任务的插件，并批准所需权限。',
          'Enable a card task plugin and approve its permission in Plugin Management.'))
          .fontSize(12).fontColor(this.palette.muted).width('100%')
      }
      if (this.after && !this.pending && !this.edit) {
        Button(this.text('加载更多插件', 'Load more plugins'), { type: ButtonType.Normal }).width('100%').height(36)
          .fontSize(11).fontColor(this.palette.accent).backgroundColor(Color.Transparent)
          .enabled(this.active && !this.busy).onClick((): void => { this.load(true); })
      }
      if (this.busy) { LoadingProgress().width(20).height(20).color(this.palette.accent) }
      if (this.result) { this.Result(this.result, this.preview(this.result.bytes)) }
      if (this.error) {
        Text(this.problem()).id('plugin-card-error').fontSize(11).fontColor(this.palette.muted).width('100%')
        if (!this.pending) {
          Button(this.text('刷新插件', 'Refresh plugins'), { type: ButtonType.Normal }).width('100%').height(36)
            .fontSize(11).fontColor(this.palette.accent).backgroundColor(Color.Transparent)
            .enabled(this.active && !this.busy).onClick((): void => { this.load(false); })
        }
      }
    }.alignItems(HorizontalAlign.Start).width('100%')
      .onAreaChange((_, current: Area): void => { this.wideReview = Number(current.width) >= 600; })
  }
}
