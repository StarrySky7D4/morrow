import { workbench } from '../model/Workbench';
import { uiText } from '../model/UiStrings';

interface ProtectionStatus { supported: boolean; state: string; pending_events: string; }
interface ProtectionReply { ok: boolean; error: string; effect: string; library_protection?: ProtectionStatus; }
interface ProtectionCommand { action: string; flag?: boolean; }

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
      return zh ? '启用结果待核对。请刷新内容保护状态。' : 'Refresh the protection status to confirm the result.';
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
  @Prop fontFamily: string = 'HarmonyOS Sans';
  @State private status: ProtectionStatus | undefined = undefined;
  @State private busy: boolean = false;
  @State private reviewing: boolean = false;
  @State private notice: string = '';
  private alive: boolean = false;

  aboutToAppear(): void { this.alive = true; this.refreshForeground(); }
  aboutToDisappear(): void { this.alive = false; this.reviewing = false; }
  private t(zh: string, en: string): string { return this.locale.startsWith('zh') ? zh : en; }
  private refreshForeground(): void { if (this.foreground) { this.read(false); } }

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
        !['legacy', 'restart_required', 'active', 'attention'].includes(status.state) || !/^\d+$/.test(status.pending_events)) {
        this.notice = libraryProtectionNotice(reply.error || 'LibraryProtectionWriteUnknown', this.locale);
        return;
      }
      this.status = status;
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

  private description(): string {
    if (this.status?.state === 'active') {
      return this.t('已启用审计封存，系统密钥保护签名身份。', 'Audit sealing is active. The system protects the signing identity.');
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

  build() {
    Column({ space: 12 }) {
      if (this.description()) {
        Text(this.description()).fontFamily(this.fontFamily).fontSize(13).lineHeight(22).fontColor(this.ink)
          .id('library-protection-status').width('100%')
      }
      if (this.sealingPending()) {
        Text(this.t('待封存记录 ', 'Records waiting ') + (this.status?.pending_events ?? '')).fontFamily(this.fontFamily)
          .fontSize(12).fontColor(this.muted).width('100%')
      }
      if (this.notice) {
        Text(this.notice).fontFamily(this.fontFamily).fontSize(12).fontColor(this.muted).id('library-protection-notice').width('100%')
      }
      if (this.busy) {
        LoadingProgress().width(22).height(22).color(this.accent).id('library-protection-loading')
      }
      if (this.notice || this.sealingPending()) {
        Button(this.t('重新核对', 'Check again')).fontSize(12).backgroundColor(this.accent).id('library-protection-refresh')
          .enabled(!this.busy).onClick(() => this.read(false))
      } else if (this.status?.supported && this.status.state === 'legacy') {
        Button(this.t('启用内容保护', 'Enable library protection')).fontSize(12).backgroundColor(this.accent)
          .id('library-protection-enable').enabled(!this.busy && !this.reviewing).onClick(() => this.confirmEnable())
      }
    }.width('100%').alignItems(HorizontalAlign.Start).id('library-protection')
  }
}
