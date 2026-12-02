import type { CardView, Reply } from './Workbench';

export const WORKSPACE_CARD_LIMIT: number = 10000;
const PAGE_ROWS: number = 32;

export interface WorkspaceProjection {
  kind: string;
  token?: string;
  index?: number;
  done?: boolean;
}
interface WorkspaceRead {
  token: string;
  index: number;
}
interface WorkspaceCommand {
  action: string;
  workspace: WorkspaceRead;
}

// The Rust store cursor orders by UTF-8. Code-point comparison also preserves
// that order for supplementary characters where UTF-16 string order differs.
function precedes(left: string, right: string): boolean {
  let offset = 0;
  while (offset < left.length && offset < right.length) {
    const a = left.codePointAt(offset)!;
    const b = right.codePointAt(offset)!;
    if (a !== b) { return a < b; }
    offset += a > 0xFFFF ? 2 : 1;
  }
  return left.length < right.length;
}

export async function readWorkspace(token: string, request: (serialized: string) => Promise<Reply>): Promise<Reply> {
  const cards: CardView[] = [];
  let previous: string = '';
  let complete = false;
  let index = 0;
  try {
    for (; index <= WORKSPACE_CARD_LIMIT; index++) {
      const command: WorkspaceCommand = { action: 'workspace_page', workspace: { token, index } };
      const reply = await request(JSON.stringify(command));
      if (!reply.ok) { return reply; }
      const part = reply.workspace;
      if (part?.kind !== 'page' || part.token !== token || part.index !== index || typeof part.done !== 'boolean' ||
        !Array.isArray(reply.cards) || reply.cards.length > PAGE_ROWS || (!part.done && reply.cards.length === 0) ||
        cards.length + reply.cards.length > WORKSPACE_CARD_LIMIT) {
        throw new Error('工作台分页回执不完整，请重新读取。');
      }
      for (const card of reply.cards) {
        if (typeof card.id !== 'string' || !card.id || (previous !== '' && !precedes(previous, card.id))) {
          throw new Error('工作台分页卡片身份不一致，请重新读取。');
        }
        previous = card.id;
        cards.push(card);
      }
      if (part.done) {
        complete = true;
        reply.cards = cards;
        reply.workspace = undefined;
        return reply;
      }
    }
    throw new Error('工作台分页未收到结束回执，请重新读取。');
  } finally {
    if (!complete) {
      const command: WorkspaceCommand = { action: 'workspace_cancel', workspace: { token, index } };
      // Keep the original read error. A subsequent initial page can replace a
      // cursor whose cancellation acknowledgement was lost.
      try { await request(JSON.stringify(command)); } catch (_) {}
    }
  }
}

export function mergeWorkspaceCard(cards: CardView[], card: CardView): CardView[] {
  const position = cards.findIndex((item: CardView): boolean => item.id === card.id || precedes(card.id, item.id));
  if (position < 0) { return [...cards, card]; }
  const old = cards[position];
  if (old.id === card.id) {
    const before = old.revision;
    const after = card.revision;
    if (before.length > after.length || (before.length === after.length && before > after)) { return cards; }
    if (before === after) {
      if (old.source !== card.source) { throw new Error('同一修订的卡片来源不一致，请重新读取。'); }
      return cards;
    }
  }
  const next = cards.slice();
  next.splice(position, old.id === card.id ? 1 : 0, card);
  return next;
}
