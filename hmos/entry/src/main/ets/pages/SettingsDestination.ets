@Component
export struct SettingsDestination {
  @Prop active: boolean = false;
  @BuilderParam content: () => void;
  onShown: () => void = (): void => {};
  onBack: () => boolean = (): boolean => false;
  @State private pageOpacity: number = 1;

  private fade(entering: boolean): NavDestinationTransition[] {
    if (entering) { this.pageOpacity = 0; }
    return [{
      duration: 220,
      curve: Curve.EaseOut,
      event: (): void => { this.pageOpacity = entering ? 1 : 0; }
    }];
  }

  build() {
    NavDestination() {
      Stack() {
        this.content()
      }.width('100%').height('100%').enabled(this.active).focusable(this.active)
        .accessibilityLevel(this.active ? 'auto' : 'no-hide-descendants')
    }.hideTitleBar(true).backgroundColor(Color.Transparent).opacity(this.pageOpacity)
      .customTransition((_operation: NavigationOperation, entering: boolean) => this.fade(entering))
      .onShown((): void => {
        this.pageOpacity = 1;
        this.onShown();
      })
      .onBackPressed((): boolean => this.onBack())
  }
}
