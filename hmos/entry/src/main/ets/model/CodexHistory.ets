import { util } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CodexConnection, CodexLink, CodexTurn, codexActions, validCodexConnection } from './CodexAssist';
import { CodexModelChoice, validCodexModelChoices } from './CodexModels';

export interface CodexChat {
  id: string; title: string; links: CodexLink[]; turns: CodexTurn[];
  archived?: boolean; draft?: string; action?: string; models?: CodexModelChoice[];
}
export interface CodexChatUpdate {
  title?: string; links?: CodexLink[]; turns?: CodexTurn[];
  archived?: boolean; draft?: string; action?: string; models?: CodexModelChoice[];
}
export interface CodexJournal { version: number; current: string; chats: CodexChat[]; connection?: CodexConnection; }
export type CodexSessionChange = 'archive' | 'restore' | 'delete';

export function newCodexChat(): CodexChat {
  return { id: util.generateRandomUUID(true), title: '', links: [], turns: [] };
}

export function updateCodexChat(chat: CodexChat, update: CodexChatUpdate): CodexChat {
  return { id: chat.id, title: update.title ?? chat.title, links: update.links ?? chat.links, turns: update.turns ?? chat.turns,
    archived: update.archived ?? chat.archived, draft: update.draft ?? chat.draft, action: update.action ?? chat.action,
    models: update.models ?? chat.models };
}

export function changeCodexSession(journal: CodexJournal, id: string, change: CodexSessionChange): CodexJournal | undefined {
  const target = journal.chats.find((chat: CodexChat): boolean => chat.id === id);
  if (!target || target.turns.some((turn: CodexTurn): boolean => turn.state === 'sending') ||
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

function validateJournal(value: CodexJournal): void {
  if (!value || value.version !== 1 || !Array.isArray(value.chats) ||
    !value.chats.some((chat: CodexChat): boolean => chat?.id === value.current && !chat?.archived) ||
    new Set<string>(value.chats.map((chat: CodexChat): string => chat?.id)).size !== value.chats.length ||
    (value.connection && !validCodexConnection(value.connection))) { throw new Error('CodexHistoryUnavailable'); }
  for (const chat of value.chats) {
    if (!chat || typeof chat.id !== 'string' || !chat.id || typeof chat.title !== 'string' ||
      (chat.archived !== undefined && typeof chat.archived !== 'boolean') ||
      (chat.draft !== undefined && typeof chat.draft !== 'string') ||
      (chat.action !== undefined && !codexActions.includes(chat.action)) ||
      !validCodexModelChoices(chat.models) || !validateLinks(chat.links) || !Array.isArray(chat.turns)) {
      throw new Error('CodexHistoryUnavailable');
    }
    chat.turns.forEach((turn: CodexTurn, index: number): void => {
      if (!turn || turn.number !== index + 1 || typeof turn.question !== 'string' || typeof turn.answer !== 'string' ||
        typeof turn.error !== 'string' || !codexActions.includes(turn.action) || !validateLinks(turn.references) ||
        !['sending', 'complete', 'stopped', 'failed', 'interrupted'].includes(turn.state)) { throw new Error('CodexHistoryUnavailable'); }
    });
  }
}

export class CodexHistory {
  private readonly path: string;
  private loaded: boolean = false;
  private confirmedText: string | undefined;
  constructor(root: string) { this.path = root + '/codex-assist-v1.json'; }

  private read(): string | undefined {
    try { return fs.readTextSync(this.path); }
    catch (error) {
      if ((error as BusinessError).code !== 13900002) { throw error as Error; }
      return undefined;
    }
  }

  load(): CodexJournal {
    this.loaded = false;
    const raw = this.read();
    if (raw === undefined) {
      const chat = newCodexChat();
      this.confirmedText = undefined;
      this.loaded = true;
      return { version: 1, current: chat.id, chats: [chat] };
    }
    const value = JSON.parse(raw) as CodexJournal;
    validateJournal(value);
    for (const chat of value.chats) {
      for (const turn of chat.turns) {
        if (turn.state === 'sending') { turn.state = 'interrupted'; turn.error = 'CodexUnconfirmedRequest'; }
      }
    }
    this.confirmedText = raw;
    this.loaded = true;
    return value;
  }

  save(value: CodexJournal): void {
    validateJournal(value);
    // A panel replaced by a new layout must not rewrite a newer session journal.
    if (!this.loaded || this.read() !== this.confirmedText) { throw new Error('CodexHistoryUnavailable'); }
    const temporary = this.path + '.' + util.generateRandomUUID(true) + '.tmp';
    const text = JSON.stringify(value);
    const bytes = new util.TextEncoder().encodeInto(text);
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
      fs.renameSync(temporary, this.path);
      this.confirmedText = text;
    } catch (error) {
      try { fs.unlinkSync(temporary); } catch (_) {}
      throw error as Error;
    }
  }
}
