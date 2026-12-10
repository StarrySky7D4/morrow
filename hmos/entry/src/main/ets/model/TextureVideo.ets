import { ResolvedTexture } from './TextureSource';

export interface TextureVideoPlayer {
  open(): Promise<void>;
  cancelOpen?(): void;
  hasAudio(): boolean;
  isPlaying(): boolean;
  setVolume(value: number): Promise<void>;
  play(): Promise<void>;
  pause(): Promise<void>;
  release(): Promise<void>;
}

export interface TextureVideoEvents {
  changed: () => void;
  size: (width: number, height: number) => void;
  frame: () => void;
  failed: () => void;
}

export interface TextureVideoHooks {
  create: (source: ResolvedTexture, surface: string, events: TextureVideoEvents) => TextureVideoPlayer;
  beforeSound: () => Promise<void>;
  changed: () => void;
}

export class TextureVideoView {
  token: number = 0;
  ready: boolean = false;
  frame: boolean = false;
  playing: boolean = false;
  aspectRatio: number = 0;
  hasAudio: boolean = false;
  sound: boolean = false;
  audible: boolean = false;
  busy: boolean = false;
  failed: boolean = false;
  soundError: boolean = false;
}

class TextureVideoSession {
  token: number;
  surface: string;
  player: TextureVideoPlayer;
  ready: boolean = false;
  frame: boolean = false;
  aspectRatio: number = 0;
  faulty: boolean = false;
  volume: number = -1;
  mayOutput: boolean = false;
  constructor(token: number, surface: string, player: TextureVideoPlayer) {
    this.token = token; this.surface = surface; this.player = player;
  }
}

export class TextureVideo {
  private hooks: TextureVideoHooks;
  private source: ResolvedTexture | undefined;
  private surface: string = '';
  private playing: boolean = false;
  // Like Windows, sound is an opt-in for this page session.
  private sound: boolean = false;
  private session: TextureVideoSession | undefined;
  private busy: boolean = false;
  private failed: boolean = false;
  private soundError: boolean = false;
  private revision: number = 0;
  private work: Promise<void> = Promise.resolve();

  constructor(hooks: TextureVideoHooks) { this.hooks = hooks; }

  use(source?: ResolvedTexture): void {
    const video = source?.kind === 'video' ? source : undefined;
    if (this.source?.token === video?.token) { return; }
    this.source = video; this.surface = ''; this.failed = false; this.soundError = false;
    this.cancelRetiredOpen();
    this.schedule();
  }

  setSurface(token: number, id: string): void {
    if (this.source?.token !== token || !id || this.surface === id) { return; }
    this.surface = id;
    this.cancelRetiredOpen();
    this.schedule();
  }

  clearSurface(token: number, id: string): void {
    if (this.source?.token !== token || this.surface !== id) { return; }
    this.surface = '';
    this.cancelRetiredOpen();
    this.schedule();
  }

  setPlaying(value: boolean): void {
    if (this.playing === value) { return; }
    this.playing = value; this.schedule();
  }

  setSound(value: boolean): void {
    if (this.sound === value || (value && !this.view().hasAudio)) { return; }
    this.sound = value; this.soundError = false; this.schedule();
  }

  retry(): void {
    this.failed = false; this.soundError = false; this.schedule();
  }

  private current(session: TextureVideoSession): boolean {
    return session.token === this.source?.token && session.surface === this.surface;
  }

  private cancelRetiredOpen(): void {
    const session = this.session;
    if (session && !session.ready && !session.faulty && !this.current(session)) {
      session.faulty = true;
      session.player.cancelOpen?.();
    }
  }

  blocksAudio(): boolean {
    const session = this.session;
    return !!session && (session.mayOutput ||
      (this.current(session) && session.ready && this.playing && this.sound && session.player.hasAudio()));
  }

  view(): TextureVideoView {
    const view = new TextureVideoView(), session = this.session;
    view.token = this.source?.token ?? 0;
    view.busy = this.busy; view.sound = this.sound; view.failed = this.failed; view.soundError = this.soundError;
    view.audible = !!session && session.volume === 1 && session.player.isPlaying();
    if (session && this.current(session) && !session.faulty) {
      view.ready = session.ready;
      view.frame = session.frame;
      view.playing = session.ready && session.player.isPlaying();
      view.aspectRatio = session.aspectRatio;
      view.hasAudio = session.ready && session.player.hasAudio();
    }
    return view;
  }

  private schedule(): void {
    const revision = ++this.revision;
    this.busy = true;
    this.work = this.work.then(async (): Promise<void> => {
      if (revision !== this.revision) { return; }
      try { await this.apply(revision); }
      catch (_) {
        const session = this.session;
        if (!session || (this.current(session) && !session.faulty)) { this.failed = true; this.sound = false; }
        if (session) { session.faulty = true; }
        await this.release();
      } finally {
        if (revision === this.revision) { this.busy = false; }
        this.hooks.changed();
      }
    });
    this.hooks.changed();
  }

  private async release(): Promise<boolean> {
    const session = this.session;
    if (!session) { return true; }
    try {
      await session.player.release();
      this.session = undefined;
      return true;
    } catch (_) {
      this.failed = true;
      this.sound = false;
      return false;
    }
  }

  private async setVolume(session: TextureVideoSession, value: number): Promise<void> {
    if (session.volume === value) { return; }
    // An unmute request can take effect before its reply. Keep the gate held
    // until a synchronous no-audio result, a volume-zero reply or release.
    if (value === 1) { session.mayOutput = true; }
    if (session.player.hasAudio()) { await session.player.setVolume(value); }
    session.volume = value;
    if (value === 0) { session.mayOutput = false; }
  }

  private async open(source: ResolvedTexture, surface: string): Promise<TextureVideoSession> {
    let session: TextureVideoSession;
    const player = this.hooks.create(source, surface, {
      changed: (): void => { if (session === this.session) { this.hooks.changed(); } },
      size: (width: number, height: number): void => {
        if (session !== this.session || !this.current(session) || width <= 0 || height <= 0) { return; }
        session.aspectRatio = width / height;
        this.hooks.changed();
      },
      frame: (): void => {
        if (session === this.session && this.current(session)) { session.frame = true; this.hooks.changed(); }
      },
      failed: (): void => {
        if (session !== this.session || session.faulty) { return; }
        session.faulty = true;
        if (this.current(session)) { this.failed = true; this.sound = false; }
        this.schedule();
      }
    });
    session = new TextureVideoSession(source.token, surface, player);
    this.session = session;
    await player.open();
    await this.setVolume(session, 0);
    session.ready = true;
    return session;
  }

  private async apply(revision: number): Promise<void> {
    const old = this.session;
    if (old && (old.faulty || !this.current(old)) && !await this.release()) { return; }
    const source = this.source;
    if (revision !== this.revision || !source || !this.surface || this.failed) { return; }
    const session = this.session ?? await this.open(source, this.surface);
    if (revision !== this.revision) { return; }
    let audible = this.playing && this.sound && session.player.hasAudio();
    if (audible && session.volume !== 1) {
      try { await this.hooks.beforeSound(); }
      catch (_) {
        if (revision !== this.revision) { return; }
        this.sound = false; this.soundError = true; audible = false;
      }
      if (revision !== this.revision) { return; }
    }
    await this.setVolume(session, audible ? 1 : 0);
    if (revision !== this.revision) { return; }
    if (this.playing && !session.player.isPlaying()) { await session.player.play(); }
    else if (!this.playing && session.player.isPlaying()) { await session.player.pause(); }
  }
}
