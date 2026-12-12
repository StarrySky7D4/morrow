import { common } from '@kit.AbilityKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { AttachmentFiles } from '../model/AttachmentFiles';
import { LibraryBackupAppearance } from '../model/LibraryAppearance';
import { libraryPresentation } from '../model/LibraryPresentation';
import { workbench } from '../model/Workbench';
import { uiText } from '../model/UiStrings';

const SNAPSHOT_LIMIT: number = (8 * 1024 + 64) * 1024 * 1024;
const KEY_LIMIT: number = 68;
interface ProtectionStatus {
  supported: boolean;
  state: string;
  pending_events: string;
  restore_pending: boolean;
  can_switch_previous: boolean;
}
interface LibraryEntry { id: string; name: string; file_present: boolean; kind?: string; }
interface LibraryCatalog { current: string; active?: string; supported: boolean; entries: LibraryEntry[]; }
interface LibraryTransfer {
  cards: number;
  attachments: number;
  drafts: number;
  draft_copies: number;
  draft_history: number;
  archived_drafts: number;
  appearance: boolean;
  texture_needs_selection: boolean;
  font_needs_selection: boolean;
  music_preferences: boolean;
  music_tracks: number;
}
interface ProtectionReply {
  ok: boolean;
  error: string;
  effect: string;
  library_protection?: ProtectionStatus;
  library_catalog?: LibraryCatalog;
  library_transfer?: LibraryTransfer;
}
interface ProtectionCommand { action: string; flag?: boolean; path?: string; id?: string; title?: string; }

export function libraryProtectionNotice(error: string, locale: string): string {
  const zh = locale.startsWith('zh');
  switch (error) {
    case 'LibraryOwnerBusy':
    case 'LibraryOwnerConflict':
      return zh ? '资料库正在使用。关闭原工作台后重试。' : 'The library is in use. Close the original workbench and try again.';
    case 'LibraryProtectionKeyMissing':
    case 'LibraryProtectionKeyUnavailable':
    case 'LibraryProtectionInvalidKey':
    case 'LibraryProtectionDatabaseMissing':
      return zh ? '无法核实资料库及其原保护密钥。' : 'Could not verify this library and its original protection key.';
    case 'LibraryProtectionWriteUnknown':
      return zh ? '保护文件状态待核对。请重新打开资料库核对结果。' : 'Reopen the library to confirm the protection file status.';
    case 'LibraryBackupInvalid':
      return zh ? '备份文件格式或完整性校验不通过。' : 'The backup failed its format or integrity check.';
    case 'LibraryBackupAppearanceInvalid':
      return zh ? '备份中的工作台外观未通过校验。' : 'The workbench appearance in the backup could not be verified.';
    case 'LibraryBackupAppearanceChanged':
      return zh ? '资料库或前台状态已变化，请重新开始备份。' : 'The library or active window changed. Start the backup again.';
    case 'LibraryBackupDifferentPlatform':
      return zh ? '请选择在本应用中保存的鸿蒙备份。' : 'Choose a HarmonyOS backup saved by this app.';
    case 'LibraryMigrationWindowsBackupRequired':
      return zh ? '请选择 Windows 版 Morrow 保存的内容库备份。' : 'Choose a library backup saved by Morrow for Windows.';
    case 'LibraryMigrationSourceVersion':
      return zh ? '暂不支持此 Windows 资料库版本。' : 'This Windows library version is not supported.';
    case 'LibraryMigrationSourceInvalid':
      return zh ? 'Windows 资料库未通过签名或完整性校验。' : 'The Windows library failed its signature or integrity check.';
    case 'LibraryMigrationCardIncompatible':
      return zh ? '备份中有无法迁移的卡片格式。' : 'The backup contains an unsupported card format.';
    case 'LibraryMigrationCardLimit':
      return zh ? '备份超出鸿蒙资料库的容量上限。' : 'The backup exceeds the HarmonyOS library capacity.';
    case 'LibraryMigrationCopyFailed':
      return zh ? '无法完整导入 Windows 卡片或附件。' : 'Could not import all Windows cards and attachments.';
    case 'LibraryMigrationAppearanceInvalid':
      return zh ? '备份中的工作台外观未通过校验。' : 'The Windows workbench appearance could not be verified.';
    case 'LibraryMigrationNoCards':
      return zh ? '备份里没有可导入的卡片、草稿或外观设置。' : 'There are no cards, drafts or appearance settings to import.';
    case 'LibraryMigrationDraftHistoryLimit':
    case 'DraftHistoryArchiveCapacity':
      return zh ? '备份中的草稿记录超出资料库容量。' : 'The backup exceeds the library capacity for draft records.';
    case 'LibraryMigrationDraftArchiveChanged':
      return zh ? '备份中的草稿归档未通过完整性校验。' : 'An archived Windows draft failed its integrity check.';
    case 'LibraryMigrationDraftInvalid':
      return zh ? '备份中的草稿或附件未通过完整性校验。' : 'A Windows draft or attachment failed its integrity check.';
    case 'LibraryMigrationDraftIdentityConflict':
      return zh ? '导入的草稿与资料库记录发生冲突。' : 'An imported draft conflicts with a library record.';
    case 'LibraryBackupProtectionRequired':
      return zh ? '启用内容保护并重新打开资料库后可以备份。' : 'Enable protection and reopen the library before backing up.';
    case 'LibraryBackupSealingPending':
      return zh ? '仍有变更待封存。重新核对内容保护状态后再备份。' : 'Some changes are awaiting sealing. Check the protection status before backing up.';
    case 'LibraryBackupOriginalBindingRequired':
      return zh ? '需要保护文件对应的原资料库。' : 'The original library for this protection file is required.';
    case 'LibraryBackupKeyExists':
      return zh ? '资料库已有关联的保护文件。' : 'This library already has an associated protection file.';
    case 'LibraryBackupCloseRequired':
    case 'LibrarySelectionRestartRequired':
      return zh ? '请先关闭应用并重新打开。' : 'Close and reopen the app to continue.';
    case 'LibrarySelectionInvalid':
      return zh ? '无法核实已选资料库。' : 'Could not verify the selected library.';
    case 'LibrarySelectionNotFound':
      return zh ? '找不到所选资料库。请更新列表。' : 'The selected library is missing from the list. Refresh it and try again.';
    case 'LibrarySelectionAlreadySelected':
      return zh ? '此资料库已经选中。' : 'This library is already selected.';
    case 'LibrarySelectionNameInvalid':
      return zh ? '输入一个不超过 60 字的资料库名称。' : 'Enter a library name of up to 60 characters.';
    case 'LibrarySelectionLimit':
      return zh ? '已达到可登记的资料库数量。' : 'The registered library limit has been reached.';
    case 'LibraryProtectionUnavailable':
      return zh ? '此设备无法创建受保护资料库。' : 'This device cannot create a protected library.';
    case 'LibrarySelectionNoPrevious':
      return zh ? '没有可切换的上一个资料库。' : 'There is no previous library to switch to.';
    case 'LibrarySelectionWriteUnknown':
      return zh ? '资料库选择待核对。请重新打开应用。' : 'Reopen the app to confirm the selected library.';
    default: return error;
  }
}

@Component
export struct LibraryProtection {
  @Prop @Watch('refreshForeground') foreground: boolean = true;
  @Prop locale: string = 'zh';
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#6C667A';
  @Prop accent: string = '#7662BA';
  @Prop line: string = '#20302D43';
  @Prop edgeWidth: number = 1;
  @Prop controlRadius: number = 12;
  @Prop fontFamily: string = 'HarmonyOS Sans';
  @Prop startup: boolean = false;
  @Prop startupMessage: string = '';
  onRetry: () => void = (): void => {};
  appearanceForBackup: () => Promise<LibraryBackupAppearance | undefined> = async (): Promise<undefined> => undefined;
  @State private status: ProtectionStatus | undefined = undefined;
  @State private busy: boolean = false;
  @State private reviewing: boolean = false;
  @State private notice: string = '';
  @State private selectionPending: boolean = false;
  @State private keyRestored: boolean = false;
  @State private catalog: LibraryCatalog | undefined = undefined;
  @State private choosing: boolean = false;
  @State private creating: boolean = false;
  @State private newName: string = '';
  private alive: boolean = false;

  aboutToAppear(): void { this.alive = true; this.refreshForeground(); }
  aboutToDisappear(): void { this.alive = false; this.reviewing = false; }
  private t(zh: string, en: string): string {
    const translated = uiText(zh, this.locale);
    return this.locale.startsWith('zh') || translated !== zh ? translated : en;
  }
  private refreshForeground(): void { if (this.foreground && !this.startup) { this.read(false); } }

  private async read(enable: boolean): Promise<void> {
    if (!this.alive || !this.foreground || this.busy) { return; }
    this.busy = true;
    this.notice = '';
    try {
      const command: ProtectionCommand = enable ? { action: 'library_protection_stage', flag: true } : { action: 'library_protection_status' };
      const reply = JSON.parse(await workbench.sendRaw(JSON.stringify(command))) as ProtectionReply;
      if (!this.alive) { return; }
      const status = reply.library_protection;
      if (!reply.ok || !status || (enable && reply.effect !== 'committed') ||
        !['legacy', 'restart_required', 'active', 'attention'].includes(status.state) || !/^\d+$/.test(status.pending_events) ||
        typeof status.restore_pending !== 'boolean' || typeof status.can_switch_previous !== 'boolean') {
        this.notice = libraryProtectionNotice(reply.error || 'LibraryProtectionWriteUnknown', this.locale);
        return;
      }
      this.status = status;
      this.selectionPending = status.restore_pending;
    } catch (_) {
      if (this.alive) { this.notice = this.t('内容保护状态读取失败。', 'Could not read library protection status.'); }
    } finally { if (this.alive) { this.busy = false; } }
  }

  private confirmEnable(): void {
    if (this.busy || this.reviewing || !this.foreground || this.status?.state !== 'legacy' || !this.status.supported) { return; }
    this.reviewing = true;
    this.getUIContext().showAlertDialog({
      title: this.t('启用内容保护？', 'Enable library protection?'),
      message: this.t('重新打开应用后，此资料库会用系统保护的签名密钥校验变更记录。打开此库需要保留原保护密钥。',
        'After reopening the app, this library will use a system-protected signing key to verify its change records. Keep the original protection key to open this library.'),
      primaryButton: { value: uiText('取消', this.locale), action: (): void => { this.reviewing = false; } },
      secondaryButton: { value: this.t('启用', 'Enable'), action: (): void => {
        if (this.reviewing) { this.reviewing = false; this.read(true); }
      } },
      onWillDismiss: (action: DismissDialogAction): void => { this.reviewing = false; action.dismiss(); }
    });
  }

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private controlsReady(): boolean {
    return this.foreground && !this.busy && !this.reviewing && !this.selectionPending && !this.keyRestored;
  }

  private libraryName(entry: LibraryEntry): string {
    if (entry.name) { return entry.name; }
    if (entry.id === 'original') { return this.t('默认资料库', 'Default library'); }
    const prefix = entry.kind === 'windows_import' ? this.t('Windows 导入 ', 'Windows import ') :
      this.t('恢复副本 ', 'Recovered copy ');
    return prefix + entry.id.slice('library-'.length);
  }

  private entryState(entry: LibraryEntry): string {
    if (!entry.file_present) { return this.t('资料库文件缺失', 'Library file missing'); }
    if (entry.id === this.catalog?.active) { return this.t('正在使用', 'In use'); }
    if (entry.id === this.catalog?.current) { return this.t('已选中', 'Selected'); }
    return '';
  }

  private async showLibraries(): Promise<void> {
    if (!this.alive || !this.controlsReady()) { return; }
    if (this.choosing) { this.choosing = false; this.creating = false; return; }
    this.busy = true;
    this.notice = '';
    try {
      const command: ProtectionCommand = { action: 'library_catalog', path: this.context().filesDir + '/hmos-development.sqlite' };
      const reply = JSON.parse(await workbench.sendRaw(JSON.stringify(command))) as ProtectionReply;
      if (!this.alive) { return; }
      if (!reply.ok || !reply.library_catalog) {
        this.notice = libraryProtectionNotice(reply.error || 'LibrarySelectionInvalid', this.locale);
        return;
      }
      this.catalog = reply.library_catalog;
      this.choosing = true;
    } catch (_) {
      if (this.alive) { this.notice = libraryProtectionNotice('LibrarySelectionInvalid', this.locale); }
    } finally { if (this.alive) { this.busy = false; } }
  }

  private async backup(snapshot: boolean): Promise<void> {
    if (!this.alive || !this.controlsReady()) { return; }
    this.busy = true;
    this.notice = '';
    try {
      const stamp = Date.now();
      const name = snapshot ? `morrow-library-${stamp}.morrowbackup` : `morrow-protection-${stamp}.backup`;
      const command: ProtectionCommand = { action: snapshot ? 'library_backup_snapshot' : 'library_backup_key' };
      let captured: boolean = false;
      const saved = await new AttachmentFiles(this.context()).exportToPicker(JSON.stringify(command), name,
        async (request: string, fd: number): Promise<string> => {
          if (!snapshot) { return workbench.exportFd(request, fd); }
          const appearance = await this.appearanceForBackup();
          if (!appearance) { return workbench.exportFd(request, fd); }
          captured = true;
          return workbench.exportLibrarySnapshot(appearance, fd);
        }, true,
        snapshot ? SNAPSHOT_LIMIT : KEY_LIMIT);
      if (this.alive && saved) {
        this.notice = snapshot ? this.t('内容库备份已保存。', 'Library backup saved.') :
          this.t('保护文件已保存。', 'Protection file saved.');
        if (snapshot) {
          this.notice += captured ? this.t(' 已包含确认的工作台外观。', ' Includes the confirmed workbench appearance.') :
            this.t(' 当前外观尚未核对。', ' The current appearance could not be confirmed.');
        }
      }
    } catch (error) {
      if (this.alive) { this.notice = libraryProtectionNotice((error as Error).message, this.locale); }
    } finally { if (this.alive) { this.busy = false; } }
  }

  private confirmRecovery(action: string, id: string = '', name: string = ''): void {
    if (!this.alive || !this.controlsReady()) { return; }
    const previous = action === 'library_switch_previous';
    const key = action === 'library_restore_key';
    const choose = action === 'library_choose';
    const create = action === 'library_create';
    const windows = action === 'library_import_windows';
    const title = create ? this.t('新建资料库？', 'Create a library?') :
      choose ? this.t('选用资料库？', 'Select this library?') :
      previous ? this.t('切换到上一个资料库？', 'Switch to the previous library?') :
      key ? this.t('恢复保护文件？', 'Restore the protection file?') :
      windows ? this.t('导入 Windows 备份？', 'Import a Windows backup?') :
      this.t('从内容库备份恢复？', 'Restore from a library backup?');
    const message = create || choose ?
      (this.startup ? this.t('打开「', 'Open ') + name + this.t('」。', '.') :
        this.t('重新打开应用后使用「', 'Reopen the app to use ') + name + this.t('」。', '.')) :
      previous ?
      this.t('重新打开应用后会使用上一个资料库。', 'Reopen the app to use the previous library.') : key ?
      this.t('请选择和原资料库配对的保护文件。需要保存备份时使用的系统密钥。',
        'Choose the protection file paired with the original library. The original system key is required.') : windows ?
      this.t('选择一个 .morrowbackup 文件。卡片、草稿、附件和已保存的工作台外观会进入新的鸿蒙资料库。原卡片有变化的草稿将作为独立副本恢复。',
        'Choose a .morrowbackup file. Cards, drafts, attachments and saved workbench appearance go into a new HarmonyOS library. Drafts whose source card has changed open as separate copies.') :
      this.t('备份会恢复为独立副本，当前资料库可以切回。恢复需要保存备份时使用的系统密钥。',
        'The backup opens as a separate copy. You can switch back to the current library. The original system key is required.');
    this.reviewing = true;
    this.getUIContext().showAlertDialog({
      title,
      message,
      primaryButton: { value: uiText('取消', this.locale), action: (): void => { this.reviewing = false; } },
      secondaryButton: { value: create ? this.t('新建', 'Create') : choose ? this.t('选用', 'Select') :
        previous ? this.t('切换', 'Switch') : windows ? this.t('导入', 'Import') : this.t('恢复', 'Restore'), action: (): void => {
        if (this.reviewing) { this.reviewing = false; this.recover(action, id, name); }
      } },
      onWillDismiss: (dismiss: DismissDialogAction): void => { this.reviewing = false; dismiss.dismiss(); }
    });
  }

  private async recover(action: string, id: string, name: string): Promise<void> {
    if (!this.alive || !this.controlsReady()) { return; }
    this.busy = true;
    this.notice = '';
    let source: fs.File | undefined = undefined;
    try {
      const key = action === 'library_restore_key';
      const context = this.context();
      const command: ProtectionCommand = { action, flag: true };
      const selection = action === 'library_choose' || action === 'library_create';
      let serialized: string;
      if (action === 'library_switch_previous' || selection) {
        if (selection) {
          command.path = context.filesDir + '/hmos-development.sqlite';
          if (action === 'library_choose') { command.id = id; }
          else { command.title = name; }
        }
        serialized = await workbench.sendRaw(JSON.stringify(command));
      } else {
        const options = new picker.DocumentSelectOptions();
        options.maxSelectNumber = 1;
        options.selectMode = picker.DocumentSelectMode.FILE;
        options.fileSuffixFilters = key ? ['Morrow|.backup,.BACKUP'] : ['Morrow|.morrowbackup,.MORROWBACKUP'];
        const uris = await new picker.DocumentViewPicker(context).select(options);
        if (!this.alive || uris.length === 0) { return; }
        if (uris.length !== 1 || !uris[0]) { throw new Error('LibraryBackupInvalid'); }
        source = await fs.open(uris[0], fs.OpenMode.READ_ONLY);
        if (!this.alive) { return; }
        command.path = context.filesDir + '/hmos-development.sqlite';
        serialized = await workbench.importFd(JSON.stringify(command), source.fd);
      }
      if (!this.alive) { return; }
      const reply = JSON.parse(serialized) as ProtectionReply;
      if (!reply.ok || reply.effect !== 'committed') {
        this.notice = libraryProtectionNotice(reply.error || 'LibrarySelectionWriteUnknown', this.locale);
        if (reply.effect === 'unknown' && !this.startup) {
          this.status = undefined;
          this.choosing = false;
          this.creating = false;
        }
        return;
      }
      this.keyRestored = key;
      this.selectionPending = !key;
      this.choosing = false;
      this.creating = false;
      const transfer = reply.library_transfer;
      if (transfer) {
        this.notice = this.t('已导入 ', 'Imported ') + transfer.cards + this.t(' 张卡片，', ' cards and ') +
          transfer.attachments + this.t(' 个附件。', ' attachments.');
        if (transfer.drafts > 0) {
          this.notice += this.t(' 已恢复 ', ' Recovered ') + transfer.drafts + this.t(' 份草稿。', ' drafts.');
        }
        if (transfer.draft_copies > 0) {
          this.notice += this.t(' 其中 ', ' Separate copies ') + transfer.draft_copies + this.t(' 份为独立副本。', '.');
        }
        if (transfer.draft_history > 0) {
          this.notice += this.t(' 已导入 ', ' Imported ') + transfer.draft_history + this.t(' 份历史草稿。', ' draft history records.');
          if (transfer.archived_drafts > 0) {
            this.notice += this.t(' 其中 ', ' Archived ') + transfer.archived_drafts + this.t(' 份已归档。', '.');
          }
        }
        if (transfer.appearance) {
          this.notice += this.t(' 已导入工作台外观。', ' Imported workbench appearance.');
          if (transfer.texture_needs_selection) {
            this.notice += this.t(' 请在新资料库中重新选择背景素材。', ' Choose the background media again in the new library.');
          }
          if (transfer.font_needs_selection) {
            this.notice += this.t(' 请在新资料库中重新导入字体文件。', ' Import the font file again in the new library.');
          }
        }
        if (transfer.music_preferences) {
          this.notice += this.t(' 已恢复随身听的歌词设置。', ' Music lyric settings restored.');
        }
        if (transfer.music_tracks > 0) {
          this.notice += this.t(' 可在随身听为 ', ' In Music, link audio for ') + transfer.music_tracks +
            this.t(' 首 Windows 曲目关联原音频。', ' Windows tracks.');
        }
      }
      if (selection && this.startup) { this.onRetry(); }
    } catch (error) {
      if (this.alive) { this.notice = libraryProtectionNotice((error as Error).message, this.locale); }
    } finally {
      if (source) { try { await fs.close(source); } catch (_) {} }
      if (this.alive) { this.busy = false; }
    }
  }

  private description(): string {
    if (this.status?.state === 'active') {
      return libraryPresentation(this.locale).activeStatus;
    }
    if (this.status?.state === 'restart_required') {
      return this.t('保护密钥已保存。请重新打开应用完成启用。', 'The protection key is ready. Reopen the app to enable protection.');
    }
    if (this.status?.state === 'attention') {
      return this.t('部分变更记录仍待封存。', 'Some change records are waiting to be sealed.');
    }
    if (this.status?.supported === false) {
      return this.t('此设备无法使用资料库签名密钥。', 'This device cannot use a library signing key.');
    }
    return this.status ? this.t('可为当前资料库启用变更记录校验。', 'You can enable change verification for this library.') : '';
  }

  private sealingPending(): boolean {
    return !!this.status && (this.status.state === 'attention' ||
      (this.status.state === 'active' && this.status.pending_events !== '0'));
  }

  @Builder private Icon(code: number, size: number, color: string) {
    Text(String.fromCodePoint(code)).fontFamily('MorrowIcons').fontSize(size).fontColor(color)
      .width(size).height(size).textAlign(TextAlign.Center).accessibilityLevel('no')
  }

  @Builder private Action(label: string, id: string, icon: number, canRun: () => boolean, action: () => void) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 8 }) {
        this.Icon(icon, 16, this.ink)
        Text(label).fontFamily(this.fontFamily).fontSize(11).lineHeight(17.6).fontColor(this.ink).layoutWeight(1)
      }.width('100%').alignItems(VerticalAlign.Center)
    }.width('100%').constraintSize({ minHeight: 38 }).padding({ left: 12, right: 12, top: 9, bottom: 9 })
      .backgroundColor(Color.Transparent).border({ width: this.edgeWidth, color: this.line, radius: this.controlRadius })
      .accessibilityText(label).opacity(canRun() ? 1 : 0.46).id(id).enabled(canRun()).onClick(action)
  }

  @Builder private Primary(label: string, id: string, canRun: () => boolean, action: () => void) {
    Button(label, { type: ButtonType.Normal }).fontFamily(this.fontFamily).fontSize(12)
      .constraintSize({ minHeight: 38 }).borderRadius(this.controlRadius).backgroundColor(this.accent)
      .id(id).enabled(canRun()).onClick(action)
  }

  @Builder private SectionTitle(label: string) {
    Text(label).fontFamily(this.fontFamily).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.ink).width('100%')
  }

  @Builder private Guide(text: string, id: string) {
    Text(text).fontFamily(this.fontFamily).fontSize(11).lineHeight(17.6).fontColor(this.muted).width('100%').id(id)
  }

  @Builder private LibraryList() {
    Column({ space: 8 }) {
      ForEach(this.catalog?.entries ?? [], (entry: LibraryEntry) => {
        Row({ space: 10 }) {
          Column({ space: 4 }) {
            Text(this.libraryName(entry)).fontFamily(this.fontFamily).fontSize(13).fontColor(this.ink)
              .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.entryState(entry)) {
              Text(this.entryState(entry)).fontFamily(this.fontFamily).fontSize(11).fontColor(this.muted)
            }
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          if (entry.file_present && entry.id !== this.catalog?.current) {
            Button(this.t('选用', 'Select'), { type: ButtonType.Normal }).fontFamily(this.fontFamily).fontSize(12)
              .fontColor(this.accent).backgroundColor(Color.Transparent).height(38).borderRadius(this.controlRadius)
              .id('library-choose:' + entry.id).enabled(this.controlsReady())
              .onClick(() => this.confirmRecovery('library_choose', entry.id, this.libraryName(entry)))
          }
        }.width('100%').padding({ top: 6, bottom: 6 }).id('library-entry:' + entry.id)
      }, (entry: LibraryEntry): string => entry.id)
      if (this.creating) {
        TextInput({ text: this.newName, placeholder: this.t('资料库名称', 'Library name') })
          .fontFamily(this.fontFamily).fontSize(13).fontColor(this.ink).maxLength(60)
          .id('library-create-name').enabled(this.controlsReady()).onChange((value: string): void => { this.newName = value; })
          .borderRadius(this.controlRadius)
        Row({ space: 10 }) {
          Button(uiText('取消', this.locale), { type: ButtonType.Normal }).fontFamily(this.fontFamily).fontSize(12)
            .fontColor(this.accent).backgroundColor(Color.Transparent).height(38).borderRadius(this.controlRadius)
            .id('library-create-cancel').enabled(this.controlsReady()).onClick(() => { this.creating = false; })
          this.Primary(this.t('新建并选用', 'Create and select'), 'library-create-confirm',
            (): boolean => this.controlsReady() && !!this.newName.trim(),
            (): void => this.confirmRecovery('library_create', '', this.newName.trim()))
        }.width('100%')
      } else if (this.catalog?.supported) {
        this.Action(this.t('新建资料库', 'New library'), 'library-create', 0xf537, (): boolean => this.controlsReady(),
          (): void => { this.creating = true; this.newName = ''; })
      }
    }.width('100%').alignItems(HorizontalAlign.Start).id('library-catalog')
  }

  @Builder private LibraryActions() {
    Column({ space: 8 }) {
      this.Action(this.choosing ? libraryPresentation(this.locale).hideLibraries : libraryPresentation(this.locale).chooseLibrary,
        'library-catalog-open', 0xf77d, (): boolean => this.controlsReady(), (): void => { this.showLibraries(); })
      if (this.choosing) { this.LibraryList() }
      if (!this.startup && this.status?.can_switch_previous) {
        this.Action(libraryPresentation(this.locale).switchPrevious, 'library-switch-previous', 0xf7ef,
          (): boolean => this.controlsReady(), (): void => this.confirmRecovery('library_switch_previous'))
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder private BackupActions() {
    Column({ space: 12 }) {
      this.SectionTitle(libraryPresentation(this.locale).backup)
      Column({ space: 8 }) {
        this.Guide(libraryPresentation(this.locale).snapshotContents, 'library-backup-snapshot-guide')
        this.Action(uiText('备份内容库', this.locale), 'library-backup-snapshot', 0xf134,
          (): boolean => this.controlsReady() && !this.sealingPending(), (): void => { this.backup(true); })
      }.width('100%')
      Column({ space: 8 }) {
        this.Guide(libraryPresentation(this.locale).keyContents, 'library-backup-key-guide')
        this.Action(uiText('备份保护文件', this.locale), 'library-backup-key', 0xf0125,
          (): boolean => this.controlsReady(), (): void => { this.backup(false); })
      }.width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start).id('library-backup-actions')
  }

  @Builder private RecoveryActions() {
    Column({ space: 12 }) {
      this.SectionTitle(libraryPresentation(this.locale).recovery)
      Column({ space: 8 }) {
        this.Guide(libraryPresentation(this.locale).restoreSnapshot, 'library-restore-snapshot-guide')
        this.Action(uiText('从内容库备份恢复', this.locale), 'library-restore-snapshot', 0xf134,
          (): boolean => this.controlsReady(), (): void => this.confirmRecovery('library_restore_snapshot'))
      }.width('100%')
      Column({ space: 8 }) {
        this.Guide(libraryPresentation(this.locale).windowsContents, 'library-import-windows-guide')
        this.Action(libraryPresentation(this.locale).importWindows, 'library-import-windows', 0xf026a,
          (): boolean => this.controlsReady(), (): void => this.confirmRecovery('library_import_windows'))
      }.width('100%')
      if (this.startup) {
        Column({ space: 8 }) {
          this.Guide(libraryPresentation(this.locale).restoreKeyGuide, 'library-restore-key-guide')
          this.Action(libraryPresentation(this.locale).restoreKey, 'library-restore-key', 0xf0343,
            (): boolean => this.controlsReady(), (): void => this.confirmRecovery('library_restore_key'))
        }.width('100%')
      }
    }.width('100%').alignItems(HorizontalAlign.Start).id('library-recovery-actions')
  }

  build() {
    Column({ space: 16 }) {
      if (this.startup && this.startupMessage && !this.selectionPending && !this.keyRestored) {
        Text(this.startupMessage).fontFamily(this.fontFamily).fontSize(13).lineHeight(21).fontColor(this.muted)
          .width('100%').id('library-startup-message')
      }
      if (this.description()) {
        Row({ space: 8 }) {
          if (this.startup) { this.Icon(0xf0343, 16, this.ink) }
          Text(this.description()).fontFamily(this.fontFamily).fontSize(this.startup ? 13 : 11)
            .lineHeight(this.startup ? 20.8 : 17.6).fontColor(this.startup ? this.ink : this.muted)
            .id('library-protection-status').layoutWeight(1)
        }.width('100%').alignItems(VerticalAlign.Top)
      }
      if (this.sealingPending()) {
        Text(this.t('待封存记录 ', 'Records waiting ') + (this.status?.pending_events ?? '')).fontFamily(this.fontFamily)
          .fontSize(12).fontColor(this.muted).width('100%')
      }
      if (this.notice) {
        Text(this.notice).fontFamily(this.fontFamily).fontSize(12).fontColor(this.muted).id('library-protection-notice').width('100%')
      }
      if (this.selectionPending || this.keyRestored) {
        Text(this.startup ? this.t('恢复已就绪。请选择「重新打开」。', 'Recovery is ready. Select Reopen.') :
          this.t('关闭并重新打开应用后使用所选资料库。', 'Close and reopen the app to use the selected library.'))
          .fontFamily(this.fontFamily).fontSize(13).fontColor(this.ink).id('library-restart-notice').width('100%')
      }
      if (this.busy) {
        Row({ space: 8 }) {
          LoadingProgress().width(18).height(18).color(this.accent).id('library-protection-loading')
          Text(uiText('正在处理…', this.locale)).fontFamily(this.fontFamily).fontSize(11).fontColor(this.muted)
            .layoutWeight(1).id('library-protection-loading-text')
        }.width('100%')
      }
      if (!this.selectionPending && !this.keyRestored) {
        if (!this.startup && (this.notice || this.sealingPending())) {
          this.Primary(this.t('重新核对', 'Check again'), 'library-protection-refresh', (): boolean => this.controlsReady(),
            (): void => { this.read(false); })
        } else if (this.status?.supported && this.status.state === 'legacy') {
          this.Primary(this.t('启用内容保护', 'Enable library protection'), 'library-protection-enable', (): boolean => this.controlsReady(),
            (): void => this.confirmEnable())
        }
        if (this.startup || this.status) { this.LibraryActions() }
        if (!this.startup && (this.status?.state === 'active' || this.status?.state === 'attention')) { this.BackupActions() }
        if (this.startup || this.status?.supported) { this.RecoveryActions() }
      }
      if (this.startup) {
        this.Primary(this.t('重新打开', 'Reopen'), 'library-retry-open',
          (): boolean => this.foreground && !this.busy && !this.reviewing, (): void => this.onRetry())
      }
    }.width('100%').alignItems(HorizontalAlign.Start).id('library-protection')
  }
}
