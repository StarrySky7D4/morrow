import { MusicLyricsSearchView } from '../model/MusicUi';
import { MusicLyricOption } from '../model/MusicLyricsSearch';
import { uiText } from '../model/UiStrings';

@Component
export struct MusicLyricsSearchDialog {
  @Prop view: MusicLyricsSearchView = new MusicLyricsSearchView();
  @Prop fontFamily: string = '';
  @Prop locale: string = 'zh';
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#787181';
  @Prop accent: string = '#AE85AB';
  @Prop line: string = '#33787181';
  @Prop bodyHeight: number = 380;
  onSearch: (title: string, artist: string) => void = (): void => {};
  onChoose: (id: string) => void = (): void => {};
  onClose: () => void = (): void => {};
  @State private title: string = '';
  @State private artist: string = '';

  aboutToAppear(): void { this.title = this.view.title; this.artist = this.view.artist; }
  private t(value: string): string { return uiText(value, this.locale); }
  private family(): string { return this.fontFamily || 'HarmonyOS Sans'; }
  private canSearch(): boolean { return this.view.phase !== 'loading' && !!this.title.trim(); }
  private search(): void { if (this.canSearch()) { this.onSearch(this.title, this.artist); } }
  private subtitle(option: MusicLyricOption): string {
    const labels: string[] = [this.t(option.synced ? '同步歌词' : '纯文本歌词')];
    if (option.album) { labels.unshift(option.album); }
    if (option.duration > 0) {
      const seconds = Math.round(option.duration);
      labels.push(Math.floor(seconds / 60).toString() + ':' + (seconds % 60).toString().padStart(2, '0'));
    }
    return labels.join(' · ');
  }

  @Builder
  private optionRow(option: MusicLyricOption) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 10 }) {
        Column({ space: 4 }) {
          Text(option.title + (option.artist ? ' · ' + option.artist : '')).fontFamily(this.family()).fontColor(this.ink)
            .fontSize(13).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          Text(this.subtitle(option)).fontFamily(this.family()).fontColor(this.muted).fontSize(10)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Text('›').fontColor(this.muted).fontSize(20)
      }.width('100%')
    }.width('100%').id('music-lyric-option-' + option.id).borderRadius(8)
      .backgroundColor(Color.Transparent).padding({ top: 7, bottom: 7, left: 4, right: 6 })
      .onClick((): void => this.onChoose(option.id))
    Divider().color(this.line)
  }

  build() {
    Column({ space: 10 }) {
      Text(this.t('查找歌词')).fontFamily(this.family()).fontSize(18).fontWeight(FontWeight.Medium).fontColor(this.ink)
        .width('100%').id('music-lyrics-search-title')
      Text(this.t('按歌名和歌手查询 LRCLIB，选择对应版本。')).fontFamily(this.family()).fontSize(11).lineHeight(18.7)
        .fontColor(this.muted).width('100%')
      Scroll() {
        Column({ space: 7 }) {
          Text(this.t('歌名')).fontFamily(this.family()).fontSize(11).fontColor(this.muted).width('100%')
          TextInput({ text: this.title }).id('music-lyrics-query-title').fontFamily(this.family()).fontColor(this.ink)
            .height(42).width('100%').maxLength(1024).enterKeyType(EnterKeyType.Search)
            .accessibilityText(this.t('歌名')).onSubmit((): void => this.search()).onChange((value: string): void => { this.title = value; })
          Text(this.t('歌手（可选）')).fontFamily(this.family()).fontSize(11).fontColor(this.muted).width('100%').margin({ top: 5 })
          TextInput({ text: this.artist }).id('music-lyrics-query-artist').fontFamily(this.family()).fontColor(this.ink)
            .height(42).width('100%').maxLength(1024).enterKeyType(EnterKeyType.Search)
            .accessibilityText(this.t('歌手（可选）')).onSubmit((): void => this.search()).onChange((value: string): void => { this.artist = value; })
          if (this.view.phase === 'loading') {
            LoadingProgress().width(22).height(22).color(this.accent).accessibilityText(this.t('正在读取歌词…'))
          } else if (this.view.phase === 'failed' || this.view.phase === 'results' && !this.view.options.length) {
            Text(this.t(this.view.phase === 'failed' ? '无法连接歌词服务，请稍后重试或导入本地歌词。' : '没有找到歌词，试试调整歌名或歌手。'))
              .fontFamily(this.family()).fontSize(11).fontColor(this.muted).width('100%').margin({ top: 6 })
          } else {
            ForEach(this.view.options, (option: MusicLyricOption): void => {
              this.optionRow(option)
            }, (option: MusicLyricOption): string => option.id)
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.width('100%').constraintSize({ maxHeight: this.bodyHeight }).align(Alignment.TopStart).scrollBar(BarState.Auto)
      Row({ space: 8 }) {
        Button(this.t('取消'), { type: ButtonType.Normal }).fontFamily(this.family()).fontSize(12).fontColor(this.muted)
          .height(36).borderRadius(18).backgroundColor(Color.Transparent).onClick((): void => this.onClose())
        Button(this.t('搜索'), { type: ButtonType.Normal }).id('music-lyrics-search-submit').fontFamily(this.family()).fontSize(12)
          .height(36).borderRadius(18).padding({ left: 16, right: 16 }).backgroundColor(this.accent)
          .fontColor(Color.White).enabled(this.canSearch()).onClick((): void => this.search())
      }.width('100%').justifyContent(FlexAlign.End)
    }.width('100%').padding(22).alignItems(HorizontalAlign.Start)
  }
}
