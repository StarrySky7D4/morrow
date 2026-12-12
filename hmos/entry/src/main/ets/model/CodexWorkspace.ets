import { ReadCodexAttachment } from './CodexAttachment';
import { CodexProvider, CodexRun, CodexTurn, ReadCard, codexActions } from './CodexAssist';
import { CodexChat, CodexHistory, CodexJournal, updateCodexChat } from './CodexHistory';
import { PluginEntry, PluginWorkbench } from './PluginWorkbench';

export interface CodexWorkspaceView {
  journal: CodexJournal;
  runningChat: string;
  preview: string;
  saveFailed: boolean;
  unsavedAnswerChat: string;
}

export interface CodexWorkspaceRequest {
  chatId: string;
  title: string;
  turn: CodexTurn;
  provider: CodexProvider;
  assistant: PluginEntry;
  readCard: ReadCard;
  readAttachment?: ReadCodexAttachment;
}

type WorkspaceListener = (view: CodexWorkspaceView) => void;

// One history writer and one confirmed request belong to the open library,
// regardless of which conversation surface is currently mounted.
export class CodexWorkspace {
  private readonly history: CodexHistory;
  private readonly makeTransport: () => PluginWorkbench;
  private readonly available: () => boolean;
  private readonly listeners: Set<WorkspaceListener> = new Set();
  private journal?: CodexJournal;
  private runner?: CodexRun;
  private runningChat: string = '';
  private preview: string = '';
  private saveFailed: boolean = false;
  private unsavedAnswerChat: string = '';
  private disposed: boolean = false;

  constructor(history: CodexHistory, makeTransport: () => PluginWorkbench, available: () => boolean) {
    this.history = history;
    this.makeTransport = makeTransport;
    this.available = available;
  }

  subscribe(listener: WorkspaceListener): () => void {
    if (this.disposed) { throw new Error('CodexHistoryUnavailable'); }
    if (!this.journal) { this.journal = this.history.load(); }
    listener(this.view(this.journal));
    this.listeners.add(listener);
    return (): void => { this.listeners.delete(listener); };
  }

  private view(journal: CodexJournal): CodexWorkspaceView {
    return { journal, runningChat: this.runningChat, preview: this.preview, saveFailed: this.saveFailed,
      unsavedAnswerChat: this.unsavedAnswerChat };
  }

  private publish(): void {
    if (!this.journal || this.disposed) { return; }
    const view = this.view(this.journal);
    this.listeners.forEach((listener: WorkspaceListener): void => { listener(view); });
  }

  private persist(value: CodexJournal, finalChat: string = ''): void {
    if (this.disposed || !this.journal) { throw new Error('CodexHistoryUnavailable'); }
    if (this.unsavedAnswerChat) {
      // Metadata edits retain the transcript array. A stale panel or deletion
      // must not replace an answer that has never reached the history index.
      const id = this.unsavedAnswerChat;
      const turns = this.journal.chats.find((chat: CodexChat): boolean => chat.id === id)?.turns;
      if (!turns || value.chats.find((chat: CodexChat): boolean => chat.id === id)?.turns !== turns) {
        throw new Error('CodexHistoryUnavailable');
      }
    }
    try {
      this.history.save(value);
      this.journal = value;
      this.saveFailed = false;
      this.unsavedAnswerChat = '';
    } catch (_) {
      this.saveFailed = true;
      if (finalChat) {
        // The run has already ended. Keep its exact result for this library,
        // then publish once execute() has also cleared the running indicator.
        this.journal = value;
        this.unsavedAnswerChat = finalChat;
      } else { this.publish(); }
      throw new Error('CodexHistoryUnavailable');
    }
  }

  retryAnswer(): boolean {
    if (this.disposed || this.runner || !this.unsavedAnswerChat || !this.journal) { return false; }
    try { this.save(this.journal); return true; }
    catch (_) { return false; }
  }

  save(value: CodexJournal): void {
    this.persist(value);
    this.publish();
  }

  async loadTurns(id: string, current: () => boolean): Promise<void> {
    const owns = (): boolean => !this.disposed && current();
    const turns = await this.history.readTurns(id, owns);
    const journal = this.journal;
    if (!turns || !owns() || !journal) { return; }
    const chat = journal.chats.find((entry: CodexChat): boolean => entry.id === id);
    if (!chat || chat.turns) { return; }
    this.journal = { version: journal.version, current: journal.current, connection: journal.connection,
      chats: journal.chats.map((entry: CodexChat): CodexChat => entry === chat ? updateCodexChat(entry, { turns }) : entry) };
    this.publish();
  }

  start(request: CodexWorkspaceRequest): boolean {
    const journal = this.journal;
    if (!journal || this.disposed || this.runner || this.unsavedAnswerChat || !this.available() ||
      journal.current !== request.chatId) { return false; }
    const chat = journal.chats.find((entry: CodexChat): boolean => entry.id === request.chatId);
    const history = chat?.turns;
    if (!chat || chat.archived || !history || request.turn.state !== 'sending' || request.turn.readSource !== undefined ||
      request.turn.number !== history.length + 1 ||
      history[history.length - 1]?.state === 'sending') { return false; }
    const next = updateCodexChat(chat, { title: request.title, draft: '', action: codexActions[0],
      links: request.turn.references, turns: history.concat(request.turn),
      lastDestination: { origin: request.provider.endpoint.policy.origin, connection: request.provider.connection } });
    this.persist({ version: journal.version, current: journal.current, connection: journal.connection,
      chats: journal.chats.map((entry: CodexChat): CodexChat => entry === chat ? next : entry) });
    const run = new CodexRun(request.provider, (): boolean => !this.disposed && this.available() && this.runner === run);
    this.runner = run;
    this.runningChat = request.chatId;
    this.preview = '';
    this.publish();
    this.execute(request, history, run);
    return true;
  }

  private async execute(request: CodexWorkspaceRequest, history: CodexTurn[], run: CodexRun): Promise<void> {
    let transport: PluginWorkbench | undefined;
    let answer = '';
    let state = 'complete';
    let error = '';
    let lastWrite = 0;
    try {
      transport = this.makeTransport();
      await transport.refresh();
      answer = await run.run(transport, request.assistant, request.turn, history, request.readCard, (value: string): void => {
        if (this.disposed || this.runner !== run || this.preview === value) { return; }
        this.preview = value;
        const now = Date.now();
        if (now - lastWrite >= 500) {
          lastWrite = now;
          this.record(request, 'sending', value, '');
        }
        this.publish();
      }, request.readAttachment);
    } catch (failure) {
      state = run.cancelled() || !this.available() ? 'stopped' : 'failed';
      answer = this.preview;
      error = state === 'stopped' ? 'CodexStopped' : (failure as Error).message || 'CodexRequestFailed';
    } finally {
      transport?.dispose();
      if (this.runner === run) {
        if (!this.disposed) { this.record(request, state, answer, error, state === 'complete' ? run.readSource : undefined); }
        this.runner = undefined;
        this.runningChat = '';
        this.preview = '';
        this.publish();
      }
    }
  }

  private record(request: CodexWorkspaceRequest, state: string, answer: string, error: string, readSource?: string): void {
    const journal = this.journal;
    const chat = journal?.chats.find((entry: CodexChat): boolean => entry.id === request.chatId);
    const turns = chat?.turns;
    const pending = turns?.[turns.length - 1];
    if (!journal || !chat || !turns || !pending || pending.number !== request.turn.number || pending.state !== 'sending') { return; }
    const turn: CodexTurn = { number: pending.number, question: pending.question, action: pending.action,
      references: pending.references, state, answer, error, readSource };
    try {
      this.persist({ version: journal.version, current: journal.current, connection: journal.connection,
        chats: journal.chats.map((entry: CodexChat): CodexChat =>
          entry === chat ? updateCodexChat(entry, { turns: turns.slice(0, -1).concat(turn) }) : entry) },
        state === 'sending' ? '' : chat.id);
    } catch (_) { /* persist keeps the write error and any final result. */ }
  }

  stop(): void { this.runner?.stop(); }

  dispose(): void {
    this.disposed = true;
    this.listeners.clear();
    this.stop();
  }
}
