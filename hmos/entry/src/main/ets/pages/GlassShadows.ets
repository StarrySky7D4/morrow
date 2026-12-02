import { drawing } from '@kit.ArkGraphics2D';
import { glassMaterialAnimation } from './GlassMaterialMotion';

const paintOutset: number = 6;
const clearShadow: ShadowOptions = { radius: 0, color: Color.Transparent, fill: false };

class GlassShadowMask extends DrawModifier {
  corner: number = 0;

  drawBehind(context: DrawContext): void {
    const width = context.sizeInPixel.width;
    const height = context.sizeInPixel.height;
    if (width <= 0 || context.size.width <= 0) { return; }
    const scale = width / context.size.width;
    const outset = paintOutset * scale;
    if (width <= 2 * outset || height <= 2 * outset) { return; }
    const corner = Math.max(0, Math.min(this.corner * scale, width / 2 - outset, height / 2 - outset));
    const inset = outset / 2;
    const outline = new drawing.RoundRect({ left: outset, top: outset, right: width - outset, bottom: height - outset },
      corner, corner);
    const feather = new drawing.RoundRect({ left: inset, top: inset, right: width - inset, bottom: height - inset },
      corner + inset, corner + inset);
    const brush = new drawing.Brush();
    brush.setColor({ alpha: 255, red: 255, green: 255, blue: 255 });
    brush.setAntiAlias(true);
    // Center the fade in the outside band. Three standard deviations fit on
    // either side, so the shadow has faded by the six-point paint boundary.
    brush.setMaskFilter(drawing.MaskFilter.createBlurMaskFilter(drawing.BlurType.NORMAL, outset / 6));
    const canvas = context.canvas;
    canvas.save();
    canvas.clipRoundRect(outline, drawing.ClipOp.DIFFERENCE, true);
    canvas.attachBrush(brush);
    canvas.drawRoundRect(feather);
    canvas.detachBrush();
    canvas.restore();
  }
}

@Component
export struct GlassShadows {
  @Prop panelWidth: number = 0;
  @Prop panelHeight: number = 0;
  @Prop @Watch('updateMask') corner: number = 0;
  @Prop shade: ShadowOptions = clearShadow;
  @Prop light: ShadowOptions | undefined = undefined;
  @Prop motion: boolean = true;
  private readonly shadowMask: GlassShadowMask = new GlassShadowMask();

  aboutToAppear(): void { this.updateMask(); }

  private updateMask(): void {
    this.shadowMask.corner = this.corner;
    this.shadowMask.invalidate();
  }

  build() {
    if (this.panelWidth > 0 && this.panelHeight > 0) {
      Stack({ alignContent: Alignment.Center }) {
        Stack() {}.borderRadius(this.corner).shadow(this.light ?? clearShadow)
          .animation(glassMaterialAnimation(this.motion)).width(this.panelWidth).height(this.panelHeight)
        Stack() {}.borderRadius(this.corner).shadow(this.shade)
          .animation(glassMaterialAnimation(this.motion)).width(this.panelWidth).height(this.panelHeight)
        Stack() {}.width('100%').height('100%').drawModifier(this.shadowMask)
          .blendMode(BlendMode.DST_IN, BlendApplyType.OFFSCREEN)
      }.width(this.panelWidth + 2 * paintOutset).height(this.panelHeight + 2 * paintOutset)
        .position({ x: -paintOutset, y: -paintOutset }).clip(true)
        .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
    }
  }
}
