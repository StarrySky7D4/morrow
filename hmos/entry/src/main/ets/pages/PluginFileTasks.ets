import { common } from '@kit.AbilityKit';
import { choosePluginFileHandle, SelectedPluginFile } from '../model/PluginFiles';
import { clearFilePendingSubmission, controlFileTask, FileTaskChoice, FileTaskCommand, FileTaskError, FileTaskReceipt,
  filePendingSubmission, fileTaskChoices, FileTaskView, prepareFileTask, submitFileTask } from '../model/PluginFileTasks';
import { PluginEntry } from '../model/PluginWorkbench';
import { uiText } from '../model/UiStrings';
import { PluginFormPalette } from './PluginForm';

@Extend(Button)
function fileAction(palette: PluginFormPalette) {
  .height(38).fontSize(12).fontColor(palette.accent).backgroundColor(Color.Transparent)
}

@Component
export struct PluginFileTasks {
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
  @State private fileName: string = '';
  @State private ceiling: string = '262144';
  @State private timeout: string = '10000';
  @State private notice: string = '';
  @State private pending: string = '';
  @State private view: FileTaskView = new FileTaskView();
  private source: SelectedPluginFile | undefined;
  private alive: boolean = false;
  private pickerEpoch: number = 0;
  private timer: number = -1;

  aboutToAppear(): void { this.alive = true; this.pending = filePendingSubmission(); }

  aboutToDisappear(): void {
    this.alive = false;
    this.stopTimer();
    this.clearSelection();
  }

  private t(label: string): string { return uiText(label, this.locale); }

  private stopTimer(): void {
    if (this.timer >= 0) { clearTimeout(this.timer); this.timer = -1; }
  }

  private visibilityChanged(): void {
    this.stopTimer();
    if (this.alive && this.active && this.open) { this.control('plugin_file_status'); }
  }

  private catalogChanged(): void {
    this.handlerKey = '';
    this.clearSelection();
    this.ready = false;
    this.visibilityChanged();
  }

  private toggle(): void {
    this.open = !this.open;
    if (!this.open) { this.clearSelection(); }
    this.visibilityChanged();
  }

  private clearSelection(): void {
    this.pickerEpoch++;
    this.picking = false;
    const prior = this.source;
    this.source = undefined;
    this.fileName = '';
    if (prior) { prior.close().catch((): void => {}); }
  }

  private schedule(): void {
    this.stopTimer();
    if (this.alive && this.active && this.open && this.ready &&
      ((this.view.job && !this.view.job.terminal) || this.view.otherSession)) {
      this.timer = setTimeout((): void => { this.control('plugin_file_status'); }, 500);
    }
  }

  private canControl(): boolean { return this.active && this.open && !this.busy && !this.picking; }

  private canEdit(): boolean {
    return this.canControl() && this.ready && !!this.catalogRevision && !this.pending && !this.view.job &&
      !this.view.otherSession;
  }

  private choices(): FileTaskChoice[] { return fileTaskChoices(this.plugins); }

  private selected(): FileTaskChoice | undefined {
    return this.choices().find((choice: FileTaskChoice): boolean => choice.key === this.handlerKey);
  }

  private async choose(): Promise<void> {
    if (!this.canEdit()) { return; }
    const epoch = ++this.pickerEpoch;
    this.picking = true;
    this.notice = '';
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const source = await choosePluginFileHandle(context);
      if (!source) { return; }
      if (!this.alive || !this.open || epoch !== this.pickerEpoch) {
        await source.close();
        return;
      }
      const previous = this.source;
      this.source = source;
      this.fileName = source.name;
      if (previous) { await previous.close(); }
    } catch (_) {
      if (this.alive && epoch === this.pickerEpoch) {
        this.notice = '无法选择或提交文件，请检查选择、字节上限与期限。';
      }
    } finally {
      if (this.alive && epoch === this.pickerEpoch) { this.picking = false; this.schedule(); }
    }
  }

  private apply(view: FileTaskView): void {
    this.view = view;
    this.pending = filePendingSubmission();
    this.ready = true;
  }

  private async control(action: string): Promise<void> {
    if (!this.canControl()) { return; }
    this.stopTimer();
    this.busy = true;
    try {
      const next = await controlFileTask(action, this.view.job?.submission ?? '');
      if (this.alive) {
        const recovering = !this.ready;
        this.apply(next);
        if (recovering || action !== 'plugin_file_status') { this.notice = ''; }
        if (action === 'plugin_file_acknowledge') { this.fileName = ''; }
      }
    } catch (_) {
      if (this.alive) {
        this.ready = false;
        this.notice = '无法确认控制操作结果，请刷新任务状态后再决定下一步。';
      }
    } finally {
      if (this.alive) { this.busy = false; this.schedule(); }
    }
  }

  private start(): void {
    const choice = this.selected();
    if (!this.canEdit() || !choice || !this.source) { return; }
    try {
      const command = prepareFileTask(this.catalogRevision, choice, this.ceiling, this.timeout);
      const source = this.source;
      this.source = undefined;
      this.submit(command, source);
    } catch (_) { this.notice = '无法选择或提交文件，请检查选择、字节上限与期限。'; }
  }

  private async submit(command: FileTaskCommand, source: SelectedPluginFile): Promise<void> {
    this.busy = true;
    this.notice = '';
    let retained = false;
    try {
      const next = await submitFileTask(command, source);
      if (this.alive) { this.apply(next); }
    } catch (error) {
      if (this.alive) {
        const failure = error as FileTaskError;
        this.pending = filePendingSubmission();
        if (failure.uncertain) {
          this.ready = false;
          this.notice = '结果未知，不会自动重试';
        } else {
          if (this.open && command.plugin.revision === this.catalogRevision) {
            this.source = source;
            retained = true;
          }
          if (failure.message === 'PluginIoOtherSession') {
            this.view.otherSession = true;
          } else {
            this.notice = '无法选择或提交文件，请检查选择、字节上限与期限。';
          }
        }
      }
    } finally {
      if (!retained) { await source.close().catch((): void => {}); }
      if (this.alive) { this.busy = false; this.schedule(); }
    }
  }

  private status(phase: string): string {
    switch (phase) {
      case 'capturing': return this.t('正在捕获选中文件');
      case 'reading': return this.t('等待或正在读取并校验');
      case 'finishing': return this.t('正在结束文件会话');
      case 'stopping': return this.t('正在停止，等待后台线程实际退出');
      case 'verified': return this.t('文件字节校验通过；会话已结束');
      case 'cancelled': return this.t('已取消');
      case 'revoked': return this.t('批准已撤销');
      case 'expired': return this.t('超过期限');
      case 'quota': return this.t('已达到限额');
      case 'integrity': return this.t('文件偏移、长度、结束标记或摘要校验失败。');
      case 'unknown': return this.t('结果未知，不会自动重试');
      default: return this.t('文件校验或任务未完成');
    }
  }

  @Builder
  note(label: string) {
    Text(label).fontSize(12).fontColor(this.palette.muted).width('100%')
  }

  @Builder
  form() {
    if (this.choices().length > 0) {
      Select(this.choices().map((choice: FileTaskChoice): SelectOption => { return { value: choice.label }; }))
        .id('file-task-handler').value(this.selected()?.label ?? this.t('选择文件处理器'))
        .backgroundColor(Color.Transparent).width('100%').enabled(this.canEdit())
        .onSelect((index: number): void => { this.handlerKey = this.choices()[index]?.key ?? ''; })
    } else {
      this.note(this.t('选择文件处理器'))
    }
    Button(this.t('选择文件'), { type: ButtonType.Normal }).id('file-task-pick').fileAction(this.palette)
      .enabled(this.canEdit() && this.choices().length > 0).onClick((): void => { this.choose(); })
    if (this.fileName) {
      Text(this.fileName).id('file-task-selected').fontSize(12).fontColor(this.palette.ink).width('100%')
    }
    this.note(this.t('文件上限（字节，最多 256 MiB）'))
    TextInput({ text: this.ceiling }).id('file-task-ceiling').type(InputType.Number).maxLength(9)
      .accessibilityText(this.t('文件上限（字节，最多 256 MiB）'))
      .fontSize(13).fontColor(this.palette.ink).backgroundColor(Color.Transparent).height(40).width('100%')
      .enabled(this.canEdit()).onChange((value: string): void => { this.ceiling = value; })
    this.note(this.t('任务期限（1–30000 毫秒）'))
    TextInput({ text: this.timeout }).id('file-task-timeout').type(InputType.Number).maxLength(5)
      .accessibilityText(this.t('任务期限（1–30000 毫秒）'))
      .fontSize(13).fontColor(this.palette.ink).backgroundColor(Color.Transparent).height(40).width('100%')
      .enabled(this.canEdit()).onChange((value: string): void => { this.timeout = value; })
    this.note(this.t('实际可读大小和期限仍受插件批准额度限制。校验只保留摘要和最多 4096 字节预览。'))
    Button(this.t('读取并校验所选文件'), { type: ButtonType.Normal }).id('file-task-start').fileAction(this.palette)
      .enabled(this.canEdit() && !!this.selected() && !!this.source).onClick((): void => { this.start(); })
  }

  @Builder
  result() {
    Text(this.status(this.view.job!.phase)).id('file-task-state').fontSize(13).fontColor(this.palette.ink).width('100%')
    if (this.fileName) { this.note(this.fileName) }
    if (this.view.job!.length !== null) {
      Text(this.view.job!.received + ' / ' + this.view.job!.length + ' B').id('file-task-progress')
        .fontSize(12).fontColor(this.palette.muted).width('100%')
    }
    if (this.ready && this.view.job!.sha256) {
      Text('SHA-256: ' + this.view.job!.sha256).id('file-task-sha256')
        .fontSize(12).fontColor(this.palette.ink).wordBreak(WordBreak.BREAK_ALL)
        .copyOption(CopyOptions.LocalDevice).width('100%')
    }
    if (this.ready && this.view.job!.preview) {
      Text(this.t('十六进制预览（前 64 字节）') + ' · ' + this.view.job!.preview).id('file-task-preview')
        .fontSize(12).fontColor(this.palette.muted).wordBreak(WordBreak.BREAK_ALL).width('100%')
    }
    if (this.view.job!.terminal) {
      Button(this.t('确认任务结束'), { type: ButtonType.Normal }).id('file-task-acknowledge').fileAction(this.palette)
        .enabled(this.canControl() && this.ready).onClick((): void => { this.control('plugin_file_acknowledge'); })
    } else if (this.view.job!.phase !== 'stopping') {
      Button(this.t('请求取消'), { type: ButtonType.Normal }).id('file-task-cancel').fileAction(this.palette)
        .enabled(this.canControl() && this.ready).onClick((): void => { this.control('plugin_file_cancel'); })
    }
  }

  build() {
    Column({ space: 8 }) {
      Divider().color(this.palette.line)
      Button(this.t('文件读取与校验') + (this.open ? ' ▾' : ' ›'), { type: ButtonType.Normal }).id('plugin-file-tasks')
        .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.ink).height(40)
        .padding({ left: 0, right: 12 }).backgroundColor(Color.Transparent).alignSelf(ItemAlign.Start)
        .onClick((): void => { this.toggle(); })
      if (this.open) {
        this.note(this.t('选择一个文件，通过当前已批准的插件读取并校验。不会修改源文件。'))
        if (this.notice) {
          Text(this.t(this.notice)).id('file-task-notice').fontSize(12).fontColor(this.palette.muted).width('100%')
        }
        Button(this.t('刷新任务状态'), { type: ButtonType.Normal }).id('file-task-refresh').fileAction(this.palette)
          .enabled(this.canControl()).onClick((): void => { this.control('plugin_file_status'); })
        if (this.busy || this.picking || (this.view.job && !this.view.job.terminal)) {
          Progress({ value: this.view.job?.received ?? 0, total: Math.max(1, this.view.job?.length ?? 0), type: ProgressType.Linear })
            .width('100%').color(this.palette.accent)
        }
        if (this.view.job) {
          this.result()
        } else if (this.view.otherSession) {
          this.note(this.t('当前任务不属于此文件会话，请在原任务面板操作。'))
        } else if (this.pending) {
          this.note(this.t('结果未知，不会自动重试'))
          Button(this.t('结束本次尝试的观察'), { type: ButtonType.Normal }).id('file-task-clear-unknown').fileAction(this.palette)
            .enabled(this.canControl() && this.ready).onClick((): void => {
              clearFilePendingSubmission(this.pending);
              this.pending = '';
              this.notice = '';
              this.fileName = '';
            })
        } else {
          this.form()
          this.note(this.t('尚未开始文件任务'))
        }
        ForEach(this.view.history, (receipt: FileTaskReceipt): void => {
          this.note(this.t('此前文件任务') + ' · ' + this.status(receipt.phase) + ' · ' +
            receipt.received + ' / ' + (receipt.length ?? '—') + ' B' + (receipt.sha256 ? ' · ' + receipt.sha256 : ''))
        }, (receipt: FileTaskReceipt): string => receipt.submission)
      }
    }.id('file-task-panel').width('100%').alignItems(HorizontalAlign.Start)
  }
}
