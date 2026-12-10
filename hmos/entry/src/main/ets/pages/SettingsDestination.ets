import { settingsRouteCurve, settingsRouteDuration } from './SettingsPageTransition';

@AnimatableExtend(Stack)
function settingsRouteOpacity(progress: number) {
  .opacity(progress <= 1 ? settingsRouteCurve.interpolate(progress) : 1 - settingsRouteCurve.interpolate(progress - 1))
}

@Component
export struct SettingsDestination {
  @Prop active: boolean = false;
  @BuilderParam content: () => void;
  onShown: () => void = (): void => {};
  onBack: () => boolean = (): boolean => false;
  @State private fadeProgress: number = 1;

  private fade(operation: NavigationOperation, entering: boolean): NavDestinationTransition[] {
    // The upper route uses the curve forward on push and backward on pop.
    const upper = operation === NavigationOperation.POP ? !entering : entering;
    this.fadeProgress = entering ? (upper ? 0 : 2) : 1;
    return [{
      duration: settingsRouteDuration,
      curve: Curve.Linear,
      event: (): void => { this.fadeProgress = entering ? 1 : upper ? 0 : 2; }
    }];
  }

  build() {
    NavDestination() {
      Stack() {
        this.content()
      }.width('100%').height('100%').enabled(this.active).focusable(this.active)
        .accessibilityLevel(this.active ? 'auto' : 'no-hide-descendants')
        .settingsRouteOpacity(this.fadeProgress)
    }.hideTitleBar(true).backgroundColor(Color.Transparent)
      .customTransition((operation: NavigationOperation, entering: boolean) => this.fade(operation, entering))
      .onShown((): void => {
        this.fadeProgress = 1;
        this.onShown();
      })
      .onBackPressed((): boolean => this.onBack())
  }
}
