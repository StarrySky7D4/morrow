import { common } from '@kit.AbilityKit';
import { CardChangesPageView, CardChangesWatch, ChangesWatchSelection } from '../model/CardChangesWatch';
import { PluginDependency, PluginDependencyPicker, PluginEntry, PluginHandler, PluginProvider,
  PluginView, PluginWorkbench } from '../model/PluginWorkbench';
import { contentKinds } from '../model/PluginContentWorkbench';
import { PluginContentDialog } from './PluginContentDialog';
import { PluginChangesWatch } from './PluginChangesWatch';
import { PluginForm, PluginFormPalette } from './PluginForm';
import { PluginEndpoints } from './PluginEndpoints';
import { IoPanelStyle, IoSettingsGroup } from './IoSettingsGroup';
import { PluginServices } from './PluginServices';
import { PluginServiceRun } from './PluginServiceRun';
import { uiText } from '../model/UiStrings';

function permissionLabel(permission: string, zh: boolean): string {
  switch (permission) {
    case 'rename': return zh ? '重命名卡片' : 'Rename cards';
    case 'summary': return zh ? '读取卡片摘要' : 'Read card summaries';
    case 'operation': return zh ? '查询操作结果' : 'Look up operation results';
    case 'attachment': return zh ? '读取附件' : 'Read attachments';
    case 'create-content': return zh ? '创建卡片内容' : 'Create card content';
    case 'edit-content': return zh ? '编辑卡片内容' : 'Edit card content';
    case 'read-content': return zh ? '读取卡片内容' : 'Read card content';
    default: return permission;
  }
}

function ioLabel(permission: string, locale: string): string {
  switch (permission) {
    case 'file-read': return uiText('读取已批准的文件', locale);
    case 'file-list': return uiText('浏览已批准的文件夹', locale);
    case 'file-create': return uiText('创建文件', locale);
    case 'file-replace': return uiText('替换文件', locale);
    case 'file-delete': return uiText('删除文件', locale);
    case 'file-rename': return uiText('重命名文件', locale);
    case 'http-request': return uiText('调用网络 API', locale);
    case 'http-listen': return uiText('监听网络连接', locale);
    case 'http-publish': return uiText('对外提供 API 服务', locale);
    case 'credential-use': return uiText('使用已批准的凭据', locale);
    case 'websocket-connect': return uiText('连接 WebSocket 服务', locale);
    default: return permission;
  }
}

@Component
struct PluginPermissions {
  @Prop pluginId: string = '';
  @Prop pluginEnabled: boolean = false;
  @Prop ioMode: boolean = false;
  @Prop editable: boolean = false;
  @Prop locale: string = 'zh';
  @Prop declared: string[] = [];
  @Prop approved: string[] = [];
  @Prop palette: PluginFormPalette = new PluginFormPalette();
  @State selected: string[] = [];
  onApprove: (approved: string[]) => void = (): void => {};

  aboutToAppear(): void { this.selected = this.approved.slice(); }

  private text(zh: string, en: string): string { return this.locale === 'zh' ? zh : en; }

  private update(permission: string, checked: boolean): void {
    if (!this.editable || this.selected.includes(permission) === checked) { return; }
    this.selected = checked ? this.selected.concat(permission) : this.selected.filter((item: string): boolean => item !== permission);
  }

  build() {
    Column({ space: 5 }) {
      Text(this.ioMode ? uiText('网络与文件权限', this.locale) : this.text('工作台权限', 'Workbench permissions')).fontFamily(this.palette.fontFamily)
        .fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.ink).width('100%')
      Text(this.ioMode ? uiText('这些选择仅保存权限类别。连接地址、文件范围和凭据仍需另行批准；尚未提供的能力不会因此启用。修改后需重新打开插件表单。', this.locale)
        : this.text('这些选项限定插件可申请的权限。访问具体对象时仍需单独授权。',
          'These choices limit the permissions the plugin can request. Access to an individual item requires a separate grant.'))
        .fontFamily(this.palette.fontFamily).fontSize(11).fontColor(this.palette.muted).width('100%')
      ForEach(this.declared, (permission: string) => {
        Row({ space: 8 }) {
          Checkbox({ name: permission, group: this.pluginId })
            .id((this.ioMode ? 'plugin-io-permission:' : 'plugin-permission:') + this.pluginId + ':' + permission)
            .width(20).height(20).selectedColor(this.palette.accent).select(this.selected.includes(permission))
            .enabled(this.editable).onChange((checked: boolean): void => this.update(permission, checked))
          Text(this.ioMode ? ioLabel(permission, this.locale) : permissionLabel(permission, this.locale === 'zh'))
            .fontFamily(this.palette.fontFamily).fontSize(12)
            .fontColor(this.palette.ink).layoutWeight(1).enabled(this.editable)
            .onClick((): void => this.update(permission, !this.selected.includes(permission)))
        }.height(34).width('100%')
      }, (permission: string): string => permission)
      Button(this.ioMode ? uiText('保存网络与文件权限', this.locale) :
        this.pluginEnabled ? this.text('保存权限', 'Save permissions') : this.text('批准并启用', 'Approve and enable'),
        { type: ButtonType.Normal }).id((this.ioMode ? 'plugin-io-save:' : 'plugin-approve:') + this.pluginId).width('100%').height(38)
        .fontSize(11).fontColor(this.palette.accent).backgroundColor(Color.Transparent)
        .border({ width: 1, radius: this.palette.radius, color: this.palette.line }).enabled(this.editable)
        .onClick((): void => this.onApprove(this.selected.slice()))
      if (this.ioMode && this.approved.length > 0) {
        Button(uiText('撤销全部网络与文件权限', this.locale), { type: ButtonType.Normal })
          .id('plugin-io-revoke:' + this.pluginId).height(38).fontSize(11).fontColor(this.palette.muted)
          .backgroundColor(Color.Transparent).enabled(this.editable).onClick((): void => this.onApprove([]))
      }
    }.alignItems(HorizontalAlign.Start).width('100%').padding({ top: 3 })
  }
}

@Component
export struct PluginLibrary {
  @Prop ioMode: boolean = false;
  @Prop ioPanels: Record<string, IoPanelStyle> = {};
  @Prop allowIo: boolean = false;
  @Prop libraryScope: string = '';
  @Prop @Watch('resumeFromIo') foreground: boolean = true;
  onOpenIo: () => boolean = (): boolean => false;
  private returningFromIo: boolean = false;
  @Prop locale: string = 'zh';
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#777184';
  @Prop accent: string = '#7662BA';
  @Prop line: string = '#332D2543';
  @Prop surface: string = '#FFFFFF';
  @Prop radius: number = 11;
  @Prop fontFamily: string = 'HarmonyOS Sans';
  @Prop changeFieldsUseSystemKeyboard: boolean = true;
  changesWatch?: CardChangesWatch;
  @State private changesPage: CardChangesPageView = new CardChangesPageView();
  private unsubscribeChanges?: () => void;
  @State view: PluginView = new PluginView();
  @State private serviceApprovalChanges: number = 0;
  @State private expandedIo: string[] = [];
  @State selectedId: string = '';
  @State selectedDigest: string = '';
  @State handlerIndex: number = 0;
  @State input: string = '';
  @State openFormId: string = '';
  @State openFormDigest: string = '';
  @State dependencyIndex: number = -1;
  private workbench: PluginWorkbench | undefined;
  private contentDialog: CustomDialogController | undefined;
  private contentBusy: boolean = false;

  aboutToAppear(): void {
    if (!this.ioMode) {
      this.unsubscribeChanges = this.changesWatch?.pages.subscribe((page: CardChangesPageView): void => {
        this.changesPage = page;
      });
    }
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.workbench = new PluginWorkbench(context, (view: PluginView): void => {
      if (view.revision !== this.view.revision) {
        this.dependencyIndex = -1;
        if (view.activeForm !== this.openFormId) {
          this.openFormId = '';
          this.openFormDigest = '';
        }
      }
      this.view = view;
      if (this.openFormId && !view.entries.some((entry: PluginEntry): boolean => this.isFormOpen(entry) && entry.runnable)) {
        this.openFormId = '';
        this.openFormDigest = '';
      }
    }, this.ioMode);
    this.workbench.refresh();
  }

  aboutToDisappear(): void {
    this.returningFromIo = false;
    this.unsubscribeChanges?.();
    this.unsubscribeChanges = undefined;
    this.closeContentTask();
    this.workbench?.dispose();
    this.workbench = undefined;
  }

  private text(zh: string, en: string): string { return this.locale === 'zh' ? zh : en; }

  private available(): boolean { return this.foreground && this.view.ready && !this.view.busy; }

  private canOpenIo(): boolean {
    return this.allowIo && !this.ioMode && this.foreground && !this.view.busy && !this.view.preview && !this.contentDialog &&
      !!this.workbench && !this.returningFromIo;
  }

  private openIo(): void {
    if (!this.canOpenIo() || !this.onOpenIo()) { return; }
    this.returningFromIo = true;
    this.openFormId = '';
    this.openFormDigest = '';
  }

  private resumeFromIo(): void {
    if (!this.foreground || !this.returningFromIo) { return; }
    this.returningFromIo = false;
    this.workbench?.refresh();
  }

  private canReviewChanges(selection: ChangesWatchSelection): boolean {
    return this.workbench !== undefined && this.available() && !this.view.preview && this.view.revision === selection.revision &&
      this.view.entries.some((entry: PluginEntry): boolean =>
        entry.id === selection.id && entry.digest === selection.digest && entry.enabled && entry.supportsChangesWatch === true);
  }

  private showRetainedChanges(): boolean {
    const selection = this.changesPage.selection;
    const phase = this.changesPage.phase;
    if (!selection || (phase !== 'running' && phase !== 'stopping' && phase !== 'waiting' &&
      phase !== 'waitStarting' && phase !== 'waitUnknown' && phase !== 'unknown' && phase !== 'checking')) {
      return false;
    }
    return !this.view.entries.some((entry: PluginEntry): boolean =>
      entry.id === selection.id && entry.digest === selection.digest && entry.supportsChangesWatch === true);
  }

  private transforms(entry: PluginEntry): PluginHandler[] {
    return entry.handlers.filter((handler: PluginHandler): boolean => handler.name !== 'ui.form' && handler.name !== 'ui.edit');
  }

  private isFormOpen(entry: PluginEntry): boolean { return this.openFormId === entry.id && this.openFormDigest === entry.digest; }

  private toggleForm(entry: PluginEntry): void {
    const closing = this.isFormOpen(entry);
    this.openFormId = closing ? '' : entry.id;
    this.openFormDigest = closing ? '' : entry.digest;
  }

  private formPalette(): PluginFormPalette {
    return { ink: this.ink, muted: this.muted, accent: this.accent, line: this.line, radius: this.radius, fontFamily: this.fontFamily };
  }

  private openContentTask(entry: PluginEntry): void {
    if (this.contentDialog || !entry.runnable || !this.available() || this.view.preview || !contentKinds(entry).length) { return; }
    const revision = this.view.revision;
    this.contentBusy = false;
    const dialog = new CustomDialogController({
      builder: PluginContentDialog({
        entry, catalogRevision: revision, locale: this.locale, surface: this.surface, palette: this.formPalette(),
        isCurrent: (): boolean => !!this.workbench && this.available() && this.view.revision === revision && !this.view.preview,
        onBusy: (busy: boolean): void => { this.contentBusy = busy; },
        onClose: (): void => { this.closeContentTask(); }
      }),
      autoCancel: false, alignment: DialogAlignment.Center, customStyle: true,
      onWillDismiss: (action: DismissDialogAction): void => {
        if (!this.contentBusy) { action.dismiss(); }
      },
      onDidDisappear: (): void => {
        if (this.contentDialog === dialog) { this.contentDialog = undefined; }
      }
    });
    this.contentDialog = dialog;
    dialog.open();
  }

  private closeContentTask(): void {
    this.contentDialog?.close();
    this.contentDialog = undefined;
  }

  private select(entry: PluginEntry): void {
    const closing = this.selectedId === entry.id && this.selectedDigest === entry.digest;
    this.selectedId = closing ? '' : entry.id;
    this.selectedDigest = closing ? '' : entry.digest;
    this.handlerIndex = 0;
    this.input = '';
    this.workbench?.clearInput();
  }

  private remove(entry: PluginEntry): void {
    this.getUIContext().showAlertDialog({ title: this.text('移除插件？', 'Remove plugin?'), message: entry.name,
      primaryButton: { value: this.text('取消', 'Cancel'), action: (): void => {} },
      secondaryButton: { value: this.text('移除', 'Remove'), action: (): void => {
        if (this.available() && !this.view.preview) { this.workbench?.configure(entry, 'plugin_remove'); }
      } } });
  }

  private problem(): string {
    switch (this.view.error) {
      case 'PluginThemeUseAppearance': return this.text('请在下方「主题插件」导入该主题。', 'Import this package under Theme plugins below.');
      case 'PureTransformPackageRequired': return this.text('此插件需要当前版本尚未提供的运行能力。', 'This plugin requires capabilities unavailable in this version.');
      case 'PluginPackageInvalid': return this.text('无法读取这个 Morrow 插件包。', 'Could not read this Morrow plugin package.');
      case 'PluginTransformInputLimit': return this.text('输入超出此转换工具的字节限制。', 'The input exceeds this tool’s byte limit.');
      case 'PluginLibraryRevisionChanged': return this.text('插件列表已更新，请核对当前版本后重试。', 'The plugin list changed. Review the current version and retry.');
      case 'PluginApprovalInvalid': return this.text('权限选择与当前插件版本不符。', 'The permissions do not match the selected plugin version.');
      case 'PluginApprovalSavedEnableFailed': return this.text('权限已保存，插件启用未完成。', 'Permissions were saved. Plugin activation is incomplete.');
      case 'PluginDependencyUnavailable': return this.text('插件调用的依赖还未绑定或已停用。', 'A dependency requested by this plugin is unbound or disabled.');
      case 'PluginDependencyIncompatible': return this.text('这个版本不满足依赖要求，或绑定会形成必需依赖循环。', 'This version does not match the requirement, or the binding creates a required dependency cycle.');
      case 'PluginDependencyCycle': return this.text('插件调用形成依赖循环。', 'Plugin calls form a dependency cycle.');
      case 'PluginDependencyLimit': return this.text('插件依赖调用超出限制。', 'The plugin exceeded its dependency call limit.');
      case 'PluginDependencyProviderFailed': return this.text('依赖插件未返回有效结果。', 'The dependency plugin did not return a valid result.');
      case 'PureTransformResultInvalid': return this.text('插件未返回有效的转换结果。', 'The plugin did not return a valid result.');
      default: return this.text('插件操作未完成，请刷新核对。', 'Plugin operation incomplete. Refresh to check its state.');
    }
  }

  private providerLabel(provider: PluginProvider): string {
    return provider.name + ' · ' + provider.version + (provider.enabled ? '' : this.text(' · 已停用', ' · Disabled'));
  }

  private picking(entry: PluginEntry, dependency: PluginDependency): boolean {
    const picker = this.view.dependencyPicker;
    return picker?.id === entry.id && picker.digest === entry.digest && picker.slot === dependency.slot;
  }

  private entryKey(entry: PluginEntry): string {
    const providers = entry.dependencies.map((dependency: PluginDependency): string =>
      (dependency.provider?.digest ?? '') + ':' + (dependency.provider?.enabled ?? false).toString());
    return entry.id + ':' + entry.digest + ':' + entry.enabled.toString() + ':' + entry.runnable.toString() +
      ':' + entry.approved.join(',') + ':' + providers.join(',');
  }

  private ioEntries(): PluginEntry[] {
    return this.view.entries.filter((entry: PluginEntry): boolean =>
      (entry.declaredIo?.length ?? 0) > 0 || (entry.approvedIo?.length ?? 0) > 0);
  }

  @Builder
  Requirement(dependency: PluginDependency) {
    Text(dependency.slot + ' · ' + (dependency.optional ? this.text('可选', 'Optional') : this.text('必需', 'Required')))
      .fontSize(12).fontFamily(this.fontFamily).fontWeight(FontWeight.Medium).fontColor(this.ink).width('100%')
    Text(dependency.handler + ' · ' + dependency.inputType + ' → ' + dependency.outputType + ' · ' + dependency.versionRange)
      .fontSize(11).fontFamily(this.fontFamily).fontColor(this.muted).width('100%').wordBreak(WordBreak.BREAK_WORD)
  }

  @Builder
  Candidates(entry: PluginEntry, picker: PluginDependencyPicker) {
    if (picker.candidates.length > 0) {
      Select(picker.candidates.map((provider: PluginProvider): SelectOption => {
        return { value: this.providerLabel(provider) + ' · ' + provider.id };
      })).id('plugin-dependency-provider-select').selected(this.dependencyIndex)
        .value(picker.candidates[this.dependencyIndex] ? this.providerLabel(picker.candidates[this.dependencyIndex]) : this.text('选择插件版本', 'Choose plugin version'))
        .font({ size: 12 }).fontColor(this.ink).backgroundColor(Color.Transparent).width('100%')
        .enabled(this.available() && !this.view.preview).onSelect((index: number): void => { this.dependencyIndex = index; })
      if (picker.candidates[this.dependencyIndex]) {
        Text(picker.candidates[this.dependencyIndex].id + ' · ' + picker.candidates[this.dependencyIndex].digest)
          .fontSize(10).fontFamily('monospace').fontColor(this.muted).width('100%').wordBreak(WordBreak.BREAK_ALL)
        Button(this.text('绑定此版本', 'Bind this version'), { type: ButtonType.Normal }).id('plugin-dependency-bind')
          .width('100%').height(38).fontColor(this.accent).fontSize(11).backgroundColor(Color.Transparent)
          .border({ width: 1, radius: this.radius, color: this.accent }).enabled(this.available() && !this.view.preview)
          .onClick((): void => {
            const provider = picker.candidates[this.dependencyIndex];
            if (provider) { this.workbench?.updateDependency(entry, picker.slot, picker.revision, provider); }
          })
      }
    } else if (!picker.after) {
      Text(this.text('没有已安装的兼容插件版本。', 'No compatible plugin version is installed.'))
        .fontSize(11).fontFamily(this.fontFamily).fontColor(this.muted).width('100%')
    }
    if (picker.after) {
      Button(this.text('加载更多候选版本', 'Load more versions'), { type: ButtonType.Normal })
        .id('plugin-dependency-load-more').width('100%').height(38).fontSize(11).fontColor(this.accent)
        .backgroundColor(Color.Transparent).enabled(this.available() && !this.view.preview)
        .onClick((): void => { this.workbench?.moreCandidates(); })
    }
  }

  @Builder
  Dependency(entry: PluginEntry, dependency: PluginDependency) {
    Column({ space: 5 }) {
      this.Requirement(dependency)
      Text(dependency.provider ? this.providerLabel(dependency.provider) : this.text('尚未绑定', 'Unbound'))
        .id('plugin-dependency-provider:' + entry.id + ':' + dependency.slot)
        .fontSize(11).fontFamily(this.fontFamily).fontColor(this.muted).width('100%')
      Row({ space: 6 }) {
        Button(this.picking(entry, dependency) ? this.text('收起选项', 'Close options') : this.text('选择版本', 'Choose version'),
          { type: ButtonType.Normal }).id('plugin-dependency-choose:' + entry.id + ':' + dependency.slot)
          .layoutWeight(1).height(36).fontSize(11).fontColor(this.accent).backgroundColor(Color.Transparent)
          .border({ width: 1, radius: this.radius, color: this.line }).enabled(this.available() && !this.view.preview)
          .onClick((): void => {
            this.dependencyIndex = -1;
            this.workbench?.toggleDependency(entry, dependency.slot);
          })
        if (dependency.provider) {
          Button(this.text('解除绑定', 'Unbind'), { type: ButtonType.Normal })
            .id('plugin-dependency-unbind:' + entry.id + ':' + dependency.slot)
            .layoutWeight(1).height(36).fontSize(11).fontColor(this.muted).backgroundColor(Color.Transparent)
            .enabled(this.available() && !this.view.preview)
            .onClick((): void => { this.workbench?.updateDependency(entry, dependency.slot, this.view.revision); })
        }
      }.width('100%')
      if (this.picking(entry, dependency) && this.view.dependencyPicker) {
        this.Candidates(entry, this.view.dependencyPicker)
      }
    }.alignItems(HorizontalAlign.Start).width('100%').padding({ top: 3 })
  }

  @Builder
  Facts(entry: PluginEntry) {
    Column({ space: 5 }) {
      Text(entry.name + ' · ' + entry.version).id('plugin-import-preview').fontFamily(this.fontFamily)
        .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.ink).width('100%')
      if (entry.name !== entry.id) { Text(entry.id).fontFamily(this.fontFamily).fontSize(11).fontColor(this.muted).width('100%') }
      Text(entry.digest).fontFamily('monospace').fontSize(10).fontColor(this.muted).width('100%')
        .wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.LocalDevice)
      if (entry.declared.length > 0) {
        Text(this.text('声明的工作台权限 · ', 'Declared workbench permissions · ') +
          entry.declared.map((permission: string): string => permissionLabel(permission, this.locale === 'zh')).join(' · '))
          .fontSize(11).fontFamily(this.fontFamily).fontColor(this.muted).width('100%')
      }
      if (entry.declaredIo && entry.declaredIo.length > 0) {
        Text(uiText('网络与文件权限', this.locale) + ' · ' +
          entry.declaredIo.map((permission: string): string => ioLabel(permission, this.locale)).join(' · '))
          .fontSize(11).fontFamily(this.fontFamily).fontColor(this.muted).width('100%')
      }
      ForEach(entry.handlers, (handler: PluginHandler) => {
        Text(handler.name + ' · ' + handler.inputType + ' → ' + handler.outputType).fontSize(11)
          .fontFamily(this.fontFamily).fontColor(this.ink).width('100%')
      }, (handler: PluginHandler): string => handler.name)
      ForEach(entry.dependencies, (dependency: PluginDependency) => { this.Requirement(dependency) },
        (dependency: PluginDependency): string => dependency.slot)
    }.alignItems(HorizontalAlign.Start).width('100%')
  }

  @Builder
  Transform(entry: PluginEntry, handlers: PluginHandler[]) {
    Column({ space: 9 }) {
      Select(handlers.map((handler: PluginHandler): SelectOption => { return { value: handler.name }; }))
        .id('plugin-handler').selected(this.handlerIndex).value(handlers[this.handlerIndex].name)
        .font({ size: 12 }).fontColor(this.ink).backgroundColor(Color.Transparent).width('100%')
        .enabled(this.available() && !this.view.preview).onSelect((index: number): void => {
          this.handlerIndex = index;
          this.workbench?.clearInput();
        })
      Text(handlers[this.handlerIndex].inputType + ' → ' + handlers[this.handlerIndex].outputType +
        ' · ' + handlers[this.handlerIndex].maxInputBytes.toString() + this.text(' 字节', ' bytes'))
        .fontSize(10).fontFamily(this.fontFamily).fontColor(this.muted).width('100%')
      if (!this.view.inputName) {
        TextArea({ text: this.input, placeholder: this.text('输入文本', 'Text input') }).id('plugin-input')
          .width('100%').height(94).maxLength(65536).fontSize(13).fontColor(this.ink).placeholderColor(this.muted)
          .backgroundColor(Color.Transparent).border({ width: 1, radius: this.radius, color: this.line })
          .enabled(this.available() && !this.view.preview).onChange((value: string): void => {
            this.input = value;
            this.workbench?.clearOutput();
          })
      } else {
        Text(this.view.inputName + ' · ' + this.view.inputSize.toString() + this.text(' 字节', ' bytes'))
          .id('plugin-input-file-name').fontSize(12).fontFamily(this.fontFamily).fontColor(this.ink).width('100%')
      }
      Row({ space: 8 }) {
        if (this.view.inputName) {
          Button(this.text('移除文件', 'Clear file'), { type: ButtonType.Normal }).id('plugin-clear-input')
            .layoutWeight(1).height(40).fontSize(11).fontColor(this.accent).backgroundColor(Color.Transparent)
            .border({ width: 1, radius: this.radius, color: this.line }).enabled(this.available() && !this.view.preview)
            .onClick((): void => this.workbench?.clearInput())
        } else {
          Button(this.text('选择输入文件', 'Choose input file'), { type: ButtonType.Normal }).id('plugin-input-file')
            .layoutWeight(1).height(40).fontSize(11).fontColor(this.accent).backgroundColor(Color.Transparent)
            .border({ width: 1, radius: this.radius, color: this.line }).enabled(this.available() && !this.view.preview)
            .onClick((): void => { this.workbench?.chooseInput(handlers[this.handlerIndex]); })
        }
        Button(this.text('运行转换', 'Run transform'), { type: ButtonType.Normal }).id('plugin-run')
          .layoutWeight(1).height(40).fontSize(11).fontColor(this.accent).backgroundColor(Color.Transparent)
          .border({ width: 1, radius: this.radius, color: this.accent }).enabled(this.available() && !this.view.preview)
          .onClick((): void => { this.workbench?.transform(entry, handlers[this.handlerIndex], this.input); })
      }.width('100%')
      if (this.view.output) {
        Column({ space: 6 }) {
          Text(this.text('输出 · ', 'Output · ') + this.view.output.bytes.toString() + this.text(' 字节', ' bytes') +
            (this.view.output.binary ? this.text(' · 十六进制', ' · hexadecimal') : ''))
            .id('plugin-result-size').fontSize(11).fontColor(this.muted).width('100%')
          Text(this.view.output.bytes === 0 ? this.text('空结果', 'Empty result') : this.view.output.text)
            .id('plugin-result').fontFamily(this.view.output.binary ? 'monospace' : this.fontFamily).fontSize(13)
            .fontColor(this.ink).width('100%').wordBreak(WordBreak.BREAK_WORD).copyOption(CopyOptions.LocalDevice)
          if (this.view.output.truncated) {
            Text(this.text('预览已截断', 'Preview truncated')).fontSize(10).fontColor(this.muted).width('100%')
          }
        }.alignItems(HorizontalAlign.Start).width('100%').padding(10).border({ width: 1, radius: this.radius, color: this.line })
      }
    }.alignItems(HorizontalAlign.Start).width('100%').padding({ top: 2 })
  }

  @Builder
  Entry(entry: PluginEntry) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Column({ space: 4 }) {
          Text(entry.name).fontFamily(this.fontFamily).fontSize(13).fontColor(this.ink).fontWeight(FontWeight.Medium)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(entry.version + (entry.enabled ? this.text(' · 已启用', ' · Enabled') : this.text(' · 已停用', ' · Disabled')))
            .id('plugin-state:' + entry.id).fontSize(11).fontColor(this.muted)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (entry.supportsServiceRun || entry.supportsHttp || entry.watch ||
          (entry.fileHandlers?.length ?? 0) > 0 || (entry.directoryHandlers?.length ?? 0) > 0 ||
          (!entry.ioOnly && (entry.enabled || entry.declared.length === 0))) {
          Button(entry.enabled ? this.text('停用', 'Disable') : this.text('启用', 'Enable'), { type: ButtonType.Normal })
            .id('plugin-enable:' + entry.id).height(36).fontSize(11).fontColor(this.accent).backgroundColor(Color.Transparent)
            .enabled(this.available() && !this.view.preview)
            .onClick((): void => { this.workbench?.configure(entry, 'plugin_enable', !entry.enabled); })
        }
        Button(this.text('移除', 'Remove'), { type: ButtonType.Normal }).id('plugin-remove:' + entry.id).height(36)
          .fontSize(11).fontColor(this.muted).backgroundColor(Color.Transparent)
          .enabled(this.available() && !this.view.preview).onClick((): void => this.remove(entry))
      }.width('100%')
      if (!entry.ioOnly && entry.declared.length > 0) {
        PluginPermissions({
          pluginId: entry.id, pluginEnabled: entry.enabled, editable: this.available() && !this.view.preview,
          locale: this.locale, declared: entry.declared, approved: entry.approved, palette: this.formPalette(),
          onApprove: (permissions: string[]): void => { this.workbench?.configure(entry, 'plugin_enable', true, permissions); }
        })
      }
      if (entry.ioOnly) {
        Text(uiText('网络与文件访问', this.locale)).fontSize(11).fontFamily(this.fontFamily).fontColor(this.muted).width('100%')
      }
      if (entry.commandOnly) {
        Text(this.text('可在卡片详情运行任务。', 'Run tasks from card details.'))
          .fontSize(11).fontFamily(this.fontFamily).fontColor(this.muted).width('100%')
      }
      ForEach(entry.dependencies, (dependency: PluginDependency) => { this.Dependency(entry, dependency) },
        (dependency: PluginDependency): string => dependency.slot)
      if (!entry.ioOnly && entry.enabled && !entry.runnable && !entry.supportsChangesWatch) {
        Text(this.text('请绑定并启用必需的依赖插件。', 'Bind and enable the required plugin dependencies.'))
          .id('plugin-dependency-required:' + entry.id).fontSize(11).fontColor(this.muted).width('100%')
      }
      if (entry.supportsChangesWatch && this.changesWatch) {
        PluginChangesWatch({ entry, revision: this.view.revision, available: this.available() && !this.view.preview,
          watch: this.changesWatch, canReview: (selection: ChangesWatchSelection): boolean => this.canReviewChanges(selection),
          locale: this.locale, palette: this.formPalette(), surface: this.surface,
          useSystemKeyboard: this.changeFieldsUseSystemKeyboard })
      }
      if (entry.supportsContentTask) {
        Button(this.text('卡片任务', 'Card task'), { type: ButtonType.Normal }).id('plugin-content:' + entry.id)
          .width('100%').height(38).fontSize(11).fontColor(this.accent).backgroundColor(Color.Transparent)
          .border({ width: 1, radius: this.radius, color: this.line })
          .enabled(entry.runnable && contentKinds(entry).length > 0 && this.available() && !this.view.preview)
          .onClick((): void => { this.openContentTask(entry); })
      }
      if (entry.runnable && this.transforms(entry).length > 0) {
        Button(this.selectedId === entry.id && this.selectedDigest === entry.digest ? this.text('收起转换工具', 'Close transform') :
          this.text('使用转换工具', 'Use transform'), { type: ButtonType.Normal })
          .id('plugin-form:' + entry.id).width('100%').height(38).fontColor(this.accent).fontSize(11)
          .backgroundColor(Color.Transparent).border({ width: 1, radius: this.radius, color: this.line })
          .enabled(this.available() && !this.view.preview).onClick((): void => this.select(entry))
        if (this.selectedId === entry.id && this.selectedDigest === entry.digest) { this.Transform(entry, this.transforms(entry)) }
      }
      if (entry.runnable && entry.supportsForm) {
        Button(this.isFormOpen(entry) ? this.text('关闭表单', 'Close form') : this.text('打开表单', 'Open form'),
          { type: ButtonType.Normal }).id('plugin-ui:' + entry.id).width('100%').height(38)
          .fontColor(this.accent).fontSize(11).backgroundColor(Color.Transparent)
          .border({ width: 1, radius: this.radius, color: this.line }).enabled(this.available() && !this.view.preview)
          .onClick((): void => this.toggleForm(entry))
        if (this.isFormOpen(entry)) {
          PluginForm({ pluginId: entry.id, digest: entry.digest, catalogRevision: this.view.revision,
            foreground: this.foreground && !this.view.preview, locale: this.locale, palette: this.formPalette() })
        }
      }
    }.alignItems(HorizontalAlign.Start).width('100%').padding(11)
      .border({ width: 1, radius: this.radius, color: this.line })
  }

  private ioEntryOpen(entry: PluginEntry): boolean {
    return this.expandedIo.includes(entry.id + ':' + entry.digest);
  }

  private toggleIoEntry(entry: PluginEntry): void {
    if (!this.ioMode || !this.available()) { return; }
    const key = entry.id + ':' + entry.digest;
    this.expandedIo = this.ioEntryOpen(entry) ? this.expandedIo.filter((id: string): boolean => id !== key) :
      this.expandedIo.concat(key);
  }

  @Builder
  private IoPermissions() {
    Text(uiText('网络与文件权限', this.locale)).fontFamily(this.fontFamily).fontSize(14)
      .fontWeight(600).fontColor(this.ink).width('100%')
    if (this.view.ready && this.ioEntries().length === 0) {
      Text(uiText('当前已安装的插件尚未声明文件或网络访问能力。', this.locale))
        .fontFamily(this.fontFamily).fontSize(11).lineHeight(16.5).fontColor(this.muted).width('100%')
    }
    if (this.view.ready) {
      ForEach(this.ioEntries(), (entry: PluginEntry) => {
        Column({ space: 6 }) {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 8 }) {
              Text(entry.name + ' · ' + entry.version).fontFamily(this.fontFamily).fontSize(16).fontColor(this.ink).layoutWeight(1)
              Text(String.fromCodePoint(0xe246)).fontFamily('MorrowIcons').fontSize(24).fontColor(this.muted)
                .rotate({ angle: this.ioEntryOpen(entry) ? 180 : 0 }).accessibilityLevel('no')
            }.width('100%')
          }.width('100%').height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 48 }).padding(0)
            .backgroundColor(Color.Transparent).id('plugin-io-entry-' + entry.id)
            .accessibilityText(entry.name + ' · ' + entry.version).accessibilitySelected(this.ioEntryOpen(entry))
            .enabled(this.available()).onClick(() => this.toggleIoEntry(entry))
          Column({ space: 6 }) {
            PluginPermissions({ pluginId: entry.id, ioMode: true, editable: this.available(), locale: this.locale,
              declared: entry.declaredIo ?? [], approved: entry.approvedIo ?? [], palette: this.formPalette(),
              onApprove: (permissions: string[]): void => { this.workbench?.configureIo(entry, permissions); } })
            if (entry.watch) {
              Row({ space: 8 }) {
                Checkbox({ name: 'watch', group: entry.id }).id('plugin-watch-approve:' + entry.id)
                  .width(20).height(20).selectedColor(this.accent).select(entry.watch.approved).enabled(this.available())
                  .onChange((checked: boolean): void => {
                    if (this.available() && checked !== entry.watch?.approved) { this.workbench?.configureWatch(entry, checked); }
                  })
                Text(this.text('允许此插件观察目录变化', 'Allow this plugin to observe folder changes'))
                  .fontSize(12).fontFamily(this.fontFamily).fontColor(this.ink).layoutWeight(1)
              }.width('100%').height(34)
              Text(this.text('还需批准「列出文件」，并逐次确认要观察的文件夹。',
                'Also approve listing files and confirm the folder for each observation.'))
                .fontSize(11).fontFamily(this.fontFamily).fontColor(this.muted).width('100%')
            }
          }.width('100%').visibility(this.ioEntryOpen(entry) ? Visibility.Visible : Visibility.None)
        }.alignItems(HorizontalAlign.Start).width('100%')
      }, (entry: PluginEntry): string => entry.id + ':' + entry.digest + ':' + (entry.approvedIo ?? []).join(',') +
        ':' + (entry.watch?.approved ?? false).toString())
    }
  }

  @Builder
  private ServiceManagerPanel() {
    PluginServices({ active: this.foreground, locale: this.locale, palette: this.formPalette(),
      catalogRevision: this.view.revision, plugins: this.view.entries,
      onApprovalsChanged: (): void => { this.serviceApprovalChanges++; } })
  }

  @Builder
  private ServiceRunManagerPanel() {
    PluginServiceRun({ active: this.foreground, locale: this.locale, palette: this.formPalette(),
      catalogRevision: this.view.revision, plugins: this.view.entries, approvalChanges: this.serviceApprovalChanges })
  }

  @Builder
  IoSettings() {
    Column({ space: 20 }) {
      Column({ space: 12 }) {
        Text(uiText('在此管理插件的文件与网络权限。批准能力声明不代表授权访问所有文件或端点；具体操作以当前后端支持的能力为准。', this.locale))
          .fontFamily(this.fontFamily).fontSize(11).lineHeight(16.5).fontColor(this.muted).width('100%')
        Button({ type: ButtonType.Normal }) {
          Row({ space: 8 }) {
            Text(String.fromCodePoint(0xe514)).fontFamily('MorrowIcons').fontSize(18).fontColor(this.accent).accessibilityLevel('no')
            Text(uiText('刷新列表', this.locale)).fontFamily(this.fontFamily).fontSize(13).fontColor(this.accent)
          }
        }.id('plugin-io-refresh').height(40).backgroundColor(Color.Transparent)
          .accessibilityText(uiText('刷新列表', this.locale)).enabled(this.foreground && !this.view.busy)
          .onClick((): void => { this.workbench?.refresh(); })
        if (this.view.busy) { LoadingProgress().height(20).width(20).color(this.accent) }
        if (this.view.error) {
          Text(this.problem()).id('plugin-io-error').fontSize(11).fontColor(this.muted).width('100%')
        }
      }.width('100%').alignItems(HorizontalAlign.End)
      IoSettingsGroup({ groupId: 'permissions', panel: this.ioPanels['permissions'],
        content: (): void => { this.IoPermissions() } })
      if (this.view.ready) {
        IoSettingsGroup({ groupId: 'ServiceManager', panel: this.ioPanels['ServiceManager'], content: (): void => { this.ServiceManagerPanel() } })
        IoSettingsGroup({ groupId: 'ServiceRunManager', panel: this.ioPanels['ServiceRunManager'], content: (): void => { this.ServiceRunManagerPanel() } })
        PluginEndpoints({ active: this.foreground, ioPanels: this.ioPanels, locale: this.locale, palette: this.formPalette(),
          libraryScope: this.libraryScope, catalogRevision: this.view.revision, plugins: this.view.entries,
          onApprovalsChanged: (): void => { this.serviceApprovalChanges++; },
          onCatalogChanged: (): void => { this.workbench?.refresh(); } })
      }
    }.id('plugin-io-settings').width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  private IoSettingsLink() {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 16 }) {
        Column({ space: 2 }) {
          Text(uiText('网络与文件访问', this.locale)).fontFamily(this.fontFamily).fontSize(13).fontColor(this.ink).width('100%')
          Text(uiText('权限、凭据、端点与 API 服务', this.locale)).fontFamily(this.fontFamily)
            .fontSize(11).lineHeight(16.5).fontColor(this.muted).width('100%')
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Text(String.fromCodePoint(0xf63b)).fontFamily('MorrowIcons').fontSize(24).fontColor(this.muted)
          .width(24).height(24).textAlign(TextAlign.Center).accessibilityLevel('no')
      }.width('100%')
    }.width('100%').height(LayoutPolicy.wrapContent).constraintSize({ minHeight: 72 })
      .padding({ left: 12, right: 12, top: 8, bottom: 8 }).backgroundColor(Color.Transparent)
      .border({ width: 1, radius: this.radius, color: this.line }).id('settings-link:网络与文件访问')
      .accessibilityText(uiText('网络与文件访问', this.locale))
      .accessibilityDescription(uiText('权限、凭据、端点与 API 服务', this.locale))
      .enabled(this.canOpenIo()).onClick((): void => { this.openIo(); })
  }

  @Builder
  Library() {
    Column({ space: 10 }) {
      Text(uiText('第三方插件', this.locale)).fontFamily(this.fontFamily).fontSize(13).fontWeight(600)
        .fontColor(this.ink).width('100%').margin({ bottom: 2 })
      this.IoSettingsLink()
      Text(uiText('导入后由你选择是否启用。停用或卸载不会删除已有内容。', this.locale))
        .fontFamily(this.fontFamily).fontSize(11).lineHeight(16.5).fontColor(this.muted).width('100%').margin({ top: 6 })
      if (this.showRetainedChanges()) {
        PluginChangesWatch({ retained: true, watch: this.changesWatch, locale: this.locale, palette: this.formPalette(),
          available: this.available() && !this.view.preview, revision: this.view.revision })
      }
      Row({ space: 8 }) {
        Blank()
        Button(this.text('导入插件', 'Import plugin'), { type: ButtonType.Normal }).id('plugin-import').height(38)
          .fontSize(12).fontColor(this.accent).backgroundColor(Color.Transparent)
          .border({ width: 1, radius: this.radius, color: this.line }).enabled(this.available() && !this.view.preview)
          .onClick((): void => { this.workbench?.choosePackage(); })
      }.width('100%')
      if (this.view.preview) {
        Column({ space: 10 }) {
          this.Facts(this.view.preview)
          Row({ space: 8 }) {
            Button(this.text('取消', 'Cancel'), { type: ButtonType.Normal }).id('plugin-import-cancel')
              .layoutWeight(1).height(38).fontSize(11).fontColor(this.muted).backgroundColor(Color.Transparent)
              .enabled(this.foreground && !this.view.busy).onClick((): void => { this.workbench?.cancelPackage(); })
            Button(this.text('确认导入', 'Confirm import'), { type: ButtonType.Normal }).id('plugin-import-confirm')
              .layoutWeight(1).height(38).fontSize(11).fontColor(this.accent).backgroundColor(Color.Transparent)
              .border({ width: 1, radius: this.radius, color: this.line }).enabled(this.available())
              .onClick((): void => { this.workbench?.install(); })
          }.width('100%')
        }.width('100%').padding(11).border({ width: 1, radius: this.radius, color: this.line })
      }
      ForEach(this.view.entries, (entry: PluginEntry) => { this.Entry(entry) },
        (entry: PluginEntry): string => this.entryKey(entry))
      if (this.view.hasMore) {
        Button(this.text('加载更多', 'Load more'), { type: ButtonType.Normal }).id('plugin-load-more')
          .width('100%').height(38).fontSize(11).fontColor(this.accent).backgroundColor(Color.Transparent)
          .enabled(this.available() && !this.view.preview).onClick((): void => { this.workbench?.loadMore(); })
      }
      if (this.view.busy) { LoadingProgress().width(20).height(20).color(this.accent) }
      if (this.view.error) {
        Row({ space: 8 }) {
          Text(this.problem()).id('plugin-error').fontSize(11).fontColor(this.muted).layoutWeight(1)
          Button(this.text('刷新', 'Refresh'), { type: ButtonType.Normal }).id('plugin-refresh').height(36)
            .fontSize(11).fontColor(this.accent).backgroundColor(Color.Transparent).enabled(this.foreground && !this.view.busy && !this.view.preview)
            .onClick((): void => { this.workbench?.refresh(); })
        }.width('100%')
      }
    }.alignItems(HorizontalAlign.Start).width('100%').id('plugin-library')
  }

  build() {
    Column() {
      if (this.ioMode) { this.IoSettings() } else { this.Library() }
    }.width('100%')
  }
}
