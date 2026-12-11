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

export interface ChangesCheckpoint extends ChangesWatchPackage {
  bookmarkState: BookmarkState;
  pending: boolean;
  latest: string | null;
}

interface CheckpointReply { ok: boolean; plugin?: ChangesCheckpoint; }
interface CheckpointCommand { action: string; plugin: ChangesWatchSelection; }

interface PageRequest { pageSize: number; submission: string; }
interface PageSelection extends ChangesWatchSelection { changesPage: PageRequest; }
interface PageCommand { action: string; plugin: PageSelection; }
interface PageGuest { type: string; output: string; }
export interface ChangesPageReceipt extends ChangesWatchPackage {
  submission: string;
  offered: number;
  acknowledged: number;
  complete: boolean;
  pending: boolean;
  latest: string | null;
  guest: PageGuest | null;
}
interface PageReply { ok: boolean; effect: string; error: string; plugin?: ChangesPageReceipt; }
type PagePhase = 'idle' | 'running' | 'checking' | 'received' | 'verified' | 'rejected' | 'unknown';

export class CardChangesPageView {
  phase: PagePhase = 'idle';
  selection?: ChangesWatchSelection;
  receipt?: ChangesPageReceipt;
  checkpoint?: ChangesCheckpoint;
  problem: string = '';
}

const watchDurationMs = 60 * 60 * 1000;
const checkpointIntervalMs = 3000;
const encoder = new util.TextEncoder();

function validBookmark(bookmark: string): boolean {
  return /^01[0-9a-f]{144}$/.test(bookmark) && /[1-9a-f]/.test(bookmark.slice(2, 66)) &&
    /[1-9a-f]/.test(bookmark.slice(66, 82)) && /[1-9a-f]/.test(bookmark.slice(82));
}

function samePackage(left: ChangesWatchPackage, right: ChangesWatchPackage): boolean {
  return left.id === right.id && left.digest === right.digest && left.revision === right.revision;
}

function sameBookmarkedProgress(progress: ChangesCheckpoint, selection: ChangesWatchSelection): boolean {
  const bookmark = selection.reviewedChanges.bookmark;
  return samePackage(progress, selection) && typeof progress.pending === 'boolean' &&
    (progress.latest === null || typeof progress.latest === 'string' && validBookmark(progress.latest)) &&
    ['notSupplied', 'current', 'retained', 'unavailable'].includes(progress.bookmarkState) &&
    (bookmark === undefined) === (progress.bookmarkState === 'notSupplied') &&
    (progress.bookmarkState === 'current') === (bookmark !== undefined && progress.latest === bookmark) &&
    (progress.bookmarkState !== 'retained' || !!progress.latest);
}

function snapshot(selection: ChangesWatchSelection): ChangesWatchSelection {
  const reviewedChanges: ReviewedCards = {
    cards: selection.reviewedChanges.cards.slice(), bookmark: selection.reviewedChanges.bookmark
  };
  return { id: selection.id, digest: selection.digest, revision: selection.revision, reviewedChanges };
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
  readonly pages: CardChangesPages;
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
    this.pages = new CardChangesPages(library);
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
    this.selection = snapshot(selection);
    const command: CheckpointCommand = { action: 'plugin_changes_checkpoint', plugin: this.selection };
    this.wire = JSON.stringify(command);
    this.epoch++;
    this.deadline = this.now() + watchDurationMs;
    this.publish(new CardChangesWatchView('watching', selection.id, selection.digest, this.selection.reviewedChanges.cards.join('\n')));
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
    this.pages.dispose();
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
      if (response.ok !== true || !progress || !sameBookmarkedProgress(progress, selection)) {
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

export class CardChangesPages {
  private readonly library: string;
  private view = new CardChangesPageView();
  private listeners: ((view: CardChangesPageView) => void)[] = [];
  private disposed = false;

  constructor(library: string) { this.library = library; }

  subscribe(listener: (view: CardChangesPageView) => void): () => void {
    this.listeners.push(listener);
    listener(this.view);
    return (): void => {
      this.listeners = this.listeners.filter((value: (view: CardChangesPageView) => void): boolean => value !== listener);
    };
  }

  dispose(): void { this.disposed = true; this.listeners = []; }

  private publish(view: CardChangesPageView): void {
    if (this.disposed) { return; }
    this.view = view;
    this.listeners.forEach((listener: (view: CardChangesPageView) => void): void => listener(view));
  }

  private available(): boolean { return !this.disposed && this.view.phase !== 'running' && this.view.phase !== 'checking'; }

  async run(selection: ChangesWatchSelection, pageSize: number, canAdmit: () => boolean): Promise<void> {
    const unresolved = this.view.phase === 'unknown' && this.view.selection?.id === selection.id &&
      this.view.selection?.digest === selection.digest;
    if (!this.available() || unresolved || !canAdmit()) { return; }
    const original = snapshot(selection);
    const submission = util.generateRandomUUID(true).replace(/-/g, '').toLowerCase();
    const plugin: PageSelection = { id: original.id, digest: original.digest, revision: original.revision,
      reviewedChanges: original.reviewedChanges, changesPage: { pageSize, submission } };
    const command: PageCommand = { action: 'plugin_changes_run_page', plugin };
    const running = new CardChangesPageView();
    running.phase = 'running';
    running.selection = original;
    this.publish(running);
    const next = new CardChangesPageView();
    next.selection = original;
    let admitted = false;
    try {
      const reply = JSON.parse(await workbench.sendRaw(JSON.stringify(command), this.library, (): boolean => {
        admitted = !this.disposed && canAdmit();
        return admitted;
      })) as PageReply;
      const result = reply.plugin;
      if (reply.ok === true && result && samePackage(original, result) && result.submission === submission &&
        Number.isInteger(result.offered) && result.offered >= 0 && result.offered <= pageSize &&
        Number.isInteger(result.acknowledged) && result.acknowledged >= 0 && result.acknowledged <= result.offered &&
        typeof result.complete === 'boolean' && (!result.complete || result.acknowledged === result.offered && !!result.guest) &&
        typeof result.pending === 'boolean' &&
        (result.latest === null ? result.acknowledged === 0 : typeof result.latest === 'string' && validBookmark(result.latest)) &&
        reply.effect === (result.acknowledged > 0 ? 'committed' : 'not_committed')) {
        next.phase = 'received';
        next.receipt = result;
      } else if (reply.ok === false && reply.effect === 'not_committed') {
        next.phase = 'rejected';
        next.problem = reply.error;
      } else {
        next.phase = 'unknown';
      }
    } catch (_) {
      next.phase = admitted ? 'unknown' : 'rejected';
    }
    this.publish(next);
  }

  async check(selection: ChangesWatchSelection, canAdmit: () => boolean): Promise<void> {
    if (!this.available() || !canAdmit()) { return; }
    const previous = this.view;
    const original = snapshot(selection);
    if (previous.phase === 'unknown' && previous.selection?.id === original.id && previous.selection?.digest === original.digest) {
      original.reviewedChanges = previous.selection.reviewedChanges;
    }
    const checking = new CardChangesPageView();
    checking.phase = 'checking';
    checking.selection = original;
    this.publish(checking);
    try {
      const command: CheckpointCommand = { action: 'plugin_changes_checkpoint', plugin: original };
      const reply = JSON.parse(await workbench.sendRaw(JSON.stringify(command), this.library,
        (): boolean => !this.disposed && canAdmit())) as CheckpointReply;
      if (reply.ok !== true || !reply.plugin || !sameBookmarkedProgress(reply.plugin, original)) {
        throw new Error('ChangesCheckpointChanged');
      }
      const verified = new CardChangesPageView();
      verified.phase = 'verified';
      verified.selection = original;
      verified.checkpoint = reply.plugin;
      this.publish(verified);
    } catch (_) {
      const failed = new CardChangesPageView();
      failed.selection = original;
      failed.phase = previous.phase === 'unknown' ? 'unknown' : 'rejected';
      failed.problem = 'ChangesCheckpointChanged';
      this.publish(failed);
    }
  }
}
