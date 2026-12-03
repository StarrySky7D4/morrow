import { CardView, Command, Reply } from './Workbench';

export interface CardDeletion {
  id: string;
  source: string;
  title: string;
  deletedAt: string;
}

export function deletionUndoRemaining(deletedAt: string, now: number): number {
  const timestamp = Number(deletedAt);
  if (!/^(0|[1-9][0-9]*)$/.test(deletedAt) || !Number.isSafeInteger(timestamp) ||
    !Number.isSafeInteger(now) || now < timestamp) { return 0; }
  return Math.max(0, 8000 - (now - timestamp));
}

export function confirmedCardDeletion(command: Command, reply: Reply): CardDeletion | undefined {
  if (command.action !== 'delete' || !command.id || !command.source || !command.operation ||
    !reply.ok || reply.effect !== 'committed' || !reply.receipt_revision || !Array.isArray(reply.cards)) { return undefined; }
  const targets = reply.cards.filter((card: CardView): boolean => card?.id === command.id);
  const card = targets[0];
  if (targets.length !== 1 || card.deleted !== true || card.revision !== reply.receipt_revision ||
    !card.source || card.source === command.source || card.deleted_at !== command.now_ms ||
    typeof card.title !== 'string') { return undefined; }
  return { id: card.id, source: card.source, title: card.title, deletedAt: card.deleted_at };
}
