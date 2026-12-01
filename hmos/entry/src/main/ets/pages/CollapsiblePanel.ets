import { AnimatorResult, curves } from '@kit.ArkUI';

@Component
export struct CollapsiblePanel {
  @Prop @Watch('sync') expanded: boolean = true;
  @Prop @Watch('sync') animate: boolean = true;
  @Prop extent: number = 0;
  @Prop panelId: string = '';
  @BuilderParam content: () => void;
  @State private progress: number = 1;
  private mounted: boolean = false;
  private generation: number = 0;
  private animator: AnimatorResult | undefined = undefined;
  private readonly extentCurve = curves.cubicBezierCurve(.645, .045, .355, 1);
  private readonly opacityCurve = curves.cubicBezierCurve(0, 0, .58, 1);

  aboutToAppear(): void {
    this.progress = this.expanded ? 1 : 0;
    this.mounted = true;
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.cancel();
  }

  private cancel(): void {
    this.generation++;
    const animator = this.animator;
    this.animator = undefined;
    if (animator) {
      try { animator.cancel(); } catch (_) { /* Retired callbacks no longer own the panel. */ }
    }
  }

  private settle(target: number): void {
    this.animator = undefined;
    this.progress = target;
  }

  private sync(): void {
    if (!this.mounted) { return; }
    const target = this.expanded ? 1 : 0;
    const from = this.progress;
    this.cancel();
    if (!this.animate || from === target) { this.settle(target); return; }
    const generation = this.generation;
    try {
      const animator = this.getUIContext().createAnimator({
        duration: Math.max(1, Math.round((this.expanded ? 300 : 220) * Math.abs(target - from))),
        easing: 'linear', delay: 0, fill: 'forwards', direction: 'normal', iterations: 1, begin: from, end: target
      });
      this.animator = animator;
      animator.onFrame = (value: number): void => {
        if (this.mounted && generation === this.generation) { this.progress = Math.max(0, Math.min(1, value)); }
      };
      const finish = (): void => {
        if (this.mounted && generation === this.generation) { this.settle(target); }
      };
      animator.onFinish = finish;
      animator.onCancel = finish;
      animator.play();
    } catch (_) {
      this.cancel();
      this.settle(target);
    }
  }

  private widthFraction(): number { return this.extentCurve.interpolate(this.progress); }

  build() {
    // The non-interactive horizontal viewport measures the child at full width.
    // Its changing clip never reflows or replaces the controls inside the panel.
    Scroll() {
      Row() {
        this.content()
      }.width(this.extent).height('100%').alignItems(VerticalAlign.Top)
        .opacity(this.opacityCurve.interpolate(Math.min(1, this.widthFraction() * 1.4)))
        .translate({ x: -.045 * this.extent * (1 - this.widthFraction()) })
        .enabled(this.expanded)
    }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).edgeEffect(EdgeEffect.None)
      .enableScrollInteraction(false).align(Alignment.TopStart).clip(true).width(this.extent * this.widthFraction()).height('100%')
      .hitTestBehavior(this.expanded ? HitTestMode.Default : HitTestMode.None)
      .accessibilityLevel(this.expanded ? 'auto' : 'no-hide-descendants').id(this.panelId)
  }
}
