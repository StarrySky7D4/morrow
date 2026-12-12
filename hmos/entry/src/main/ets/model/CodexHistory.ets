import { util } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CodexConnection, CodexLink, CodexTurn, codexActions, validCodexConnection } from './CodexAssist';
import { CodexModelChoice, validCodexModelChoices } from './CodexModels';

export interface CodexSendDestination { origin: string; connection: CodexConnection; }

interface CodexChatMetadata {
  id: string; title: string; links: CodexLink[];
  archived?: boolean; draft?: string; action?: string; models?: CodexModelChoice[];
  lastDestination?: CodexSendDestination;
}
export interface CodexChat extends CodexChatMetadata { turns?: CodexTurn[]; }
export interface CodexChatUpdate {
  title?: string; links?: CodexLink[]; turns?: CodexTurn[];
  archived?: boolean; draft?: string; action?: string; models?: CodexModelChoice[];
  lastDestination?: CodexSendDestination;
}
export interface CodexJournal { version: number; current: string; chats: CodexChat[]; connection?: CodexConnection; }
export type CodexSessionChange = 'archive' | 'restore' | 'delete';

interface HistoryEntry { id: string; metadata: string; turns: string[]; }
interface HistoryIndex { version: number; current: string; connection?: CodexConnection; chats: HistoryEntry[]; }
interface SavedChat { entry: HistoryEntry; metadata: string; turns?: CodexTurn[]; }

const recordId: RegExp = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const encoder = new util.TextEncoder();

export function newCodexChat(): CodexChat {
  return { id: util.generateRandomUUID(true), title: '', links: [], turns: [] };
}

export function updateCodexChat(chat: CodexChat, update: CodexChatUpdate): CodexChat {
  return { id: chat.id, title: update.title ?? chat.title, links: update.links ?? chat.links, turns: update.turns ?? chat.turns,
    archived: update.archived ?? chat.archived, draft: update.draft ?? chat.draft, action: update.action ?? chat.action,
    models: update.models ?? chat.models, lastDestination: update.lastDestination ?? chat.lastDestination };
}

export function changeCodexSession(journal: CodexJournal, id: string, change: CodexSessionChange): CodexJournal | undefined {
  const target = journal.chats.find((chat: CodexChat): boolean => chat.id === id);
  if (!target || target.turns?.some((turn: CodexTurn): boolean => turn.state === 'sending') ||
    (change === 'archive' && target.archived) || (change === 'restore' && !target.archived)) { return undefined; }
  const chats = change === 'delete' ? journal.chats.filter((chat: CodexChat): boolean => chat.id !== id) :
    journal.chats.map((chat: CodexChat): CodexChat => chat.id === id ? updateCodexChat(chat, { archived: change === 'archive' }) : chat);
  let current = change === 'restore' ? id : journal.current;
  if (!chats.some((chat: CodexChat): boolean => chat.id === current && !chat.archived)) {
    let active = chats.find((chat: CodexChat): boolean => !chat.archived);
    if (!active) { active = newCodexChat(); chats.unshift(active); }
    current = active.id;
  }
  return { version: journal.version, current, chats, connection: journal.connection };
}

function validateLinks(links: CodexLink[]): boolean {
  return Array.isArray(links) && links.length <= 16 && links.every((link: CodexLink): boolean => !!link &&
    typeof link.id === 'string' && !!link.id && typeof link.title === 'string' && typeof link.source === 'string' && !!link.source) &&
    new Set<string>(links.map((link: CodexLink): string => link.id)).size === links.length;
}

function validateTurn(turn: CodexTurn, index: number): void {
  if (!turn || turn.number !== index + 1 || typeof turn.question !== 'string' || typeof turn.answer !== 'string' ||
    typeof turn.error !== 'string' || !codexActions.includes(turn.action) || !validateLinks(turn.references) ||
    (turn.readSource !== undefined && (turn.state !== 'complete' || turn.references.length !== 1 ||
      turn.readSource !== turn.references[0].source)) ||
    !['sending', 'complete', 'stopped', 'failed', 'interrupted'].includes(turn.state)) { throw new Error('CodexHistoryUnavailable'); }
}

function validDestination(value: CodexSendDestination): boolean {
  return !!value && typeof value.origin === 'string' && value.origin.length <= 512 &&
    /^https?:\/\/[^/\s?#@]+$/.test(value.origin) && !!value.connection && validCodexConnection(value.connection);
}

function validateJournal(value: CodexJournal, legacy: boolean = false): void {
  if (!value || value.version !== 1 || !Array.isArray(value.chats) ||
    !value.chats.some((chat: CodexChat): boolean => chat?.id === value.current && !chat?.archived) ||
    new Set<string>(value.chats.map((chat: CodexChat): string => chat?.id)).size !== value.chats.length ||
    (value.connection && !validCodexConnection(value.connection))) { throw new Error('CodexHistoryUnavailable'); }
  for (const chat of value.chats) {
    if (!chat || typeof chat.id !== 'string' || !chat.id || typeof chat.title !== 'string' ||
      (chat.archived !== undefined && typeof chat.archived !== 'boolean') ||
      (chat.draft !== undefined && typeof chat.draft !== 'string') ||
      (chat.action !== undefined && !codexActions.includes(chat.action)) ||
      !validCodexModelChoices(chat.models) || !validateLinks(chat.links) ||
      (chat.lastDestination !== undefined && !validDestination(chat.lastDestination)) ||
      ((legacy || chat.turns !== undefined) && !Array.isArray(chat.turns))) {
      throw new Error('CodexHistoryUnavailable');
    }
    chat.turns?.forEach(validateTurn);
  }
}

function chatMetadata(chat: CodexChat): CodexChatMetadata {
  return { id: chat.id, title: chat.title, links: chat.links, archived: chat.archived, draft: chat.draft,
    action: chat.action, models: chat.models, lastDestination: chat.lastDestination };
}

function withTurns(meta: CodexChatMetadata, turns?: CodexTurn[]): CodexChat {
  return { id: meta.id, title: meta.title, links: meta.links, archived: meta.archived, draft: meta.draft,
    action: meta.action, models: meta.models, lastDestination: meta.lastDestination, turns };
}

function recoverInterrupted(turns: CodexTurn[]): void {
  for (const turn of turns) {
    if (turn.state === 'sending') { turn.state = 'interrupted'; turn.error = 'CodexUnconfirmedRequest'; }
  }
}

function snapshotTurn(turn: CodexTurn): CodexTurn {
  return { number: turn.number, question: turn.question, action: turn.action, answer: turn.answer, state: turn.state, error: turn.error,
    readSource: turn.readSource,
    references: turn.references.map((link: CodexLink): CodexLink => ({ id: link.id, title: link.title, source: link.source })) };
}

function sameTurn(left: CodexTurn, right: CodexTurn): boolean {
  return left.number === right.number && left.question === right.question && left.action === right.action &&
    left.answer === right.answer && left.state === right.state && left.error === right.error && left.readSource === right.readSource &&
    left.references.length === right.references.length && left.references.every((link: CodexLink, index: number): boolean => {
      const other = right.references[index];
      return link.id === other.id && link.title === other.title && link.source === other.source;
    });
}

export class CodexHistory {
  private readonly legacy: string;
  private readonly directory: string;
  private readonly indexPath: string;
  private loaded: boolean = false;
  private confirmedIndex: string | undefined;
  private confirmedLegacy: string | undefined;
  private records: Map<string, SavedChat> = new Map<string, SavedChat>();
  private liveFiles: Set<string> = new Set<string>();
  private cleanupPending: boolean = false;

  constructor(root: string, libraryScope: string = '') {
    const suffix = libraryScope ? '-' + libraryScope : '';
    this.legacy = root + '/codex-assist-v1' + suffix + '.json';
    this.directory = root + '/codex-assist-v2' + suffix;
    this.indexPath = this.directory + '/index.json';
  }

  private read(path: string): string | undefined {
    try { return fs.readTextSync(path); }
    catch (error) {
      if ((error as BusinessError).code !== 13900002) { throw error as Error; }
      return undefined;
    }
  }

  private verifyRecordId(id: string, seen: Set<string>): void {
    if (typeof id !== 'string' || !recordId.test(id) || seen.has(id)) { throw new Error('CodexHistoryUnavailable'); }
    seen.add(id);
  }

  private loadIndex(text: string): CodexJournal {
    const index = JSON.parse(text) as HistoryIndex;
    if (!index || index.version !== 2 || !Array.isArray(index.chats)) { throw new Error('CodexHistoryUnavailable'); }
    const entries = new Map<string, SavedChat>();
    const seen = new Set<string>();
    const chats: CodexChat[] = [];
    for (const entry of index.chats) {
      if (!entry || !Array.isArray(entry.turns)) { throw new Error('CodexHistoryUnavailable'); }
      this.verifyRecordId(entry.metadata, seen);
      for (const id of entry.turns) { this.verifyRecordId(id, seen); }
      const metadata = this.read(this.directory + '/' + entry.metadata + '.json');
      if (metadata === undefined) { throw new Error('CodexHistoryUnavailable'); }
      const meta = JSON.parse(metadata) as CodexChatMetadata;
      if (!meta || meta.id !== entry.id) { throw new Error('CodexHistoryUnavailable'); }
      const hasHistory = entry.turns.length > 0;
      chats.push(withTurns(meta, hasHistory ? undefined : []));
      entries.set(entry.id, { entry, metadata, turns: hasHistory ? undefined : [] });
    }
    const journal: CodexJournal = { version: 1, current: index.current, connection: index.connection, chats };
    validateJournal(journal);
    this.records = entries;
    this.liveFiles = seen;
    return journal;
  }

  load(): CodexJournal {
    this.loaded = false;
    this.cleanupPending = true;
    this.records.clear();
    this.liveFiles.clear();
    this.confirmedIndex = this.read(this.indexPath);
    this.confirmedLegacy = this.confirmedIndex === undefined ? this.read(this.legacy) : undefined;
    let journal: CodexJournal;
    if (this.confirmedIndex !== undefined) { journal = this.loadIndex(this.confirmedIndex); }
    else if (this.confirmedLegacy !== undefined) {
      journal = JSON.parse(this.confirmedLegacy) as CodexJournal;
      validateJournal(journal, true);
      for (const chat of journal.chats) { recoverInterrupted(chat.turns!); }
    } else {
      const fresh = newCodexChat();
      journal = { version: 1, current: fresh.id, chats: [fresh] };
    }
    this.loaded = true;
    this.cleanupVerifiedHistory();
    return journal;
  }

  async readTurns(id: string, current: () => boolean = (): boolean => true): Promise<CodexTurn[] | undefined> {
    if (!current()) { return undefined; }
    const chat = this.records.get(id);
    if (!this.loaded || !chat) { throw new Error('CodexHistoryUnavailable'); }
    const refs = chat.entry.turns;
    let turns: CodexTurn[];
    if (chat.turns) { turns = chat.turns.map(snapshotTurn); }
    else {
      turns = [];
      for (let offset = 0; offset < refs.length; offset += 8) {
        const page = await Promise.all(refs.slice(offset, offset + 8).map((ref: string): Promise<string> =>
          fs.readText(this.directory + '/' + ref + '.json')));
        if (!current()) { return undefined; }
        page.forEach((value: string, index: number): void => {
          const turn = JSON.parse(value) as CodexTurn;
          validateTurn(turn, offset + index);
          turns.push(turn);
        });
      }
    }
    const latest = this.records.get(id);
    if (!latest || latest.entry.turns !== refs) { throw new Error('CodexHistoryUnavailable'); }
    this.checkWritable();
    if (!latest.turns) { latest.turns = turns.map(snapshotTurn); }
    recoverInterrupted(turns);
    this.cleanupVerifiedHistory();
    return turns;
  }

  private remove(path: string): void {
    try { fs.unlinkSync(path); } catch (_) {}
  }

  private sweep(): void {
    let names: string[];
    try { names = fs.listFileSync(this.directory); } catch (_) { return; }
    for (const name of names) {
      const part = /^(.*)\.(json|tmp)$/.exec(name);
      if (part && recordId.test(part[1]) && (part[2] === 'tmp' || !this.liveFiles.has(part[1]))) {
        this.remove(this.directory + '/' + name);
      }
    }
  }

  private cleanupVerifiedHistory(): void {
    if (!this.cleanupPending) { return; }
    for (const chat of this.records.values()) { if (!chat.turns) { return; } }
    try { this.checkWritable(); } catch (_) { return; }
    this.sweep();
    if (this.confirmedIndex !== undefined) { this.remove(this.legacy); }
    this.cleanupPending = false;
  }

  private checkWritable(): void {
    if (!this.loaded || this.read(this.indexPath) !== this.confirmedIndex ||
      (this.confirmedIndex === undefined && this.read(this.legacy) !== this.confirmedLegacy)) {
      throw new Error('CodexHistoryUnavailable');
    }
  }

  private replace(path: string, text: string): void {
    const temporary = this.directory + '/' + util.generateRandomUUID(true) + '.tmp';
    const bytes = encoder.encodeInto(text);
    try {
      const file = fs.openSync(temporary, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.NOFOLLOW);
      try {
        for (let offset = 0; offset < bytes.length;) {
          const written = fs.writeSync(file.fd, bytes.buffer.slice(bytes.byteOffset + offset, bytes.byteOffset + bytes.length));
          if (written <= 0 || written > bytes.length - offset) { throw new Error('CodexHistoryUnavailable'); }
          offset += written;
        }
        fs.fsyncSync(file.fd);
      } finally { fs.closeSync(file); }
      fs.renameSync(temporary, path);
    } catch (error) {
      this.remove(temporary);
      throw error as Error;
    }
  }

  private stage(text: string, staged: string[]): string {
    const id = util.generateRandomUUID(true);
    this.replace(this.directory + '/' + id + '.json', text);
    staged.push(id);
    return id;
  }

  private stageChat(chat: CodexChat, staged: string[]): SavedChat {
    const previous = this.records.get(chat.id);
    if (!chat.turns && !previous) { throw new Error('CodexHistoryUnavailable'); }
    const metadata = JSON.stringify(chatMetadata(chat));
    const entry: HistoryEntry = { id: chat.id, metadata: previous?.metadata === metadata ? previous.entry.metadata : this.stage(metadata, staged),
      turns: [] };
    if (!chat.turns && previous) {
      entry.turns = previous.entry.turns;
      return { entry, metadata, turns: previous.turns };
    }
    const turns: CodexTurn[] = [];
    chat.turns?.forEach((turn: CodexTurn, index: number): void => {
      const saved = previous?.turns?.[index];
      if (saved && sameTurn(saved, turn)) {
        entry.turns.push(previous!.entry.turns[index]);
        turns.push(saved);
      } else {
        entry.turns.push(this.stage(JSON.stringify(turn), staged));
        turns.push(snapshotTurn(turn));
      }
    });
    return { entry, metadata, turns };
  }

  save(value: CodexJournal): void {
    validateJournal(value);
    this.checkWritable();
    if (this.confirmedIndex === undefined) { fs.mkdirSync(this.directory, true); }
    const staged: string[] = [];
    const records = new Map<string, SavedChat>();
    const live = new Set<string>();
    const index: HistoryIndex = { version: 2, current: value.current, connection: value.connection, chats: [] };
    try {
      for (const chat of value.chats) {
        const saved = this.stageChat(chat, staged);
        records.set(chat.id, saved);
        index.chats.push(saved.entry);
        live.add(saved.entry.metadata);
        for (const id of saved.entry.turns) { live.add(id); }
      }
      const text = JSON.stringify(index);
      // Publish all changed records in a single atomic index replacement.
      this.checkWritable();
      if (text !== this.confirmedIndex) { this.replace(this.indexPath, text); }
      this.confirmedIndex = text;
    } catch (error) {
      for (const id of staged) { this.remove(this.directory + '/' + id + '.json'); }
      throw error as Error;
    }
    for (const id of this.liveFiles) {
      if (!live.has(id)) { this.remove(this.directory + '/' + id + '.json'); }
    }
    if (this.confirmedLegacy !== undefined) { this.remove(this.legacy); this.confirmedLegacy = undefined; }
    this.records = records;
    this.liveFiles = live;
    this.cleanupVerifiedHistory();
  }
}
