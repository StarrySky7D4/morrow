import { util } from '@kit.ArkTS';
import { systemDateTime } from '@kit.BasicServicesKit';
import { workbench } from './Workbench';

export interface ReviewedCards {
  cards: string[];
  bookmark?: string;
}

interface ChangesWatchPackage {
  id: string;
  digest: string;
  revision: string;
}

export interface ChangesWatchSelection extends ChangesWatchPackage {
  reviewedChanges: ReviewedCards;
}

type BookmarkState = 'notSupplied' | 'current' | 'retained' | 'unavailable';
type WatchPhase = 'idle' | 'watching' | 'expired' | 'failed';

interface ChangesCheckpoint extends ChangesWatchPackage {
  bookmarkState: BookmarkState;
  pending: boolean;
  latest: string | null;
}

interface CheckpointReply { ok: boolean; plugin?: ChangesCheckpoint; }
interface CheckpointCommand { action: string; plugin: ChangesWatchSelection; }

const watchDurationMs = 60 * 60 * 1000;
const checkpointIntervalMs = 3000;
const encoder = new util.TextEncoder();

function validBookmark(bookmark: string): boolean {
  return /^01[0-9a-f]{144}$/.test(bookmark) && /[1-9a-f]/.test(bookmark.slice(2, 66)) &&
    /[1-9a-f]/.test(bookmark.slice(66, 82)) && /[1-9a-f]/.test(bookmark.slice(82));
}

export function reviewCards(rawCards: string, rawBookmark: string): ReviewedCards {
  const cards = rawCards.split(/\r\n|\r|\n/).map((id: string): string => id.trim())
    .filter((id: string): boolean => id.length > 0);
  if (!cards.length || cards.length > 32 || new Set(cards).size !== cards.length ||
    cards.some((id: string): boolean => /[\x00-\x1f\x7f-\x9f/\\:]/.test(id) || encoder.encodeInto(id).length > 256)) {
    throw new Error('ChangesCardsInvalid');
  }
  const bookmark = rawBookmark.trim().toLowerCase();
  if (bookmark && !validBookmark(bookmark)) { throw new Error('ChangesBookmarkInvalid'); }
  return { cards, bookmark: bookmark || undefined };
}

export class CardChangesWatchView {
  readonly phase: WatchPhase;
  readonly id: string;
  readonly digest: string;
  readonly cardIds: string;
  readonly pending?: boolean;
  readonly bookmarkState?: BookmarkState;
  readonly latest: string;

  constructor(phase: WatchPhase = 'idle', id: string = '', digest: string = '', cardIds: string = '',
    pending?: boolean, bookmarkState?: BookmarkState, latest: string = '') {
    this.phase = phase;
    this.id = id;
    this.digest = digest;
    this.cardIds = cardIds;
    this.pending = pending;
    this.bookmarkState = bookmarkState;
    this.latest = latest;
  }
}

export class CardChangesWatch {
  private readonly library: string;
  private foreground: boolean;
  private view = new CardChangesWatchView();
  private listeners: ((view: CardChangesWatchView) => void)[] = [];
  private selection?: ChangesWatchSelection;
  private wire = '';
  private timer = -1;
  private epoch = 0;
  private deadline = 0;
  private inFlight = false;
  private disposed = false;

  constructor(library: string, foreground: boolean) {
    this.library = library;
    this.foreground = foreground;
  }

  subscribe(listener: (view: CardChangesWatchView) => void): () => void {
    this.listeners.push(listener);
    listener(this.view);
    return (): void => {
      this.listeners = this.listeners.filter((item: (view: CardChangesWatchView) => void): boolean => item !== listener);
    };
  }

  start(selection: ChangesWatchSelection): boolean {
    if (this.disposed || !this.foreground || this.selection) { return false; }
    const reviewedChanges: ReviewedCards = {
      cards: selection.reviewedChanges.cards.slice(), bookmark: selection.reviewedChanges.bookmark
    };
    this.selection = { id: selection.id, digest: selection.digest, revision: selection.revision, reviewedChanges };
    const command: CheckpointCommand = { action: 'plugin_changes_checkpoint', plugin: this.selection };
    this.wire = JSON.stringify(command);
    this.epoch++;
    this.deadline = this.now() + watchDurationMs;
    this.publish(new CardChangesWatchView('watching', selection.id, selection.digest, reviewedChanges.cards.join('\n')));
    this.tick();
    return true;
  }

  setForeground(foreground: boolean): void {
    if (this.foreground === foreground) { return; }
    this.foreground = foreground;
    if (foreground) { this.tick(); } else { this.clearTimer(); }
  }

  stop(): void { this.finish('idle'); }

  dispose(): void {
    this.disposed = true;
    this.listeners = [];
    this.stop();
  }

  private now(): number { return systemDateTime.getUptime(systemDateTime.TimeType.STARTUP); }

  private clearTimer(): void {
    if (this.timer >= 0) { clearTimeout(this.timer); this.timer = -1; }
  }

  private publish(view: CardChangesWatchView): void {
    this.view = view;
    this.listeners.forEach((listener: (view: CardChangesWatchView) => void): void => listener(view));
  }

  private finish(phase: WatchPhase): void {
    this.epoch++;
    this.selection = undefined;
    this.wire = '';
    this.clearTimer();
    this.publish(phase === 'idle' ? new CardChangesWatchView() :
      new CardChangesWatchView(phase, this.view.id, this.view.digest, this.view.cardIds));
  }

  private tick(): void {
    this.clearTimer();
    if (!this.selection || !this.foreground) { return; }
    const remaining = this.deadline - this.now();
    if (remaining <= 0) { this.finish('expired'); return; }
    this.timer = setTimeout((): void => this.tick(), Math.min(remaining, checkpointIntervalMs));
    if (!this.inFlight) { this.check(this.epoch, this.selection, this.wire); }
  }

  private async check(epoch: number, selection: ChangesWatchSelection, wire: string): Promise<void> {
    this.inFlight = true;
    const current = (): boolean => epoch === this.epoch && this.foreground && this.now() < this.deadline;
    try {
      const response = JSON.parse(await workbench.sendRaw(wire, this.library, current)) as CheckpointReply;
      if (!current()) { return; }
      const progress = response.plugin;
      const bookmark = selection.reviewedChanges.bookmark;
      if (response.ok !== true || !progress || progress.id !== selection.id || progress.digest !== selection.digest ||
        progress.revision !== selection.revision || typeof progress.pending !== 'boolean' ||
        !(progress.latest === null || typeof progress.latest === 'string' && validBookmark(progress.latest)) ||
        !['notSupplied', 'current', 'retained', 'unavailable'].includes(progress.bookmarkState) ||
        (bookmark === undefined) !== (progress.bookmarkState === 'notSupplied') ||
        (progress.bookmarkState === 'current') !== (bookmark !== undefined && progress.latest === bookmark) ||
        progress.bookmarkState === 'retained' && !progress.latest) {
        this.finish('failed');
        return;
      }
      this.publish(new CardChangesWatchView('watching', selection.id, selection.digest, this.view.cardIds,
        progress.pending, progress.bookmarkState, progress.latest ?? ''));
    } catch (_) {
      if (current()) { this.finish('failed'); }
    } finally {
      this.inFlight = false;
    }
  }
}
