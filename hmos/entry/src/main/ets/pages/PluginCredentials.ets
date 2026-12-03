import { CredentialRecord, CredentialRequestError, disableCredential, readCredentialCatalog, saveCredential,
  shortCredential } from '../model/PluginCredentials';
import { uiText } from '../model/UiStrings';
import { PluginFormPalette } from './PluginForm';

@Extend(Button)
function credentialAction(palette: PluginFormPalette) {
  .height(38).fontSize(12).fontColor(palette.accent).backgroundColor(Color.Transparent)
}

@Component
export struct PluginCredentials {
  @Prop @Watch('activityChanged') active: boolean = true;
  @Prop locale: string = 'zh';
  @Prop palette: PluginFormPalette = new PluginFormPalette();
  onSnapshot: (entries: CredentialRecord[], trusted: boolean) => void = (): void => {};
  onChanged: () => void = (): void => {};
  @State private entries: CredentialRecord[] = [];
  @State private open: boolean = false;
  @State private available: boolean = false;
  @State private trusted: boolean = false;
  @State private form: boolean = false;
  @State private busy: boolean = false;
  @State private replacing: CredentialRecord | undefined = undefined;
  @State private name: string = 'authorization';
  @State private secret: string = '';
  @State private days: string = '7';
  @State private notice: string = '';
  private alive: boolean = false;

  aboutToAppear(): void { this.alive = true; this.refresh(); }
  aboutToDisappear(): void { this.alive = false; this.secret = ''; }

  private t(value: string): string { return uiText(value, this.locale); }
  private editable(): boolean { return this.active && this.available && this.trusted && !this.busy; }

  private activityChanged(): void {
    if (!this.active) { this.closeForm(); }
    else if (this.alive && !this.trusted && !this.busy) { this.refresh(); }
  }

  private closeForm(): void {
    this.secret = '';
    this.replacing = undefined;
    this.form = false;
  }

  private toggle(): void {
    this.open = !this.open;
    if (!this.open) { this.closeForm(); }
    else if (!this.trusted && !this.busy) { this.refresh(); }
  }

  private publish(entries: CredentialRecord[], trusted: boolean): void {
    this.entries = entries;
    this.trusted = trusted;
    this.onSnapshot(entries.slice(), trusted);
  }

  private async refresh(): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    this.closeForm();
    this.publish([], false);
    this.notice = '';
    try {
      const catalog = await readCredentialCatalog();
      if (this.alive) {
        this.available = catalog.available;
        this.publish(catalog.entries, true);
      }
    } catch (_) {
      if (this.alive) { this.notice = '无法完整读取一致的凭据状态，请刷新后重试。'; }
    } finally {
      if (this.alive) { this.busy = false; }
    }
  }

  private edit(record?: CredentialRecord): void {
    if (!this.editable()) { return; }
    this.name = 'authorization';
    this.secret = '';
    this.days = '7';
    this.notice = '';
    this.replacing = record;
    this.form = true;
  }

  private async change(disable?: CredentialRecord): Promise<void> {
    if (!this.editable() || (!disable && !this.form)) { return; }
    const lifetime = Number(this.days);
    if (!disable && (!/^[1-9]\d?$/.test(this.days) || lifetime > 30 || !this.name || !this.secret)) { return; }
    this.busy = true;
    this.notice = '';
    const value = this.secret;
    this.secret = '';
    try {
      const record = disable ? await disableCredential(disable) :
        await saveCredential(this.name, value, lifetime, this.replacing);
      if (!this.alive) { return; }
      if (!disable && !this.replacing && this.form &&
        this.entries.some((entry: CredentialRecord): boolean => entry.reference === record.reference)) {
        throw new CredentialRequestError('PluginCredentialWriteUnknown', true);
      }
      this.publish(this.entries.filter((entry: CredentialRecord): boolean => entry.reference !== record.reference)
        .concat(record).sort((a: CredentialRecord, b: CredentialRecord): number => a.reference < b.reference ? -1 : 1), true);
      this.closeForm();
      this.notice = disable ? '凭据已停用。' : '凭据已保存，API 连接仍需单独批准。';
    } catch (error) {
      if (this.alive) {
        const failure = error as CredentialRequestError;
        if (failure.uncertain || failure.message === 'PluginCredentialChanged') {
          this.publish([], false);
          this.closeForm();
          this.notice = '暂时无法确认结果，秘密输入框已清空。请先刷新状态，再进行修改。';
        } else if (failure.message === 'PluginCredentialProtectionFailed' || failure.message === 'PluginCredentialUnavailable') {
          this.notice = '凭据保存失败';
        } else {
          this.notice = '请检查请求头名称并输入新的秘密内容。秘密输入框已清空。';
        }
      }
    } finally {
      if (this.alive) { this.busy = false; this.onChanged(); }
    }
  }

  @Builder
  label(value: string) {
    Text(this.t(value)).fontSize(12).fontColor(this.palette.muted).fontFamily(this.palette.fontFamily).width('100%')
  }

  @Builder
  editor() {
    this.label(this.replacing ? '替换秘密内容' : '新建凭据')
    this.label('请求头名称')
    TextInput({ text: this.name }).id('credential-header-name').maxLength(128)
      .width('100%').height(40).fontSize(13).fontColor(this.palette.ink).backgroundColor(Color.Transparent)
      .enabled(this.editable()).onChange((value: string): void => { this.name = value; })
    this.label('新的秘密内容')
    TextInput({ text: this.secret }).id('credential-secret').type(InputType.Password).maxLength(8192)
      .showPasswordIcon(false).enableAutoFill(false).copyOption(CopyOptions.None)
      .width('100%').height(40).fontSize(13).fontColor(this.palette.ink).backgroundColor(Color.Transparent)
      .enabled(this.editable()).onChange((value: string): void => { this.secret = value; })
    this.label('有效期（1–30 天）')
    TextInput({ text: this.days }).id('credential-days').type(InputType.Number).maxLength(2)
      .width('100%').height(40).fontSize(13).fontColor(this.palette.ink).backgroundColor(Color.Transparent)
      .enabled(this.editable()).onChange((value: string): void => { this.days = value; })
    Row({ space: 8 }) {
      Button(this.t('取消'), { type: ButtonType.Normal }).credentialAction(this.palette)
        .enabled(!this.busy).onClick((): void => { this.closeForm(); })
      Button(this.t('保存凭据'), { type: ButtonType.Normal }).id('credential-save').credentialAction(this.palette)
        .enabled(this.editable() && !!this.name && !!this.secret && /^[1-9]\d?$/.test(this.days) && Number(this.days) <= 30)
        .onClick((): void => { this.change(); })
    }.width('100%').justifyContent(FlexAlign.End)
  }

  @Builder
  entry(record: CredentialRecord) {
    Column({ space: 4 }) {
      Text(shortCredential(record.reference)).id('credential-record:' + record.reference).fontSize(13)
        .fontColor(this.palette.ink).width('100%')
      this.label(record.disabled ? '已停用' : record.expired ? '已过期' :
        this.t('有效期') + ' · ' + new Date(Number(record.expiresMs)).toLocaleDateString())
      Row({ space: 8 }) {
        Button(this.t('替换秘密内容'), { type: ButtonType.Normal }).id('credential-replace:' + record.reference)
          .credentialAction(this.palette).enabled(this.editable()).onClick((): void => { this.edit(record); })
        if (!record.disabled) {
          Button(this.t('停用'), { type: ButtonType.Normal }).id('credential-disable:' + record.reference)
            .credentialAction(this.palette).enabled(this.editable()).onClick((): void => { this.change(record); })
        }
      }.width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  build() {
    Column({ space: 8 }) {
      Button(this.t('API 凭据') + (this.open ? ' ▾' : ' ›'), { type: ButtonType.Normal }).id('plugin-credentials')
        .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.ink).height(40)
        .padding({ left: 0, right: 12 }).backgroundColor(Color.Transparent).alignSelf(ItemAlign.Start)
        .onClick((): void => { this.toggle(); })
      if (this.open) {
        if (this.notice) {
          Text(this.t(this.notice)).id('credential-notice').fontSize(12).fontColor(this.palette.muted).width('100%')
        }
        if (this.busy) { LoadingProgress().height(18).width(18).color(this.palette.accent) }
        if (this.form) {
          this.editor()
        } else {
          if (this.trusted && !this.available) { this.label('当前设备不支持安全保存凭据。') }
          else if (this.trusted && this.entries.length === 0) { this.label('尚未保存凭据') }
          Row({ space: 8 }) {
            Button(this.t('添加凭据'), { type: ButtonType.Normal }).id('credential-add').credentialAction(this.palette)
              .enabled(this.editable()).onClick((): void => { this.edit(); })
            Button(this.t('刷新状态'), { type: ButtonType.Normal }).id('credential-refresh').credentialAction(this.palette)
              .enabled(this.active && !this.busy).onClick((): void => { this.refresh(); })
          }.width('100%')
          ForEach(this.entries, (record: CredentialRecord) => { this.entry(record) },
            (record: CredentialRecord): string => record.reference + ':' + record.revision)
        }
        Divider().color(this.palette.line)
      }
    }.alignItems(HorizontalAlign.Start).width('100%')
  }
}
