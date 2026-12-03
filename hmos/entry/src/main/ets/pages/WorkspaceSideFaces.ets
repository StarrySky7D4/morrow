import { AnimatorResult, curves } from '@kit.ArkUI';

@Component
export struct WorkspaceSideFaces {
  @Prop @Watch('sync') codex: boolean = false;
  @Prop @Watch('sync') animate: boolean = true;
  @BuilderParam appearance: () => void;
  @BuilderParam assistant: () => void;

  @State private progress: number = 0;
  private readonly curve = curves.cubicBezierCurve(.215, .61, .355, 1);
  private animator: AnimatorResult | undefined = undefined;
  private generation: number = 0;
  private mounted: boolean = false;

  aboutToAppear(): void {
    this.mounted = true;
    this.progress = this.codex ? 1 : 0;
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
      try { animator.cancel(); } catch (_) { /* This animation no longer owns the panel. */ }
    }
  }

  private sync(): void {
    if (!this.mounted) { return; }
    const from = this.progress;
    const target = this.codex ? 1 : 0;
    this.cancel();
    if (from === target || !this.animate) { this.progress = target; return; }
    const generation = this.generation;
    try {
      const animator = this.getUIContext().createAnimator({
        duration: Math.max(1, Math.round(230 * Math.abs(target - from))), easing: 'linear', delay: 0, fill: 'forwards',
        direction: 'normal', iterations: 1, begin: from, end: target
      });
      this.animator = animator;
      animator.onFrame = (value: number): void => {
        if (this.mounted && generation === this.generation) { this.progress = value; }
      };
      const finish = (): void => {
        if (this.mounted && generation === this.generation) { this.progress = target; this.animator = undefined; }
      };
      animator.onFinish = finish;
      animator.onCancel = finish;
      animator.play();
    } catch (_) {
      this.cancel();
      this.progress = target;
    }
  }

  private angle(): number {
    const progress = this.curve.interpolate(this.progress);
    return (progress >= .5 ? progress - 1 : progress) * 180;
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.curve.interpolate(this.progress) >= .5) { this.assistant(); }
      else { this.appearance(); }
    }.width('100%').height('100%').rotate({ y: 1, angle: this.angle(), perspective: 833 })
      .hitTestBehavior(this.progress === (this.codex ? 1 : 0) ? HitTestMode.Default : HitTestMode.None)
  }
}
