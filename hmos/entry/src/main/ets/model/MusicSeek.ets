// A preview is UI state, never an AVPlayer position acknowledgement. Only one
// policy/transport command may run at a time, even when a new drag takes over.
export interface MusicSeekHooks {
  target: () => string;
  changed: () => void;
  apply: (token: string, positionMs: number, current: () => boolean) => Promise<void>;
}

class SeekGesture {
  token: string;
  positionMs: number = 0;
  submittedMs: number = -1;
  committed: boolean = false;
  constructor(token: string) { this.token = token; }
}

export class MusicSeek {
  private readonly hooks: MusicSeekHooks;
  private gesture: SeekGesture | undefined = undefined;
  private timer: number = -1;
  private busy: boolean = false;

  constructor(hooks: MusicSeekHooks) { this.hooks = hooks; }

  applying(): boolean { return this.busy; }
  token(): string {
    const active = this.gesture;
    return active && active.token === this.hooks.target() ? active.token : '';
  }
  positionMs(): number { return this.gesture?.positionMs ?? 0; }

  input(token: string, positionMs: number, commit: boolean): void {
    const value = Math.round(positionMs);
    if (!token || !Number.isSafeInteger(value) || positionMs < 0 || this.hooks.target() !== token) { return; }
    if (!this.gesture || this.gesture.token !== token || (this.gesture.committed && !commit)) {
      this.clearTimer();
      this.gesture = new SeekGesture(token);
    }
    this.gesture.positionMs = value;
    this.gesture.committed = commit;
    if (commit) { this.clearTimer(); }
    this.hooks.changed();
    this.schedule();
  }

  cancel(token?: string): void {
    if (!this.gesture || (token !== undefined && this.gesture.token !== token)) { return; }
    this.clearTimer();
    this.gesture = undefined;
    this.hooks.changed();
  }

  private clearTimer(): void {
    if (this.timer !== -1) { clearTimeout(this.timer); this.timer = -1; }
  }

  private schedule(): void {
    const active = this.gesture;
    if (!active || this.busy || this.timer !== -1) { return; }
    if (active.token !== this.hooks.target()) { this.cancel(); return; }
    if (active.submittedMs === active.positionMs) {
      // Keep the thumb and clock at the held position across playback ticks.
      if (active.committed) { this.cancel(); }
      return;
    }
    if (active.committed) { this.dispatch(active); return; }
    // Throttle from the first movement, not the last. Continuous drags must
    // keep reaching the player, and a tap or key event should never wait.
    this.timer = setTimeout((): void => {
      if (this.gesture !== active || active.committed) { return; }
      this.timer = -1;
      this.dispatch(active);
    }, 80);
  }

  private async dispatch(active: SeekGesture): Promise<void> {
    if (active.token !== this.hooks.target()) { this.cancel(); return; }
    const value = active.positionMs;
    // Motion within this sampling interval may have returned to the same spot.
    if (value === active.submittedMs) { return; }
    this.busy = true;
    let live = true;
    try {
      await this.hooks.apply(active.token, value, (): boolean => {
        // A slow policy may finish during continuous motion. Let that sample
        // through unless release has already selected a different final value.
        return live && this.gesture === active && this.hooks.target() === active.token &&
          (!active.committed || active.positionMs === value);
      });
      active.submittedMs = value;
    } catch (_) {
      if (this.gesture === active) { this.cancel(); }
    } finally {
      live = false;
      this.busy = false;
      this.schedule();
    }
  }
}
