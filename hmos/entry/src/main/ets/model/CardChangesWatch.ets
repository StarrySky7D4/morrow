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
interface WaitStartSelection extends PageSelection { changesWaitMs: number; }
interface WaitStartCommand { action: string; plugin: WaitStartSelection; }
interface WaitKey { changesSubmission: string; }
interface WaitCommand { action: string; plugin: WaitKey; }
interface WaitReply { ok: boolean; error: string; plugin?: WaitStatus; }
interface WaitStatus { submission: string; phase: string; }
interface PageGuest { type: string; output: string; }
export interface ChangesPageReceipt extends ChangesWatchPackage {
  submission: string;
  offered: number;
  acknowledged: number;
  complete: boolean;
  stopped: boolean;
  pending: boolean;
  latest: string | null;
  guest: PageGuest | null;
}
interface PageReply { ok: boolean; effect: string; error: string; plugin?: ChangesPageReceipt; }
interface NativeRequestError { code?: string; }
type PagePhase = 'idle' | 'running' | 'stopping' | 'stopped' | 'checking' | 'received' | 'verified' | 'rejected' | 'unknown' |
  'waitStarting' | 'waiting' | 'waitUnknown' | 'cancelled' | 'expired' | 'changed' | 'unconfirmed';

export class CardChangesPageView {
  phase: PagePhase = 'idle';
  selection?: ChangesWatchSelection;
  receipt?: ChangesPageReceipt;
  checkpoint?: ChangesCheckpoint;
  problem: string = '';
}

const watchDurationMs = 60 * 60 * 1000;
const checkpointIntervalMs = 3000;
const waitIntervalMs = 350;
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
  readonly revision: string;
  readonly pending?: boolean;
  readonly bookmarkState?: BookmarkState;
  readonly latest: string;

  constructor(phase: WatchPhase = 'idle', id: string = '', digest: string = '', cardIds: string = '',
    revision: string = '', pending?: boolean, bookmarkState?: BookmarkState, latest: string = '') {
    this.phase = phase;
    this.id = id;
    this.digest = digest;
    this.cardIds = cardIds;
    this.revision = revision;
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
    this.pages = new CardChangesPages(library, foreground);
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
    this.publish(new CardChangesWatchView('watching', selection.id, selection.digest,
      this.selection.reviewedChanges.cards.join('\n'), selection.revision));
    this.tick();
    return true;
  }

  setForeground(foreground: boolean): void {
    if (this.foreground === foreground) { return; }
    this.foreground = foreground;
    this.pages.setForeground(foreground);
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
      new CardChangesWatchView(phase, this.view.id, this.view.digest, this.view.cardIds, this.view.revision));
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
      this.publish(new CardChangesWatchView('watching', selection.id, selection.digest, this.view.cardIds, selection.revision,
        progress.pending, progress.bookmarkState, progress.latest ?? ''));
    } catch (_) {
      if (current()) { this.finish('failed'); }
    } finally {
      this.inFlight = false;
    }
  }
}

class PendingChangesWait {
  readonly selection: ChangesWatchSelection;
  readonly submission: string;
  readonly pageSize: number;
  startAdmitted = false;
  cancelling = false;
  inFlight = false;

  constructor(selection: ChangesWatchSelection, submission: string, pageSize: number) {
    this.selection = selection;
    this.submission = submission;
    this.pageSize = pageSize;
  }
}

class RunningChangesPage {
  readonly selection: ChangesWatchSelection;
  readonly submission: string;
  admitted = false;
  stopRequested = false;

  constructor(selection: ChangesWatchSelection, submission: string) {
    this.selection = selection;
    this.submission = submission;
  }
}

export class CardChangesPages {
  private readonly library: string;
  private foreground: boolean;
  private view = new CardChangesPageView();
  private listeners: ((view: CardChangesPageView) => void)[] = [];
  private disposed = false;
  private wait?: PendingChangesWait;
  private running?: RunningChangesPage;
  private waitEpoch = 0;
  private waitTimer = -1;

  constructor(library: string, foreground: boolean) {
    this.library = library;
    this.foreground = foreground;
  }

  subscribe(listener: (view: CardChangesPageView) => void): () => void {
    this.listeners.push(listener);
    listener(this.view);
    return (): void => {
      this.listeners = this.listeners.filter((value: (view: CardChangesPageView) => void): boolean => value !== listener);
    };
  }

  dispose(): void {
    const wait = this.wait;
    this.disposed = true;
    this.listeners = [];
    this.stop();
    this.wait = undefined;
    this.clearWaitTimer();
    if (wait?.startAdmitted) {
      workbench.sendRaw(this.waitWire('plugin_changes_wait_cancel', wait), this.library).catch((): void => {});
    }
  }

  setForeground(foreground: boolean): void {
    this.foreground = foreground;
    if (!foreground) {
      this.clearWaitTimer();
    } else if (this.view.phase === 'waiting') {
      this.checkWait();
    }
  }

  private publish(view: CardChangesPageView): void {
    if (this.disposed) { return; }
    this.view = view;
    this.listeners.forEach((listener: (view: CardChangesPageView) => void): void => listener(view));
  }

  private available(): boolean {
    return !this.disposed && this.foreground && !this.wait && !this.running && this.view.phase !== 'checking';
  }

  async run(selection: ChangesWatchSelection, pageSize: number, canAdmit: () => boolean): Promise<void> {
    if (!this.available() || this.view.phase === 'unknown' || !canAdmit()) { return; }
    const original = snapshot(selection);
    const submission = util.generateRandomUUID(true).replace(/-/g, '').toLowerCase();
    const plugin: PageSelection = { id: original.id, digest: original.digest, revision: original.revision,
      reviewedChanges: original.reviewedChanges, changesPage: { pageSize, submission } };
    const command: PageCommand = { action: 'plugin_changes_run_page', plugin };
    await this.receivePage(JSON.stringify(command), original, submission, pageSize, canAdmit);
  }

  stop(): void {
    const running = this.running;
    if (!running || running.stopRequested) { return; }
    if (running.admitted) {
      try {
        if (!workbench.stopChangesPage(this.library, running.submission)) { return; }
      } catch (_) { return; }
    }
    running.stopRequested = true;
    this.showPhase('stopping', running.selection);
  }

  private showPhase(phase: PagePhase, selection: ChangesWatchSelection, problem: string = ''): void {
    const view = new CardChangesPageView();
    view.phase = phase;
    view.selection = selection;
    view.problem = problem;
    this.publish(view);
  }

  private async receivePage(wire: string, original: ChangesWatchSelection, submission: string, pageSize: number,
    canAdmit: () => boolean, wait?: PendingChangesWait): Promise<void> {
    const next = new CardChangesPageView();
    next.selection = original;
    const running = new RunningChangesPage(original, submission);
    if (!wait) {
      this.running = running;
      this.showPhase('running', original);
    }
    try {
      const reply = JSON.parse(await workbench.sendChangesPage(wire, this.library, submission,
        (): boolean => !this.disposed && this.foreground && !running.stopRequested && canAdmit(),
        (): void => {
          running.admitted = true;
          if (wait) {
            this.wait = undefined;
            this.running = running;
            this.showPhase('running', original);
          }
        })) as PageReply;
      const result = reply.plugin;
      if (reply.ok === true && result && samePackage(original, result) && result.submission === submission &&
        Number.isInteger(result.offered) && result.offered >= 0 && result.offered <= pageSize &&
        Number.isInteger(result.acknowledged) && result.acknowledged >= 0 && result.acknowledged <= result.offered &&
        typeof result.stopped === 'boolean' && typeof result.complete === 'boolean' &&
        (!result.complete || !result.stopped && result.acknowledged === result.offered && !!result.guest) &&
        typeof result.pending === 'boolean' &&
        (result.latest === null ? result.acknowledged === 0 : typeof result.latest === 'string' && validBookmark(result.latest)) &&
        reply.effect === (result.acknowledged > 0 ? 'committed' : 'not_committed')) {
        next.phase = result.stopped ? 'stopped' : 'received';
        next.receipt = result;
      } else if (reply.ok === false && reply.effect === 'not_committed') {
        next.phase = reply.error === 'PluginChangesPageStopped' ? 'stopped' : 'rejected';
        next.problem = reply.error;
      } else {
        next.phase = 'unknown';
      }
    } catch (error) {
      const notStarted = (error as NativeRequestError)?.code === 'NATIVE_NOT_STARTED';
      if (wait && notStarted) {
        // The native queue can fail before returning or reject its promise without ever claiming the wait.
        if (this.disposed || wait.cancelling || (this.wait !== wait && this.running !== running)) { return; }
        this.running = undefined;
        this.wait = wait;
        wait.inFlight = false;
        this.showPhase('waitUnknown', wait.selection);
        if (running.stopRequested) { this.checkWait(true); }
        return;
      }
      next.phase = running.admitted && !notStarted ? 'unknown' : running.stopRequested ? 'stopped' : 'rejected';
    }
    if (wait && !running.admitted) {
      if (this.wait === wait && !wait.cancelling) {
        wait.inFlight = false;
        this.scheduleWait(wait);
      }
      return;
    }
    if (this.running === running) { this.running = undefined; }
    this.publish(next);
  }

  async startWait(selection: ChangesWatchSelection, pageSize: number, waitMs: number, canAdmit: () => boolean): Promise<void> {
    if (!this.available() || this.view.phase === 'unknown' || !canAdmit()) { return; }
    const original = snapshot(selection);
    const key = util.generateRandomUUID(true).replace(/-/g, '').toLowerCase();
    const wait = new PendingChangesWait(original, key, pageSize);
    const plugin: WaitStartSelection = { id: original.id, digest: original.digest, revision: original.revision,
      reviewedChanges: original.reviewedChanges, changesPage: { pageSize, submission: key }, changesWaitMs: waitMs };
    const command: WaitStartCommand = { action: 'plugin_changes_wait_start', plugin };
    this.wait = wait;
    this.showPhase('waitStarting', original);
    await this.waitExchange(wait, JSON.stringify(command), (): boolean => {
      wait.startAdmitted = this.foreground && canAdmit();
      return wait.startAdmitted;
    });
  }

  checkWait(cancel: boolean = false): void {
    const wait = this.wait;
    if (!wait || this.disposed || (!cancel && (wait.inFlight || !this.foreground))) { return; }
    if (cancel) {
      wait.cancelling = true;
      if (!wait.startAdmitted) {
        this.clearWaitTimer();
        this.wait = undefined;
        this.showPhase('cancelled', wait.selection);
        return;
      }
    }
    const action = wait.cancelling ? 'plugin_changes_wait_cancel' : 'plugin_changes_wait_status';
    this.waitExchange(wait, this.waitWire(action, wait), (): boolean => wait.cancelling || this.foreground);
  }

  private waitWire(action: string, wait: PendingChangesWait): string {
    const command: WaitCommand = { action, plugin: { changesSubmission: wait.submission } };
    return JSON.stringify(command);
  }

  private clearWaitTimer(): void {
    if (this.waitTimer >= 0) { clearTimeout(this.waitTimer); this.waitTimer = -1; }
  }

  private scheduleWait(wait: PendingChangesWait): void {
    if (!this.disposed && this.foreground && this.wait === wait && !wait.cancelling) {
      this.waitTimer = setTimeout((): void => this.checkWait(), waitIntervalMs);
    }
  }

  private async waitExchange(wait: PendingChangesWait, wire: string, canAdmit: () => boolean): Promise<void> {
    this.clearWaitTimer();
    wait.inFlight = true;
    const epoch = ++this.waitEpoch;
    const current = (): boolean => !this.disposed && this.wait === wait && this.waitEpoch === epoch;
    let admitted = false;
    try {
      const reply = JSON.parse(await workbench.sendRaw(wire, this.library, (): boolean => {
        admitted = current() && canAdmit();
        return admitted;
      })) as WaitReply;
      if (!current()) { return; }
      wait.inFlight = false;
      const status = reply.plugin;
      if (reply.ok === false && this.view.phase === 'waitStarting' && !wait.cancelling) {
        this.wait = undefined;
        this.showPhase('rejected', wait.selection, reply.error);
      } else if (reply.ok !== true || status?.submission !== wait.submission) {
        this.showPhase('waitUnknown', wait.selection);
      } else if (status.phase === 'waiting' || status.phase === 'available') {
        if (wait.cancelling) {
          this.showPhase('waitUnknown', wait.selection);
          return;
        }
        this.showPhase('waiting', wait.selection);
        if (status.phase === 'available' && this.foreground) {
          wait.inFlight = true;
          this.receivePage(this.waitWire('plugin_changes_wait_claim', wait), wait.selection, wait.submission,
            wait.pageSize, (): boolean => current() && !wait.cancelling, wait);
        } else {
          this.scheduleWait(wait);
        }
      } else {
        this.finishWait(wait, status.phase);
      }
    } catch (_) {
      if (!current()) { return; }
      wait.inFlight = false;
      const pausedBeforePoll = !admitted && !wait.cancelling && !this.foreground && this.view.phase === 'waiting';
      if (!wait.startAdmitted) {
        this.wait = undefined;
        this.showPhase('rejected', wait.selection);
      } else if (!pausedBeforePoll) {
        this.showPhase('waitUnknown', wait.selection);
      }
    }
  }

  private finishWait(wait: PendingChangesWait, phase: string): void {
    if (phase === 'cancelled' || phase === 'expired' || phase === 'changed' || phase === 'unconfirmed' || phase === 'claimed') {
      this.wait = undefined;
      this.showPhase(phase === 'claimed' ? 'unknown' : phase, wait.selection);
    } else {
      this.showPhase('waitUnknown', wait.selection);
    }
  }

  clearCheckpoint(id: string, digest: string): void {
    const selection = this.view.selection;
    if (this.view.phase === 'verified' && selection?.id === id && selection.digest === digest) {
      this.publish(new CardChangesPageView());
    }
  }

  async check(selection: ChangesWatchSelection, canAdmit: () => boolean): Promise<void> {
    if (!this.available() || !canAdmit()) { return; }
    const previous = this.view;
    const original = snapshot(selection);
    if (previous.phase === 'unknown') {
      if (!previous.selection || previous.selection.id !== original.id || previous.selection.digest !== original.digest) { return; }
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
      failed.selection = previous.phase === 'unknown' ? previous.selection : original;
      failed.phase = previous.phase === 'unknown' ? 'unknown' : 'rejected';
      failed.problem = 'ChangesCheckpointChanged';
      this.publish(failed);
    }
  }
}
