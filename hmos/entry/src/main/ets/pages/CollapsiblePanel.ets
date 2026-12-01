import { AnimatorResult, curves } from '@kit.ArkUI';

@Component
export struct CollapsiblePanel {
  @Prop @Watch('sync') expanded: boolean = true;
  @Prop @Watch('sync') animate: boolean = true;
  @Prop vertical: boolean = false;
  @Prop extent: number = 0;
  @Prop panelId: string = '';
  @BuilderParam content: () => void;
  @State private progress: number = 1;
  @State private contentHeight: number = 0;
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

  private measureContent(area: Area): void {
    if (this.vertical && typeof area.height === 'number' && Number.isFinite(area.height) && area.height >= 0 && this.contentHeight !== area.height) {
      this.contentHeight = area.height;
    }
  }

  build() {
    // Measure the child at full extent so the animated clip retains its controls.
    Scroll() {
      Row() {
        this.content()
      }.width(this.vertical ? '100%' : this.extent).height(this.vertical ? undefined : '100%').alignItems(VerticalAlign.Top)
        .onAreaChange((_previous: Area, current: Area): void => this.measureContent(current))
        .opacity(this.opacityCurve.interpolate(Math.min(1, this.widthFraction() * 1.4)))
        .translate({ x: this.vertical ? 0 : -.045 * this.extent * (1 - this.widthFraction()),
          y: this.vertical ? -.065 * this.contentHeight * (1 - this.widthFraction()) : 0 })
        .enabled(this.expanded)
    }.scrollable(this.vertical ? ScrollDirection.Vertical : ScrollDirection.Horizontal).scrollBar(BarState.Off).edgeEffect(EdgeEffect.None)
      .enableScrollInteraction(false).align(Alignment.TopStart).clip(true)
      .width(this.vertical ? '100%' : this.extent * this.widthFraction())
      .height(this.vertical ? this.contentHeight * this.widthFraction() : '100%')
      .hitTestBehavior(this.expanded ? HitTestMode.Default : HitTestMode.None)
      .accessibilityLevel(this.expanded ? 'auto' : 'no-hide-descendants').id(this.panelId)
  }
}
