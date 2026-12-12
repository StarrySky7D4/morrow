import { common } from '@kit.AbilityKit';
import { url, util } from '@kit.ArkTS';
import { PluginEntry } from '../model/PluginWorkbench';
import { activeCredential, CredentialRecord, credentialDays, shortCredential } from '../model/PluginCredentials';
import { choosePluginFile } from '../model/PluginFiles';
import { EndpointDraft, EndpointLimit, EndpointRecord, EndpointRequestError, disableEndpointApproval, draftFromEndpoint,
  endpointCertificateLimit, endpointChoices, endpointLimits, endpointMethods, endpointProfiles, readEndpointApprovals,
  saveEndpointApproval } from '../model/PluginEndpoints';
import { uiText } from '../model/UiStrings';
import { PluginFormPalette } from './PluginForm';
import { PluginHttpTasks } from './PluginHttpTasks';
import { PluginFileTasks } from './PluginFileTasks';
import { PluginWatchTasks } from './PluginWatchTasks';
import { PluginCredentials } from './PluginCredentials';
import { activeOAuthCredential, OAuthEndpointCredential, readOAuthEndpointChoices } from '../model/PluginOAuth';
import { PluginOAuthAccounts } from './PluginOAuthAccounts';
import { IoPanelStyle, IoSettingsGroup } from './IoSettingsGroup';

@Extend(Button)
function endpointAction(palette: PluginFormPalette) {
  .height(38).fontSize(12).fontColor(palette.accent)
    .border({ width: 1, radius: palette.radius, color: palette.line }).backgroundColor(Color.Transparent)
}

@Component
export struct PluginEndpoints {
  @Prop active: boolean = true;
  @Prop ioPanels: Record<string, IoPanelStyle> = {};
  @Prop libraryScope: string = '';
  @Prop locale: string = 'zh';
  @Prop palette: PluginFormPalette = new PluginFormPalette();
  @Prop plugins: PluginEntry[] = [];
  @Prop @Watch('catalogChanged') catalogRevision: string = '';
  onCatalogChanged: () => void = (): void => {};
  onApprovalsChanged: () => void = (): void => {};
  @State private entries: EndpointRecord[] = [];
  @State private credentials: CredentialRecord[] = [];
  @State private oauthCredentials: OAuthEndpointCredential[] = [];
  @State private credentialsTrusted: boolean = false;
  @State private draft: EndpointDraft = new EndpointDraft();
  @State private replacing: EndpointRecord | undefined = undefined;
  @State private form: boolean = false;
  @State private trusted: boolean = false;
  @State private busy: boolean = false;
  @State private picking: boolean = false;
  @State private wide: boolean = false;
  @State private notice: string = '';
  private alive: boolean = false;
  private epoch: number = 0;
  private formEpoch: number = 0;
  private credentialEpoch: number = 0;

  aboutToAppear(): void { this.alive = true; this.refresh(); this.refreshOAuthCredentials(); }
  aboutToDisappear(): void { this.alive = false; this.epoch++; this.formEpoch++; }

  private t(label: string): string { return uiText(label, this.locale); }
  private available(): boolean { return this.active && this.trusted && !this.busy && !this.picking; }
  private choices(): PluginEntry[] {
    const id = this.replacing?.policy.packageId;
    return endpointChoices(this.plugins).filter((plugin: PluginEntry): boolean => !id || plugin.id === id);
  }

  private selected(): PluginEntry | undefined {
    return this.choices().find((plugin: PluginEntry): boolean => plugin.id === this.draft.packageId);
  }

  private credentialChoices(): CredentialRecord[] {
    const selected = this.selected();
    if (!selected || selected.approvedIo?.includes('credential-use') !== true) { return []; }
    const api = this.credentialsTrusted
      ? this.credentials.filter((record: CredentialRecord): boolean => activeCredential(record) && credentialDays(record) > 0)
      : [];
    let origin = '';
    try { origin = url.URL.parseURL(this.draft.origin.trim()).origin; } catch (_) {}
    for (const record of this.oauthCredentials) {
      if (activeOAuthCredential(record, selected.digest, origin) && credentialDays(record) > 0) {
        api.push(record);
      }
    }
    return api;
  }

  private credentialOptions(): SelectOption[] {
    const options: SelectOption[] = [{ value: this.t('不使用凭据') }];
    return options.concat(this.credentialChoices().map((record: CredentialRecord): SelectOption => {
      const oauth = this.oauthCredentials.find((item: OAuthEndpointCredential): boolean => item.reference === record.reference);
      return { value: oauth ? oauth.oauthName + ' · ' + shortCredential(record.reference) : shortCredential(record.reference) };
    }));
  }

  private selectCredential(index: number): void {
    const record = this.credentialChoices()[index - 1];
    this.draft.credentialReference = record?.reference ?? '';
    if (record && Number(this.draft.lifetimeDays) > credentialDays(record)) {
      this.draft.lifetimeDays = credentialDays(record).toString();
    }
  }

  private compatibleCredential(): boolean {
    if (!this.draft.credentialReference) { return true; }
    const record = this.credentialChoices().find((value: CredentialRecord): boolean =>
      value.reference === this.draft.credentialReference);
    return !!record && Number(this.draft.lifetimeDays) <= credentialDays(record);
  }

  private catalogChanged(): void {
    if (this.alive) {
      this.closeForm();
      this.refresh();
      this.refreshOAuthCredentials();
    }
  }

  private async refreshOAuthCredentials(): Promise<void> {
    const current = ++this.credentialEpoch;
    this.oauthCredentials = [];
    try {
      const choices = await readOAuthEndpointChoices();
      if (this.alive && this.credentialEpoch === current) { this.oauthCredentials = choices; }
    } catch (_) { /* the scoped catalog can be reloaded on the next refresh */ }
  }

  private async refresh(): Promise<void> {
    const current = ++this.epoch;
    this.trusted = false;
    this.busy = true;
    this.notice = '';
    try {
      const list = await readEndpointApprovals(this.catalogRevision);
      if (this.alive && this.epoch === current) { this.entries = list; this.trusted = true; }
    } catch (_) {
      if (this.alive && this.epoch === current) { this.notice = '无法一致地读取端点批准，请刷新状态后重试。'; }
    } finally {
      if (this.alive && this.epoch === current) { this.busy = false; }
    }
  }

  private openForm(record?: EndpointRecord): void {
    if (!this.available()) { return; }
    this.replacing = record;
    this.draft = draftFromEndpoint(record);
    if (!record) { this.draft.packageId = this.choices()[0]?.id ?? ''; }
    this.notice = '';
    this.formEpoch++;
    this.form = true;
    this.refreshOAuthCredentials();
  }

  private closeForm(): void {
    this.formEpoch++;
    this.replacing = undefined;
    this.form = false;
  }

  private toggleMethod(method: string): void {
    this.draft.methods = this.draft.methods.includes(method)
      ? this.draft.methods.filter((value: string): boolean => value !== method)
      : this.draft.methods.concat(method);
  }

  private async pickRoot(): Promise<void> {
    if (!this.available() || !this.form || this.draft.profile === 2) { return; }
    const current = this.formEpoch;
    this.picking = true;
    this.notice = '';
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const file = await choosePluginFile(context, endpointCertificateLimit, false);
      if (!file) { return; }
      try {
        if (!/\.(der|cer)$/i.test(file.name) || file.length === 0) { throw new Error('Invalid certificate'); }
        const bytes = await file.bytes();
        if (this.alive && this.form && current === this.formEpoch) {
          this.draft.rootCertificate = new util.Base64Helper().encodeToStringSync(bytes);
        }
      } finally { await file.release(); }
    } catch (_) {
      if (this.alive && current === this.formEpoch) { this.notice = '请选择不超过 32 KiB 的单个有效二进制 DER 证书（.der 或 .cer）。'; }
    } finally {
      if (this.alive) { this.picking = false; }
    }
  }

  private problem(error: EndpointRequestError): void {
    if (error.uncertain) {
      this.trusted = false;
      this.closeForm();
      this.notice = '无法确认操作结果。请刷新状态后再修改，请求不会自动重发。';
      return;
    }
    switch (error.message) {
      case 'PluginLibraryRevisionChanged':
      case 'PluginSelectionChanged':
      case 'PluginEndpointChanged':
        this.trusted = false;
        this.closeForm();
        this.notice = '无法一致地读取端点批准，请刷新状态后重试。';
        break;
      case 'PluginEndpointCertificateInvalid':
        this.notice = '请选择不超过 32 KiB 的单个有效二进制 DER 证书（.der 或 .cer）。';
        break;
      case 'PluginEndpointHttpApprovalRequired':
        this.notice = '该插件包不可用或尚未批准 HTTP 权限，已有批准仍可停用。';
        break;
      default:
        this.notice = '请检查插件包、源地址、方法、1–30 天期限、凭据权限、证书及政策额度。';
    }
  }

  private async change(disable?: EndpointRecord): Promise<void> {
    const selected = this.selected();
    if (!this.available() || (!disable && (!this.form || !selected || !this.compatibleCredential()))) { return; }
    const current = ++this.epoch;
    this.busy = true;
    this.notice = '';
    try {
      const saved = disable ? await disableEndpointApproval(disable)
        : await saveEndpointApproval(this.catalogRevision, selected!, this.draft, this.replacing);
      if (this.alive) { this.onApprovalsChanged(); }
      if (!this.alive || current !== this.epoch) { return; }
      if (!disable && !this.replacing && this.entries.some((record: EndpointRecord): boolean => record.reference === saved.reference)) {
        throw new EndpointRequestError('PluginEndpointWriteUnknown', true);
      }
      this.entries = this.entries.filter((record: EndpointRecord): boolean => record.reference !== saved.reference).concat(saved)
        .sort((a: EndpointRecord, b: EndpointRecord): number => a.reference < b.reference ? -1 : 1);
      this.closeForm();
      this.notice = disable ? '端点批准已停用。' : '端点批准已保存，未建立网络连接。';
    } catch (error) {
      if (this.alive && (error as EndpointRequestError).uncertain) { this.onApprovalsChanged(); }
      if (this.alive && current === this.epoch) { this.problem(error as EndpointRequestError); }
    } finally {
      if (this.alive && current === this.epoch) { this.busy = false; }
    }
  }

  private packageLabel(plugin: PluginEntry): string { return plugin.name + ' · ' + plugin.version; }

  private approvedPackage(record: EndpointRecord): PluginEntry | undefined {
    return endpointChoices(this.plugins).find((plugin: PluginEntry): boolean => plugin.id === record.policy.packageId);
  }

  @Builder
  note(label: string) {
    Text(this.t(label)).fontSize(11).fontFamily(this.palette.fontFamily).fontColor(this.palette.muted)
      .wordBreak(WordBreak.BREAK_ALL).width('100%')
  }

  @Builder
  field(label: string, key: string, value: () => string, numeric: boolean, limit: boolean, change: (value: string) => void) {
    Column({ space: 4 }) {
      this.note(label)
      TextInput({ text: value() }).id(key).type(numeric ? InputType.Number : InputType.Normal)
        .maxLength(numeric ? 6 : 2048).fontSize(13).fontColor(this.palette.ink).backgroundColor(Color.Transparent)
        .border({ width: 1, color: this.palette.line, radius: this.palette.radius })
        .height(40).width('100%').enabled(this.available()).onChange(change)
    }.alignItems(HorizontalAlign.Start).width(limit && this.wide ? '48%' : '100%').margin({ bottom: 8 })
  }

  @Builder
  editor() {
    Column({ space: 10 }) {
      Text(this.t(this.replacing ? '使用当前插件包摘要替换端点批准' : '新建端点批准'))
        .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.ink).width('100%')
      this.note('为指定插件包及摘要保存服务器政策。保存不会连接网络、启用插件，也不代表网络任务立即可用。')
      this.note('插件包')
      if (this.choices().length > 0) {
        Select(this.choices().map((plugin: PluginEntry): SelectOption => { return { value: this.packageLabel(plugin) }; }))
          .id('endpoint-package').value(this.selected() ? this.packageLabel(this.selected()!) : this.t('插件包'))
          .backgroundColor(Color.Transparent).width('100%').enabled(this.available() && !this.replacing)
          .onSelect((index: number): void => {
            this.draft.packageId = this.choices()[index].id;
            this.draft.credentialReference = '';
          })
      }
      if (this.selected()) {
        Text(this.t('插件包摘要') + ' ' + this.selected()!.digest).fontSize(11).fontColor(this.palette.muted)
          .fontFamily(this.palette.fontFamily).wordBreak(WordBreak.BREAK_ALL).width('100%')
      }
      this.note('连接类型')
      Select(endpointProfiles.map((label: string): SelectOption => { return { value: this.t(label) }; }))
        .id('endpoint-profile').selected(this.draft.profile - 1).value(this.t(endpointProfiles[this.draft.profile - 1]))
        .backgroundColor(Color.Transparent).width('100%').enabled(this.available())
        .onSelect((index: number): void => { this.draft.profile = index + 1; })
      this.field('仅源地址，例如 https://api.example.com', 'endpoint-origin', (): string => this.draft.origin, false, false,
        (value: string): void => { this.draft.origin = value; })
      this.note('允许的请求方法')
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(endpointMethods, (method: string) => {
          Button(method, { type: ButtonType.Normal }).id('endpoint-method:' + method)
            .fontSize(11).height(32).margin({ right: 6, bottom: 5 })
            .fontColor(this.draft.methods.includes(method) ? this.palette.accent : this.palette.muted)
            .backgroundColor(this.draft.methods.includes(method) ? this.palette.line : Color.Transparent)
            .enabled(this.available()).onClick((): void => this.toggleMethod(method))
        }, (method: string): string => method)
      }.width('100%')
      this.field('有效期（1–30 天）', 'endpoint-days', (): string => this.draft.lifetimeDays, true, false,
        (value: string): void => { this.draft.lifetimeDays = value; })
      if (this.credentialChoices().length > 0 || this.draft.credentialReference) {
        this.note('API 凭据')
        Select(this.credentialOptions()).id('endpoint-credential')
          .value(this.draft.credentialReference ? shortCredential(this.draft.credentialReference) : this.t('不使用凭据'))
          .backgroundColor(Color.Transparent).width('100%').enabled(this.available())
          .onSelect((index: number): void => { this.selectCredential(index); })
        if (!this.compatibleCredential()) { this.note('请检查凭据权限和有效期。') }
      }
      this.note('政策额度（未注明时以字节计）')
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
        ForEach(endpointLimits, (limit: EndpointLimit, index: number) => {
          this.field(limit.label, 'endpoint-limit:' + index, (): string => this.draft.limits[index], true, true,
            (value: string): void => {
              const limits = this.draft.limits.slice();
              limits[index] = value;
              this.draft.limits = limits;
            })
        }, (limit: EndpointLimit): string => limit.label)
      }.width('100%')
      if (this.draft.profile !== 2 || this.draft.rootCertificate) {
        this.note('HTTPS 可选信任根：单个二进制 DER 证书（.der 或 .cer），最大 32 KiB。不接受 PEM 或证书包。切换到 HTTP 前请移除信任根。')
        Row({ space: 10 }) {
          Button(this.t('选择 DER 信任根'), { type: ButtonType.Normal }).id('endpoint-certificate').endpointAction(this.palette)
            .enabled(this.available() && this.draft.profile !== 2).onClick((): void => { this.pickRoot(); })
          if (this.draft.rootCertificate) {
            Button(this.t('移除信任根'), { type: ButtonType.Normal }).id('endpoint-certificate-remove').endpointAction(this.palette)
              .enabled(this.available()).onClick((): void => { this.draft.rootCertificate = ''; })
          }
        }.width('100%')
      }
      Row({ space: 12 }) {
        Button(this.t('取消'), { type: ButtonType.Normal }).id('endpoint-cancel').endpointAction(this.palette)
          .enabled(!this.busy && !this.picking).onClick((): void => { this.closeForm(); this.notice = ''; })
        Button(this.t('保存端点批准'), { type: ButtonType.Normal }).id('endpoint-save').endpointAction(this.palette)
          .enabled(this.available() && !!this.selected() && !!this.draft.origin.trim() &&
            this.draft.methods.length > 0 && this.compatibleCredential() &&
            (this.draft.profile !== 2 || !this.draft.rootCertificate))
          .onClick((): void => { this.change(); })
      }.width('100%').justifyContent(FlexAlign.End)
    }.id('endpoint-editor').alignItems(HorizontalAlign.Start).width('100%')
  }

  @Builder
  endpoint(record: EndpointRecord) {
    Column({ space: 6 }) {
      Text(record.policy.origin).id('endpoint-address:' + record.reference)
        .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.ink).wordBreak(WordBreak.BREAK_ALL).width('100%')
      this.note(record.policy.packageId + ' · ' + this.t(endpointProfiles[record.policy.profile - 1]) + ' · ' + record.policy.methods.join(', '))
      this.note(this.t('插件包摘要') + ' ' + record.policy.packageDigest)
      this.note(record.disabled ? this.t('已停用') : record.expired ? this.t('已过期') : new Date(Number(record.expiresMs)).toLocaleDateString())
      if (record.policy.credentialReference) {
        this.note(this.t('API 凭据') + ' · ' + shortCredential(record.policy.credentialReference))
      }
      if (!this.approvedPackage(record)) {
        this.note('该插件包不可用或尚未批准 HTTP 权限，已有批准仍可停用。')
      }
      Row({ space: 10 }) {
        Button(this.t('替换批准'), { type: ButtonType.Normal }).id('endpoint-replace:' + record.reference).endpointAction(this.palette)
          .enabled(this.available() && !!this.approvedPackage(record))
          .onClick((): void => this.openForm(record))
        if (!record.disabled) {
          Button(this.t('停用'), { type: ButtonType.Normal }).id('endpoint-disable:' + record.reference).endpointAction(this.palette)
            .enabled(this.available()).onClick((): void => { this.change(record); })
        }
      }
      Divider().color(this.palette.line).margin({ top: 4 })
    }.alignItems(HorizontalAlign.Start).width('100%')
  }

  @Builder
  private CredentialManagerPanel() {
    PluginCredentials({ active: this.active, locale: this.locale, palette: this.palette,
      onChanged: (): void => { this.onApprovalsChanged(); },
      onSnapshot: (entries: CredentialRecord[], trusted: boolean): void => {
        this.credentials = entries;
        this.credentialsTrusted = trusted;
      } })
    PluginOAuthAccounts({ active: this.active, locale: this.locale, palette: this.palette,
      plugins: this.plugins, catalogRevision: this.catalogRevision,
      onCatalogChanged: (): void => { this.onCatalogChanged(); },
      onAccountsChanged: (): void => { this.refreshOAuthCredentials(); this.onApprovalsChanged(); } })
  }

  @Builder
  private EndpointManagerPanel() {
    Row({ space: 8 }) {
      Text(this.t('API 端点批准')).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.ink).layoutWeight(1)
      Button(this.t('刷新'), { type: ButtonType.Normal }).id('endpoint-refresh').endpointAction(this.palette)
        .enabled(this.active && !this.busy && !this.picking && !this.form).onClick((): void => { this.refresh(); })
    }.width('100%')
    if (this.notice) {
      Text(this.t(this.notice)).id('endpoint-notice').fontSize(12).fontColor(this.palette.muted).width('100%')
    }
    if (this.busy || this.picking) { LoadingProgress().height(18).width(18).color(this.palette.accent) }
    if (this.form) {
      this.editor()
    } else {
      if (this.trusted && this.entries.length === 0) { this.note('尚无已保存的端点批准') }
      Button(this.t('添加端点'), { type: ButtonType.Normal }).id('endpoint-add').endpointAction(this.palette)
        .enabled(this.available() && this.choices().length > 0).onClick((): void => this.openForm())
      ForEach(this.entries, (record: EndpointRecord) => { this.endpoint(record) },
        (record: EndpointRecord): string => record.reference + ':' + record.revision + ':' + this.catalogRevision)
    }
  }

  @Builder
  private HttpTaskManagerPanel() {
    PluginHttpTasks({ active: this.active, endpointsReady: this.trusted && !this.busy && !this.form,
      endpoints: this.entries, credentials: this.credentials, credentialsTrusted: this.credentialsTrusted,
      oauthCredentials: this.oauthCredentials,
      plugins: this.plugins, catalogRevision: this.catalogRevision,
      locale: this.locale, palette: this.palette })
  }

  @Builder
  private FileTaskManagerPanel() {
    PluginFileTasks({ active: this.active, libraryScope: this.libraryScope, plugins: this.plugins, catalogRevision: this.catalogRevision,
      locale: this.locale, palette: this.palette })
  }

  @Builder
  private DirectoryTaskManagerPanel() {
    PluginFileTasks({ active: this.active, libraryScope: this.libraryScope, plugins: this.plugins, catalogRevision: this.catalogRevision,
      locale: this.locale, palette: this.palette, directoryMode: true })
  }

  @Builder
  private FsWatchManagerPanel() {
    PluginWatchTasks({ active: this.active, plugins: this.plugins, catalogRevision: this.catalogRevision,
      locale: this.locale, palette: this.palette })
  }

  build() {
    Column({ space: 20 }) {
      IoSettingsGroup({ groupId: 'CredentialManager', panel: this.ioPanels['CredentialManager'], content: (): void => { this.CredentialManagerPanel() } })
      IoSettingsGroup({ groupId: 'EndpointManager', panel: this.ioPanels['EndpointManager'], content: (): void => { this.EndpointManagerPanel() } })
      IoSettingsGroup({ groupId: 'HttpTaskManager', panel: this.ioPanels['HttpTaskManager'], content: (): void => { this.HttpTaskManagerPanel() } })
      IoSettingsGroup({ groupId: 'FileTaskManager', panel: this.ioPanels['FileTaskManager'], content: (): void => { this.FileTaskManagerPanel() } })
      IoSettingsGroup({ groupId: 'DirectoryTaskManager', panel: this.ioPanels['DirectoryTaskManager'], content: (): void => { this.DirectoryTaskManagerPanel() } })
      IoSettingsGroup({ groupId: 'FsWatchManager', panel: this.ioPanels['FsWatchManager'], content: (): void => { this.FsWatchManagerPanel() } })
    }.id('plugin-endpoints').alignItems(HorizontalAlign.Start).width('100%')
      .onAreaChange((_, area: Area): void => { this.wide = Number(area.width) - 40 >= 600; })
  }
}
