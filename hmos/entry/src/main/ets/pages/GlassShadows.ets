import { drawing } from '@kit.ArkGraphics2D';
import { GlassShadowPaint } from './GlassMaterialMotion';

const paintOutset: number = 6;

class GlassShadowPainter extends DrawModifier {
  corner: number = 0;
  shadows: GlassShadowPaint[] = [];

  drawBehind(context: DrawContext): void {
    const width = context.sizeInPixel.width;
    const height = context.sizeInPixel.height;
    if (width <= 0 || context.size.width <= 0) { return; }
    const scale = width / context.size.width;
    const outset = paintOutset * scale;
    if (width <= 2 * outset || height <= 2 * outset) { return; }
    const corner = Math.max(0, Math.min(this.corner * scale, width / 2 - outset, height / 2 - outset));
    const outline = new drawing.RoundRect({ left: outset, top: outset, right: width - outset, bottom: height - outset },
      corner, corner);
    const canvas = context.canvas;
    canvas.save();
    // Match Flutter's outside clip against the original, unshifted outline.
    canvas.clipRoundRect(outline, drawing.ClipOp.DIFFERENCE, true);
    for (const shadow of this.shadows) {
      const color = parseInt(shadow.color.substring(1), 16);
      const alpha = color >>> 24;
      if (alpha === 0) { continue; }
      const x = shadow.offsetX * scale;
      const y = shadow.offsetY * scale;
      const cast = new drawing.RoundRect({
        left: outset + x, top: outset + y, right: width - outset + x, bottom: height - outset + y,
      }, corner, corner);
      const brush = new drawing.Brush();
      brush.setColor({ alpha, red: (color >>> 16) & 255, green: (color >>> 8) & 255, blue: color & 255 });
      brush.setAntiAlias(true);
      if (shadow.radius > 0) {
        // Flutter BoxShadow uses Shadow.blurSigma. Drawing takes physical px.
        const sigma = (shadow.radius * .57735 + .5) * scale;
        const style = shadow.blurStyle === 'outer' ? drawing.BlurType.OUTER : drawing.BlurType.NORMAL;
        brush.setMaskFilter(drawing.MaskFilter.createBlurMaskFilter(style, sigma));
      }
      canvas.attachBrush(brush);
      canvas.drawRoundRect(cast);
      canvas.detachBrush();
    }
    canvas.restore();
  }
}

@Component
export struct GlassShadows {
  @Prop panelWidth: number = 0;
  @Prop panelHeight: number = 0;
  @Prop @Watch('updatePainter') corner: number = 0;
  @Prop @Watch('updatePainter') shadows: GlassShadowPaint[] = [];
  private readonly painter: GlassShadowPainter = new GlassShadowPainter();

  aboutToAppear(): void { this.updatePainter(); }

  private updatePainter(): void {
    this.painter.corner = this.corner;
    this.painter.shadows = this.shadows;
    this.painter.invalidate();
  }

  build() {
    if (this.panelWidth > 0 && this.panelHeight > 0 && this.shadows.length > 0) {
      Stack() {}.width(this.panelWidth + 2 * paintOutset).height(this.panelHeight + 2 * paintOutset)
        .position({ x: -paintOutset, y: -paintOutset }).clip(true).drawModifier(this.painter)
        .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
    }
  }
}
