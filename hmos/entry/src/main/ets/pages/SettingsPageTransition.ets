import { AnimatorResult, curves } from '@kit.ArkUI';

@Component
export struct SettingsPageTransition {
  @Prop @Watch('sync') showSettings: boolean = false;
  @Prop @Watch('sync') animate: boolean = true;
  @Prop @Watch('focusAvailabilityChanged') focusEnabled: boolean = true;
  @StorageProp('hmos-ui-memory-pressure') @Watch('releaseHiddenSettings') memoryPressure: number = 0;
  @BuilderParam workspace: () => void;
  @BuilderParam settings: () => void;
  onSwitching: (busy: boolean) => void = (_busy: boolean): void => {};
  onPaneChanged: (settingsVisible: boolean) => void = (_settingsVisible: boolean): void => {};
  onFocusAvailable: () => void = (): void => {};
  @State private progress: number = 0;
  @State private switching: boolean = false;
  @State private settingsVisited: boolean = false;
  private mounted: boolean = false;
  private generation: number = 0;
  private animator: AnimatorResult | undefined = undefined;
  private readonly leave = curves.cubicBezierCurve(.55, .055, .675, .19);
  private readonly enter = curves.cubicBezierCurve(.215, .61, .355, 1);

  aboutToAppear(): void {
    this.progress = this.showSettings ? 1 : 0;
    this.settingsVisited = this.showSettings;
    this.mounted = true;
    if (this.showSettings) { this.onPaneChanged(true); }
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.cancel();
  }

  private focusAvailabilityChanged(): void {
    if (this.mounted && this.focusEnabled) { this.onFocusAvailable(); }
  }
  private releaseHiddenSettings(): void {
    if (this.mounted && !this.showSettings && this.progress === 0 && !this.switching) {
      this.settingsVisited = false;
    }
  }

  private cancel(): void {
    this.generation++;
    const animator = this.animator;
    this.animator = undefined;
    if (animator) {
      try { animator.cancel(); } catch (_) { /* Its callbacks no longer own the pane. */ }
    }
  }

  private setSwitching(value: boolean): void {
    if (this.switching === value) { return; }
    this.switching = value;
    this.onSwitching(value);
  }

  private settle(target: number): void {
    this.animator = undefined;
    this.showFrame(target);
    this.setSwitching(false);
  }

  private settingsVisible(): boolean { return this.progress >= .5; }

  private showFrame(progress: number): void {
    const previous = this.settingsVisible();
    this.progress = Math.max(0, Math.min(1, progress));
    if (previous === this.settingsVisible()) { return; }
    try { this.getUIContext().getFocusController().clearFocus(); } catch (_) {}
    this.onPaneChanged(this.settingsVisible());
  }

  private sync(): void {
    if (!this.mounted) { return; }
    if (this.showSettings) { this.settingsVisited = true; }
    const target = this.showSettings ? 1 : 0;
    const from = this.progress;
    this.cancel();
    if (from === target) { this.settle(target); return; }
    if (!this.animate) { this.settle(target); return; }
    const generation = this.generation;
    this.setSwitching(true);
    try {
      const animator = this.getUIContext().createAnimator({
        duration: Math.max(1, Math.round(320 * Math.abs(target - from))), easing: 'linear',
        delay: 0, fill: 'forwards', direction: 'normal', iterations: 1, begin: from, end: target
      });
      this.animator = animator;
      animator.onFrame = (value: number): void => {
        if (this.mounted && this.generation === generation) { this.showFrame(value); }
      };
      const finished = (): void => {
        if (this.mounted && this.generation === generation) { this.settle(target); }
      };
      animator.onFinish = finished;
      animator.onCancel = finished;
      animator.play();
    } catch (_) {
      this.cancel();
      this.settle(target);
    }
  }

  private paneOpacity(settings: boolean = this.settingsVisible()): number {
    return settings ? this.enter.interpolate(Math.max(0, this.progress * 2 - 1)) :
      1 - this.leave.interpolate(Math.min(1, this.progress * 2));
  }

  private paneOffset(settings: boolean = this.settingsVisible()): number {
    return (settings ? 12 : -12) * (1 - this.paneOpacity(settings));
  }

  build() {
    Stack() {
      Stack() {
        this.workspace()
      }.width('100%').height('100%').opacity(this.paneOpacity(false)).translate({ x: this.paneOffset(false) })
        .visibility(this.settingsVisible() ? Visibility.None : Visibility.Visible)
        .enabled(!this.settingsVisible()).focusable(!this.settingsVisible() && this.focusEnabled)
        .accessibilityLevel(this.settingsVisible() ? 'no-hide-descendants' : 'auto')
      if (this.settingsVisited) {
        Stack() {
          this.settings()
        }.width('100%').height('100%').opacity(this.paneOpacity(true)).translate({ x: this.paneOffset(true) })
          .visibility(this.settingsVisible() ? Visibility.Visible : Visibility.None)
          .enabled(this.settingsVisible()).focusable(this.settingsVisible() && this.focusEnabled)
          .accessibilityLevel(this.settingsVisible() ? 'auto' : 'no-hide-descendants')
      }
      if (this.switching) {
        // Keep the active pane in the accessibility tree during pointer interception.
        Rect().width('100%').height('100%').fill(Color.Transparent)
          .onClick(() => {}).hitTestBehavior(HitTestMode.Block).accessibilityLevel('no')
      }
    }.width('100%').height('100%').clip(true).focusable(this.focusEnabled)
  }
}
