import { InputAppearance, ReliefFrame, alpha } from '../model/Appearance';
import { RecessedGlassRelief } from './RecessedGlassRelief';
import { NativeMusicTrack, WindowsMusicTrack } from '../model/MusicLibrary';
import { MusicRecoveryChoice, MusicSpoolView, MusicUiCallbacks, MusicUiView } from '../model/MusicUi';
import { uiText } from '../model/UiStrings';
import { musicSourceLabel, musicErrorLabel } from '../model/MusicLabels';
import { ActionMenuEntry } from './ActionMenuEntry';
import { KeyCode } from '@kit.InputKit';
import { LengthMetrics } from '@kit.ArkUI';
import { AppearanceSlider } from './AppearanceSlider';
import { CollapsiblePanel } from './CollapsiblePanel';
import { StyledSwitch } from './StyledSwitch';

class MusicDragTicket {
  trackId: string = '';
  importOperation: string = '';
  sha256: string = '';
  revision: string = '';
  order: string[] = [];
}
class MusicRowArea {
  revision: string = '';
  top: number = 0;
  height: number = 0;
}


@Component
export struct MusicPanelContent {
  @Prop @Watch('viewChanged') view: MusicUiView = new MusicUiView();
  callbacks: MusicUiCallbacks = { action: (): void => {}, reorder: (): void => {} };
  @Prop fontFamily: string = '';
  @Prop locale: string = 'zh';
  @Prop ink: string = '#302D43';
  @Prop surface: string = '#FFFFFF';
  @Prop paletteBackground: string = '#F9F8FC';
  @Prop muted: string = '#787181';
  @Prop accent: string = '#AE85AB';
  @Prop line: string = '#24302D43';
  @Prop dark: boolean = false;
  @Prop style: string = 'flat';
  @Prop depth: number = 1;
  @Prop radiusScale: number = 1;
  @Prop relief: ReliefFrame | undefined = undefined;
  @Prop motion: boolean = true;
  @Prop @Watch('surfaceActivityChanged') surfaceActive: boolean = true;
  onDragging: (dragging: boolean) => void = (): void => {};
  extraMenu: () => ActionMenuEntry[] = (): ActionMenuEntry[] => [];
  @BuilderParam renderMenu: (anchor: string, items: ActionMenuEntry[]) => void;
  @State private expanded: boolean = false;
  @State private failedCover: string = '';
  @State private playlistVisited: boolean = false;
  @State private dragTarget: string = '';
  @State private dragAfter: boolean = false;
  @State private keyboardMenuAnchor: string = '';
  private playlistScroller: Scroller = new Scroller();
  private alive: boolean = false;
  private drag: MusicDragTicket | undefined = undefined;
  private rowAreas: Map<string, MusicRowArea> = new Map<string, MusicRowArea>();
  private measuredOrder: string = '';
  private playlistTop: number = 0;
  private playlistHeight: number = 0;
  private dragY: number = -1;
  private dragTimer: number = -1;

  aboutToAppear(): void { this.alive = true; }
  aboutToDisappear(): void { this.alive = false; this.keyboardMenuAnchor = ''; this.finishDrag(false); }
  private surfaceActivityChanged(): void {
    if (!this.surfaceActive) { this.keyboardMenuAnchor = ''; this.finishDrag(false); }
  }
  private controlId(id: string): string { return this.surfaceActive ? id : 'offstage:' + id; }
  private t(value: string): string { return uiText(value, this.locale); }
  private family(): string { return this.fontFamily || 'HarmonyOS Sans'; }
  private round(base: number): number { return Math.max(0, base * this.radiusScale); }
  private switchTheme(): InputAppearance {
    return { style: this.style, depth: this.depth, dark: this.dark, radius: this.round(12),
      surface: this.surface, line: this.line, accent: this.accent, relief: this.relief };
  }
  private current(): NativeMusicTrack | undefined {
    return this.view.library.tracks.find((track: NativeMusicTrack): boolean => track.track_id === this.view.library.selected_track_id);
  }
  private playing(): boolean {
    const current = this.current();
    return !!current && this.view.playback.trackId === current.track_id && this.view.playback.phase === 'playing';
  }
  private canChange(): boolean {
    return this.alive && this.surfaceActive && this.view.canWrite && this.view.controlsEnabled && !this.view.working && !this.view.library.busy &&
      !this.view.library.unknown && !this.view.library.original_mutation && !this.view.library.import_plan && !this.view.playback.busy;
  }
  private canControl(): boolean {
    return this.alive && this.surfaceActive && this.view.controlsEnabled && !!this.current() && !this.view.working &&
      ((this.view.playback.phase === 'idle' && !this.view.playback.trackId) ||
        (this.view.playback.trackId === this.view.library.selected_track_id && ['prepared', 'playing', 'paused', 'completed'].includes(this.view.playback.phase))) &&
      !this.view.playback.busy && !this.view.playback.background && !this.view.library.busy && !this.view.library.unknown;
  }
  private seeking(): boolean {
    return !!this.view.seekToken && this.view.seekToken === this.view.playback.token &&
      this.view.playback.trackId === this.view.library.selected_track_id && !this.view.playback.background &&
      !this.view.library.unknown && !this.view.library.original_mutation && !this.view.library.import_plan;
  }
  private canSeek(): boolean {
    return this.alive && this.surfaceActive && (this.seeking() || this.canControl()) &&
      this.view.playback.trackId === this.view.library.selected_track_id &&
      ['prepared', 'playing', 'paused', 'completed'].includes(this.view.playback.phase) && this.duration() > 0;
  }
  private canPause(): boolean {
    // A library read/write can become Unknown while the owned player continues.
    // Stopping that exact player must not depend on another library receipt.
    return this.alive && this.view.playback.phase === 'playing' && !!this.view.playback.token &&
      !this.view.playback.busy && !this.view.playback.background;
  }
  private clock(value: number): string {
    const seconds: number = Number.isFinite(value) ? Math.max(0, Math.floor(value / 1000)) : 0;
    return Math.floor(seconds / 60).toString() + ':' + (seconds % 60).toString().padStart(2, '0');
  }
  private positionMs(): number {
    const value: number = this.seeking() ? this.view.seekPositionMs : this.view.playback.positionMs;
    return Number.isFinite(value) ? Math.max(0, Math.min(value, this.duration())) : 0;
  }
  private duration(): number {
    const value: number = this.view.playback.durationMs;
    return Number.isFinite(value) ? Math.max(0, value) : 0;
  }
  private status(): string {
    const current = this.current();
    if (!this.seeking() && (this.view.working || this.view.library.busy || this.view.playback.busy)) { return this.t('正在加载…'); }
    if (!current) { return this.t('导入喜欢的本地音乐'); }
    const position: number = this.view.library.order.indexOf(current.track_id) + 1;
    const playback: string = position.toString() + ' / ' + this.view.library.order.length.toString() + ' · ' +
      this.t(this.playing() ? '正在播放' : '已暂停');
    return current.artist ? playback + ' · ' + current.artist : playback;
  }
  private hasCurrentLyrics(): boolean {
    const current = this.current();
    return !!current && Number(current.lyrics_byte_length) > 0;
  }
  private lyricsStatus(): string {
    if (this.hasCurrentLyrics()) { return musicSourceLabel(this.current()?.lyric_source || '歌词文件', this.locale); }
    if (this.view.lyricsLoading) { return this.t('正在匹配歌词…'); }
    return this.t(this.view.lyricsFeedback || (this.view.library.online_lyrics ? '播放时自动读取歌词' : '尚未读取到歌词'));
  }
  private allowed(action: string, trackId: string = '', value: number = 0, spoolId: string = ''): boolean {
    if (!this.alive || !this.surfaceActive) { return false; }
    if (action === 'add' || action === 'add_with_lyrics') { return this.canChange() && this.view.library.records.length < 512; }
    if (action === 'add_folder') { return this.view.supportsFolderSelection && this.allowed('add'); }
    if (action === 'relink_windows') {
      return this.allowed('add') && this.view.library.windows_tracks.some((track: WindowsMusicTrack): boolean => track.track_id === trackId);
    }
    if (action === 'relink_windows_batch' || action === 'relink_windows_batch_audio') {
      return this.allowed('add') && this.view.library.windows_tracks.some((track: WindowsMusicTrack): boolean => !!track.filename_sha256);
    }
    if (['select', 'remove', 'move'].includes(action)) {
      const index: number = this.view.library.order.indexOf(trackId);
      return this.canChange() && index >= 0 && !!this.view.library.tracks.find((track: NativeMusicTrack): boolean => track.track_id === trackId) &&
        (action !== 'move' || ((value === -1 || value === 1) && index + value >= 0 && index + value < this.view.library.order.length));
    }
    if (action === 'toggle') { return this.canPause() || this.canControl(); }
    if (['previous', 'next'].includes(action)) { return this.canControl(); }
    if (action === 'seek') { return this.canSeek() && Number.isFinite(value); }
    if (action === 'lyrics_online' || action === 'lyrics_toggle') { return this.canChange(); }
    if (action === 'lyrics_retry') {
      return this.canChange() && this.view.canRetryLyrics && !this.view.lyricsLoading &&
        this.view.library.online_lyrics && !this.hasCurrentLyrics() && this.current()?.track_id === trackId;
    }
    if (['lyrics_import', 'lyrics_search_open', 'cover_choose'].includes(action)) {
      return this.canChange() && !!this.current();
    }
    if (action === 'lyrics_view') {
      return !this.view.working && !this.view.library.busy &&
        (trackId ? trackId === this.view.unsavedLyricsTrackId || this.view.library.records.some((track: NativeMusicTrack): boolean => track.track_id === trackId) : !!this.current());
    }
    if (action === 'read_retry') { return this.view.canRetryRead; }
    if (action === 'mutation_retry') { return this.view.canRetryMutation; }
    if (action === 'mutation_discard_known') { return this.view.canDiscardKnownMutation; }
    if (action === 'begin_retry') { return this.view.canRetryBegin; }
    if (action === 'import_inspect') { return this.view.canInspectImport; }
    if (action === 'import_continue') { return this.view.canContinueImport; }
    if (action === 'import_reconcile') { return this.view.canReconcileImport; }
    if (action === 'import_finish') { return this.view.canFinishImport; }
    if (action === 'spool_start' || action === 'spool_resume') {
      const spool = this.view.spools.find((entry: MusicSpoolView): boolean => entry.spoolId === spoolId);
      return this.canChange() && !!spool && (action === 'spool_start' ? spool.canStart :
        (spool.originalSaved ? trackId === '' : spool.choices.some((choice: MusicRecoveryChoice): boolean => choice.trackId === trackId)));
    }
    if (action === 'retry_close') { return !this.view.working && !this.view.playback.busy && this.view.playback.phase === 'cleanup_failed'; }
    if (action === 'retry_io' || action === 'cleanup_cache') { return !this.view.working && !this.view.library.busy && this.view.diagnostics.length > 0; }
    return false;
  }
  private issue(action: string, trackId: string = '', value: number = 0, spoolId: string = ''): void {
    if (!this.allowed(action, trackId, value, spoolId)) { return; }
    this.callbacks.action(action, trackId, action === 'seek' ? Math.round(Math.max(0, Math.min(value, this.duration()))) : value, spoolId);
  }
  private togglePlaylist(): void {
    if (!this.surfaceActive) { return; }
    this.expanded = !this.expanded; this.playlistVisited = true;
    if (!this.expanded) { this.keyboardMenuAnchor = ''; this.finishDrag(false); }
  }
  private menuAction(label: string, glyph: number, action: string, trackId: string = '', value: number = 0,
    owns: () => boolean = (): boolean => true): ActionMenuEntry {
    const enabled = (): boolean => owns() && (action === 'playlist_toggle' ? this.alive && this.surfaceActive : this.allowed(action, trackId, value));
    return { value: this.t(label), glyph: glyph, enabled: enabled(), action: (): void => {
      if (!enabled()) { return; }
      this.keyboardMenuAnchor = '';
      if (action === 'playlist_toggle') { this.togglePlaylist(); }
      else { this.issue(action, trackId, value); }
    } };
  }
  private panelMenu(): ActionMenuEntry[] {
    const playing = this.view.playback.phase === 'playing';
    const lyrics = this.view.library.show_lyrics;
    const expanded = this.expanded;
    return [this.menuAction('导入音乐', 0xf161, 'add'),
      this.menuAction(playing ? '暂停音乐' : '播放音乐', playing ? 0xe47c : 0xe4cb, 'toggle', '', 0,
        (): boolean => playing === (this.view.playback.phase === 'playing')),
      this.menuAction('上一首', 0xe5be, 'previous'), this.menuAction('下一首', 0xe5bd, 'next'),
      this.menuAction(expanded ? '收起播放列表' : '展开播放列表', 0xe4fc, 'playlist_toggle', '', 0,
        (): boolean => expanded === this.expanded),
      this.menuAction('底部显示歌词', lyrics ? 0xe156 : 0xf06f9, 'lyrics_toggle', '', lyrics ? 0 : 1,
        (): boolean => lyrics === this.view.library.show_lyrics), ...this.extraMenu()];
  }
  private trackMenu(track: NativeMusicTrack): ActionMenuEntry[] {
    const captured = this.ticket(track);
    const owns = (): boolean => this.owns(captured);
    return [this.menuAction('上移歌曲', 0xe0a0, 'move', track.track_id, -1, owns),
      this.menuAction('下移歌曲', 0xe097, 'move', track.track_id, 1, owns),
      this.menuAction('播放音乐', 0xe4cb, 'select', track.track_id, 0, owns),
      this.menuAction('移出播放列表', 0xf0551, 'remove', track.track_id, 0, owns)];
  }
  private selectRow(track: NativeMusicTrack): void {
    if (!this.drag && this.owns(this.ticket(track))) { this.issue('select', track.track_id); }
  }
  private openKeyboardMenu(event: KeyEvent, anchor: string): boolean {
    if (!this.alive || !this.surfaceActive || this.view.playback.background ||
      event.type !== KeyType.Down || (anchor !== 'player' && !this.expanded)) { return false; }
    const shiftedF10 = event.keyCode === KeyCode.KEYCODE_F10 && event.getModifierKeyState?.(['Shift']) &&
      !event.getModifierKeyState?.(['Ctrl']) && !event.getModifierKeyState?.(['Alt']);
    if (event.keyCode !== KeyCode.KEYCODE_MENU && !shiftedF10) { return false; }
    this.keyboardMenuAnchor = anchor;
    return true;
  }
  private dismissKeyboardMenu(anchor: string): void {
    if (this.keyboardMenuAnchor === anchor) { this.keyboardMenuAnchor = ''; }
  }
  private sendSeek(token: string, value: number, commit: boolean): void {
    if (!token || token !== this.view.playback.token || !this.allowed('seek', '', value)) { return; }
    const target = Math.round(Math.max(0, Math.min(value, this.duration())));
    if (this.callbacks.seek) { this.callbacks.seek(token, target, commit); }
    else if (commit) { this.issue('seek', '', target); }
  }
  private commitSeek(token: string, value: number): void {
    this.sendSeek(token, value, true);
  }
  private ticket(track: NativeMusicTrack): MusicDragTicket {
    const result = new MusicDragTicket(); result.trackId = track.track_id; result.importOperation = track.import_operation;
    result.sha256 = track.sha256; result.revision = this.view.library.library_revision; result.order = this.view.library.order.slice(); return result;
  }
  private owns(ticket: MusicDragTicket): boolean {
    const track = this.view.library.tracks.find((entry: NativeMusicTrack): boolean => entry.track_id === ticket.trackId);
    return this.canChange() && this.expanded && ticket.revision === this.view.library.library_revision && !!track &&
      ticket.importOperation === track.import_operation && ticket.sha256 === track.sha256 &&
      JSON.stringify(ticket.order) === JSON.stringify(this.view.library.order);
  }
  private viewChanged(): void {
    if (this.drag && !this.owns(this.drag)) { this.finishDrag(false); }
    if (this.view.playback.background || (this.keyboardMenuAnchor !== 'player' && !this.view.library.order.includes(this.keyboardMenuAnchor))) {
      this.keyboardMenuAnchor = '';
    }
    const order: string = JSON.stringify(this.view.library.order);
    // Lyrics/visibility CAS can change a revision without moving any fixed-height
    // row. Preserve those measured positions, but discard geometry after reorder.
    if (this.measuredOrder && this.measuredOrder === order) {
      this.rowAreas.forEach((area: MusicRowArea): void => { area.revision = this.view.library.library_revision; });
    } else { this.rowAreas.clear(); }
    this.measuredOrder = order;
  }
  private beginDrag(ticket: MusicDragTicket): void {
    this.finishDrag(false); if (!this.owns(ticket)) { return; }
    this.drag = ticket; this.dragTimer = setInterval((): void => this.scrollDrag(), 16);
    this.onDragging(true);
  }
  private eventY(event: GestureEvent): number {
    if (event.fingerList.length !== 1) { return -1; }
    const y: number = event.fingerList[0].globalY; return Number.isFinite(y) ? y : -1;
  }
  private dragMoved(event: GestureEvent): void {
    if (!this.drag || !this.owns(this.drag)) { this.finishDrag(false); return; }
    this.dragY = this.eventY(event); this.findTarget();
  }
  private findTarget(): void {
    this.dragTarget = ''; this.dragAfter = false;
    if (!this.drag || this.dragY < this.playlistTop || this.dragY > this.playlistTop + this.playlistHeight) { return; }
    for (const id of this.view.library.order) {
      const area = this.rowAreas.get(id);
      if (id !== this.drag.trackId && area && area.revision === this.drag.revision && this.dragY >= area.top && this.dragY <= area.top + area.height) {
        this.dragTarget = id; this.dragAfter = this.dragY >= area.top + area.height / 2; return;
      }
    }
  }
  private scrollDrag(): void {
    if (!this.drag || !this.owns(this.drag)) { this.finishDrag(false); return; }
    if (this.dragY < this.playlistTop - 32 || this.dragY > this.playlistTop + this.playlistHeight + 32 || this.playlistHeight <= 0) { return; }
    const delta: number = this.dragY < this.playlistTop + Math.min(64, this.playlistHeight / 3) ? -12 :
      this.dragY > this.playlistTop + this.playlistHeight - Math.min(64, this.playlistHeight / 3) ? 12 : 0;
    if (delta !== 0) { try { this.playlistScroller.scrollBy(0, delta); this.findTarget(); } catch (_) { this.finishDrag(false); } }
  }
  private finishDrag(commit: boolean): void {
    const ticket = this.drag, target: string = this.dragTarget, after: boolean = this.dragAfter;
    const accepted: boolean = commit && !!ticket && this.owns(ticket) && !!target && this.view.library.order.includes(target);
    this.drag = undefined; this.dragTarget = ''; this.dragAfter = false; this.dragY = -1;
    if (this.dragTimer !== -1) { clearInterval(this.dragTimer); this.dragTimer = -1; }
    if (ticket) { this.onDragging(false); }
    if (!accepted || !ticket) { return; }
    const order: string[] = this.view.library.order.filter((id: string): boolean => id !== ticket.trackId);
    order.splice(order.indexOf(target) + (after ? 1 : 0), 0, ticket.trackId);
    if (JSON.stringify(order) !== JSON.stringify(this.view.library.order)) { this.callbacks.reorder(order); }
  }
  private rowArea(trackId: string, area: Area): void {
    this.measuredOrder = JSON.stringify(this.view.library.order);
    if (typeof area.globalPosition.y !== 'number' || typeof area.height !== 'number' || !Number.isFinite(area.globalPosition.y) || !Number.isFinite(area.height) || area.height <= 0) {
      this.rowAreas.delete(trackId); return;
    }
    const value = new MusicRowArea(); value.revision = this.view.library.library_revision; value.top = area.globalPosition.y; value.height = area.height; this.rowAreas.set(trackId, value);
  }
  private listArea(area: Area): void {
    this.playlistTop = typeof area.globalPosition.y === 'number' && Number.isFinite(area.globalPosition.y) ? area.globalPosition.y : 0;
    this.playlistHeight = typeof area.height === 'number' && Number.isFinite(area.height) ? Math.max(0, area.height) : 0;
  }

  @Builder
  private trackActions(track: NativeMusicTrack) {
    this.renderMenu('music-track:' + track.track_id, this.trackMenu(track))
  }
  @Builder
  private panelActions() {
    this.renderMenu('music-panel', this.panelMenu())
  }
  @Builder
  private relinkActions() {
    this.renderMenu('music-relink', [this.menuAction('浏览文件', 0xe2a4, 'relink_windows_batch'),
      this.menuAction('从系统音频选择', 0xf04c4, 'relink_windows_batch_audio')])
  }
  @Builder
  private glyph(code: number, size: number, color: string) {
    Text(String.fromCodePoint(code)).fontFamily('MorrowIcons').fontSize(size).fontColor(color)
  }
  @Builder
  private iconAction(code: number, description: string, action: string, size: number = 22, trackId: string = '', value: number = 0) {
    Button({ type: ButtonType.Normal }) { this.glyph(code, size, this.muted) }
      .id(this.controlId('music-' + action + (trackId ? '-' + trackId : ''))).width(40).height(40).padding(0).backgroundColor(Color.Transparent)
      .borderRadius(this.round(12)).enabled(this.allowed(action, trackId, value)).accessibilityText(this.t(description)).bindTips(this.t(description))
      .onClick((): void => this.issue(action, trackId, value))
  }
  @Builder
  private trackCover() {
    Button({ type: ButtonType.Normal }) {
      Stack() {
        if (this.view.coverUri && this.failedCover !== this.view.coverUri) {
          ForEach([this.view.coverUri], (uri: string): void => {
            Image(uri).id(this.controlId('music-cover-image')).width('100%').height('100%').objectFit(ImageFit.Cover)
              .onError((): void => { if (this.view.coverUri === uri) { this.failedCover = uri; } })
          }, (uri: string): string => uri)
        } else {
          Row() { this.glyph(0xf554, 30, this.accent) }.width('100%').height('100%').justifyContent(FlexAlign.Center)
            .linearGradient({ colors: [[alpha(this.accent, .4), 0], [alpha(this.ink, .025), 1]], angle: 135 })
        }
      }.width('100%').height('100%')
    }.id(this.controlId('music-cover')).width(48).height(48).padding(0).borderRadius(this.round(12)).clip(true)
      .backgroundColor(Color.Transparent).accessibilityText(this.t('更换歌曲封面')).bindTips(this.t('更换歌曲封面'))
      .enabled(this.allowed('cover_choose')).onClick((): void => this.issue('cover_choose'))
  }
  @Builder
  private recoveryAction(label: string, action: string, trackId: string = '', spoolId: string = '') {
    Button(this.t(label), { type: ButtonType.Normal }).fontFamily(this.family()).fontSize(10).fontColor(this.accent)
      .padding({ left: 8, right: 8, top: 8, bottom: 8 }).backgroundColor(Color.Transparent).borderRadius(this.round(10))
      .enabled(this.allowed(action, trackId, 0, spoolId)).onClick((): void => this.issue(action, trackId, 0, spoolId))
  }
  @Builder
  private songTool(glyph: number, label: string, action: string, trackId: string = '') {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 5 }) {
        this.glyph(glyph, 14, this.accent)
        Text(this.t(label)).fontFamily(this.family()).fontSize(10).fontColor(this.accent)
          .wordBreak(WordBreak.BREAK_WORD).flexShrink(1)
      }
    }.padding({ left: 8, right: 8, top: 8, bottom: 8 }).constraintSize({ minHeight: 36, maxWidth: '100%' })
      .backgroundColor(Color.Transparent).borderRadius(this.round(10)).accessibilityText(this.t(label))
      .enabled(this.allowed(action, trackId)).id(this.controlId('music-' + action))
      .onClick((): void => this.issue(action, trackId))
  }
  @Builder
  private dragHandle(track: NativeMusicTrack, captured: MusicDragTicket) {
    Row() { this.glyph(0xf6e3, 19, this.muted) }.width(36).height(40).justifyContent(FlexAlign.Center)
      .opacity(this.canChange() ? 1 : .3).accessibilityText(this.t('拖拽排序')).bindTips(this.t('拖拽排序'))
      .id(this.controlId('music-drag-' + track.track_id))
      .gesture(GestureGroup(GestureMode.Sequence,
        LongPressGesture({ fingers: 1, repeat: false, duration: 380 }).onAction((): void => this.beginDrag(captured)),
        PanGesture({ fingers: 1, direction: PanDirection.All }).onActionUpdate((event: GestureEvent): void => this.dragMoved(event))
          .onActionEnd((event: GestureEvent): void => { this.dragMoved(event); this.finishDrag(true); })
      ).onCancel((): void => this.finishDrag(false)))
  }
  @Builder
  private trackRow(track: NativeMusicTrack) {
    Stack() {
      Row() {
        this.dragHandle(track, this.ticket(track))
        Button({ type: ButtonType.Normal }) {
          Row({ space: 4 }) {
            Text((this.view.library.order.indexOf(track.track_id) + 1).toString().padStart(2, '0'))
              .fontFamily(this.family()).fontSize(9).fontColor(this.muted).constraintSize({ minWidth: 18 })
            Text(track.title || track.name).fontFamily(this.family()).fontSize(10)
              .fontColor(track.track_id === this.view.library.selected_track_id ? this.accent : this.ink)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          }.width('100%').height(40)
            .bindContextMenuByResponseType(this.trackActions(track), ResponseType.LongPress)
        }.height(40).layoutWeight(1).padding({ left: 4, right: 4 }).borderRadius(this.round(8)).backgroundColor(Color.Transparent)
          .id(this.controlId('music-track-' + track.track_id)).focusable(this.expanded && this.surfaceActive)
          .accessibilityText(track.title || track.name).accessibilitySelected(track.track_id === this.view.library.selected_track_id)
          .enabled(this.canChange() && this.expanded).onClick((): void => this.selectRow(track))
          .bindContextMenuByResponseType(this.trackActions(track), ResponseType.RightClick)
          .onKeyEvent((event: KeyEvent): boolean => this.openKeyboardMenu(event, track.track_id))
          .bindMenu(this.keyboardMenuAnchor === track.track_id, this.trackActions(track),
            { onDisappear: (): void => this.dismissKeyboardMenu(track.track_id) })
        this.iconAction(0xf647, '移出播放列表', 'remove', 14, track.track_id)
      }.width('100%').padding({ left: 8, right: 2 }).borderRadius(this.round(10)).backgroundColor(Color.Transparent)
      if (track.track_id === this.view.library.selected_track_id) {
        RecessedGlassRelief({ style: this.style, depth: this.depth, depthMultiplier: -.8, dark: this.dark, surface: this.surface,
          radius: this.round(10), frame: this.relief })
      }
      if (this.dragTarget === track.track_id) {
        Divider().color(this.accent).strokeWidth(2).position({ left: 8, right: 8, top: this.dragAfter ? undefined : 0, bottom: this.dragAfter ? 0 : undefined })
          .hitTestBehavior(HitTestMode.None)
      }
    }.width('100%').height(40).onAreaChange((_old: Area, next: Area): void => this.rowArea(track.track_id, next))
  }
  @Builder
  private windowsPlaylist() {
    Column({ space: 6 }) {
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, justifyContent: FlexAlign.SpaceBetween }) {
        Text(this.t('待关联的 Windows 曲目')).fontFamily(this.family()).fontSize(10).fontColor(this.ink)
        if (this.view.library.windows_tracks.some((track: WindowsMusicTrack): boolean => !!track.filename_sha256)) {
          Button(this.t('按文件名批量关联') + ' ▾', { type: ButtonType.Normal }).fontFamily(this.family()).fontSize(10)
            .fontColor(this.accent).backgroundColor(Color.Transparent).height(38).padding({ left: 8, right: 8 })
            .id(this.controlId('music-relink-windows-batch')).enabled(this.allowed('relink_windows_batch'))
            .accessibilityText(this.t('按文件名批量关联'))
            .bindMenu(this.relinkActions())
        }
      }.width('100%')
      List() {
        ForEach(this.view.library.windows_tracks, (track: WindowsMusicTrack) => {
          ListItem() {
            Row({ space: 4 }) {
              Column({ space: 3 }) {
                Text(track.title || track.name).fontFamily(this.family()).fontSize(10).fontColor(this.ink)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                if (track.title && track.title !== track.name || track.previous_selection) {
                  Text(track.name + (track.previous_selection ? ' · ' + this.t('Windows 上次选中') : ''))
                    .fontFamily(this.family()).fontSize(9).fontColor(this.muted)
                    .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                }
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              Button(this.t('关联音频'), { type: ButtonType.Normal }).fontFamily(this.family()).fontSize(10)
                .fontColor(this.accent).backgroundColor(Color.Transparent).height(40).padding({ left: 8, right: 8 })
                .id(this.controlId('music-relink:' + track.track_id)).accessibilityText(this.t('关联音频') + ' · ' + (track.title || track.name))
                .enabled(this.allowed('relink_windows', track.track_id)).onClick((): void => this.issue('relink_windows', track.track_id))
            }.height(44).width('100%')
          }
        }, (track: WindowsMusicTrack): string => track.track_id)
      }.width('100%').height(Math.min(220, this.view.library.windows_tracks.length * 44)).scrollBar(BarState.Off)
        .id(this.controlId('music-windows-playlist'))
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
  @Builder
  private playlist() {
    Column({ space: 4 }) {
      Divider().color(this.line).margin({ top: 12, bottom: 12 })
      if (!this.view.library.tracks.length && !this.view.library.windows_tracks.length) {
        Text(this.t('播放列表还是空的')).fontFamily(this.family()).fontSize(10).fontColor(this.muted).padding({ bottom: 8 })
      }
      List({ scroller: this.playlistScroller }) {
        ForEach(this.view.library.tracks, (track: NativeMusicTrack): void => {
          ListItem() { this.trackRow(track) }
        }, (track: NativeMusicTrack): string => track.track_id + ':' + track.import_operation)
      }.width('100%').height(Math.min(240, this.view.library.tracks.length * 40)).onAreaChange((_old: Area, next: Area): void => this.listArea(next))
        .onScroll((): void => this.findTarget()).scrollBar(BarState.Off).enableScrollInteraction(!this.drag)
      if (this.view.library.windows_tracks.length > 0) { this.windowsPlaylist() }
      StyledSwitch({ controlId: this.controlId('music-online-lyrics'), checked: this.view.library.online_lyrics, controlEnabled: this.canChange(),
        theme: this.switchTheme(), ink: this.ink, muted: this.muted, paletteBackground: this.paletteBackground,
        title: this.t('自动联网补全歌词'), detail: this.t('本地文件 → 内嵌 → LRCLIB'),
        fontFamily: this.family(), titleSize: 10, detailSize: 9, tile: true, dense: true, motion: this.motion,
        onChange: (checked: boolean): void => this.issue('lyrics_online', '', checked ? 1 : 0) })
      if (this.current()) {
        Row({ space: 5 }) {
          if (this.view.lyricsLoading) { LoadingProgress().width(14).height(14).color(this.accent).enableLoading(this.motion && this.expanded) }
          Text(this.lyricsStatus()).fontFamily(this.family()).fontSize(10).fontColor(this.muted)
            .layoutWeight(1).wordBreak(WordBreak.BREAK_WORD).id(this.controlId('music-lyrics-status'))
        }.width('100%')
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(4) } }) {
          if (this.view.canRetryLyrics) {
            this.songTool(0xe514, '重试匹配歌词', 'lyrics_retry', this.view.library.selected_track_id)
          }
          this.songTool(0xf120, '封面', 'cover_choose')
          this.songTool(0xe67c, '搜索歌词', 'lyrics_search_open')
          this.songTool(0xe616, '查看歌词', 'lyrics_view')
          this.songTool(0xf06f9, '导入歌词', 'lyrics_import')
        }.width('100%')
      }
      Flex({ wrap: FlexWrap.Wrap }) {
        this.recoveryAction('导入音频和同名 LRC', 'add_with_lyrics')
        if (this.view.supportsFolderSelection) { this.recoveryAction('导入音乐文件夹', 'add_folder') }
      }.width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
  @Builder
  private playlistBody() {
    if (this.playlistVisited) { this.playlist() }
  }
  @Builder
  private recovery() {
    Column({ space: 4 }) {
      if (this.view.canRetryRead) { this.recoveryAction('重新核对曲库', 'read_retry') }
      if (this.view.canRetryMutation) { this.recoveryAction('核对原写入', 'mutation_retry') }
      if (this.view.canDiscardKnownMutation) { this.recoveryAction('取消未写入的更改', 'mutation_discard_known') }
      if (this.view.canRetryBegin) { this.recoveryAction('核对原导入登记', 'begin_retry') }
      if (this.view.canInspectImport) { this.recoveryAction('核对原导入', 'import_inspect') }
      if (this.view.canContinueImport) { this.recoveryAction('继续原导入', 'import_continue') }
      if (this.view.canReconcileImport) { this.recoveryAction('核对已保留的音乐', 'import_reconcile') }
      if (this.view.canFinishImport) { this.recoveryAction('完成原导入', 'import_finish') }
      ForEach(this.view.spools, (spool: MusicSpoolView): void => {
        Column({ space: 4 }) {
          Text(spool.name).fontFamily(this.family()).fontSize(10).fontColor(this.ink).width('100%')
          Text(this.t('保留了完整文件，等待确认导入。')).fontFamily(this.family()).fontSize(9).fontColor(this.muted).width('100%')
          if (spool.originalSaved) { this.recoveryAction('核对原导入', 'spool_resume', '', spool.spoolId) }
          ForEach(spool.choices, (choice: MusicRecoveryChoice): void => {
            this.recoveryAction(this.t('继续原导入') + ' · ' + (choice.title || choice.trackId) + ' · ' + choice.phase, 'spool_resume', choice.trackId, spool.spoolId)
          }, (choice: MusicRecoveryChoice): string => choice.trackId)
          if (spool.canStart) { this.recoveryAction('导入保留的文件', 'spool_start', '', spool.spoolId) }
        }.width('100%').padding({ top: 4, bottom: 4 }).alignItems(HorizontalAlign.Start)
      }, (spool: MusicSpoolView): string => spool.spoolId)
      if (this.view.diagnostics.length > 0) {
        ForEach(this.view.diagnostics, (message: string): void => { Text(message).fontFamily(this.family()).fontSize(9).fontColor(this.muted).width('100%') })
        Row() { this.recoveryAction('重试关闭原文件', 'retry_io'); this.recoveryAction('清理旧播放缓存', 'cleanup_cache') }.width('100%')
      }
      if (this.allowed('retry_close')) { this.recoveryAction('重试关闭播放器', 'retry_close') }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      Row({ space: 7 }) {
        this.glyph(0xf7bd, 17, this.accent)
        Text(this.t('随身听')).fontFamily(this.family()).fontSize(12).fontWeight(600).fontColor(this.ink).layoutWeight(1)
        this.iconAction(0xf537, '导入音乐', 'add', 18)
      }.width('100%').id(this.controlId('music-panel-heading'))
        .bindContextMenuByResponseType(this.panelActions(), ResponseType.LongPress)
      Stack() {
        Row({ space: 10 }) {
          this.trackCover()
          Column({ space: 4 }) {
            Text(this.current()?.title || this.t(this.view.library.windows_tracks.length > 0 ? '待关联的 Windows 曲目' : '留一点空间给音乐'))
              .fontFamily(this.family()).fontSize(11).lineHeight(15.4).fontColor(this.ink)
              .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
            Text(this.status()).fontFamily(this.family()).fontSize(9).fontColor(this.muted).width('100%')
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.width('100%').padding(8).borderRadius(this.round(14)).backgroundColor(Color.Transparent)
        RecessedGlassRelief({ style: this.style, depth: this.depth, depthMultiplier: -.8, dark: this.dark, surface: this.surface,
          radius: this.round(14), frame: this.relief })
      }.width('100%').height(64).margin({ top: 8 })
      Row() {
        this.iconAction(0xf0193, '上一首', 'previous')
        Button({ type: ButtonType.Normal }) {
          Text(String.fromCodePoint(this.view.playback.phase === 'playing' ? 0xf0056 : 0xf00a0))
            .fontFamily('MorrowIcons').fontSize(24).fontColor(this.accent)
        }
          .id(this.controlId('music-toggle')).width(40).height(40).padding(0).backgroundColor(alpha(this.accent, .12)).borderRadius(this.round(12))
          .enabled(this.allowed('toggle')).accessibilityText(this.t(this.view.playback.phase === 'playing' ? '暂停音乐' : '播放音乐'))
          .bindTips(this.t(this.view.playback.phase === 'playing' ? '暂停音乐' : '播放音乐')).onClick((): void => this.issue('toggle'))
        this.iconAction(0xf0192, '下一首', 'next')
        Button({ type: ButtonType.Normal }) { this.glyph(0xf00d0, 21, this.expanded ? this.accent : this.muted) }
          .id(this.controlId('music-playlist-toggle')).width(40).height(40).padding(0).backgroundColor(Color.Transparent).borderRadius(this.round(12))
          .accessibilityText(this.t(this.expanded ? '收起播放列表' : '展开播放列表')).accessibilitySelected(this.expanded)
          .bindTips(this.t(this.expanded ? '收起播放列表' : '展开播放列表')).onClick((): void => this.togglePlaylist())
      }.width('100%').justifyContent(FlexAlign.SpaceBetween).margin({ top: 12 })
      if (this.current()) {
        ForEach([this.view.playback.token], (token: string): void => {
          AppearanceSlider({ sliderId: this.controlId('music-seek'), label: this.t('播放进度'), value: this.positionMs(), max: Math.max(1, this.duration()),
            transport: true, acceptInput: this.canSeek(), visualStyle: this.style, motion: this.motion, depth: this.depth,
            dark: this.dark, surface: this.surface, ink: this.ink, accent: this.accent,
            onPreview: (value: number): void => this.sendSeek(token, value, false),
            onCommit: (value: number): void => this.commitSeek(token, value),
            onCancel: (): void => { this.callbacks.cancelSeek?.(token); } })
        }, (token: string): string => token)
        Row() {
          Text(this.clock(this.positionMs())).fontFamily(this.family()).fontSize(9).fontColor(this.seeking() ? this.accent : this.muted)
            .id(this.controlId('music-elapsed'))
          Blank()
          Text(this.clock(this.duration())).fontFamily(this.family()).fontSize(9).fontColor(this.muted).id(this.controlId('music-duration'))
        }.width('100%')
        Row() {
          Text(this.t('底部显示歌词')).fontFamily(this.family()).fontSize(10).fontColor(this.muted).layoutWeight(1)
          StyledSwitch({ controlId: this.controlId('music-lyrics-toggle'), checked: this.view.library.show_lyrics, controlEnabled: this.canChange(),
            theme: this.switchTheme(), ink: this.ink, muted: this.muted, paletteBackground: this.paletteBackground,
            title: this.t('底部显示歌词'), motion: this.motion,
            onChange: (checked: boolean): void => this.issue('lyrics_toggle', '', checked ? 1 : 0) })
        }.width('100%').margin({ top: 7 })
        Text(this.t(this.view.library.show_lyrics && !this.hasCurrentLyrics() ? '从播放列表菜单导入 LRC 歌词' : '播放列表与歌词自动保存'))
          .fontFamily(this.family()).fontSize(9).fontColor(this.muted).width('100%').margin({ top: 4 })
      }
      if (this.view.error || this.view.playback.error || this.view.library.error) {
        Text(musicErrorLabel(this.view.error || this.view.playback.error || this.view.library.error, this.locale))
          .fontFamily(this.family()).fontSize(10).fontColor(this.accent).width('100%').margin({ top: 8 })
      }
      if (this.view.notice) { Text(this.t(this.view.notice)).fontFamily(this.family()).fontSize(9).fontColor(this.muted).width('100%').margin({ top: 4 }) }
      if (this.view.unsavedLyricsTrackId) {
        Text((this.view.unsavedLyricsTitle || this.view.unsavedLyricsTrackId) + ' · ' + this.t('已读取完整歌词，尚未保存。请查看歌词保留的全文。'))
          .fontFamily(this.family()).fontSize(10).fontColor(this.accent).width('100%').margin({ top: 4 })
        this.recoveryAction('查看未保存的原歌词', 'lyrics_view', this.view.unsavedLyricsTrackId)
      }
      if (!this.seeking() && (this.view.working || this.view.library.busy || this.view.playback.busy)) {
        Progress({ value: 0, type: ProgressType.Linear }).height(2).width('100%').color(this.accent).margin({ top: 6 })
      }
      CollapsiblePanel({ expanded: this.expanded, animate: this.motion, vertical: true,
        panelId: this.controlId('music-playlist'), content: (): void => this.playlistBody() })
      this.recovery()
    }.width('100%').alignItems(HorizontalAlign.Start)
      .id(this.controlId('music-panel-menu')).focusable(this.surfaceActive)
      .bindContextMenuByResponseType(this.panelActions(), ResponseType.RightClick)
      .onKeyEvent((event: KeyEvent): boolean => this.openKeyboardMenu(event, 'player'))
      .bindMenu(this.keyboardMenuAnchor === 'player', this.panelActions(),
        { onDisappear: (): void => this.dismissKeyboardMenu('player') })
  }
}
