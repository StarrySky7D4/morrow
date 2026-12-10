import { AnimatorResult, curves } from '@kit.ArkUI';
import { DialogRefractionLight, dialogRefractionSourceId, RefractionMotion } from '../model/CanvasRefraction';
import { DialogRefraction } from './DialogRefraction';

@Component
export struct StudioDialogLayer {
  @Prop @Watch('sync') animate: boolean = true;
  @Prop @Watch('sync') closing: boolean = false;
  @Prop focusEnabled: boolean = true;
  @Prop dimColor: string = '#33000000';
  @Prop refractionKey: string = '';
  @Prop refractionTarget: string = '';
  @Prop refractionSource: string = '';
  @Prop refractionRadius: number = 28;
  refractionLight?: DialogRefractionLight;
  refractionMotion?: RefractionMotion;
  @BuilderParam content: () => void;
  onDismiss: () => void = (): void => {};
  onExitComplete: () => void = (): void => {};
  onRefractionChanged: () => void = (): void => {};

  @State private progress: number = 0;
  @State private panelLayout: string = '';
  private shown: boolean = false;
  private exitReported: boolean = false;
  private generation: number = 0;
  private animator: AnimatorResult | undefined = undefined;
  private readonly barrierCurve = curves.cubicBezierCurve(.25, .1, .25, 1);
  private readonly panelCurve = curves.cubicBezierCurve(.215, .61, .355, 1);

  aboutToAppear(): void {
    this.progress = this.animate || this.closing ? 0 : 1;
  }

  aboutToDisappear(): void {
    this.shown = false;
    this.cancel();
    this.reportExit();
  }

  private cancel(): void {
    this.generation++;
    const animator = this.animator;
    this.animator = undefined;
    if (animator) {
      try { animator.cancel(); } catch (_) { /* Its callbacks no longer own this layer. */ }
    }
  }

  private reportExit(): void {
    if (!this.closing || this.exitReported) { return; }
    this.exitReported = true;
    this.onExitComplete();
  }

  private settle(target: number): void {
    this.animator = undefined;
    this.progress = target;
    if (target === 0) { this.reportExit(); }
  }

  private sync(): void {
    if (!this.shown) { return; }
    if (!this.closing) { this.exitReported = false; }
    const target = this.closing ? 0 : 1;
    const from = this.progress;
    this.cancel();
    if (!this.animate || from === target) { this.settle(target); return; }
    const generation = this.generation;
    try {
      const animator = this.getUIContext().createAnimator({
        duration: Math.max(1, Math.round(260 * Math.abs(target - from))), easing: 'linear',
        delay: 0, fill: 'forwards', direction: 'normal', iterations: 1, begin: from, end: target
      });
      this.animator = animator;
      animator.onFrame = (value: number): void => {
        if (this.shown && generation === this.generation) { this.progress = Math.max(0, Math.min(1, value)); }
      };
      const finished = (): void => {
        if (this.shown && generation === this.generation) { this.settle(target); }
      };
      animator.onFinish = finished;
      animator.onCancel = finished;
      animator.play();
    } catch (_) {
      this.cancel();
      this.settle(target);
    }
  }

  private panelScale(): number {
    return .96 + .04 * this.panelCurve.interpolate(this.progress);
  }

  private rememberPanel(area: Area): void {
    if (!this.refractionTarget) { return; }
    const layout = JSON.stringify([area.width, area.height, area.globalPosition.x, area.globalPosition.y]);
    if (this.panelLayout !== layout) { this.panelLayout = layout; }
  }

  build() {
    Stack() {
      Rect().width('100%').height('100%').fill(this.dimColor).opacity(this.barrierCurve.interpolate(this.progress))
        .accessibilityLevel('no').onClick(() => { if (!this.closing) { this.onDismiss(); } })
      if (this.progress === 1 && !this.closing && this.refractionKey && this.refractionTarget && this.panelLayout) {
        DialogRefraction({ sceneKey: this.refractionKey + this.panelLayout, targetId: this.refractionTarget,
          sourceId: this.refractionSource || dialogRefractionSourceId, radius: this.refractionRadius,
          dimColor: this.dimColor, light: this.refractionLight, motion: this.refractionMotion,
          onPatchChanged: this.onRefractionChanged })
      }
      // Match the panel's bounds so that the backdrop handles only outside taps.
      Stack() { this.content() }
        .opacity(this.progress).scale({ x: this.panelScale(), y: this.panelScale() })
        .hitTestBehavior(this.closing ? HitTestMode.None : HitTestMode.Default)
        .accessibilityLevel(this.closing ? 'no-hide-descendants' : 'auto')
        .onAreaChange((_, area: Area) => this.rememberPanel(area))
      if (this.closing) {
        Rect().width('100%').height('100%').fill(Color.Transparent).onClick(() => {})
          .hitTestBehavior(HitTestMode.Block).accessibilityLevel('no')
      }
    }.width('100%').height('100%').focusable(this.focusEnabled)
      .onKeyPreIme(() => this.closing).onKeyEvent(() => this.closing)
      .onAppear(() => { this.shown = true; this.sync(); })
  }
}
