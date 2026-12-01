const paintOutset: number = 6;

// Match the Flutter SurfacePaintBoundary around Glass. The clip belongs to a
// parent of the shadow nodes so it doesn't become their casting shape.
@Component
export struct GlassShadows {
  @Prop panelWidth: number = 0;
  @Prop panelHeight: number = 0;
  @Prop corner: number = 0;
  @Prop shade: ShadowOptions = { radius: 0, color: Color.Transparent };
  @Prop light: ShadowOptions | undefined = undefined;

  build() {
    if (this.panelWidth > 0 && this.panelHeight > 0 && (this.light || this.shade.color !== Color.Transparent)) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.light) {
          Stack() {}.width(this.panelWidth).height(this.panelHeight).borderRadius(this.corner).shadow(this.light)
        }
        if (this.shade.color !== Color.Transparent) {
          Stack() {}.width(this.panelWidth).height(this.panelHeight).borderRadius(this.corner).shadow(this.shade)
        }
      }.width(this.panelWidth + 2 * paintOutset).height(this.panelHeight + 2 * paintOutset)
        .position({ x: -paintOutset, y: -paintOutset }).clip(true).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
    }
  }
}
