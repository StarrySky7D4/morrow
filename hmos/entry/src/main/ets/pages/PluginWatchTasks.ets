import { common } from '@kit.AbilityKit';
import { FileTaskError } from '../model/PluginFileTasks';
import { choosePluginFolderHandle, SelectedPluginFile } from '../model/PluginFiles';
import { PluginEntry } from '../model/PluginWorkbench';
import { WatchChoice, WatchCommand, WatchReceipt, WatchView, controlWatch, prepareWatch, submitWatch,
  watchChoices, watchPendingSubmission } from '../model/PluginWatchWorkbench';
import { PluginFormPalette } from './PluginForm';

@Extend(Button)
function watchAction(palette: PluginFormPalette) {
  .height(38).fontSize(12).fontColor(palette.accent).backgroundColor(Color.Transparent)
}

@Component
struct WatchLimitField {
  @Link value: string;
  @Prop editable: boolean = false;
  fieldId: string = '';
  label: string = '';
  palette: PluginFormPalette = new PluginFormPalette();

  build() {
    Column({ space: 4 }) {
      Text(this.label).fontSize(11).fontColor(this.palette.muted).fontFamily(this.palette.fontFamily)
      TextInput({ text: this.value }).id(this.fieldId).type(InputType.Number).enableKeyboardOnFocus(false)
        .width('100%').height(38).fontSize(12).fontColor(this.palette.ink)
        .backgroundColor(this.palette.line).borderRadius(this.palette.radius).enabled(this.editable)
        .onChange((next: string): void => { if (this.editable) { this.value = next; } })
    }.alignItems(HorizontalAlign.Start).width('100%')
  }
}

@Component
export struct PluginWatchTasks {
  @Prop @Watch('visibilityChanged') active: boolean = true;
  @Prop @Watch('catalogChanged') catalogRevision: string = '';
  @Prop plugins: PluginEntry[] = [];
  @Prop locale: string = 'zh';
  @Prop palette: PluginFormPalette = new PluginFormPalette();
  @State private open: boolean = false;
  @State private ready: boolean = false;
  @State private busy: boolean = false;
  @State private picking: boolean = false;
  @State private handlerKey: string = '';
  @State private folderName: string = '';
  @State private maxFrames: string = '4';
  @State private maxBytes: string = '4194304';
  @State private windowMs: string = '30000';
  @State private notice: string = '';
  @State private pending: string = '';
  @State private view: WatchView = new WatchView();
  private folder?: SelectedPluginFile;
  private alive: boolean = false;
  private pickerEpoch: number = 0;
  private timer: number = -1;

  aboutToAppear(): void { this.alive = true; this.pending = watchPendingSubmission(); }

  aboutToDisappear(): void {
    this.alive = false;
    this.stopTimer();
    this.clearFolder();
  }

  private t(zh: string, en: string): string { return this.locale === 'zh' ? zh : en; }

  private stopTimer(): void {
    if (this.timer >= 0) { clearTimeout(this.timer); this.timer = -1; }
  }

  private visibilityChanged(): void {
    this.stopTimer();
    if (this.alive && this.active && this.open) { this.control('status'); }
  }

  private catalogChanged(): void {
    this.handlerKey = '';
    this.clearFolder();
    this.ready = false;
    this.visibilityChanged();
  }

  private toggle(): void {
    this.open = !this.open;
    if (!this.open) { this.clearFolder(); }
    this.visibilityChanged();
  }

  private clearFolder(): void {
    this.pickerEpoch++;
    this.picking = false;
    const folder = this.folder;
    this.folder = undefined;
    this.folderName = '';
    folder?.close().catch((): void => {});
  }

  private schedule(): void {
    this.stopTimer();
    if (this.alive && this.active && this.open && this.ready &&
      ((this.view.job && !this.view.job.terminal) || this.view.otherSession)) {
      this.timer = setTimeout((): void => { this.control('status'); }, 500);
    }
  }

  private canControl(): boolean { return this.active && this.open && !this.busy && !this.picking; }
  private canEdit(): boolean {
    return this.canControl() && this.ready && !!this.catalogRevision && !this.pending && !this.view.job &&
      !this.view.otherSession && canIUse('SystemCapability.FileManagement.UserFileService.FolderSelection');
  }
  private choices(): WatchChoice[] { return watchChoices(this.plugins); }
  private selected(): WatchChoice | undefined { return this.choices().find((choice: WatchChoice): boolean => choice.key === this.handlerKey); }
  private options(): SelectOption[] {
    return this.choices().map((choice: WatchChoice): SelectOption => ({ value: choice.entry.name + ' · ' + choice.handler }));
  }

  private select(index: number): void {
    const choice = this.choices()[index];
    if (!choice || !this.canEdit()) { return; }
    this.handlerKey = choice.key;
    this.maxFrames = Math.min(choice.limit.maxFrames, 4).toString();
    this.maxBytes = choice.limit.maxWireBytes.toString();
    this.windowMs = choice.limit.maxWindowMs.toString();
    this.notice = '';
  }

  private async pick(): Promise<void> {
    if (!this.canEdit() || !this.selected()) { return; }
    const epoch = ++this.pickerEpoch;
    this.picking = true;
    this.notice = '';
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const source = await choosePluginFolderHandle(context);
      if (!source) { return; }
      if (!this.alive || !this.open || epoch !== this.pickerEpoch) { await source.close(); return; }
      const previous = this.folder;
      this.folder = source;
      this.folderName = source.name;
      if (previous) { await previous.close(); }
    } catch (_) {
      if (this.alive && epoch === this.pickerEpoch) { this.notice = this.t('无法打开选择的文件夹。', 'Could not open the selected folder.'); }
    } finally {
      if (this.alive && epoch === this.pickerEpoch) { this.picking = false; this.schedule(); }
    }
  }

  private apply(view: WatchView): void {
    this.view = view;
    this.pending = watchPendingSubmission();
    this.ready = true;
  }

  private async control(action: string): Promise<void> {
    if (!this.canControl()) { return; }
    this.stopTimer();
    this.busy = true;
    try {
      const next = await controlWatch(action, this.view.job?.submission);
      if (this.alive) {
        this.apply(next);
        this.notice = '';
      }
    } catch (_) {
      if (this.alive) {
        this.ready = false;
        this.notice = this.t('无法确认这次操作，请刷新原任务。', 'The outcome is uncertain. Refresh the original task.');
      }
    } finally {
      if (this.alive) { this.busy = false; this.schedule(); }
    }
  }

  private start(): void {
    const choice = this.selected();
    const folder = this.folder;
    if (!this.canEdit() || !choice || !folder) { return; }
    try {
      const command = prepareWatch(this.catalogRevision, choice, folder.name, this.maxFrames, this.maxBytes, this.windowMs);
      this.folder = undefined;
      this.submit(command, folder);
    } catch (_) {
      this.notice = this.t('请检查记录数、字节数和观察时长。', 'Check the record count, byte limit, and duration.');
    }
  }

  private async submit(command: WatchCommand, folder: SelectedPluginFile): Promise<void> {
    this.stopTimer();
    this.busy = true;
    this.notice = '';
    try {
      const view = await submitWatch(command, folder);
      if (this.alive) { this.apply(view); }
    } catch (error) {
      if (this.alive) {
        this.pending = watchPendingSubmission();
        this.ready = !(error as FileTaskError).uncertain;
        this.notice = this.ready ? this.t('未能开始观察。请核对插件权限和目录。', 'Could not start observation. Check the plugin and folder.')
          : this.t('提交结果未确认，请刷新原任务。', 'Submission is uncertain. Refresh the original task.');
      }
    } finally {
      await folder.close().catch((): void => {});
      if (this.alive) { this.folderName = ''; this.busy = false; this.schedule(); }
    }
  }

  private phase(receipt: WatchReceipt): string {
    switch (receipt.phase) {
      case 'opening': return this.t('正在打开目录。', 'Opening the folder.');
      case 'observing': return this.t('正在观察目录变化。', 'Observing folder changes.');
      case 'stopping': return this.t('正在停止并释放目录。', 'Stopping and releasing the folder.');
      case 'completed': return this.t('观察已结束。', 'Observation finished.');
      case 'cancelled': return this.t('观察已取消。', 'Observation cancelled.');
      case 'revoked': return this.t('授权已撤销，观察已停止。', 'Approval withdrawn. Observation stopped.');
      case 'expired': return this.t('已到观察时限。', 'Observation timed out.');
      case 'limited': return this.t('已达到任务上限。', 'The task reached its limit.');
      case 'gap': return this.t('观察提前结束，可能缺少部分变更。', 'Observation ended early. Some changes may be missing.');
      case 'openFailed': return this.t('无法观察这个文件夹。', 'Could not observe this folder.');
      case 'observationFailed': return this.t('系统停止了目录观察。', 'The system stopped observing the folder.');
      default: return this.t('插件交付无法确认。', 'Plugin delivery could not be verified.');
    }
  }

  private counts(receipt: WatchReceipt): string {
    return this.t('插件接收 ' + receipt.frames + ' 条记录，含 ' + receipt.changes + ' 项变更，已计入 ' + receipt.chargedBytes + ' 字节。',
      receipt.frames + ' records delivered, ' + receipt.changes + ' changes, ' + receipt.chargedBytes + ' bytes charged.');
  }

  @Builder
  Form() {
    if (this.choices().length === 0) {
      Text(this.t('暂无已启用且获准列出文件和观察目录的插件。', 'No enabled plugin has both folder permissions.'))
        .fontSize(11).fontColor(this.palette.muted).width('100%')
    } else {
      Select(this.options()).id('watch-task-handler')
        .selected(this.choices().findIndex((choice: WatchChoice): boolean => choice.key === this.handlerKey))
        .value(this.selected() ? this.selected()!.entry.name + ' · ' + this.selected()!.handler : this.t('选择插件处理器', 'Choose a handler'))
        .enabled(this.canEdit()).onSelect((index: number): void => { this.select(index); })
      WatchLimitField({ value: $maxFrames, fieldId: 'watch-task-frames', label: this.t('最多交付记录数', 'Maximum records'),
        editable: this.canEdit() && !!this.selected(), palette: this.palette })
      WatchLimitField({ value: $maxBytes, fieldId: 'watch-task-bytes', label: this.t('交付数据上限（字节）', 'Maximum bytes'),
        editable: this.canEdit() && !!this.selected(), palette: this.palette })
      WatchLimitField({ value: $windowMs, fieldId: 'watch-task-window', label: this.t('观察时长（毫秒）', 'Duration (ms)'),
        editable: this.canEdit() && !!this.selected(), palette: this.palette })
      if (this.selected()) {
        Text(this.t('插件上限', 'Plugin limits') + ' · ' + this.selected()!.limit.maxFrames + ' / ' +
          this.selected()!.limit.maxWireBytes + ' B / ' + this.selected()!.limit.maxWindowMs + ' ms')
          .id('watch-task-limits').fontSize(11).fontColor(this.palette.muted).width('100%')
      }
      if (this.folderName) {
        Text(this.folderName).id('watch-task-folder').fontSize(12).fontColor(this.palette.ink).width('100%')
      }
    }
  }

  build() {
    Column({ space: 8 }) {
      Button(this.t('目录变化观察', 'Observe folder changes'), { type: ButtonType.Normal }).id('plugin-watch-tasks')
        .watchAction(this.palette).enabled(this.active).onClick((): void => this.toggle())
      if (this.open) {
        Text(this.t('观察所选文件夹的直属条目。定期核对可能漏过瞬时变化。',
          'Observe direct entries in the selected folder. Changes between checks may be missed.'))
          .fontSize(11).fontColor(this.palette.muted).width('100%')
        if (!this.view.job) { this.Form() }
        if (this.view.otherSession) {
          Text(this.t('请先在原面板确认结束当前任务。', 'Finish the current task in its original panel.'))
            .id('watch-task-other').fontSize(11).fontColor(this.palette.muted).width('100%')
        }
        if (this.view.job) {
          Text(this.view.job.packageId + ' · ' + this.view.job.handler + '\n' + this.view.job.folder)
            .id('watch-task-original').fontSize(12).fontColor(this.palette.ink).width('100%')
          Text(this.phase(this.view.job)).id('watch-task-phase').fontSize(12).fontColor(this.palette.ink).width('100%')
          if (this.view.job.reviewed) {
            Text(this.counts(this.view.job)).id('watch-task-result').fontSize(12).fontColor(this.palette.ink).width('100%')
            Text(this.t('目录已释放。', 'The folder has been released.'))
              .id('watch-task-closed').fontSize(11).fontColor(this.palette.muted).width('100%')
          }
        }
        Flex({ wrap: FlexWrap.Wrap }) {
          if (!this.view.job) {
            Button(this.t('选择文件夹', 'Choose folder'), { type: ButtonType.Normal }).id('watch-task-pick')
              .watchAction(this.palette).enabled(this.canEdit() && !!this.selected()).onClick((): void => { this.pick(); })
            Button(this.t('确认并开始观察', 'Confirm and start'), { type: ButtonType.Normal }).id('watch-task-start')
              .watchAction(this.palette).enabled(this.canEdit() && !!this.selected() && !!this.folderName)
              .onClick((): void => { this.start(); })
          }
          Button(this.t('刷新', 'Refresh'), { type: ButtonType.Normal }).id('watch-task-refresh')
            .watchAction(this.palette).enabled(this.canControl()).onClick((): void => { this.control('status'); })
          if (this.view.job) {
            if (!this.view.job.terminal) {
              Button(this.t('停止观察', 'Stop observation'), { type: ButtonType.Normal }).id('watch-task-cancel')
                .watchAction(this.palette).enabled(this.canControl() && this.ready).onClick((): void => { this.control('cancel'); })
            } else if (!this.view.job.reviewed) {
              Button(this.t('读取结果', 'Read result'), { type: ButtonType.Normal }).id('watch-task-read')
                .watchAction(this.palette).enabled(this.canControl() && this.ready).onClick((): void => { this.control('read'); })
            } else {
              Button(this.t('确认结束', 'Acknowledge'), { type: ButtonType.Normal }).id('watch-task-ack')
                .watchAction(this.palette).enabled(this.canControl() && this.ready).onClick((): void => { this.control('acknowledge'); })
            }
          }
        }.width('100%')
        if (this.busy || this.picking) { LoadingProgress().width(20).height(20).color(this.palette.accent) }
        if (this.notice) { Text(this.notice).id('watch-task-notice').fontSize(11).fontColor(this.palette.muted).width('100%') }
        ForEach(this.view.history, (record: WatchReceipt) => {
          Text(record.folder + ' · ' + this.phase(record) + '\n' + this.counts(record))
            .id('watch-task-history:' + record.submission).fontSize(11).fontColor(this.palette.muted).width('100%')
        }, (record: WatchReceipt): string => record.submission)
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
