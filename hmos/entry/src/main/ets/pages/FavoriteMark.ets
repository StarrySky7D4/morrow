import { AnimatorResult, curves } from '@kit.ArkUI';
import { FavoriteSwap, favoriteSwapMs } from '../model/CardDataSource';

const easeOutCubic = curves.cubicBezierCurve(.215, .61, .355, 1);

@Component
export struct FavoriteMark {
  @Prop favorite: boolean = false;
  @Prop revision: string = '';
  @Prop selectedColor: string = '#7662BA';
  @Prop idleColor: string = '#80777184';
  @Prop @Watch('activityChanged') active: boolean = false;
  swap?: FavoriteSwap;
  @State private progress: number = 1;
  private animator?: AnimatorResult;

  aboutToAppear(): void {
    if (!this.swap?.claim(this.revision) || !this.active) { return; }
    this.progress = 0;
    try {
      const animator = this.getUIContext().createAnimator({
        duration: favoriteSwapMs, begin: 0, end: 1, delay: 0, easing: 'linear',
        iterations: 1, direction: 'normal', fill: 'forwards'
      });
      this.animator = animator;
      animator.onFrame = (value: number): void => {
        if (this.animator === animator) { this.progress = Math.max(0, Math.min(1, value)); }
      };
      const finish = (): void => {
        if (this.animator === animator) { this.animator = undefined; this.progress = 1; }
      };
      animator.onFinish = finish;
      animator.onCancel = finish;
      animator.play();
    } catch (_) { this.stop(); this.progress = 1; }
  }

  private stop(): void {
    const animator = this.animator;
    this.animator = undefined;
    if (animator) { try { animator.cancel(); } catch (_) {} }
  }

  private activityChanged(): void {
    if (!this.active) { this.stop(); this.progress = 1; }
  }

  aboutToDisappear(): void { this.stop(); }

  private amount(outgoing: boolean): number {
    return outgoing ? 1 - this.progress : easeOutCubic.interpolate(this.progress);
  }

  @Builder
  private Mark(outgoing: boolean) {
    Text(String.fromCodePoint(this.favorite !== outgoing ? 0xf5d1 : 0xf5cf)).fontFamily('MorrowIcons').fontSize(17)
      .fontColor(this.favorite !== outgoing ? this.selectedColor : this.idleColor).width(17).height(17).textAlign(TextAlign.Center)
      .opacity(this.amount(outgoing)).scale({ x: .9 + this.amount(outgoing) * .1, y: .9 + this.amount(outgoing) * .1 })
  }

  build() {
    Stack() {
      if (this.progress < 1) { this.Mark(true) }
      this.Mark(false)
    }.width(17).height(17).accessibilityLevel('no-hide-descendants').hitTestBehavior(HitTestMode.None)
  }
}
