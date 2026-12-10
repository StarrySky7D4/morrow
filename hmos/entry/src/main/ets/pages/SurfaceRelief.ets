import { AnimatorResult, curves } from '@kit.ArkUI';
import { blendReliefFrame, ReliefFrame, reliefFrame, sameReliefFrame } from '../model/Appearance';
import { RecessedGlassRelief } from './RecessedGlassRelief';

const paintOutset: number = 6;
const easing = curves.cubicBezierCurve(.215, .61, .355, 1);

// Flutter NeumorphicSurface changes signed depth without replacing the control.
@Component
export struct SurfaceRelief {
  @Prop panelWidth: number = 0;
  @Prop panelHeight: number = 0;
  @Prop @Watch('sync') frame: ReliefFrame = reliefFrame('flat', 0, false, '#FFFFFF');
  @Prop @Watch('sync') radius: number = 0;
  @Prop @Watch('sync') animate: boolean = true;
  @State private displayed: ReliefFrame = reliefFrame('flat', 0, false, '#FFFFFF');
  @State private corner: number = 0;
  private target: ReliefFrame = reliefFrame('flat', 0, false, '#FFFFFF');
  private targetRadius: number = 0;
  private alive: boolean = false;
  private revision: number = 0;
  private animator: AnimatorResult | undefined = undefined;

  aboutToAppear(): void { this.alive = true; this.target = this.frame; this.targetRadius = this.radius; this.finish(); }
  aboutToDisappear(): void { this.alive = false; this.cancel(); }

  private cancel(): void {
    this.revision++;
    const animator = this.animator;
    this.animator = undefined;
    if (animator) { try { animator.cancel(); } catch (_) {} }
  }

  private finish(): void { this.displayed = this.target; this.corner = this.targetRadius; }

  private sync(): void {
    if (!this.alive) { return; }
    const changed = !sameReliefFrame(this.frame, this.target) || this.radius !== this.targetRadius;
    if (!changed && (this.animate || !this.animator)) { return; }
    const from = this.displayed, corner = this.corner;
    this.target = this.frame; this.targetRadius = this.radius;
    this.cancel();
    const revision = this.revision;
    if (!this.animate || (from.depth === 0 && this.target.depth === 0)) { this.finish(); return; }
    try {
      const animator = this.getUIContext().createAnimator({
        duration: 160, easing: 'linear', delay: 0, fill: 'forwards', direction: 'normal', iterations: 1, begin: 0, end: 1,
      });
      this.animator = animator;
      animator.onFrame = (progress: number): void => {
        if (!this.alive || revision !== this.revision) { return; }
        const t = easing.interpolate(progress);
        this.displayed = blendReliefFrame(from, this.target, t);
        this.corner = corner + (this.targetRadius - corner) * t;
      };
      const done = (): void => {
        if (this.alive && revision === this.revision) { this.animator = undefined; this.finish(); }
      };
      animator.onFinish = done;
      animator.onCancel = done;
      animator.play();
    } catch (_) { this.cancel(); this.finish(); }
  }

  private paintFrame(): ReliefFrame {
    const frame = this.displayed;
    return { depth: Math.abs(frame.depth), darkness: frame.darkness, surface: frame.surface, weights: frame.weights };
  }

  build() {
    Stack() {
      if (this.panelWidth > 0 && this.panelHeight > 0 && this.displayed.depth !== 0 && this.displayed.weights[0] < .999) {
        RecessedGlassRelief({ frame: this.paintFrame(), depthMultiplier: this.displayed.depth > 0 ? 1 : -1,
          radius: this.corner, paintOutset })
          .width(this.panelWidth + 2 * paintOutset).height(this.panelHeight + 2 * paintOutset)
          .position({ x: -paintOutset, y: -paintOutset }).clip(true)
      }
    }.width(this.panelWidth).height(this.panelHeight).clip(false)
      .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }
}
