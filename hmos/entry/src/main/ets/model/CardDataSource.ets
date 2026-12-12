import { CardView } from './Workbench';

export const favoriteSwapMs: number = 220;

// The card body is replaced on revision changes. Carry only the visual
// transition across that boundary, never an old card or its event handlers.
export class FavoriteSwap {
  private revision: string;
  private readonly changedAt: number = Date.now();
  constructor(revision: string) { this.revision = revision; }
  cancel(): void { this.revision = ''; }
  claim(revision: string): boolean {
    if (!this.revision || this.revision !== revision) { return false; }
    this.cancel();
    const age = Date.now() - this.changedAt;
    return age >= 0 && age < favoriteSwapMs;
  }
}

@Observed
export class WorkspaceCard {
  key: string;
  card: CardView;
  index: number;
  favoriteSwap?: FavoriteSwap;
  constructor(page: string, card: CardView, index: number) {
    this.key = page + ':' + card.id;
    this.card = card;
    this.index = index;
  }
}

// UI virtualization only. The Rust query limit and authorization are unchanged.
export class CardDataSource implements IDataSource {
  private items: WorkspaceCard[] = [];
  private byKey: Map<string, WorkspaceCard> = new Map();
  private listeners: DataChangeListener[] = [];
  totalCount(): number { return this.items.length; }
  getData(index: number): WorkspaceCard { return this.items[index]; }
  indexOf(page: string, id: string): number { return this.byKey.get(page + ':' + id)?.index ?? -1; }
  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) { this.listeners.push(listener); }
  }
  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners = this.listeners.filter((entry: DataChangeListener) => entry !== listener);
  }
  replace(page: string, cards: CardView[], visible?: Map<string, WorkspaceCard>): void {
    const oldRevisions: Map<string, string> = new Map();
    const oldKeys = this.items.map((item: WorkspaceCard) => item.key);
    const reordered = cards.length !== oldKeys.length ||
      cards.some((card: CardView, index: number) => page + ':' + card.id !== oldKeys[index]);
    const nextByKey: Map<string, WorkspaceCard> = new Map();
    this.items.forEach((item: WorkspaceCard) => {
      oldRevisions.set(item.key, item.card.revision);
      if (reordered || visible?.get(item.key) !== item) { item.favoriteSwap?.cancel(); }
    });
    const next = cards.map((card: CardView, index: number): WorkspaceCard => {
      const item = this.byKey.get(page + ':' + card.id) ?? new WorkspaceCard(page, card, index);
      if (item.card.revision !== card.revision) {
        item.favoriteSwap?.cancel();
        const changed = page === '概览' && item.card.favorite !== card.favorite;
        item.favoriteSwap = changed && !reordered && visible?.get(item.key) === item ? new FavoriteSwap(card.revision) : undefined;
        item.card = card;
      }
      if (item.index !== index) { item.index = index; }
      nextByKey.set(item.key, item);
      return item;
    });
    this.items = next;
    this.byKey = nextByKey;
    if (reordered) { this.listeners.forEach((listener: DataChangeListener) => listener.onDataReloaded()); }
    // Reload retains keyed nodes but the native layout also caches sizes by
    // position. Invalidate moved indexes as well as changed content, otherwise
    // mixed-height cards can overlap after sorting/filtering.
    next.forEach((item: WorkspaceCard, index: number) => {
      if (oldKeys[index] !== item.key || (oldRevisions.has(item.key) && oldRevisions.get(item.key) !== item.card.revision)) {
        this.listeners.forEach((listener: DataChangeListener) => listener.onDataChange(index));
      }
    });
  }
}
