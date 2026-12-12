import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { MusicFiles, MusicSelection, PreparedMusicFile, SelectedMusicLyrics, musicSidecarIdentity } from './MusicFiles';
import { MusicLibrary, MusicImportRequest, MusicLibraryTrackIdentity, MusicLibraryView, NativeMusicTrack,
  NativeMusicLyrics, NativeMusicPlayback, MusicPlaybackPolicyRequest, MusicMatchCandidate, WindowsMusicTrack,
  sameMusicCover, sameMusicSidecar } from './MusicLibrary';
import { MusicPlayback, MusicPlaybackIdentity, MusicPlaybackSource, MusicPlayer, musicPlaybackSameTrack } from './MusicPlayback';
import { MusicUiView, MusicSpoolView, MusicRecoveryChoice, MusicLyricsSearchView } from './MusicUi';
import { MusicSeek } from './MusicSeek';
import { MusicLyricsSearch, MusicLyricMatch, MusicLyricOption } from './MusicLyricsSearch';
import { createMusicPlayer } from '../pages/PlatformMusicPlayer';
import { workbench } from './Workbench';
import { editorInputHash } from './EditorInputHash';
import { TextureFiles } from './TextureFiles';
import { TextureSource } from './TextureSource';

export interface MusicWorkbenchHooks {
  owned: () => boolean;
  foreground: () => boolean;
  owner: () => string;
  changed: () => void;
  beforePlay: () => Promise<void>;
  canStartAudio?: () => boolean;
}

class MusicCachedLyrics {
  identity: MusicLibraryTrackIdentity;
  lyrics: NativeMusicLyrics;
  byteLength: string;
  constructor(identity: MusicLibraryTrackIdentity, lyrics: NativeMusicLyrics, byteLength: string) {
    this.identity = identity; this.lyrics = lyrics; this.byteLength = byteLength;
  }
}
class MusicPickerTicket {
  resume: ((owner: string) => void) | undefined = undefined;
  cancel: ((error: Error) => void) | undefined = undefined;
}
class MusicCoverImage {
  readonly trackId: string;
  readonly source: TextureSource;
  uri: string = '';
  constructor(trackId: string, source: TextureSource) { this.trackId = trackId; this.source = source; }
}
interface MusicLyricFeedback {
  track: NativeMusicTrack;
  message: string;
}

// A reorder changes the shared revision without changing the search. Reusing
// an ID for a new import or changing the query must invalidate old feedback.
function sameLyricQuery(track: NativeMusicTrack, other: NativeMusicTrack): boolean {
  return track.track_id === other.track_id && track.request_sha256 === other.request_sha256 &&
    track.title === other.title && track.artist === other.artist && track.duration_ms === other.duration_ms;
}

class MusicLyricsSelection {
  readonly track: NativeMusicTrack;
  readonly owner: string;
  readonly originalText: string;
  phase: string = 'idle';
  matches: MusicLyricMatch[] = [];
  constructor(track: NativeMusicTrack, owner: string, originalText: string) {
    this.track = track; this.owner = owner; this.originalText = originalText;
  }
}

// This joins the actual durable library, selected document grants and player
// leases. A Rust transport proposal is never used as an AVPlayer acknowledgement.
export class MusicWorkbench {
  private hooks: MusicWorkbenchHooks;
  private context: common.UIAbilityContext;
  private textureFiles: TextureFiles;
  private coverImage: MusicCoverImage | undefined = undefined;
  private files: MusicFiles;
  private library: MusicLibrary;
  private playback: MusicPlayback;
  private readonly sliderSeek: MusicSeek = new MusicSeek({
    target: (): string => this.seekTarget(),
    changed: (): void => this.notify(),
    apply: (token: string, value: number, current: () => boolean): Promise<void> =>
      this.run(async (owner: string): Promise<void> => {
        try { await this.applySeek(owner, token, value, current); }
        catch (error) { this.sliderSeek.cancel(token); throw error as Error; }
      }, true)
  });
  private admitted: Map<string, MusicPlaybackIdentity> = new Map<string, MusicPlaybackIdentity>();
  private spools: PreparedMusicFile[] = [];
  private activeSpool: PreparedMusicFile | undefined = undefined;
  private released: Set<string> = new Set<string>();
  private working: boolean = false;
  private disposed: boolean = false;
  private error: string = '';
  private notice: string = '';
  private lyricsOpen: boolean = false;
  private lyricsService: MusicLyricsSearch = new MusicLyricsSearch();
  private lyricsSelection: MusicLyricsSelection | undefined = undefined;
  private automaticLyrics: NativeMusicTrack | undefined = undefined;
  private lyricFeedback: Map<string, MusicLyricFeedback> = new Map<string, MusicLyricFeedback>();
  private lyricQuery: number = 0;
  private lyricsTrack: string = '';
  private lyrics: Map<string, MusicCachedLyrics> = new Map<string, MusicCachedLyrics>();
  private unsavedLyrics: string = '';
  private unsavedLyricsTrack: string = '';
  private unsavedLyricsTitle: string = '';
  private pickerTicket: MusicPickerTicket | undefined = undefined;
  private runOwner: string = '';

  constructor(context: common.UIAbilityContext, hooks: MusicWorkbenchHooks, textureFiles?: TextureFiles, libraryScope: string = '') {
    this.hooks = hooks; this.context = context; this.files = new MusicFiles(context, libraryScope);
    this.textureFiles = textureFiles ?? new TextureFiles(context.filesDir);
    this.library = new MusicLibrary({
      send: (wire: string): Promise<string> => workbench.sendRaw(wire),
      hash: (wire: string): Promise<string> => editorInputHash(wire),
      persistImport: (wire: string, request: MusicImportRequest): Promise<void> => this.persistImport(wire, request),
      importFile: (wire: string, request: MusicImportRequest): Promise<string> => this.importFile(wire, request),
      owned: (): boolean => this.available(), owner: (): string => this.hooks.owner(),
      changed: (): void => this.notify()
    });
    this.playback = new MusicPlayback({
      acquire: (identity: MusicPlaybackIdentity): Promise<MusicPlaybackSource> => this.files.acquire(identity),
      ownsSource: (source: MusicPlaybackSource): boolean => this.files.ownsSource(source),
      createPlayer: (source: MusicPlaybackSource): Promise<MusicPlayer> => createMusicPlayer(source, this.files),
      releaseSource: (source: MusicPlaybackSource): Promise<void> => this.files.releaseSource(source),
      admitSelection: (identity: MusicPlaybackIdentity): Promise<MusicPlaybackIdentity> => this.admitSelection(identity),
      adjacent: (identity: MusicPlaybackIdentity, direction: number): MusicPlaybackIdentity | undefined => this.adjacent(identity, direction),
      isCurrentOwner: (): boolean => !this.disposed && this.hooks.owned(),
      canStartAudio: (): boolean => this.hooks.canStartAudio?.() ?? true,
      changed: (): void => this.notify()
    });
  }
  private available(): boolean { return !this.disposed && this.hooks.owned() && this.hooks.foreground(); }
  private notify(): void { if (!this.disposed && this.hooks.owned()) { this.hooks.changed(); } }
  private guard(owner: string): void {
    if (!this.available() || owner !== this.hooks.owner()) { throw new Error('音乐页面已变化，原操作和缓存仍保留。'); }
  }
  private operation(): string { return 'music-' + util.generateRandomUUID(true); }
  private beginPicker(): MusicPickerTicket {
    if (!this.available() || this.pickerTicket) { throw new Error('音乐文件选择仍在处理。'); }
    const ticket = new MusicPickerTicket(); this.pickerTicket = ticket; return ticket;
  }
  private async returnPicker(ticket: MusicPickerTicket): Promise<string> {
    if (this.pickerTicket !== ticket || this.disposed || !this.hooks.owned()) { throw new Error('原文件选择页面已关闭，未派发音乐写入。'); }
    // A system document picker may put this same page in the background. Its
    // single explicit result can wait for foreground and bind a new epoch;
    // ordinary Native/file work never receives this exception.
    const owner: string = this.hooks.foreground() ? this.hooks.owner() : await new Promise<string>((resolve, reject): void => {
      ticket.resume = resolve; ticket.cancel = reject;
    });
    if (this.pickerTicket !== ticket) { throw new Error('原文件选择请求已变化。'); }
    this.guard(owner); this.pickerTicket = undefined; this.runOwner = owner;
    return owner;
  }
  private endPicker(ticket: MusicPickerTicket): void {
    if (this.pickerTicket === ticket) { this.pickerTicket = undefined; }
  }
  private preparedMatches(file: PreparedMusicFile, request: MusicImportRequest): boolean {
    return file.name === request.name && file.byteLength === request.byte_length && file.sha256 === request.sha256 &&
      sameMusicSidecar(musicSidecarIdentity(file.sidecar), request.sidecar);
  }
  private adjacent(identity: MusicPlaybackIdentity, direction: number): MusicPlaybackIdentity | undefined {
    const actual = this.library.identity(identity.trackId);
    return actual && musicPlaybackSameTrack(actual, identity) ? this.library.adjacent(actual, direction) : undefined;
  }
  private async importFile(wire: string, request: MusicImportRequest): Promise<string> {
    const file = this.activeSpool;
    if (!file || this.released.has(file.spoolId) || !this.preparedMatches(file, request)) { throw new Error('原音乐导入没有匹配的完整缓存。'); }
    return this.files.importPrepared(file, wire, (original: string, fd: number): Promise<string> => workbench.importFd(original, fd));
  }
  private async persistImport(wire: string, request: MusicImportRequest): Promise<void> {
    const file = this.activeSpool;
    if (!file || this.released.has(file.spoolId) || !this.preparedMatches(file, request)) { throw new Error('原音乐导入没有匹配的完整缓存。'); }
    await this.files.persistImport(file, wire);
  }
  private async admitSelection(identity: MusicPlaybackIdentity): Promise<MusicPlaybackIdentity> {
    const owner = this.hooks.owner(); this.guard(owner);
    let actual = this.library.identity(identity.trackId);
    if (!actual || !musicPlaybackSameTrack(actual, identity)) { throw new Error('曲目来源已变化，请重新读取。'); }
    if (this.library.view().selected_track_id !== identity.trackId) {
      actual = await this.library.select(identity.trackId, this.operation()); this.guard(owner);
    }
    if (!actual || this.library.view().selected_track_id !== identity.trackId) { throw new Error('原选曲尚未确认。'); }
    await this.hooks.beforePlay(); this.guard(owner);
    await this.readLyrics(identity.trackId, owner); this.guard(owner);
    const confirmed = this.library.identity(identity.trackId);
    if (!confirmed || !musicPlaybackSameTrack(actual, confirmed)) { throw new Error('选曲后的完整来源尚未确认。'); }
    this.admitted.set(confirmed.trackId, confirmed);
    this.refreshCover();
    this.findAutomaticLyrics();
    return confirmed;
  }
  private recordMatches(file: PreparedMusicFile, record: NativeMusicTrack): boolean {
    return this.preparedMatches(file, record.request) && record.name === file.name && record.byte_length === file.byteLength && record.sha256 === file.sha256;
  }
  private cachedLyrics(record: NativeMusicTrack | undefined): NativeMusicLyrics | undefined {
    if (!record) { return undefined; }
    const cached = this.lyrics.get(record.track_id);
    if (!cached || record.import_operation !== cached.identity.importOperation || record.sha256 !== cached.identity.sha256 ||
      record.byte_length !== String(cached.identity.byteLength) || record.lyric_source !== cached.lyrics.source ||
      record.lyrics_byte_length !== cached.byteLength) { return undefined; }
    return cached.lyrics;
  }
  private spoolView(file: PreparedMusicFile): MusicSpoolView {
    const result = new MusicSpoolView(); result.spoolId = file.spoolId; result.name = file.name; result.byteLength = file.byteLength;
    result.originalSaved = !!file.requestJson;
    const state = this.library.view();
    if (!file.requestJson && state.loaded && !state.unknown && !state.original_read) {
      for (const record of state.records) {
        if (record.phase === 'pending' && this.recordMatches(file, record)) {
          const choice = new MusicRecoveryChoice(); choice.trackId = record.track_id; choice.title = record.title || record.name; choice.phase = record.phase;
          result.choices.push(choice);
        }
      }
      result.canStart = result.choices.length === 0 && !state.import_plan && !state.original_mutation;
    }
    return result;
  }
  view(): MusicUiView {
    const result = new MusicUiView(); result.library = this.library.view(); result.playback = this.playback.view();
    result.seekToken = this.sliderSeek.token();
    if (result.seekToken) { result.seekPositionMs = this.sliderSeek.positionMs(); }
    result.spools = this.spools.filter((file: PreparedMusicFile): boolean => !this.released.has(file.spoolId)).map((file: PreparedMusicFile): MusicSpoolView => this.spoolView(file));
    const stable = result.library.loaded && !result.library.busy && !result.library.unknown &&
      !result.library.original_read && !result.library.original_mutation && !result.library.import_plan;
    result.working = this.working || result.library.busy || result.playback.busy;
    result.canWrite = this.available() && stable && !result.working;
    result.supportsFolderSelection = this.files.supportsFolderSelection();
    result.controlsEnabled = this.available() && !result.playback.background && !this.working && !result.playback.busy &&
      (result.playback.phase === 'playing' || result.canWrite && ['idle', 'prepared', 'paused', 'completed', 'failed'].includes(result.playback.phase));
    result.error = this.error || result.library.error || result.playback.error; result.notice = this.notice;
    result.canRetryRead = this.available() && !result.working && !!result.library.original_read;
    result.canRetryMutation = this.available() && !result.working && !!result.library.original_mutation;
    result.canDiscardKnownMutation = result.canRetryMutation && !result.library.unknown;
    const plan = result.library.import_plan;
    const canImport = this.available() && !result.working && !!plan;
    result.canInspectImport = canImport;
    result.canContinueImport = canImport && !plan!.unknown && plan!.phase === 'pending' && !!this.activeSpool;
    result.canReconcileImport = canImport && !plan!.qualified_ready;
    result.canFinishImport = canImport && !plan!.unknown && plan!.qualified_ready;
    result.canRetryBegin = canImport && plan!.phase === 'unissued' && !!plan!.original_begin;
    result.diagnostics = this.files.diagnostics(); result.lyricsOpen = this.lyricsOpen;
    const cover = this.coverImage;
    if (cover?.uri && cover.trackId === result.library.selected_track_id &&
      result.library.tracks.some((item: NativeMusicTrack): boolean =>
        item.track_id === cover.trackId && sameMusicCover(item.cover, cover.source))) { result.coverUri = cover.uri; }
    const search = this.lyricsSelection;
    const automatic = this.automaticTarget(result.library);
    if (automatic && !search && this.available()) {
      const pending = this.automaticLyrics;
      const feedback = this.lyricFeedback.get(automatic.track_id);
      result.lyricsLoading = !!pending && sameLyricQuery(automatic, pending);
      if (!pending && feedback && sameLyricQuery(automatic, feedback.track)) {
        result.lyricsFeedback = feedback.message;
        result.canRetryLyrics = result.canWrite && result.controlsEnabled;
      }
    }
    if (search) {
      const view = new MusicLyricsSearchView();
      view.title = search.track.title || search.track.name; view.artist = search.track.artist;
      view.phase = this.manualLyricsTrack(search, result.library) ? search.phase : 'stale';
      view.canApply = view.phase === 'results' && result.canWrite;
      if (view.phase === 'results') {
        view.options = search.matches.map((match: MusicLyricMatch): MusicLyricOption => ({
          id: match.id, title: match.title, artist: match.artist, album: match.album, duration: match.duration, synced: match.synced
        }));
      }
      result.lyricsSearch = view;
    }
    const current = result.playback.trackId || result.library.selected_track_id;
    const record = result.library.tracks.find((track: NativeMusicTrack): boolean => track.track_id === current);
    const panelRecord = result.library.records.find((track: NativeMusicTrack): boolean => track.track_id === (this.lyricsTrack || current));
    const panel = this.cachedLyrics(panelRecord), currentLyrics = this.cachedLyrics(record);
    result.lyricsText = panel ? panel.text : ''; result.lyricsSource = panel ? panel.source : '';
    result.lyricsTitle = panelRecord ? panelRecord.title || panelRecord.name : ''; result.lyricsUntimed = panel ? panel.untimed : false;
    result.unsavedLyrics = (this.lyricsTrack || current) === this.unsavedLyricsTrack ? this.unsavedLyrics : '';
    result.unsavedLyricsTrackId = this.unsavedLyricsTrack; result.unsavedLyricsTitle = this.unsavedLyricsTitle;
    if (record && result.library.show_lyrics && result.playback.phase === 'playing' && !result.playback.background) {
      const title = record.title || record.name;
      result.footerText = '♪ ' + title;
      if (currentLyrics && currentLyrics.lines.length) {
        for (const line of currentLyrics.lines) {
          if (Number(line.time_ms) <= result.playback.positionMs) { result.footerText = line.text || '♪'; } else { break; }
        }
      } else if (currentLyrics && currentLyrics.text.trim()) {
        result.footerText = currentLyrics.text.trim().split('\n')[0];
        result.footerStatus = '无时间轴';
      } else { result.footerStatus = record.lyrics_byte_length === '0' ? '暂无歌词' : '尚未读取到歌词'; }
    }
    return result;
  }
  private async run(action: (owner: string) => Promise<void>, preserveNotice: boolean = false): Promise<void> {
    if (!this.available() || this.working) { return; }
    const owner = this.hooks.owner(); this.runOwner = owner; this.working = true;
    if (!preserveNotice) { this.error = ''; this.notice = ''; }
    this.notify();
    try { await action(owner); }
    catch (error) { if (this.available() && this.runOwner === this.hooks.owner()) { this.error = String(error); } }
    finally {
      this.runOwner = ''; this.working = false; this.notify();
      this.refreshCover(); this.findAutomaticLyrics();
    }
  }
  private async recover(owner: string): Promise<void> {
    const spools = await this.files.recover(); this.guard(owner); this.spools = spools;
    if (this.activeSpool) {
      const found = spools.find((file: PreparedMusicFile): boolean => file.spoolId === this.activeSpool!.spoolId);
      if (found) { this.activeSpool = found; }
    }
    this.notify();
  }
  load(): Promise<void> {
    return this.run(async (owner: string): Promise<void> => {
      await this.library.load(); this.guard(owner); await this.reconcilePlayer(owner); await this.recover(owner);
      // Restoring the selected ID is only a read. Opening or autoplaying audio
      // would turn application startup into an unrequested transport action.
    });
  }
  private async reconcilePlayer(owner: string): Promise<void> {
    const state = this.library.view(), player = this.playback.view();
    if (!state.loaded || state.busy || state.unknown || state.original_read || state.original_mutation || state.import_plan || !player.trackId) { return; }
    const actual = this.library.identity(player.trackId), original = this.admitted.get(player.trackId);
    if (!actual || !original || !musicPlaybackSameTrack(actual, original)) {
      await this.playback.close(); this.guard(owner); this.admitted.delete(player.trackId);
    }
    // A read or fixed write retry may retire the formerly playing track. It
    // only closes that old source; replacement transport needs a user action.
  }
  private requireWrite(): void {
    const state = this.library.view();
    if (!state.loaded || state.busy || state.unknown || state.original_read || state.original_mutation || state.import_plan) { throw new Error('请先核对音乐原操作。'); }
  }
  private seekTarget(): string {
    const player = this.playback.view(), applying = this.sliderSeek.applying();
    if (!this.available() || !player.token || player.background || player.durationMs <= 0 ||
      !['prepared', 'playing', 'paused', 'completed'].includes(player.phase) ||
      (!applying && (this.working || player.busy)) || !this.library.canSeekTrack(player.trackId, applying)) { return ''; }
    return player.token;
  }
  seek(token: string, value: number, commit: boolean): void {
    if (!Number.isFinite(value) || value < 0) { return; }
    this.sliderSeek.input(token, Math.min(value, this.playback.view().durationMs), commit);
  }
  cancelSeek(token: string): void { this.sliderSeek.cancel(token); }
  private async applySeek(owner: string, token: string, value: number, current: () => boolean): Promise<void> {
    const player = this.playback.view();
    if (!token || token !== player.token || player.background || !current()) { return; }
    const proposal = await this.policy('seek', value); this.guard(owner);
    const latest = this.playback.view();
    if (!current() || token !== latest.token || player.trackId !== latest.trackId || latest.background ||
      proposal.track_id !== player.trackId || !this.library.canSeekTrack(player.trackId, false)) { return; }
    await this.playback.seek(Number(proposal.position_ms), token);
  }
  private async policy(action: string, value: number = 0, flag: boolean = true): Promise<NativeMusicPlayback> {
    this.requireWrite(); const state = this.library.view(), player = this.playback.view();
    const current = player.trackId || state.selected_track_id;
    const request: MusicPlaybackPolicyRequest = { library_revision: state.library_revision,
      index: String(Math.max(0, state.order.indexOf(current))), playing: player.phase === 'playing', blocked: player.background,
      position_ms: String(Math.max(0, Math.round(player.positionMs))), duration_ms: String(Math.max(0, Math.round(player.durationMs))),
      music_action: action, value: String(Math.round(value)), flag: flag };
    const result = await this.library.playbackPolicy(request);
    if (!result) { throw new Error('音乐播放策略未确认，播放器状态未替换。'); }
    return result;
  }
  private async readLyrics(trackId: string, owner: string): Promise<void> {
    const identity = this.library.identity(trackId); if (!identity) { return; }
    await this.library.readLyrics(trackId); this.guard(owner);
    this.captureLyrics(trackId, identity);
  }
  private async refreshCover(): Promise<void> {
    if (!this.available()) { return; }
    const state = this.library.view();
    if (!state.loaded || state.busy || state.unknown || state.original_read || state.original_mutation) { return; }
    const track = state.tracks.find((item: NativeMusicTrack): boolean => item.track_id === state.selected_track_id);
    if (!track?.cover) { this.coverImage = undefined; return; }
    if (this.coverImage?.trackId === track.track_id && sameMusicCover(this.coverImage.source, track.cover)) { return; }
    const image = new MusicCoverImage(track.track_id, track.cover), owner = this.hooks.owner();
    this.coverImage = image;
    const owns = (): boolean => this.coverImage === image && this.available() && this.hooks.owner() === owner;
    try {
      const uri = await this.textureFiles.resolve(image.source, owns);
      if (owns()) { image.uri = uri; this.notify(); }
    } catch (_) {
      // Use the record icon while the saved artwork cannot be verified.
    } finally {
      if (this.coverImage === image && !owns()) {
        this.coverImage = undefined;
        this.refreshCover();
      }
    }
  }
  private async chooseCover(owner: string): Promise<void> {
    this.requireWrite();
    const state = this.library.view(), id = state.selected_track_id;
    const track = state.tracks.find((item: NativeMusicTrack): boolean => item.track_id === id);
    const original = this.library.identity(id);
    if (!track || !original) { throw new Error('请选择封面所属曲目。'); }
    const ticket = this.beginPicker();
    let activeOwner = owner;
    let selected: TextureSource | undefined;
    try {
      selected = await this.textureFiles.pick(this.context, async (): Promise<boolean> => {
        activeOwner = await this.returnPicker(ticket);
        return true;
      }, (): boolean => this.available() && this.hooks.owner() === activeOwner, true);
    } finally { this.endPicker(ticket); }
    if (!selected) { return; }
    this.guard(activeOwner);
    await this.library.load(); this.guard(activeOwner); this.requireWrite();
    const actual = this.library.identity(id);
    const current = this.library.view().tracks.find((item: NativeMusicTrack): boolean => item.track_id === id);
    if (!actual || !musicPlaybackSameTrack(actual, original) || !current || !sameMusicCover(current.cover, track.cover)) {
      throw new Error('原曲目或封面已变化，请重新选择。');
    }
    await this.library.setCover(id, selected, this.operation());
    this.guard(activeOwner);
    if (this.coverImage?.trackId === id && !this.coverImage.uri) { this.coverImage = undefined; }
  }
  private captureLyrics(trackId: string, identity: MusicLibraryTrackIdentity): void {
    const lyrics = this.library.view().lyrics, actual = this.library.identity(trackId);
    if (lyrics && actual && lyrics.track_id === trackId && musicPlaybackSameTrack(actual, identity)) {
      const track = this.library.view().tracks.find((item: NativeMusicTrack): boolean => item.track_id === trackId);
      if (track) { this.lyrics.set(trackId, new MusicCachedLyrics(actual, lyrics, track.lyrics_byte_length)); }
      if (trackId === this.unsavedLyricsTrack && lyrics.text === this.unsavedLyrics) {
        this.unsavedLyrics = ''; this.unsavedLyricsTrack = ''; this.unsavedLyricsTitle = '';
      }
    }
  }
  private automaticTarget(state: MusicLibraryView): NativeMusicTrack | undefined {
    // The unsaved lyrics buffer is shared by all tracks. Leave it intact even
    // when the user switches to a different song before resolving a failed save.
    if (!state.loaded || !state.online_lyrics || this.unsavedLyrics) { return undefined; }
    return state.tracks.find((track: NativeMusicTrack): boolean => track.track_id === state.selected_track_id &&
      track.phase === 'ready' && track.bytes_retained && track.lyrics_byte_length === '0');
  }
  private manualLyricsTrack(selection: MusicLyricsSelection, state: MusicLibraryView): NativeMusicTrack | undefined {
    if (!this.available() || this.hooks.owner() !== selection.owner || selection.phase === 'stale') { return undefined; }
    const original = selection.track;
    return state.tracks.find((track: NativeMusicTrack): boolean => track.track_id === original.track_id &&
      track.phase === 'ready' && track.bytes_retained && track.request_json === original.request_json &&
      track.request_sha256 === original.request_sha256 && track.lyrics_byte_length === original.lyrics_byte_length &&
      track.lyric_source === original.lyric_source);
  }
  private async readSearchLyrics(track: NativeMusicTrack, owner: string): Promise<string> {
    if (track.lyrics_byte_length === '0') { return ''; }
    await this.library.readLyrics(track.track_id);
    this.guard(owner);
    const state = this.library.view();
    if (state.unknown || state.original_read || state.library_revision !== track.library_revision ||
      state.lyrics?.track_id !== track.track_id) { throw new Error('原歌词未确认，请先核对音乐原操作。'); }
    return state.lyrics.text;
  }
  private closeLyricsSearch(): void {
    if (!this.lyricsSelection) { return; }
    this.lyricsSelection = undefined;
    this.lyricsService.cancel();
    this.notify();
  }
  private stopAutomaticLyrics(): void {
    const pending = this.automaticLyrics;
    if (!pending) { return; }
    this.automaticLyrics = undefined;
    this.lyricsService.cancel();
    this.notify();
  }
  async searchLyrics(title: string, artist: string): Promise<void> {
    const selection = this.lyricsSelection;
    if (!selection || selection.phase === 'loading' || !title.trim() ||
      !this.manualLyricsTrack(selection, this.library.view())) { return; }
    selection.phase = 'loading'; selection.matches = []; this.notify();
    try {
      const matches = await this.lyricsService.search(title, artist, String(++this.lyricQuery));
      if (this.lyricsSelection !== selection) { return; }
      if (!this.manualLyricsTrack(selection, this.library.view())) { selection.phase = 'stale'; return; }
      selection.matches = matches; selection.phase = 'results';
    } catch (_) {
      if (this.lyricsSelection === selection) { selection.phase = 'failed'; }
    } finally {
      this.notify();
    }
  }
  private async applyManualLyrics(selection: MusicLyricsSelection, match: MusicLyricMatch, owner: string): Promise<void> {
    this.requireWrite();
    const track = this.manualLyricsTrack(selection, this.library.view());
    if (!track) { selection.phase = 'stale'; return; }
    // A playlist advance changes the shared revision. Compare the original
    // lyrics at the latest observed revision before writing against that CAS.
    if (track.library_revision !== selection.track.library_revision) {
      const text = await this.readSearchLyrics(track, owner);
      if (this.lyricsSelection !== selection) { return; }
      if (text !== selection.originalText) { selection.phase = 'stale'; return; }
    }
    if (this.library.view().library_revision !== track.library_revision) { return; }
    this.closeLyricsSearch();
    await this.storeOnlineLyrics(track, match, owner);
  }
  private async storeOnlineLyrics(track: NativeMusicTrack, match: MusicLyricMatch, owner: string): Promise<void> {
    this.guard(owner); this.requireWrite();
    if (this.library.view().library_revision !== track.library_revision) { throw new Error('歌词所属曲目已变化，未保存。'); }
    const source = match.artist ? 'LRCLIB · ' + match.artist : 'LRCLIB';
    this.unsavedLyrics = match.lyrics; this.unsavedLyricsTrack = track.track_id;
    this.unsavedLyricsTitle = track.title || track.name; this.lyricsTrack = track.track_id;
    await this.library.setLyrics(track.track_id, match.lyrics, source, this.operation()); this.guard(owner);
    if (!this.library.view().unknown && !this.library.view().original_mutation) { await this.readLyrics(track.track_id, owner); }
  }
  private async findAutomaticLyrics(): Promise<void> {
    if (!this.available() || this.working || this.lyricsSelection) { return; }
    const state = this.library.view();
    if (state.busy || state.unknown || state.original_read || state.original_mutation || state.import_plan) { return; }
    const track = this.automaticTarget(state);
    const pending = this.automaticLyrics;
    if (pending) {
      if (track && pending.library_revision === track.library_revision && sameLyricQuery(track, pending)) { return; }
      this.stopAutomaticLyrics();
    }
    if (!track) { return; }
    const previous = this.lyricFeedback.get(track.track_id);
    if (previous && sameLyricQuery(track, previous.track)) { return; }
    this.lyricFeedback.delete(track.track_id);
    const owner = this.hooks.owner();
    this.automaticLyrics = track;
    let settled = false;
    try {
      const request = this.lyricsService.search(track.title || track.name, track.artist, String(++this.lyricQuery));
      this.notify();
      const matches = await request;
      if (!this.canApplyAutomatic(track, owner)) { return; }
      const candidates = matches.map((match: MusicLyricMatch): MusicMatchCandidate => ({
        title: match.title, artist: match.artist, duration: match.duration, synced: match.synced, has_lyrics: !!match.lyrics
      }));
      const index = matches.length ? await this.library.matchLyrics(track, candidates) : -1;
      if (!this.canApplyAutomatic(track, owner)) { return; }
      settled = true;
      if (index < 0) {
        this.lyricFeedback.set(track.track_id, { track: track,
          message: matches.length > 1 ? '存在多个版本，请在搜索中选择' : '未找到歌词，可导入或重新搜索' });
      } else {
        await this.run(async (activeOwner: string): Promise<void> => { await this.storeOnlineLyrics(track, matches[index], activeOwner); }, true);
      }
    } catch (_) {
      if (this.canApplyAutomatic(track, owner)) {
        settled = true;
        this.lyricFeedback.set(track.track_id, { track: track, message: '无法连接歌词服务，请稍后重试或导入本地歌词。' });
      }
    } finally {
      if (this.automaticLyrics === track) {
        this.automaticLyrics = undefined;
        this.notify();
        if (!settled || this.library.view().selected_track_id !== track.track_id) { this.findAutomaticLyrics(); }
      }
    }
  }
  private canApplyAutomatic(track: NativeMusicTrack, owner: string): boolean {
    if (this.automaticLyrics !== track || !this.available() || this.hooks.owner() !== owner ||
      this.working || this.lyricsSelection) { return false; }
    const state = this.library.view(), actual = this.automaticTarget(state);
    return !state.busy && !state.unknown && !state.original_read && !state.original_mutation && !state.import_plan &&
      !!actual && actual.library_revision === track.library_revision && sameLyricQuery(actual, track);
  }
  private async finishImport(owner: string): Promise<void> {
    const plan = this.library.view().import_plan, file = this.activeSpool;
    if (!plan || plan.unknown || !plan.qualified_ready || !plan.record || plan.record.phase !== 'ready' || !plan.record.bytes_retained ||
      !file || !this.preparedMatches(file, plan.request) || !this.recordMatches(file, plan.record) || plan.record.request_json !== plan.original_import ||
      file.requestJson && file.requestJson !== plan.original_import) { throw new Error('原音乐完整导入尚未核对，缓存已保留。'); }
    this.guard(owner);
    if (!this.released.has(file.spoolId)) {
      try { await this.files.release(file); this.released.add(file.spoolId); }
      catch (error) {
        // A partly deleted Ready spool is no longer a complete import source.
        // Preserve its exact registered handle and plan for release retry while
        // the public recovery list only shows fully recovered sources.
        try { await this.recover(owner); } catch (_) {}
        throw error as Error;
      }
    }
    this.guard(owner); this.library.finishImport(); this.activeSpool = undefined;
    this.spools = this.spools.filter((item: PreparedMusicFile): boolean => item.spoolId !== file.spoolId);
    await this.library.load(); this.guard(owner); this.notice = '已保存完整音乐文件。'; this.notify();
  }
  private async startImport(file: PreparedMusicFile, owner: string, windowsTrack: string = ''): Promise<void> {
    this.requireWrite(); this.activeSpool = file;
    const request = new MusicImportRequest(); request.track_id = windowsTrack || 'track-' + util.generateRandomUUID(true);
    request.operation_id = this.operation(); request.expected_revision = this.library.view().library_revision;
    request.name = file.name; request.byte_length = file.byteLength; request.sha256 = file.sha256;
    request.sidecar = musicSidecarIdentity(file.sidecar);
    await this.library.beginImport(request, file.sidecar?.text); this.guard(owner);
    if (this.library.view().import_plan?.unknown) { return; }
    await this.library.commitImport(); this.guard(owner);
    if (this.library.view().import_plan?.qualified_ready && !this.library.view().import_plan?.unknown) { await this.finishImport(owner); }
  }
  private async importSelection(selection: MusicSelection, owner: string, windowsTrack: string = ''): Promise<boolean> {
    const file = await this.files.prepareUri(selection.uri, selection.sidecar, selection.name);
    this.spools.push(file); this.guard(owner);
    await this.startImport(file, owner, windowsTrack); this.guard(owner);
    const state = this.library.view();
    return !state.import_plan && !state.unknown;
  }
  private async relinkWindowsSelection(selections: MusicSelection[], owner: string): Promise<void> {
    const files = new Map<string, MusicSelection | undefined>();
    for (const selection of selections) {
      // Match complete basenames using the same ASCII case folding as Rust.
      const filename = selection.name.replace(/[A-Z]/g, (letter: string): string => letter.toLowerCase());
      const key = await editorInputHash(filename);
      this.guard(owner);
      files.set(key, files.has(key) ? undefined : selection);
    }
    const state = this.library.view();
    const pending = state.windows_tracks;
    if (!state.selected_track_id) {
      const previous = pending.findIndex((track: WindowsMusicTrack): boolean => track.previous_selection &&
        !!track.filename_sha256 && !!files.get(track.filename_sha256));
      if (previous > 0) {
        // Rust selects the first import, then inserts the other tracks in Windows order.
        const first = pending[previous];
        pending.splice(previous, 1);
        pending.unshift(first);
      }
    }
    let linked = 0;
    for (const track of pending) {
      const selection = track.filename_sha256 ? files.get(track.filename_sha256) : undefined;
      if (!selection) { continue; }
      if (!await this.importSelection(selection, owner, track.track_id)) { return; }
      linked++;
    }
    if (linked === 0) { this.notice = '没有文件能按原文件名唯一匹配。可逐首关联。'; }
    else if (linked < selections.length) { this.notice = '已关联匹配的音频，其余文件已跳过。'; }
  }
  private async add(owner: string, action: string, windowsTrack: string = ''): Promise<string> {
    this.requireWrite();
    if (action === 'relink_windows' && !this.library.view().windows_tracks.some((track: WindowsMusicTrack): boolean => track.track_id === windowsTrack)) {
      throw new Error('待关联的 Windows 曲目已变化。');
    }
    const ticket = this.beginPicker();
    const folder = action === 'add_folder', withLyrics = action === 'add_with_lyrics';
    const systemAudio = action === 'relink_windows_batch_audio';
    try {
      const uris = folder ? [] : await this.files.selectUris(withLyrics || windowsTrack ? 1 : undefined, systemAudio);
      const selected = folder ? await this.files.selectFolder() : uris.length > 0;
      owner = await this.returnPicker(ticket);
      if (!selected) { return owner; }
      this.requireWrite();
      const owns = (): boolean => this.available() && this.hooks.owner() === owner;
      const selections = folder ? await this.files.planFolder(owns) : await this.files.planSelection(uris, owns);
      this.guard(owner);
      if (withLyrics) {
        const lyricTicket = this.beginPicker();
        try {
          selections[0].sidecar = await this.files.pickLyrics(selections[0]); owner = await this.returnPicker(lyricTicket);
        } finally { this.endPicker(lyricTicket); }
        if (!selections[0].sidecar) { return owner; }
      }
      await this.library.load(); this.guard(owner); this.requireWrite();
      if (windowsTrack && !this.library.view().windows_tracks.some((track: WindowsMusicTrack): boolean => track.track_id === windowsTrack)) {
        throw new Error('待关联的 Windows 曲目已变化。');
      }
      if (action === 'relink_windows_batch' || systemAudio) {
        await this.relinkWindowsSelection(selections, owner);
      } else {
        for (const selection of selections) {
          if (!await this.importSelection(selection, owner, windowsTrack)) { break; }
        }
      }
      return owner;
    } finally { this.endPicker(ticket); this.files.discardSelection(); }
  }
  private async resume(spoolId: string, trackId: string, owner: string): Promise<void> {
    const state = this.library.view();
    if (!state.loaded || state.unknown || state.original_read || state.import_plan || state.original_mutation) { throw new Error('请先核对曲库原操作。'); }
    const file = this.spools.find((item: PreparedMusicFile): boolean => item.spoolId === spoolId);
    if (!file) { throw new Error('此音乐缓存尚未完整恢复。'); }
    let literal = file.requestJson;
    if (!literal) {
      const record = state.records.find((item: NativeMusicTrack): boolean => item.track_id === trackId && item.phase === 'pending' && this.recordMatches(file, item));
      if (!record) { throw new Error('缓存没有匹配的实际待导入原请求，请明确选择。'); }
      literal = record.request_json;
    }
    this.activeSpool = file; this.library.restoreImportLiteral(literal, file.sidecar?.text);
    await this.library.inspectImport(); this.guard(owner);
    // Inspection and continuation are separate user actions. A matching request
    // alone neither replays FD input nor deletes a prepared source.
  }
  private async remove(trackId: string, owner: string): Promise<void> {
    this.requireWrite(); const player = this.playback.view(), current = player.trackId === trackId;
    const wasPlaying = player.phase === 'playing';
    await this.library.remove(trackId, this.operation()); this.guard(owner);
    if (this.library.view().original_mutation || this.library.view().unknown) { return; }
    if (current) {
      await this.playback.close(); this.guard(owner);
      const selected = this.library.identity(this.library.view().selected_track_id);
      if (selected) { await this.playback.select(selected, wasPlaying); this.guard(owner); }
    }
    this.lyrics.delete(trackId); this.lyricFeedback.delete(trackId);
  }
  reorder(ids: string[]): Promise<void> {
    this.sliderSeek.cancel();
    return this.run(async (owner: string): Promise<void> => { this.requireWrite(); await this.library.reorder(ids, this.operation()); this.guard(owner); });
  }
  action(action: string, trackId: string = '', value: number = 0, spoolId: string = ''): Promise<void> {
    this.sliderSeek.cancel();
    if (action === 'lyrics_retry') {
      const current = this.view();
      if (!current.canRetryLyrics || current.library.selected_track_id !== trackId) { return Promise.resolve(); }
      this.lyricFeedback.delete(trackId);
      return this.findAutomaticLyrics();
    }
    if (action === 'lyrics_search_close') {
      this.closeLyricsSearch();
      return Promise.resolve();
    }
    if (action === 'lyrics_close') {
      this.lyricsOpen = false; this.lyricsTrack = ''; this.notify();
      return Promise.resolve();
    }
    return this.run(async (owner: string): Promise<void> => {
      if (action === 'add' || action === 'add_with_lyrics' || action === 'add_folder' ||
        action === 'relink_windows_batch' || action === 'relink_windows_batch_audio') { owner = await this.add(owner, action); }
      else if (action === 'relink_windows') { owner = await this.add(owner, action, trackId); }
      else if (action === 'cover_choose') { await this.chooseCover(owner); return; }
      else if (action === 'select' || action === 'next' || action === 'previous') {
        const order = this.library.view().order;
        if (action === 'select' && !order.includes(trackId)) { throw new Error('所选曲目不在实际播放列表。'); }
        const proposal = await this.policy(action, action === 'select' ? order.indexOf(trackId) : 0, true); this.guard(owner);
        const identity = this.library.identity(proposal.track_id);
        if (!identity) { throw new Error('实际播放曲目未确认。'); }
        await this.playback.select(identity, proposal.playing); this.guard(owner);
      } else if (action === 'toggle') {
        if (this.playback.view().phase === 'playing') {
          await this.playback.pause(this.playback.view().token); this.guard(owner); return;
        }
        const proposal = await this.policy('toggle'); this.guard(owner);
        if (proposal.transport_effect === 'play') {
          await this.hooks.beforePlay(); this.guard(owner);
          const identity = this.library.identity(proposal.track_id);
          if (!identity) { throw new Error('实际播放曲目未确认。'); }
          await this.playback.select(identity, true);
        } else if (proposal.transport_effect === 'pause') { await this.playback.pause(this.playback.view().token); }
      } else if (action === 'seek') {
        if (!Number.isFinite(value) || value < 0) { throw new Error('播放位置无效。'); }
        await this.applySeek(owner, this.playback.view().token, value, (): boolean => true);
      } else if (action === 'remove') { await this.remove(trackId, owner); }
      else if (action === 'move') {
        this.requireWrite(); const order = this.library.view().order, index = order.indexOf(trackId), target = index + value;
        if (!Number.isInteger(value) || Math.abs(value) !== 1 || index < 0 || target < 0 || target >= order.length) { throw new Error('音乐移动位置无效。'); }
        const other = order[target]; order[target] = trackId; order[index] = other;
        await this.library.reorder(order, this.operation());
      } else if (action === 'lyrics_toggle') {
        if (value !== 0 && value !== 1) { throw new Error('歌词开关目标无效。'); }
        this.requireWrite();
        if (this.library.view().show_lyrics !== (value === 1)) { await this.library.setShowLyrics(value === 1, this.operation()); }
      } else if (action === 'lyrics_online') {
        if (value !== 0 && value !== 1) { throw new Error('歌词开关目标无效。'); }
        this.requireWrite();
        if (this.library.view().online_lyrics !== (value === 1)) {
          this.stopAutomaticLyrics(); this.lyricFeedback.clear();
          await this.library.setOnlineLyrics(value === 1, this.operation());
        }
      } else if (action === 'lyrics_search_open') {
        this.requireWrite();
        const state = this.library.view();
        const track = state.tracks.find((item: NativeMusicTrack): boolean => item.track_id === state.selected_track_id);
        if (track) {
          this.stopAutomaticLyrics();
          this.closeLyricsSearch();
          const originalText = await this.readSearchLyrics(track, owner);
          this.guard(owner);
          this.lyricsSelection = new MusicLyricsSelection(track, owner, originalText);
        }
      } else if (action === 'lyrics_search_apply') {
        const selection = this.lyricsSelection;
        const match = selection?.matches.find((item: MusicLyricMatch): boolean => item.id === trackId);
        if (selection && match) { await this.applyManualLyrics(selection, match, owner); }
      } else if (action === 'lyrics_import') {
        this.requireWrite(); const identity = this.library.identity(trackId || this.library.view().selected_track_id);
        if (!identity) { throw new Error('请选择歌词所属曲目。'); }
        this.stopAutomaticLyrics();
        const ticket = this.beginPicker();
        let chosen: SelectedMusicLyrics | undefined = undefined;
        try { chosen = await this.files.pickLyrics(); owner = await this.returnPicker(ticket); }
        finally { this.endPicker(ticket); }
        if (!chosen) { return; }
        // Preserve the whole user-selected text under the original track before
        // the fresh Store read; a changed/missing track cannot consume it.
        this.unsavedLyrics = chosen.text; this.unsavedLyricsTrack = identity.trackId; this.lyricsTrack = identity.trackId;
        const original = this.library.view().tracks.find((item: NativeMusicTrack): boolean => item.track_id === identity.trackId);
        this.unsavedLyricsTitle = original ? original.title || original.name : identity.trackId; this.notify();
        this.requireWrite(); await this.library.load(); this.guard(owner); this.requireWrite();
        const actual = this.library.identity(identity.trackId);
        if (!actual || !musicPlaybackSameTrack(actual, identity)) { throw new Error('歌词所属曲目已变化，未保存。'); }
        await this.library.setLyrics(identity.trackId, chosen.text, chosen.name, this.operation()); this.guard(owner);
        if (!this.library.view().unknown && !this.library.view().original_mutation) { await this.readLyrics(identity.trackId, owner); }
      } else if (action === 'lyrics_view') {
        const target = trackId || this.playback.view().trackId || this.library.view().selected_track_id;
        if (!this.lyrics.has(target) && this.unsavedLyricsTrack !== target) { this.requireWrite(); await this.readLyrics(target, owner); }
        this.lyricsTrack = target;
        this.guard(owner); this.lyricsOpen = true;
      } else if (action === 'read_retry') {
        await this.library.retryRead(); this.guard(owner);
        await this.reconcilePlayer(owner); this.guard(owner);
        const lyrics = this.library.view().lyrics, identity = lyrics ? this.library.identity(lyrics.track_id) : undefined;
        if (lyrics && identity) { this.captureLyrics(lyrics.track_id, identity); }
        await this.recover(owner);
      }
      else if (action === 'mutation_retry') {
        await this.library.retryMutation(); this.guard(owner);
        await this.reconcilePlayer(owner); this.guard(owner);
        if (this.unsavedLyricsTrack && !this.library.view().unknown && !this.library.view().original_mutation) { await this.readLyrics(this.unsavedLyricsTrack, owner); }
      } else if (action === 'mutation_discard_known') { this.library.discardKnownMutation(); }
      else if (action === 'begin_retry') { await this.library.retryImportBegin(); }
      else if (action === 'import_inspect') { await this.library.inspectImport(); }
      else if (action === 'import_continue') {
        await this.library.commitImport(); this.guard(owner);
        if (this.library.view().import_plan?.qualified_ready && !this.library.view().import_plan?.unknown) { await this.finishImport(owner); }
      } else if (action === 'import_reconcile') { await this.library.reconcileImport(); }
      else if (action === 'import_finish') { await this.finishImport(owner); }
      else if (action === 'spool_resume') { await this.resume(spoolId, trackId, owner); }
      else if (action === 'spool_start') {
        this.requireWrite(); const file = this.spools.find((item: PreparedMusicFile): boolean => item.spoolId === spoolId);
        if (!file || file.requestJson || !this.spoolView(file).canStart) { throw new Error('此音乐缓存已有原请求，不能生成新导入。'); }
        await this.startImport(file, owner);
      } else if (action === 'retry_io') {
        await this.files.retryPendingIo(); this.guard(owner);
        if (this.playback.view().phase === 'cleanup_failed') { await this.playback.retryClose(); this.guard(owner); }
        await this.recover(owner);
      } else if (action === 'cleanup_cache') { await this.files.cleanupInactivePlaybackCache(); }
      else if (action === 'retry_close') { await this.playback.retryClose(); }
      else { throw new Error('未知音乐操作，未执行。'); }
      this.guard(owner); this.notify();
    });
  }
  background(): Promise<void> {
    this.sliderSeek.cancel();
    this.closeLyricsSearch(); this.stopAutomaticLyrics();
    if (!this.coverImage?.uri) { this.coverImage = undefined; }
    return this.playback.pauseForBackground();
  }
  async pauseForMedia(): Promise<void> {
    this.sliderSeek.cancel();
    const player = this.playback.view();
    if (['failed', 'cleanup_failed', 'closing'].includes(player.phase)) { throw new Error('请先确认原音乐播放器已关闭。'); }
    if (player.phase === 'loading' || player.busy) { throw new Error('音乐播放器仍在处理请求，请稍后重试。'); }
    await this.playback.pause(player.token);
    if (!['idle', 'prepared', 'paused', 'completed'].includes(this.playback.view().phase)) { throw new Error('音乐播放器尚未确认暂停，未打开其他媒体。'); }
  }
  foreground(): void {
    if (!this.disposed && this.hooks.owned() && this.hooks.foreground()) {
      this.playback.foreground();
      const ticket = this.pickerTicket;
      if (ticket?.resume) { const resume = ticket.resume; ticket.resume = undefined; ticket.cancel = undefined; resume(this.hooks.owner()); }
      this.notify();
      this.refreshCover();
      this.findAutomaticLyrics();
    }
  }
  async dispose(): Promise<void> {
    this.disposed = true;
    this.sliderSeek.cancel();
    this.coverImage = undefined;
    this.closeLyricsSearch(); this.stopAutomaticLyrics();
    if (this.pickerTicket?.cancel) { this.pickerTicket.cancel(new Error('原文件选择页面已关闭，未派发音乐写入。')); }
    this.pickerTicket = undefined; this.library.dispose(); this.files.discardSelection(); await this.playback.dispose();
  }
}
