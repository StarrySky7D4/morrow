import { util } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CodexConnection, CodexLink, CodexTurn, codexActions, validCodexConnection } from './CodexAssist';

export interface CodexChat { id: string; title: string; links: CodexLink[]; turns: CodexTurn[]; }
export interface CodexJournal { version: number; current: string; chats: CodexChat[]; connection?: CodexConnection; }

export function newCodexChat(): CodexChat {
  return { id: util.generateRandomUUID(true), title: '', links: [], turns: [] };
}

function validateLinks(links: CodexLink[]): boolean {
  return Array.isArray(links) && links.length <= 16 && links.every((link: CodexLink): boolean => !!link &&
    typeof link.id === 'string' && !!link.id && typeof link.title === 'string' && typeof link.source === 'string' && !!link.source) &&
    new Set<string>(links.map((link: CodexLink): string => link.id)).size === links.length;
}

function validateJournal(value: CodexJournal): void {
  if (!value || value.version !== 1 || !Array.isArray(value.chats) ||
    !value.chats.some((chat: CodexChat): boolean => chat?.id === value.current) ||
    new Set<string>(value.chats.map((chat: CodexChat): string => chat?.id)).size !== value.chats.length ||
    (value.connection && !validCodexConnection(value.connection))) { throw new Error('CodexHistoryUnavailable'); }
  for (const chat of value.chats) {
    if (!chat || typeof chat.id !== 'string' || !chat.id || typeof chat.title !== 'string' ||
      !validateLinks(chat.links) || !Array.isArray(chat.turns)) { throw new Error('CodexHistoryUnavailable'); }
    chat.turns.forEach((turn: CodexTurn, index: number): void => {
      if (!turn || turn.number !== index + 1 || typeof turn.question !== 'string' || typeof turn.answer !== 'string' ||
        typeof turn.error !== 'string' || !codexActions.includes(turn.action) || !validateLinks(turn.references) ||
        !['sending', 'complete', 'stopped', 'failed', 'interrupted'].includes(turn.state)) { throw new Error('CodexHistoryUnavailable'); }
    });
  }
}

export class CodexHistory {
  private readonly path: string;
  constructor(root: string) { this.path = root + '/codex-assist-v1.json'; }

  load(): CodexJournal {
    let raw: string;
    try { raw = fs.readTextSync(this.path); }
    catch (error) {
      if ((error as BusinessError).code !== 13900002) { throw error as Error; }
      const chat = newCodexChat();
      return { version: 1, current: chat.id, chats: [chat] };
    }
    const value = JSON.parse(raw) as CodexJournal;
    validateJournal(value);
    for (const chat of value.chats) {
      for (const turn of chat.turns) {
        if (turn.state === 'sending') { turn.state = 'interrupted'; turn.error = 'CodexUnconfirmedRequest'; }
      }
    }
    return value;
  }

  save(value: CodexJournal): void {
    validateJournal(value);
    const temporary = this.path + '.' + util.generateRandomUUID(true) + '.tmp';
    const bytes = new util.TextEncoder().encodeInto(JSON.stringify(value));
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
    } catch (error) {
      try { fs.unlinkSync(temporary); } catch (_) {}
      throw error as Error;
    }
  }
}
