const rotationIntervalMs: number = 14000;
const fadeDurationMs: number = 700;

@Component
export struct RotatingTip {
  @Prop @Watch('linesChanged') lines: string[] = [];
  @Prop @Watch('syncTimer') rotationEnabled: boolean = false;
  @Prop overrideText: string | undefined = undefined;
  @Prop family: string = 'HarmonyOS Sans';
  @Prop textSize: number = 11;
  @Prop textLineHeight: number = 18.7;
  @Prop color: string = '#787181';
  @State private index: number = 0;
  private timer: number = -1;
  private mounted: boolean = false;
  private lineKey: string = '';

  aboutToAppear(): void {
    this.mounted = true;
    this.linesChanged();
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.stopTimer();
  }

  private linesChanged(): void {
    const key = JSON.stringify(this.lines);
    if (key === this.lineKey) { this.syncTimer(); return; }
    this.lineKey = key;
    this.index = 0;
    this.stopTimer();
    this.syncTimer();
  }

  private stopTimer(): void {
    if (this.timer >= 0) { clearInterval(this.timer); this.timer = -1; }
  }

  private syncTimer(): void {
    if (!this.mounted || !this.rotationEnabled || this.lines.length < 2) { this.stopTimer(); return; }
    if (this.timer >= 0) { return; }
    this.timer = setInterval((): void => {
      if (this.overrideText === undefined) { this.index = (this.index + 1) % this.lines.length; }
    }, rotationIntervalMs);
  }

  private currentText(): string {
    return this.overrideText ?? this.lines[this.index] ?? '';
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      ForEach([this.currentText()], (text: string) => {
        Text(text).width('100%').fontFamily(this.family).fontSize(this.textSize).lineHeight(this.textLineHeight).fontColor(this.color)
          .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).accessibilityLevel('no')
          .transition(this.rotationEnabled ? TransitionEffect.OPACITY.animation({ duration: fadeDurationMs }) : TransitionEffect.IDENTITY)
      }, (text: string) => text)
    }.width('100%').accessibilityGroup(true).accessibilityText(this.currentText())
  }
}
