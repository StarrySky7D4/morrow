import { common } from '@kit.AbilityKit';
import { KeyboardAvoidMode } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { KeyCode } from '@kit.InputKit';
import { InputAppearance, alpha, defaultInputAppearance } from '../model/Appearance';
import { ReadCodexAttachment } from '../model/CodexAttachment';
import { CodexChat, CodexChatUpdate, CodexJournal, CodexSessionChange, changeCodexSession, newCodexChat,
  updateCodexChat } from '../model/CodexHistory';
import { CodexWorkspace, CodexWorkspaceView } from '../model/CodexWorkspace';
import { CodexSessionDialog, CodexSessionDialogKind } from './CodexSessionDialog';
import { CodexMessageDialog } from './CodexMessageDialog';
import { CodexModelPicker } from './CodexModelPicker';
import { CodexConnectionDialog } from './CodexConnectionDialog';
import { HardwareKeyboard } from './HardwareKeyboard';
import { CodexTranscript } from './CodexTranscript';
import { StyledInputFrame } from './StyledInputFrame';
import { CodexModelScope, chooseCodexModel, codexModelsTarget, modelForScope, validCodexModelId } from '../model/CodexModels';
import { scalarPrefix } from '../model/CodexText';
import { CodexConnection, CodexLink, CodexLinkRequest, CodexProposal, CodexProvider, CodexReferenceChoice, CodexRun, CodexTurn,
  canAskCodex, canReviewCodexOriginal, codexActions,
  codexPackage, codexPackageId, codexPackageVersion, codexProposal, codexTransport, codexTransportId, readCodexLinks,
  validCodexConnection } from '../model/CodexAssist';
import { CodexConnectionPlan, codexConnectionFromPlan, codexHttpBundle, codexHttpDigest, codexTransportReady,
  saveCodexApproval } from '../model/CodexSetup';
import { EndpointRecord, readEndpointApprovals } from '../model/PluginEndpoints';
import { PluginEntry, PluginView, PluginWorkbench } from '../model/PluginWorkbench';
import { uiText } from '../model/UiStrings';
import { CardView } from '../model/Workbench';

interface SendReview { connection: CodexConnection; origin: string; chat: CodexChat; turn: CodexTurn; }
interface CodexReferenceChip { id: string; title: string; available: boolean; key: string; }

class CodexReferenceSource implements IDataSource {
  private choices: CodexReferenceChoice[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number { return this.choices.length; }
  getData(index: number): CodexReferenceChoice { return this.choices[index]; }
  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) { this.listeners.push(listener); }
  }
  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners = this.listeners.filter((entry: DataChangeListener): boolean => entry !== listener);
  }
  replace(choices: CodexReferenceChoice[]): void {
    this.choices = choices;
    this.listeners.forEach((listener: DataChangeListener): void => listener.onDataReloaded());
  }
}

function sameConnection(left: CodexConnection | undefined, right: CodexConnection): boolean {
  return !!left && left.reference === right.reference && left.revision === right.revision &&
    left.target === right.target && left.format === right.format && left.model === right.model;
}

@Component
export struct CodexAssistant {
  @Prop locale: string = 'zh';
  @Prop openKeyboardOnFocus: boolean = true;
  @Prop @Watch('activityChanged') active: boolean = false;
  @Prop @Watch('initialChanged') initial: CodexLinkRequest | null = null;
  @Prop @Watch('referenceListChanged') cardListRevision: number = 0;
  @Prop @Watch('referenceListChanged') hasReferenceCards: boolean = false;
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#6C667A';
  @Prop accent: string = '#7662BA';
  @Prop surface: string = '#F8F7FC';
  @Prop line: string = '#237662BA';
  @Prop family: string = 'HarmonyOS Sans';
  @Prop codeRadius: number = 12;
  @Prop inputTheme: InputAppearance = defaultInputAppearance;
  workspace?: CodexWorkspace;
  findCards: (query: string) => CodexReferenceChoice[] = (): CodexReferenceChoice[] => [];
  currentCardTitle: (id: string) => string | undefined = (): string | undefined => undefined;
  readCard: (id: string) => Promise<CardView | undefined> = async (): Promise<CardView | undefined> => undefined;
  readAttachment?: ReadCodexAttachment;
  onOpenCard: (id: string) => void = (): void => {};
  onOpenLink: (url: string) => void = (): void => {};
  onReviewDraft: (turn: CodexTurn, proposal: CodexProposal, create: boolean) => Promise<void> = async (): Promise<void> => {};
  onSetup: () => void = (): void => {};
  onClose: () => void = (): void => {};
  onLinkHandled: (nonce: string) => void = (): void => {};

  @State private journal: CodexJournal | null = null;
  @State private catalog: PluginView = new PluginView();
  @State private endpoints: EndpointRecord[] = [];
  @State private digest: string = '';
  @State private checkingService: boolean = false;
  @State private serviceFailed: boolean = false;
  @State @Watch('initialChanged') private busy: boolean = false;
  @State private loadingTurns: boolean = false;
  @State private runningChat: string = '';
  @State private status: string = '';
  @State private choosing: boolean = false;
  @State private search: string = '';
  @State private referenceCount: number = 0;
  @State private readingReference: boolean = false;
  @State private reviewingReferences: boolean = false;
  @State private question: string = '';
  @State private action: string = 'codex.assist.ask';
  @State private promptComposing: boolean = false;
  @State private softKeyboard: boolean = false;
  @State private messageOpen: boolean = false;
  @State private focusedInput: string = '';
  @State private preview: string = '';
  @State private workspaceSaveFailed: boolean = false;
  @State private unsavedAnswerChat: string = '';
  private library?: PluginWorkbench;
  private unsubscribeWorkspace?: () => void;
  private historyRead: number = 0;
  private referenceRead: number = 0;
  private readonly references: CodexReferenceSource = new CodexReferenceSource();
  private readonly referenceScroller: Scroller = new Scroller();
  private alive: boolean = false;
  private newSessionFocused: boolean = false;
  private newSessionPrompt: string = '';
  private appliedInitial: string = '';
  private draftTimer: number = -1;
  private sessionDialog?: CustomDialogController;
  private messageDialog?: CustomDialogController;
  private modelDialog?: CustomDialogController;
  private connectionDialog?: CustomDialogController;
  private modelLookup?: CodexRun;
  private pendingReview?: SendReview;
  private previousKeyboardMode?: KeyboardAvoidMode;

  private t(zh: string, en: string): string { return this.locale.startsWith('zh') ? zh : en; }
  private useSystemKeyboard(): boolean { return this.openKeyboardOnFocus || this.softKeyboard; }
  private canEditSessions(): boolean { return this.active && (!this.busy || !!this.runningChat); }
  private requestBusy(): boolean { return this.busy || this.checkingService || !!this.runningChat; }
  private chat(): CodexChat | undefined {
    return this.journal?.chats.find((item: CodexChat): boolean => item.id === this.journal?.current);
  }
  private activeChats(): CodexChat[] {
    return this.journal?.chats.filter((chat: CodexChat): boolean => !chat.archived) ?? [];
  }
  private serviceReady(): boolean {
    return !!this.digest && !this.checkingService && !this.serviceFailed &&
      this.catalog.ready && !this.catalog.busy && !this.catalog.error;
  }
  private assistant(): PluginEntry | undefined {
    if (!this.serviceReady()) { return undefined; }
    return this.catalog.entries.find((entry: PluginEntry): boolean => !!this.digest && entry.id === codexPackageId &&
      entry.version === codexPackageVersion && entry.digest === this.digest && entry.enabled && entry.runnable);
  }
  private choices(): EndpointRecord[] {
    return this.endpoints.filter((endpoint: EndpointRecord): boolean => !!codexTransport(endpoint, this.catalog.entries));
  }
  private connectionEndpoint(connection: CodexConnection): EndpointRecord | undefined {
    return this.choices().find((record: EndpointRecord): boolean => record.reference === connection.reference &&
      record.revision === connection.revision);
  }

  aboutToAppear(): void {
    this.alive = true;
    this.updateKeyboardLayout(this.active);
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.library = new PluginWorkbench(context, (value: PluginView): void => { if (this.alive) { this.catalog = value; } }, true);
    this.loadLocalHistory();
    this.checkService();
  }

  private loadLocalHistory(): void {
    if (!this.alive || this.unsubscribeWorkspace) { return; }
    try {
      if (!this.workspace) { throw new Error('CodexHistoryUnavailable'); }
      this.unsubscribeWorkspace = this.workspace.subscribe((view: CodexWorkspaceView): void => {
        this.journal = view.journal;
        this.runningChat = view.runningChat;
        this.preview = view.preview;
        this.workspaceSaveFailed = view.saveFailed;
        this.unsavedAnswerChat = view.unsavedAnswerChat;
      });
      this.useCurrentChat();
      this.initialChanged();
    } catch (_) {
      this.status = 'CodexHistoryUnavailable';
    }
  }

  aboutToDisappear(): void {
    this.releaseNewSessionFocus();
    this.updateKeyboardLayout(false);
    this.flushDraft();
    this.closeSessionDialog();
    this.closeMessageDialog();
    this.closeModelPicker();
    this.closeConnection();
    this.closeLinkPicker();
    this.clearSendReview();
    this.historyRead++;
    this.alive = false;
    this.unsubscribeWorkspace?.();
    this.unsubscribeWorkspace = undefined;
    this.library?.dispose();
  }

  // Only the explicit Enable button may install the bundle. Reading its digest
  // and the locally approved endpoints must not block the conversation book.
  private async checkService(): Promise<void> {
    const library = this.library;
    if (!this.alive || !library || this.checkingService || this.busy) { return; }
    this.checkingService = true;
    try {
      if (!this.digest) {
        const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
        const md = cryptoFramework.createMd('SHA256');
        await md.update({ data: await context.resourceManager.getRawFileContent(codexPackage) });
        const hash = await md.digest();
        if (!this.alive || this.library !== library) { return; }
        let digest = '';
        for (const byte of hash.data) { digest += byte.toString(16).padStart(2, '0'); }
        this.digest = digest;
      }
      await this.refresh();
    } catch (_) {
      if (this.alive && this.library === library) { this.serviceFailed = true; }
    } finally {
      if (this.library === library) { this.checkingService = false; }
    }
  }

  private async refresh(): Promise<void> {
    const library = this.library;
    try {
      if (!library) { throw new Error('CodexServiceChanged'); }
      await library.refresh();
      if (!this.alive || this.library !== library || !this.catalog.ready || this.catalog.busy || this.catalog.error) {
        throw new Error('CodexServiceChanged');
      }
      const revision = this.catalog.revision;
      const endpoints = await readEndpointApprovals(revision);
      if (!this.alive || this.library !== library || this.catalog.revision !== revision) { throw new Error('CodexServiceChanged'); }
      this.endpoints = endpoints;
      this.serviceFailed = false;
    } catch (_) {
      if (this.alive && this.library === library) { this.endpoints = []; this.serviceFailed = true; }
      throw new Error('CodexServiceChanged');
    }
  }

  private async enable(): Promise<void> {
    if (!this.alive || !this.active || this.requestBusy() || !this.serviceReady() || this.assistant() ||
      !this.journal || !this.library) { return; }
    this.busy = true;
    this.status = '';
    try {
      await this.library.enableBundledTransform(codexPackage, codexPackageId, codexPackageVersion);
      if (!this.assistant()) { this.status = this.catalog.error || 'PluginSelectionChanged'; }
    } finally { this.busy = false; }
  }

  private save(next: CodexJournal): boolean {
    if (!this.alive || !this.workspace) { return false; }
    try {
      this.workspace.save(next);
      if (this.status === 'CodexHistoryUnavailable') { this.status = ''; }
      return true;
    }
    catch (_) { this.status = 'CodexHistoryUnavailable'; return false; }
  }

  private changeChat(id: string, update: CodexChatUpdate): boolean {
    const journal = this.journal;
    return !!journal && journal.chats.some((chat: CodexChat): boolean => chat.id === id) &&
      this.save({ version: journal.version, current: journal.current, connection: journal.connection,
        chats: journal.chats.map((chat: CodexChat): CodexChat => chat.id === id ? updateCodexChat(chat, update) : chat) });
  }

  private updateKeyboardLayout(active: boolean): void {
    const context = this.getUIContext();
    if (active && this.useSystemKeyboard()) {
      if (this.previousKeyboardMode === undefined) {
        this.previousKeyboardMode = context.getKeyboardAvoidMode();
        context.setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
      }
    } else if (this.previousKeyboardMode !== undefined) {
      if (context.getKeyboardAvoidMode() === KeyboardAvoidMode.RESIZE) {
        context.setKeyboardAvoidMode(this.previousKeyboardMode);
      }
      this.previousKeyboardMode = undefined;
    }
  }

  private activityChanged(): void {
    if (!this.alive) { return; }
    if (!this.active) { this.releaseNewSessionFocus(); }
    this.updateKeyboardLayout(this.active);
    if (this.active) { this.readCurrentTurns(); this.initialChanged(); this.checkService(); }
    else {
      this.historyRead++;
      this.loadingTurns = false;
      this.clearSendReview();
      this.closeLinkPicker();
      this.flushDraft(); this.closeSessionDialog(); this.closeMessageDialog(); this.closeModelPicker(); this.closeConnection();
    }
  }

  private cancelDraftWrite(): void {
    if (this.draftTimer >= 0) { clearTimeout(this.draftTimer); this.draftTimer = -1; }
  }

  private useCurrentChat(): void {
    this.newSessionPrompt = '';
    this.cancelDraftWrite();
    const chat = this.chat();
    this.question = chat?.draft ?? '';
    this.action = chat?.action ?? codexActions[0];
    this.promptComposing = false;
    this.clearSendReview();
    this.closeLinkPicker();
    this.status = '';
    this.readCurrentTurns();
  }

  private async readCurrentTurns(): Promise<void> {
    const request = ++this.historyRead;
    const workspace = this.workspace;
    const chat = this.chat();
    if (!this.alive || !this.active || !workspace || !chat || chat.turns) { this.loadingTurns = false; return; }
    const id = chat.id;
    const current = (): boolean => this.alive && this.active && this.historyRead === request && this.journal?.current === id;
    this.loadingTurns = true;
    if (this.status === 'CodexTurnsUnavailable') { this.status = ''; }
    try {
      await workspace.loadTurns(id, current);
    } catch (_) {
      if (current()) { this.status = 'CodexTurnsUnavailable'; }
    } finally {
      if (current()) { this.loadingTurns = false; }
    }
  }

  private editPrompt(id: string, question: string, action: string): void {
    if (!this.canEditSessions() || this.journal?.current !== id ||
      (question === this.question && action === this.action)) { return; }
    this.question = question; this.action = action;
    this.cancelDraftWrite();
    this.draftTimer = setTimeout((): void => {
      this.draftTimer = -1;
      if (this.alive && this.journal?.current === id) { this.flushDraft(); }
    }, 350);
  }

  private promptChanged(id: string, value: string, preview?: PreviewText): void {
    if (this.journal?.current !== id || this.messageDialog) { return; }
    this.promptComposing = !!preview?.value.length;
    if (!this.promptComposing) { this.editPrompt(id, value, this.action); }
  }

  private composerKey(id: string, event: KeyEvent): boolean {
    if (!this.active || this.journal?.current !== id || event.type !== KeyType.Down ||
      (event.keyCode !== KeyCode.KEYCODE_ENTER && event.keyCode !== KeyCode.KEYCODE_NUMPAD_ENTER) ||
      !event.getModifierKeyState?.(['Ctrl']) || event.getModifierKeyState?.(['Shift']) ||
      event.getModifierKeyState?.(['Alt']) || event.metaKey) { return false; }
    this.confirmSend();
    return true;
  }

  private flushDraft(): boolean {
    this.cancelDraftWrite();
    const chat = this.chat();
    if (!chat || (this.question === (chat.draft ?? '') && this.action === (chat.action ?? codexActions[0]))) { return true; }
    return this.changeChat(chat.id, { draft: this.question, action: this.action });
  }

  private initialChanged(): void {
    const request = this.initial;
    if (this.alive && this.chat() && this.canEditSessions() && request && request.nonce !== this.appliedInitial) {
      this.appliedInitial = request.nonce;
      this.addLink(request.link);
      this.onLinkHandled(request.nonce);
    }
  }

  private addLink(link: CodexLink): void {
    const chat = this.chat();
    if (!chat || !this.canEditSessions()) { return; }
    const links = chat.links.slice();
    const index = links.findIndex((item: CodexLink): boolean => item.id === link.id);
    if (index < 0 && links.length >= 16) { this.status = 'CodexReferenceLimit'; return; }
    if (index >= 0) { links[index] = link; } else { links.push(link); }
    if (this.changeChat(chat.id, { links })) {
      if (this.status === 'CodexReferenceLimit' || this.status === 'CodexReferenceUnavailable') { this.status = ''; }
      this.closeLinkPicker();
    }
  }

  private async chooseReference(choice: CodexReferenceChoice): Promise<void> {
    const chat = this.chat();
    if (!this.alive || !chat || !this.choosing || !this.canEditSessions() || this.readingReference) { return; }
    const request = ++this.referenceRead;
    const owns = (): boolean => this.alive && this.choosing && this.canEditSessions() &&
      this.referenceRead === request && this.chat()?.id === chat.id;
    this.readingReference = true;
    try {
      const card = await this.readCard(choice.id);
      if (!owns()) { return; }
      if (!card || card.id !== choice.id || card.deleted || !card.source) {
        this.status = 'CodexReferenceUnavailable';
        return;
      }
      this.addLink({ id: card.id, source: card.source, title: card.title || uiText('还没起名字的想法', this.locale) });
    } catch (_) {
      if (owns()) { this.status = 'CodexReferenceUnavailable'; }
    } finally {
      if (this.referenceRead === request) { this.readingReference = false; }
    }
  }

  private removeLink(id: string): void {
    const chat = this.chat();
    if (chat && this.canEditSessions()) {
      if (this.changeChat(chat.id, { links: chat.links.filter((link: CodexLink): boolean => link.id !== id) }) && this.choosing) {
        this.updateLinkSearch(this.search);
      }
    }
  }

  private referenceListChanged(): void {
    if (!this.choosing) { return; }
    if (!this.hasReferenceCards || !this.canEditSessions()) { this.closeLinkPicker(); return; }
    this.updateLinkSearch(this.search);
  }

  private updateLinkSearch(value: string): void {
    if (!this.choosing || !this.canEditSessions()) { return; }
    this.referenceRead++;
    this.readingReference = false;
    this.search = value;
    const links = this.chat()?.links ?? [];
    const attached = new Set<string>(links.map((link: CodexLink): string => link.id));
    const matches = this.findCards(value).filter((choice: CodexReferenceChoice): boolean => !attached.has(choice.id));
    const hadResults = this.referenceCount > 0;
    this.references.replace(matches);
    this.referenceCount = matches.length;
    if (hadResults && matches.length > 0) { this.referenceScroller.scrollToIndex(0, false, ScrollAlign.START); }
  }

  private closeLinkPicker(): void {
    this.referenceRead++;
    this.readingReference = false;
    this.choosing = false;
    if (this.focusedInput === 'reference') { this.focusedInput = ''; }
    this.search = '';
    this.references.replace([]);
    this.referenceCount = 0;
  }

  private toggleLinks(): void {
    if (!this.canEditSessions() || (this.chat()?.links.length ?? 0) >= 16) { return; }
    if (this.choosing) { this.closeLinkPicker(); return; }
    this.choosing = true;
    this.updateLinkSearch('');
  }

  private selectChat(id: string): void {
    if (!this.canEditSessions() || !this.journal || id === this.journal.current ||
      !this.activeChats().some((chat: CodexChat): boolean => chat.id === id) || !this.flushDraft()) { return; }
    if (this.save({ version: this.journal.version, current: id, chats: this.journal.chats, connection: this.journal.connection })) {
      this.useCurrentChat();
    }
  }

  private createChat(): void {
    if (!this.canEditSessions() || !this.journal || !this.flushDraft()) { return; }
    const chat = newCodexChat();
    if (this.save({ version: this.journal.version, current: chat.id, chats: [chat].concat(this.journal.chats),
      connection: this.journal.connection })) {
      this.useCurrentChat();
      // A touch can deliver onClick before the button receives onFocus.
      if (!this.useSystemKeyboard()) { this.newSessionPrompt = chat.id; }
    }
  }

  private releaseNewSessionFocus(): void {
    this.newSessionFocused = false;
    this.newSessionPrompt = '';
  }

  private focusNewSessionPrompt(id: string): void {
    // Each conversation remounts the same field ID. Wait for the new field's
    // first layout and transfer focus only while the add button still owns it.
    if (!id || this.newSessionPrompt !== id) { return; }
    this.newSessionPrompt = '';
    if (!this.newSessionFocused || !this.alive || !this.canEditSessions() || this.useSystemKeyboard() ||
      this.journal?.current !== id || this.focusedInput || this.promptComposing || this.choosing ||
      this.sessionDialog || this.messageDialog || this.modelDialog || this.connectionDialog || this.pendingReview) { return; }
    try { this.getUIContext().getFocusController().requestFocus('codex-prompt'); }
    catch (_) { /* The panel can close while the field is attaching. */ }
  }

  private renameSession(id: string, name: string): boolean {
    const chat = this.chat();
    const title = name.trim();
    return this.canEditSessions() && !!chat && chat.id === id && !!title &&
      (chat.title === title || this.changeChat(chat.id, { title }));
  }

  private changeSession(id: string, change: CodexSessionChange): boolean {
    if (!this.canEditSessions() || !this.journal || id === this.runningChat ||
      (id === this.unsavedAnswerChat && change !== 'restore') || !this.flushDraft()) { return false; }
    const current = this.journal.current;
    const next = changeCodexSession(this.journal, id, change);
    if (!next || !this.save(next)) { return false; }
    if (next.current !== current) { this.useCurrentChat(); }
    return true;
  }

  private sessionMenu(): MenuElement[] {
    const id = this.chat()?.id ?? '';
    return [
      { value: uiText('重命名', this.locale), action: () => this.openSessionDialog('rename', id) },
      { value: uiText('归档', this.locale), enabled: id !== this.runningChat && id !== this.unsavedAnswerChat,
        action: () => { if (this.journal?.current === id) { this.changeSession(id, 'archive'); } } },
      { value: uiText('已归档会话', this.locale), action: () => this.openSessionDialog('archive', id) },
      { value: uiText('删除会话', this.locale), enabled: id !== this.runningChat && id !== this.unsavedAnswerChat,
        action: () => this.openSessionDialog('delete', id) }
    ];
  }

  private openSessionDialog(kind: CodexSessionDialogKind, id: string): void {
    const chat = this.chat();
    if (!this.canEditSessions() || !chat || chat.id !== id ||
      (kind === 'delete' && (id === this.runningChat || id === this.unsavedAnswerChat)) ||
      this.sessionDialog || this.messageDialog) { return; }
    const dialog = new CustomDialogController({
      builder: CodexSessionDialog({ kind, selected: chat, openKeyboardOnFocus: this.useSystemKeyboard(),
        archived: this.journal?.chats.filter((item: CodexChat): boolean => item.archived === true) ?? [],
        locale: this.locale, family: this.family, surface: this.surface, ink: this.ink, muted: this.muted, accent: this.accent,
        onRename: (session: string, name: string): boolean => this.sessionDialog === dialog && this.renameSession(session, name),
        onRestore: (session: string): boolean => this.sessionDialog === dialog && this.changeSession(session, 'restore'),
        onDelete: (session: string): boolean => this.sessionDialog === dialog && this.changeSession(session, 'delete'),
        onClose: (): void => { if (this.sessionDialog === dialog) { this.closeSessionDialog(); } }
      }),
      alignment: DialogAlignment.Center, customStyle: true,
      onDidDisappear: (): void => { if (this.sessionDialog === dialog) { this.sessionDialog = undefined; } }
    });
    this.sessionDialog = dialog;
    dialog.open();
  }

  private closeSessionDialog(): void {
    const dialog = this.sessionDialog;
    this.sessionDialog = undefined;
    dialog?.close();
  }

  private openMessageDialog(id: string, text: string, edit: boolean): void {
    if (!this.alive || !this.active || this.journal?.current !== id || (edit && (!this.canEditSessions() || this.promptComposing)) ||
      this.messageDialog || this.sessionDialog) { return; }
    const save = (): boolean => this.messageDialog === dialog && (!edit || this.journal?.current === id && this.flushDraft());
    const dialog = new CustomDialogController({
      builder: CodexMessageDialog({ edit, text, openKeyboardOnFocus: this.useSystemKeyboard(),
        locale: this.locale, family: this.family, surface: this.surface,
        ink: this.ink, muted: this.muted, accent: this.accent, inputTheme: this.inputTheme,
        onEdit: (value: string): void => { if (this.messageDialog === dialog) { this.editPrompt(id, value, this.action); } },
        onDone: (): boolean => {
          if (!save()) { return false; }
          this.closeMessageDialog();
          return true;
        }
      }),
      alignment: DialogAlignment.Center, customStyle: true,
      onWillDismiss: (action: DismissDialogAction): void => { if (save()) { action.dismiss(); } },
      onDidDisappear: (): void => {
        if (this.messageDialog === dialog) { this.messageDialog = undefined; this.messageOpen = false; }
      }
    });
    this.messageDialog = dialog;
    this.messageOpen = true;
    dialog.open();
  }

  private closeMessageDialog(): void {
    const dialog = this.messageDialog;
    this.messageDialog = undefined;
    this.messageOpen = false;
    dialog?.close();
  }

  private modelScope(connection: CodexConnection, endpoint: EndpointRecord): CodexModelScope {
    return { reference: connection.reference, origin: endpoint.policy.origin,
      target: codexModelsTarget(connection.target, connection.format) || connection.target };
  }

  private selectedConnection(): CodexConnection | undefined {
    const connection = this.journal?.connection;
    if (!connection) { return undefined; }
    const endpoint = this.connectionEndpoint(connection);
    const model = endpoint ? modelForScope(this.chat()?.models, this.modelScope(connection, endpoint)) : undefined;
    return model ? { reference: connection.reference, revision: connection.revision, format: connection.format,
      target: connection.target, model } : connection;
  }

  private async loadModelOptions(connection: CodexConnection, ownsPicker: () => boolean): Promise<string[]> {
    if (!ownsPicker() || !this.assistant() || this.requestBusy()) { throw new Error('CodexModelListUnavailable'); }
    this.busy = true;
    try {
      await this.refresh();
      const endpoint = this.connectionEndpoint(connection);
      const transport = endpoint ? codexTransport(endpoint, this.catalog.entries) : undefined;
      if (!ownsPicker() || !this.assistant() || !endpoint || !transport) {
        throw new Error('CodexModelListUnavailable');
      }
      const request = new CodexRun({ endpoint, transport, connection, revision: this.catalog.revision }, ownsPicker);
      this.modelLookup = request;
      return await request.listModels();
    } finally {
      this.modelLookup = undefined;
      this.busy = false;
    }
  }

  private openModelPicker(id: string): void {
    if (!this.alive || !this.active || this.requestBusy() || !this.assistant() || this.journal?.current !== id ||
      this.modelDialog || this.messageDialog || this.sessionDialog) { return; }
    const connection = this.journal.connection;
    const endpoint = connection ? this.connectionEndpoint(connection) : undefined;
    if (!connection || !endpoint) { this.showConnection(); return; }
    const scope = this.modelScope(connection, endpoint);
    const current = modelForScope(this.chat()?.models, scope) ?? connection.model;
    const saved: string[] = [connection.model];
    for (const chat of this.journal.chats) {
      const model = modelForScope(chat.models, scope);
      if (model) { saved.push(model); }
    }
    const discover = endpoint.policy.methods.includes('GET') && !!codexModelsTarget(connection.target, connection.format);
    const owned = (): boolean => this.alive && this.active && this.modelDialog === dialog && this.journal?.current === id &&
      sameConnection(this.journal.connection, connection) && this.connectionEndpoint(connection)?.policy.origin === scope.origin;
    const dialog = new CustomDialogController({
      builder: CodexModelPicker({ current, saved, origin: scope.origin, locale: this.locale, family: this.family,
        inputTheme: this.inputTheme, errorMessage: (code: string): string => this.message(code),
        surface: this.surface, ink: this.ink, muted: this.muted, accent: this.accent,
        openKeyboardOnFocus: this.useSystemKeyboard(),
        loadModels: discover ? (): Promise<string[]> => this.loadModelOptions(connection, owned) : undefined,
        onSelect: (model: string): boolean => {
          if (!owned() || !validCodexModelId(model) || !this.flushDraft() ||
            !this.changeChat(id, { models: chooseCodexModel(this.chat()?.models, scope, model) })) { return false; }
          this.closeModelPicker();
          return true;
        },
        onClose: (): void => { if (this.modelDialog === dialog) { this.closeModelPicker(); } }
      }),
      alignment: DialogAlignment.Center, customStyle: true,
      onWillDismiss: (action: DismissDialogAction): void => {
        if (this.modelDialog === dialog) { this.modelDialog = undefined; this.modelLookup?.stop(); }
        action.dismiss();
      },
      onDidDisappear: (): void => {
        if (this.modelDialog === dialog) { this.modelDialog = undefined; this.modelLookup?.stop(); }
      }
    });
    this.modelDialog = dialog;
    dialog.open();
  }

  private closeModelPicker(): void {
    const dialog = this.modelDialog;
    this.modelDialog = undefined;
    this.modelLookup?.stop();
    dialog?.close();
  }

  private async copyAnswer(text: string): Promise<void> {
    if (!this.alive || !this.active || !text) { return; }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      const properties = data.getProperty(); properties.shareOption = pasteboard.ShareOption.LOCALDEVICE;
      data.setProperty(properties);
      await pasteboard.getSystemPasteboard().setData(data);
    } catch (_) {
      if (this.alive && this.active) { this.status = 'CodexCopyFailed'; }
      return;
    }
    if (this.alive && this.active) {
      this.getUIContext().getPromptAction().showToast({ message: uiText('回答已复制', this.locale) });
    }
  }

  private async showConnection(): Promise<void> {
    if (!this.alive || !this.active || this.requestBusy() || !this.journal || this.connectionDialog || this.modelDialog ||
      this.messageDialog || this.sessionDialog) { return; }
    this.busy = true;
    try { await this.refresh(); }
    catch (_) { this.status = 'CodexConnectionChanged'; return; }
    finally { this.busy = false; }
    if (!this.alive || !this.active || !this.catalog.ready || this.catalog.error) { return; }
    const initial = this.journal.connection;
    const origin = this.endpoints.find((item: EndpointRecord): boolean => item.reference === initial?.reference)?.policy.origin;
    const selectedTransport = this.catalog.entries.find((entry: PluginEntry): boolean => entry.id === codexTransportId);
    const digest = selectedTransport?.digest ?? codexHttpDigest;
    const owns = (): boolean => this.alive && this.active && this.connectionDialog === dialog;
    const dialog = new CustomDialogController({
      builder: CodexConnectionDialog({ endpoints: this.choices(), initial, initialAddress: origin && initial ? origin + initial.target : '',
        locale: this.locale, family: this.family, surface: this.surface, ink: this.ink, muted: this.muted, accent: this.accent,
        inputTheme: this.inputTheme, openKeyboardOnFocus: this.useSystemKeyboard(),
        onApprove: (plan: CodexConnectionPlan, key: string): Promise<CodexConnection> => this.approveConnection(plan, key, digest, owns),
        onSave: (connection: CodexConnection): boolean => owns() && this.saveConnection(connection),
        onManage: (): void => { if (owns()) { this.closeConnection(); this.onSetup(); } },
        onClose: (): void => { if (owns()) { this.closeConnection(); } }
      }),
      alignment: DialogAlignment.Center, customStyle: true,
      onWillDismiss: (action: DismissDialogAction): void => { if (!this.busy) { action.dismiss(); } },
      onDidDisappear: (): void => { if (this.connectionDialog === dialog) { this.connectionDialog = undefined; } }
    });
    this.connectionDialog = dialog;
    dialog.open();
  }

  private closeConnection(): void {
    const dialog = this.connectionDialog;
    this.connectionDialog = undefined;
    dialog?.close();
  }

  private async approveConnection(plan: CodexConnectionPlan, key: string, digest: string, owns: () => boolean): Promise<CodexConnection> {
    const library = this.library;
    if (!library || !owns() || this.requestBusy()) { throw new Error('CodexServiceChanged'); }
    this.busy = true;
    try {
      await this.refresh();
      if (!owns() || !this.catalog.ready || this.catalog.error) { throw new Error('CodexServiceChanged'); }
      const selected = plan.previous;
      const previous = selected ? this.choices().find((record: EndpointRecord): boolean =>
        record.reference === selected.reference && record.revision === selected.revision && record.policy.origin === plan.address.origin) : undefined;
      if (selected && !previous) { throw new Error('CodexServiceChanged'); }
      if (previous && !plan.draft) { return codexConnectionFromPlan(plan, previous); }

      let transport = this.catalog.entries.find((entry: PluginEntry): boolean => entry.id === codexTransportId);
      if (transport && transport.digest !== digest) { throw new Error('CodexTransportUnavailable'); }
      if (!codexTransportReady(transport, plan.withKey)) {
        if (digest !== codexHttpDigest) { throw new Error('CodexTransportUnavailable'); }
        await library.approveBundledHttp(codexHttpBundle, codexTransportId, digest, plan.withKey, owns);
        await this.refresh();
        transport = this.catalog.entries.find((entry: PluginEntry): boolean => entry.id === codexTransportId && entry.digest === digest);
      }
      const revision = this.catalog.revision;
      const current = (): boolean => owns() && this.catalog.ready && !this.catalog.error && this.catalog.revision === revision;
      if (!current() || !transport || !codexTransportReady(transport, plan.withKey)) { throw new Error('CodexTransportUnavailable'); }
      const approved = await saveCodexApproval(plan, key, revision, transport, this.endpoints, current);
      if (!current()) { throw new Error('CodexApprovalUnconfirmed'); }
      this.endpoints = this.endpoints.filter((item: EndpointRecord): boolean => item.reference !== approved.reference).concat(approved);
      return codexConnectionFromPlan(plan, approved);
    } finally { this.busy = false; }
  }

  private saveConnection(connection: CodexConnection): boolean {
    if (!this.connectionEndpoint(connection) || !validCodexConnection(connection) || !this.flushDraft()) { return false; }
    const journal = this.journal;
    if (journal && this.save({ version: journal.version, current: journal.current, chats: journal.chats, connection })) {
      this.status = '';
      this.closeConnection();
      return true;
    }
    return false;
  }

  private label(action: string): string {
    if (action === codexActions[1]) { return this.t('改写正文', 'Rewrite text'); }
    if (action === codexActions[2]) { return this.t('拆解待办', 'Break into tasks'); }
    if (action === codexActions[3]) { return this.t('汇总所选卡片', 'Summarize linked cards'); }
    return this.t('提问', 'Ask');
  }

  private actionMenu(id: string): MenuElement[] {
    return codexActions.slice(1).map((action: string): MenuElement => ({ value: this.label(action), action: (): void => {
      if (!this.assistant() || !this.canEditSessions() || this.journal?.current !== id || this.promptComposing) { return; }
      this.editPrompt(id, this.question, action);
      if (!this.useSystemKeyboard()) { this.getUIContext().getFocusController().requestFocus('codex-prompt'); }
    } }));
  }

  private prompt(): string {
    return this.question.trim() || (this.action === codexActions[0] ? '' : this.label(this.action));
  }

  private canConfirmSend(): boolean {
    const chat = this.chat();
    const connection = this.selectedConnection();
    return this.active && this.alive && !this.requestBusy() && !this.pendingReview && !this.promptComposing && !this.messageOpen &&
      !this.readingReference && !this.reviewingReferences && !this.unsavedAnswerChat &&
      !!chat?.turns && !!this.assistant() && !!connection && !!this.connectionEndpoint(connection) &&
      canAskCodex(this.action, chat.links.length, this.prompt());
  }

  private clearSendReview(review?: SendReview): void {
    if (!this.pendingReview || (review && this.pendingReview !== review)) { return; }
    this.pendingReview = undefined;
    this.reviewingReferences = false;
  }

  private async confirmSend(): Promise<void> {
    if (!this.canConfirmSend() || !this.flushDraft()) { return; }
    const connection = this.selectedConnection();
    const endpoint = connection ? this.connectionEndpoint(connection) : undefined;
    const chat = this.chat()!;
    const history = chat.turns!;
    if (!connection || !endpoint) { return; }
    const question = this.prompt(), action = this.action;
    const current = (): boolean => this.active && this.alive && this.chat() === chat && !this.requestBusy() &&
      !this.promptComposing && !this.messageDialog && this.prompt() === question && this.action === action &&
      sameConnection(this.selectedConnection(), connection);
    let references: CodexLink[] | undefined;
    this.reviewingReferences = true;
    try {
      references = await readCodexLinks(chat.links, this.readCard, uiText('还没起名字的想法', this.locale), current);
    } catch (_) {
      if (current()) { this.status = 'CodexReferenceUnavailable'; }
    }
    if (!references || !current()) { this.reviewingReferences = false; return; }
    const turn: CodexTurn = { number: history.length + 1, question, action, references,
      state: 'sending', answer: '', error: '' };
    const review: SendReview = { connection, origin: endpoint.policy.origin, chat, turn };
    const scope = references.map((link: CodexLink, index: number): string =>
      link.title + (link.source !== chat.links[index].source ? this.t('（已更新）', ' (updated)') : '')).join('\n');
    const previous = chat.lastDestination;
    const switched = history.length > 0 && !!previous &&
      (previous.origin !== review.origin || !sameConnection(previous.connection, connection));
    const clear = (): void => { this.clearSendReview(review); };
    this.status = '';
    this.pendingReview = review;
    try {
      this.getUIContext().showAlertDialog({
        title: switched ? this.t('使用新连接继续此会话？', 'Continue this conversation with a new connection?') : this.t('确认发送', 'Confirm send'),
        message: this.t('本次发送允许模型按需读取此会话的历史、列出卡片的当前版本及其附件。',
          'This send allows the model to read this conversation, the listed card versions, and their attachments as needed.') + '\n\n' +
          review.origin + connection.target + '\n' + connection.model + (scope ? '\n\n' + scope : ''),
        primaryButton: { value: this.t('取消', 'Cancel'), action: clear },
        secondaryButton: { value: this.t('确认发送', 'Confirm send'), action: (): void => {
          if (this.pendingReview === review) { clear(); this.send(review); }
        } },
        onWillDismiss: (action: DismissDialogAction): void => { clear(); action.dismiss(); }
      });
    } catch (_) { clear(); this.status = 'CodexRequestFailed'; }
  }

  private async send(review: SendReview): Promise<void> {
    const workspace = this.workspace;
    const current = (): boolean => this.active && this.alive && this.chat() === review.chat &&
      !this.promptComposing && this.prompt() === review.turn.question && this.action === review.turn.action &&
      sameConnection(this.selectedConnection(), review.connection);
    if (!current() || this.requestBusy() || this.unsavedAnswerChat || !this.assistant() || !workspace || !this.library) { return; }
    this.busy = true;
    this.status = '';
    const turn = review.turn;
    const title = review.chat.title || turn.question.slice(0, scalarPrefix(turn.question, 42).end);
    try {
      await this.refresh();
      const endpoint = this.connectionEndpoint(review.connection);
      const assistant = this.assistant();
      const transport = endpoint ? codexTransport(endpoint, this.catalog.entries) : undefined;
      if (!current()) { return; }
      if (!assistant || !this.catalog.ready || !endpoint || !transport ||
        review.origin !== endpoint.policy.origin) { throw new Error('CodexConnectionChanged'); }
      const revision = this.catalog.revision;
      for (const reference of turn.references) {
        const card = await this.readCard(reference.id);
        if (!current()) { return; }
        if (!card || card.id !== reference.id || card.deleted || card.source !== reference.source) { throw new Error('CodexReferenceChanged'); }
      }
      if (!this.assistant() || this.catalog.revision !== revision) { throw new Error('CodexConnectionChanged'); }
      const provider: CodexProvider = { endpoint, transport, revision, connection: review.connection };
      if (workspace.start({ chatId: review.chat.id, title, turn, provider, assistant,
        readCard: this.readCard, readAttachment: this.readAttachment })) { this.useCurrentChat(); }
    } catch (error) {
      if (current()) { this.status = (error as Error).message || 'CodexRequestFailed'; }
    } finally { this.busy = false; }
  }

  private async review(turn: CodexTurn, create: boolean): Promise<void> {
    if (!this.active || this.requestBusy() || !this.assistant() || !this.library || (!create && !canReviewCodexOriginal(turn))) { return; }
    this.busy = true;
    this.status = '';
    try {
      await this.refresh();
      const assistant = this.assistant();
      if (!assistant || !this.active || !this.alive) { return; }
      const proposal = await codexProposal(this.library, this.catalog.revision, assistant, turn);
      if (this.active && this.alive) { await this.onReviewDraft(turn, proposal, create); }
    } catch (error) {
      if (this.active && this.alive) { this.status = error instanceof Error ? error.message : 'CodexDraftUnavailable'; }
    }
    finally { this.busy = false; }
  }

  private message(error: string): string {
    switch (error) {
      case 'CodexHistoryUnavailable': return uiText('会话记录未能读取或保存。', this.locale);
      case 'CodexTurnsUnavailable': return uiText('此会话的问答加载失败。', this.locale);
      case 'CodexCopyFailed': return uiText('未能复制回答。', this.locale);
      case 'CodexInvalidConnection': return this.t('请检查模型名称和请求路径。', 'Check the model name and request path.');
      case 'CodexReferenceChanged': return this.t('卡片在确认后更新，请再次发送以核对当前版本。', 'A card changed after confirmation. Review its current version by sending again.');
      case 'CodexReferenceUnavailable': return uiText('无法读取所选卡片，请重新选择。', this.locale);
      case 'CodexOriginalChanged': return this.t('原卡片已更新。请用当前版本重新生成建议，或存为新卡。', 'The original card changed. Generate a suggestion from its current version or save this as a new card.');
      case 'CodexOriginalHasDraft': return this.t('原卡片已有编辑草稿。请从草稿列表继续编辑，或将建议存为新卡。', 'The original card already has a draft. Resume it from Drafts or save this suggestion as a new card.');
      case 'CodexDraftUnavailable': return this.t('当前无法打开编辑草稿。请完成正在进行的编辑后重试。', 'Could not open the draft. Finish the current edit and try again.');
      case 'CodexReferenceLimit': return uiText('一次会话最多引用 16 张卡片。', this.locale);
      case 'CodexConnectionChanged': return this.t('模型端点已变更，请重新选择。', 'The model endpoint changed. Select it again.');
      case 'CodexAuthenticationFailed': return uiText('身份验证失败，请在「模型连接」中检查 API Key。', this.locale);
      case 'CodexEndpointNotFound': return uiText('找不到接口或模型，请检查地址、接口格式和模型名。', this.locale);
      case 'CodexRateLimited': return uiText('服务已限流或额度不足，请查看服务用量。', this.locale);
      case 'CodexServiceUnavailable': return uiText('模型服务暂时不可用。', this.locale);
      case 'CodexProposalTooLarge': return uiText('回答过长，无法拆分为待办。请缩短回答后重试。', this.locale);
      case 'CodexIncompleteResponse': return this.t('未收到完整回答。', 'The answer was incomplete.');
      case 'CodexStopped': return this.t('已停止本次请求。', 'This request was stopped.');
      case 'CodexRequestTooLarge': return this.t('请求超过所选端点的大小上限。', 'The request exceeds the endpoint limit.');
      case 'CodexUnconfirmedRequest': return this.t('上次发送结果未确认。', 'The last send was unconfirmed.');
      case 'PluginHttpJobActive': return this.t('网络任务正在运行，请稍后再发送。', 'A network task is active. Try again after it ends.');
      case 'PluginSelectionChanged': return this.t('Codex 插件版本已变更。', 'The Codex plugin version changed.');
      default: return this.t('本次操作未能完成。', 'This operation could not be completed.');
    }
  }

  @Builder
  private ReferenceSearchInput() {
    TextInput({ text: this.search, placeholder: uiText('搜索要引用的卡片', this.locale) }).id('codex-find-card')
      .fontFamily(this.family).fontSize(12).fontColor(this.ink).placeholderColor(this.muted).backgroundColor(Color.Transparent)
      .enableKeyboardOnFocus(this.useSystemKeyboard())
      .customKeyboard(this.useSystemKeyboard() ? undefined : HardwareKeyboard)
      .width('100%').enabled(this.canEditSessions()).onChange((value: string): void => this.updateLinkSearch(value))
      .onFocus(() => { this.focusedInput = 'reference'; })
      .onBlur(() => { if (this.focusedInput === 'reference') { this.focusedInput = ''; } })
  }

  @Builder
  LinkPicker() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        StyledInputFrame({ theme: this.inputTheme, focused: this.focusedInput === 'reference', controlEnabled: this.canEditSessions(),
          content: (): void => { this.ReferenceSearchInput(); } }).layoutWeight(1)
        if (this.readingReference) {
          LoadingProgress().width(16).height(16).color(this.accent).id('codex-reference-loading')
        }
      }.width('100%')
      if (this.referenceCount === 0) {
        Text(uiText('没有可添加的卡片。', this.locale)).fontSize(12).fontColor(this.muted)
      } else {
        List({ scroller: this.referenceScroller }) {
          LazyForEach(this.references, (choice: CodexReferenceChoice) => {
            ListItem() {
              Button(choice.title, { type: ButtonType.Normal }).id('codex-link:' + choice.id)
                .fontFamily(this.family).fontSize(12).fontColor(this.accent).backgroundColor(Color.Transparent)
                .width('100%').height(36).enabled(!this.readingReference && this.canEditSessions())
                .onClick((): void => { this.chooseReference(choice); })
            }.width('100%')
          }, (choice: CodexReferenceChoice): string => choice.id + ':' + choice.title)
        }.id('codex-reference-results').width('100%').height(Math.min(this.useSystemKeyboard() ? 108 : 216, this.referenceCount * 36))
          .cachedCount(2).scrollBar(BarState.Auto).edgeEffect(EdgeEffect.None)
      }
    }.width('100%')
  }

  @Builder
  private ComposerIcon(code: number, size: number, color: string) {
    Text(String.fromCodePoint(code)).fontFamily('MorrowIcons').fontSize(size).fontColor(color)
      .width(size).height(size).textAlign(TextAlign.Center).accessibilityLevel('no')
  }

  @Builder
  private ConversationHeader() {
    Row() {
      this.ComposerIcon(0xf0b0, 19, this.ink)
      Text(uiText('Codex 对话', this.locale)).fontFamily(this.family).fontSize(16).fontWeight(FontWeight.Medium)
        .fontColor(this.ink).minFontSize(13).maxFontSize(16).maxLines(2).wordBreak(WordBreak.BREAK_WORD)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1).bindTips(uiText('Codex 对话', this.locale))
        .margin({ left: 6 }).id('codex-title')
      if (!this.openKeyboardOnFocus) {
        Button({ type: ButtonType.Normal }) {
          this.ComposerIcon(this.softKeyboard ? 0xe359 : 0xe351, 19, this.softKeyboard ? this.accent : this.muted)
        }.id('codex-soft-keyboard').width(48).height(48).padding(0).borderRadius(24).backgroundColor(Color.Transparent)
          .accessibilityText(uiText(this.softKeyboard ? '停用软键盘' : '启用软键盘', this.locale))
          .bindTips(uiText(this.softKeyboard ? '停用软键盘' : '启用软键盘', this.locale))
          .onClick((): void => {
            this.getUIContext().getFocusController().clearFocus();
            this.softKeyboard = !this.softKeyboard;
            this.updateKeyboardLayout(this.active);
          })
      }
      Button({ type: ButtonType.Normal }) { this.ComposerIcon(0xe683, 19, this.muted) }
        .id('codex-connection').width(48).height(48).padding(0).borderRadius(24).backgroundColor(Color.Transparent)
        .accessibilityText(uiText('模型连接', this.locale)).bindTips(uiText('模型连接', this.locale))
        .enabled(this.serviceReady() && !this.requestBusy() && !!this.journal)
        .onClick(() => this.showConnection())
      Button({ type: ButtonType.Normal }) { this.ComposerIcon(0xf08a, 19, this.muted) }
        .id('codex-close').width(48).height(48).padding(0).borderRadius(24).backgroundColor(Color.Transparent)
        .accessibilityText(uiText('翻回外观设置', this.locale)).bindTips(uiText('翻回外观设置', this.locale))
        .onClick(() => { if (this.flushDraft()) { this.onClose(); } })
    }.width('100%')
  }

  private referenceChips(): CodexReferenceChip[] {
    // Only project the current chat's links. Consent still reads and compares the original snapshots.
    const prefix = this.locale + ':' + this.cardListRevision + ':';
    const links = this.chat()?.links ?? [];
    return links.map((link: CodexLink): CodexReferenceChip => {
      const current = this.currentCardTitle(link.id);
      const title = current ?? link.title;
      // Separate chats can retain different labels for the same deleted card.
      return { id: link.id, title, available: current !== undefined, key: prefix + JSON.stringify([link.id, title]) };
    });
  }

  @Builder
  private References() {
    Scroll() {
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
        if (this.hasReferenceCards && (this.chat()?.links.length ?? 0) < 16) {
          Button({ type: ButtonType.Normal }) { this.ComposerIcon(0xe0b1, 18, this.accent) }
            .id('codex-add-card').width(48).height(48).padding(0).borderRadius(24).backgroundColor(Color.Transparent)
            .accessibilityText(uiText('添加卡片引用', this.locale)).bindTips(uiText('添加卡片引用', this.locale))
            .enabled(this.canEditSessions()).onClick(() => this.toggleLinks())
        }
        if (!this.openKeyboardOnFocus && !this.chat()?.links.length && !this.choosing) {
          Text(uiText('拖入卡片作为引用', this.locale)).fontFamily(this.family).fontSize(12).fontColor(this.muted)
        }
        ForEach(this.referenceChips(), (link: CodexReferenceChip) => {
          Row() {
            Button({ type: ButtonType.Normal }) {
              Text(link.title).fontFamily(this.family).fontSize(11).fontColor(link.available ? this.accent : this.muted).maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 145 })
            }.id('codex-open-reference:' + link.id).height(34).padding({ left: 9, right: 1 })
              .backgroundColor(Color.Transparent).enabled(link.available && this.canEditSessions())
              .bindTips(link.available ? uiText('打开引用卡片 · 本轮可按需读取', this.locale) : link.title)
              .onClick(() => {
                if (this.canEditSessions() && this.currentCardTitle(link.id) !== undefined) { this.onOpenCard(link.id); }
              })
            Button({ type: ButtonType.Normal }) { this.ComposerIcon(0xe16a, 13, this.muted) }
              .id('codex-unlink:' + link.id).width(30).height(34).padding(0).backgroundColor(Color.Transparent)
              .accessibilityText(uiText('移除引用卡片', this.locale) + ' ' + link.title)
              .bindTips(uiText('移除引用卡片', this.locale) + ' ' + link.title)
              .enabled(this.canEditSessions()).onClick(() => this.removeLink(link.id))
          }.id('codex-reference-chip:' + link.id).borderRadius(17).backgroundColor(alpha(this.accent, 0.1))
            .margin({ right: 4, bottom: 2 })
        }, (link: CodexReferenceChip): string => link.key)
      }.width('100%')
    }.id('codex-references').width('100%').constraintSize({ maxHeight: 88 }).align(Alignment.TopStart).scrollBar(BarState.Off)
  }

  @Builder
  private ComposerField(id: string) {
    Row({ space: 4 }) {
      TextArea({ text: this.question, placeholder: uiText('输入问题…', this.locale) }).id('codex-prompt').fontSize(13)
        .fontFamily(this.family).fontColor(this.ink).placeholderColor(this.muted).backgroundColor(Color.Transparent)
        .minLines(1).lineHeight(19).maxLines(4, { overflowMode: MaxLinesMode.SCROLL }).textOverflow(TextOverflow.Clip)
        .constraintSize({ minHeight: 42, maxHeight: 100 }).layoutWeight(1).enabled(this.canEditSessions())
        .enableKeyboardOnFocus(this.useSystemKeyboard())
        .customKeyboard(this.useSystemKeyboard() ? undefined : HardwareKeyboard)
        .onAreaChange((): void => {
          if (this.newSessionPrompt === id) {
            setTimeout((): void => this.focusNewSessionPrompt(id), 32);
          }
        })
        .onChange((value: string, preview?: PreviewText): void => this.promptChanged(id, value, preview))
        .onKeyPreIme((event: KeyEvent): boolean => this.composerKey(id, event))
        .onKeyEvent((event: KeyEvent): boolean => this.composerKey(id, event))
        .onFocus(() => { this.focusedInput = id; })
        .onBlur(() => { if (this.focusedInput === id) { this.focusedInput = ''; } })
      Button({ type: ButtonType.Normal }) { this.ComposerIcon(0xe45b, 16, this.muted) }
        .id('codex-long-edit').width(44).height(42).padding(0).borderRadius(21).backgroundColor(Color.Transparent)
        .accessibilityText(uiText('展开输入框', this.locale)).bindTips(uiText('展开输入框', this.locale))
        .enabled(this.canEditSessions() && !this.promptComposing)
        .onClick(() => this.openMessageDialog(id, this.question, true))
    }.width('100%').alignItems(VerticalAlign.Top)
  }

  private modelPickerLabel(): string {
    const model = this.assistant() ? this.selectedConnection()?.model : '';
    return uiText('选择模型', this.locale) + (model ? ' · ' + model : '');
  }

  @Builder
  Compose(id: string) {
    Column({ space: 4 }) {
      this.References()
      if (this.choosing) { this.LinkPicker() }
      if (this.action !== codexActions[0]) {
        Row() {
          Text(this.label(this.action)).fontFamily(this.family).fontSize(12).fontColor(this.accent).margin({ left: 9 })
          Button({ type: ButtonType.Normal }) { this.ComposerIcon(0xe16a, 13, this.muted) }
            .id('codex-clear-action').accessibilityText(uiText('清除所选操作', this.locale))
            .bindTips(uiText('清除所选操作', this.locale))
            .width(32).height(34).padding(0).backgroundColor(Color.Transparent).enabled(this.canEditSessions())
            .onClick(() => this.editPrompt(id, this.question, codexActions[0]))
        }.id('codex-selected-action').alignSelf(ItemAlign.Start).borderRadius(17).backgroundColor(alpha(this.accent, 0.1))
        if (!canAskCodex(this.action, this.chat()?.links.length ?? 0, this.prompt())) {
          Text(this.action === codexActions[3] ? uiText('至少引用一张卡片。', this.locale) :
            uiText('此操作需要引用一张卡片。', this.locale))
            .id('codex-action-requirement').fontFamily(this.family).fontSize(11).fontColor(this.muted).width('100%')
        }
      }
      StyledInputFrame({ theme: this.inputTheme, focused: this.focusedInput === id, controlEnabled: this.canEditSessions(),
        content: (): void => { this.ComposerField(id); } }).width('100%')
      Row() {
        if (this.assistant()) {
          Button({ type: ButtonType.Normal }) { this.ComposerIcon(0xeeab, 17, this.muted) }
            .id('codex-actions').accessibilityText(uiText('卡片操作', this.locale)).width(48).height(48).padding(0).borderRadius(24)
            .bindTips(uiText('卡片操作', this.locale))
            .backgroundColor(Color.Transparent).enabled(this.canEditSessions() && !this.promptComposing)
            .bindMenu(this.actionMenu(id))
        }
        Button({ type: ButtonType.Normal }) {
          Row() {
            Text((this.assistant() ? this.selectedConnection()?.model : '') || uiText('选择模型', this.locale))
              .fontFamily(this.family).fontSize(14).fontColor(this.accent).flexShrink(1)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            this.ComposerIcon(0xe098, 17, this.accent)
          }.width('100%')
        }.id('codex-model-picker').accessibilityText(this.modelPickerLabel()).bindTips(this.modelPickerLabel()).layoutWeight(1)
          .backgroundColor(Color.Transparent).height(48).padding({ left: 8, right: 8 }).enabled(!this.requestBusy() && !!this.assistant())
          .onClick(() => this.openModelPicker(id))
        if (this.runningChat === id) {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 6 }) {
              this.ComposerIcon(0xe606, 15, this.accent)
              Text(uiText('停止', this.locale)).fontFamily(this.family).fontSize(14).fontColor(this.accent)
            }
          }.id('codex-stop').height(40).padding({ left: 12, right: 12 }).borderRadius(20).backgroundColor(Color.Transparent)
            .accessibilityText(uiText('停止', this.locale)).onClick(() => this.workspace?.stop())
        } else {
          Button(uiText('发送', this.locale)).id('codex-send').fontFamily(this.family).fontSize(14).height(40)
            .padding({ left: 22, right: 22 }).backgroundColor(this.accent)
            .enabled(this.canConfirmSend())
            .onClick(() => this.confirmSend())
        }
      }.width('100%')
    }.width('100%')
  }

  private sessionLabel(chat: CodexChat): string {
    return (chat.title || uiText('新会话', this.locale)) + (chat.id === this.runningChat ? ' …' : '');
  }

  @Builder
  SessionBar() {
    Row() {
      Select(this.activeChats().map((chat: CodexChat): SelectOption => ({ value: this.sessionLabel(chat) })))
        .id('codex-sessions').value(this.sessionLabel(this.chat()!)).layoutWeight(1).height(48)
        .font({ size: 16, family: this.family }).fontColor(this.ink).backgroundColor(Color.Transparent)
        .enabled(this.canEditSessions()).onSelect((index: number): void => {
          const chat = this.activeChats()[index];
          if (chat) { this.selectChat(chat.id); }
        })
      Button({ type: ButtonType.Normal }) { this.ComposerIcon(0xe047, 20, this.muted) }
        .id('codex-new-session').width(48).height(48).padding(0).borderRadius(24).backgroundColor(Color.Transparent)
        .accessibilityText(uiText('新建会话', this.locale)).bindTips(uiText('新建会话', this.locale))
        .enabled(this.canEditSessions()).focusOnTouch(true)
        .onFocus((): void => { this.newSessionFocused = true; })
        .onBlur((): void => this.releaseNewSessionFocus())
        .onClick(() => this.createChat())
      Button({ type: ButtonType.Normal }) { this.ComposerIcon(0xe402, 20, this.muted) }
        .id('codex-session-menu').width(48).height(48).padding(0).borderRadius(24).backgroundColor(Color.Transparent)
        .accessibilityText(uiText('会话管理', this.locale)).bindTips(uiText('会话管理', this.locale))
        .enabled(this.canEditSessions()).bindMenu(this.sessionMenu())
    }.width('100%')
  }

  build() {
    Column() {
      this.ConversationHeader()
      if (this.chat()) { this.SessionBar() }
      if (this.checkingService) {
        LoadingProgress().width(22).height(22).color(this.accent).id('codex-service-loading')
      } else if (this.serviceFailed || this.catalog.error) {
        Row({ space: 8 }) {
          Text(uiText('未能读取会话助手设置。', this.locale))
            .fontFamily(this.family).fontSize(12).fontColor(this.muted).layoutWeight(1)
          Button(uiText('重试', this.locale), { type: ButtonType.Normal }).id('codex-service-retry')
            .fontColor(this.accent).backgroundColor(Color.Transparent).enabled(this.active && !this.requestBusy())
            .onClick(() => { if (this.active && !this.requestBusy()) { this.checkService(); } })
        }.width('100%')
      } else if (this.serviceReady() && !this.assistant()) {
        Button(uiText('启用会话助手', this.locale)).id('codex-enable').fontSize(14).fontFamily(this.family)
          .fontColor(this.accent).backgroundColor(alpha(this.accent, .13)).height(40).borderRadius(20)
          .enabled(this.active && !this.requestBusy() && !!this.journal).onClick(() => this.enable())
      }
      if (this.unsavedAnswerChat) {
        Row({ space: 8 }) {
          Text(uiText('回答尚未保存，关闭资料库前请重试。', this.locale)).id('codex-answer-unsaved')
            .fontFamily(this.family).fontSize(12).fontColor(this.ink).layoutWeight(1)
          Button(uiText('重试保存', this.locale), { type: ButtonType.Normal }).id('codex-retry-answer')
            .fontColor(this.accent).backgroundColor(Color.Transparent).enabled(this.active && !!this.workspace)
            .onClick((): void => {
              if (this.alive && this.active && this.unsavedAnswerChat && this.workspace?.retryAnswer() &&
                this.status === 'CodexHistoryUnavailable') { this.status = ''; }
            })
        }.width('100%')
      } else if (this.status || this.workspaceSaveFailed) {
        Text(this.message(this.status || 'CodexHistoryUnavailable')).fontFamily(this.family).fontSize(12)
          .fontColor(this.muted).width('100%')
      }
      if (!this.journal && this.status === 'CodexHistoryUnavailable') {
        Button(uiText('重试', this.locale), { type: ButtonType.Normal }).id('codex-book-retry')
          .fontColor(this.accent).backgroundColor(Color.Transparent).enabled(this.active && !!this.workspace)
          .onClick(() => { if (this.active) { this.loadLocalHistory(); } })
      }
      if (this.chat()) {
        Divider().color(this.line).strokeWidth(1).margin({ top: 5.5, bottom: 5.5 })
        ForEach([this.chat()!], (chat: CodexChat) => {
          if (this.chat()?.turns) {
            CodexTranscript({ turns: this.chat()?.turns ?? [], preview: this.runningChat === chat.id ? this.preview : '',
              busy: this.requestBusy() || !this.assistant(), locale: this.locale, codeRadius: this.codeRadius,
              family: this.family, ink: this.ink, muted: this.muted, accent: this.accent, line: this.line,
              onReadQuestion: (turn: CodexTurn): void => this.openMessageDialog(chat.id, turn.question, false),
              onCopyAnswer: (text: string): void => { this.copyAnswer(text); }, onOpenLink: this.onOpenLink,
              onReview: (turn: CodexTurn, create: boolean): void => { this.review(turn, create); },
              errorMessage: (error: string): string => this.message(error) })
          } else {
            Column() {
              if (this.loadingTurns) {
                LoadingProgress().width(24).height(24).color(this.accent).id('codex-history-loading')
              } else {
                Button(uiText('重试加载问答', this.locale), { type: ButtonType.Normal }).id('codex-history-retry')
                  .fontColor(this.accent).backgroundColor(Color.Transparent).enabled(this.active).onClick(() => this.readCurrentTurns())
              }
            }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
          }
          Divider().color(this.line).strokeWidth(1).margin({ top: 4.5, bottom: 4.5 })
          this.Compose(chat.id)
        }, (chat: CodexChat): string => chat.id)
      }
    }.width('100%').height('100%').padding({ left: 12, top: 8, right: 12, bottom: 10 })
      .borderRadius(18).backgroundColor(this.surface)
      .alignItems(HorizontalAlign.Start).id('codex-assistant')
  }
}
