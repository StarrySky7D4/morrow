import { CardTimeLabel, cardTimeLabel } from '../model/CardTime';

@Component
export struct CardCreationTime {
  @Prop @Watch('refresh') created: number = 0;
  @Prop @Watch('refresh') locale: string = 'zh';
  @Prop @Watch('refresh') full: boolean = false;
  @Prop @Watch('refresh') active: boolean = false;
  @Prop labelId: string = '';
  @Prop family: string = 'HarmonyOS Sans';
  @Prop muted: string = '#6C667A';
  @State private label: CardTimeLabel = new CardTimeLabel();
  private visible: boolean = false;
  private mounted: boolean = false;
  private timeout: number = -1;

  aboutToAppear(): void { this.mounted = true; this.refresh(); }
  aboutToDisappear(): void {
    this.mounted = false;
    this.visible = false;
    this.stop();
  }

  private stop(): void {
    if (this.timeout !== -1) {
      clearTimeout(this.timeout);
      this.timeout = -1;
    }
  }

  private refresh(): void {
    this.stop();
    if (!this.mounted) { return; }
    const now = Date.now();
    const label = cardTimeLabel(this.created, now, this.locale, this.full);
    this.label = label;
    if (!this.active || !this.visible || !label.refreshAt) { return; }
    const timer = setTimeout((): void => {
      if (this.timeout !== timer) { return; }
      this.timeout = -1;
      this.refresh();
    }, Math.max(1, label.refreshAt - now));
    this.timeout = timer;
  }

  build() {
    Text(this.label.text).id(this.labelId).fontFamily(this.family).fontSize(this.full ? 11 : 9)
      .fontColor(this.muted).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      .accessibilityText(this.label.absolute).bindTips(this.label.absolute)
      .onVisibleAreaChange([0], (visible: boolean): void => {
        this.visible = visible;
        if (visible) { this.refresh(); } else { this.stop(); }
      })
  }
}
