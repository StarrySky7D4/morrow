import { glassMaterialAnimation } from './GlassMaterialMotion';

const paintOutset: number = 6;
const clearShadow: ShadowOptions = { radius: 0, color: Color.Transparent, fill: false };

// Match the Flutter SurfacePaintBoundary around Glass. The clip belongs to a
// parent of the shadow nodes so it doesn't become their casting shape.
@Component
export struct GlassShadows {
  @Prop panelWidth: number = 0;
  @Prop panelHeight: number = 0;
  @Prop corner: number = 0;
  @Prop shade: ShadowOptions = clearShadow;
  @Prop light: ShadowOptions | undefined = undefined;
  @Prop motion: boolean = true;

  build() {
    if (this.panelWidth > 0 && this.panelHeight > 0) {
      Stack({ alignContent: Alignment.Center }) {
        Stack() {}.borderRadius(this.corner).shadow(this.light ?? clearShadow)
          .animation(glassMaterialAnimation(this.motion)).width(this.panelWidth).height(this.panelHeight)
        Stack() {}.borderRadius(this.corner).shadow(this.shade)
          .animation(glassMaterialAnimation(this.motion)).width(this.panelWidth).height(this.panelHeight)
      }.width(this.panelWidth + 2 * paintOutset).height(this.panelHeight + 2 * paintOutset)
        .position({ x: -paintOutset, y: -paintOutset }).clip(true).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
    }
  }
}
