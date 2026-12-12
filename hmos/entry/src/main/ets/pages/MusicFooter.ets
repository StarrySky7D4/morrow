import { MusicUiCallbacks, MusicUiView } from '../model/MusicUi';
import { uiText } from '../model/UiStrings';
import { musicSourceLabel } from '../model/MusicLabels';
import { RotatingTip } from './RotatingTip';

@Component
export struct MusicFooterContent {
  @Prop view: MusicUiView = new MusicUiView();
  callbacks: MusicUiCallbacks = { action: (): void => {}, reorder: (): void => {} };
  @Prop fontFamily: string = '';
  @Prop locale: string = 'zh';
  @Prop accent: string = '#AE85AB';
  @Prop muted: string = '#787181';
  @Prop tipLines: string[] = [];
  @Prop rotateTips: boolean = false;
  private playing(): boolean {
    return this.view.playback.phase === 'playing' && !!this.view.playback.trackId &&
      this.view.playback.trackId === this.view.library.selected_track_id &&
      this.view.library.tracks.some((track): boolean => track.track_id === this.view.playback.trackId);
  }
  private lyricOverride(): string | undefined {
    if (!this.playing() || !this.view.library.show_lyrics) { return undefined; }
    const status = this.view.footerStatus;
    return status ? this.view.footerText + ' · ' + uiText(status, this.locale) : this.view.footerText;
  }
  private canToggle(): boolean {
    return this.playing() && this.view.controlsEnabled && this.view.canWrite && !this.view.working && !this.view.library.busy &&
      !this.view.library.unknown && !this.view.library.original_mutation && !this.view.library.import_plan && !this.view.playback.busy && !this.view.playback.background;
  }
  private toggleLabel(): string {
    return uiText(this.view.library.show_lyrics ? '底部显示提示语' : '底部显示歌词', this.locale);
  }
  private toggleLyrics(): void {
    if (this.canToggle()) { this.callbacks.action('lyrics_toggle', '', this.view.library.show_lyrics ? 0 : 1, ''); }
  }
  build() {
    Row({ space: 8 }) {
      if (this.playing()) { Text(String.fromCodePoint(0xf8ed)).fontFamily('MorrowIcons').fontSize(15).fontColor(this.accent) }
      else { Circle().width(6).height(6).fill(this.accent) }
      RotatingTip({ lines: this.tipLines, overrideText: this.lyricOverride(), rotationEnabled: this.rotateTips,
        family: this.fontFamily || 'HarmonyOS Sans', color: this.muted }).layoutWeight(1)
      Button({ type: ButtonType.Normal }) { Text(String.fromCodePoint(0xf06f9)).fontFamily('MorrowIcons').fontSize(17).fontColor(this.view.library.show_lyrics ? this.accent : this.muted) }
        .id('footer-lyrics-toggle').width(48).height(48).padding(0).backgroundColor(Color.Transparent).enabled(this.canToggle())
        .accessibilityText(this.toggleLabel()).bindTips(this.toggleLabel()).onClick((): void => this.toggleLyrics())
    }.width('100%').padding({ left: 14, right: 14, top: 4, bottom: 4 })
  }
}

@Component
export struct LyricsDialogContent {
  @Prop view: MusicUiView = new MusicUiView();
  @BuilderParam header: (title: string, subtitle: string) => void;
  onClose: () => void = (): void => {};
  @Prop fontFamily: string = '';
  @Prop locale: string = 'zh';
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#787181';
  @Prop accent: string = '#AE85AB';
  @Prop line: string = '#33787181';
  @Prop bodyHeight: number = 380;
  private lyricsText(): string {
    return this.view.unsavedLyrics || this.view.lyricsText || uiText('可导入歌词文件，或联网搜索。', this.locale);
  }
  private lyricsTitle(): string {
    return (this.view.unsavedLyrics ? this.view.unsavedLyricsTitle : this.view.lyricsTitle) || uiText('查看歌词', this.locale);
  }
  private lyricsSource(): string {
    return this.view.unsavedLyrics ? uiText('已读取完整歌词，尚未保存。', this.locale) :
      musicSourceLabel(this.view.lyricsSource, this.locale) || uiText('尚未读取到歌词', this.locale);
  }
  build() {
    Column() {
      this.header(this.lyricsTitle(), this.lyricsSource())
      Scroll() {
        Column({ space: 8 }) {
          if (!this.view.unsavedLyrics && this.view.lyricsUntimed) {
            Text(uiText('纯文本歌词', this.locale)).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(11).fontColor(this.muted).width('100%')
          }
          Text(this.lyricsText()).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(14).lineHeight(25.2).fontColor(this.ink)
            .copyOption(CopyOptions.LocalDevice).textSelectable(TextSelectableMode.SELECTABLE_FOCUSABLE)
            .focusOnTouch(true).width('100%').id('music-lyrics-text')
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.height('auto').width('100%').constraintSize({ maxHeight: this.bodyHeight }).align(Alignment.TopStart)
        .scrollBar(BarState.Off).id('music-lyrics-scroll')
      Divider().color(this.line).margin({ top: 20, bottom: 16 })
      Row() {
        Button(uiText('关闭', this.locale), { type: ButtonType.Normal }).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(12).fontColor(this.accent)
          .backgroundColor(Color.Transparent).height(40).onClick((): void => this.onClose()).id('music-lyrics-close')
      }.width('100%').justifyContent(FlexAlign.End)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
