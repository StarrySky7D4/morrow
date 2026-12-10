import { common2D, drawing } from '@kit.ArkGraphics2D';
import { image } from '@kit.ImageKit';
import { canvasLiquidRadius, canvasRefractionMesh } from '../model/CanvasRefraction';

const sourceId: string = 'canvas-refraction-source';
const samplePixelLimit: number = 2_000_000;

class CanvasRefractionPainter extends DrawModifier {
  private shader?: drawing.ShaderEffect;
  private positions: common2D.Point[] = [];
  private samples: common2D.Point[] = [];
  private indices: number[] = [];
  private width: number = 0;
  private height: number = 0;

  setSource(map: image.PixelMap, width: number, height: number): void {
    const pixels = map.getImageInfoSync().size;
    const mesh = canvasRefractionMesh(width, height);
    const shader = drawing.ShaderEffect.createImageShader(map, drawing.TileMode.CLAMP, drawing.TileMode.CLAMP,
      new drawing.SamplingOptions(drawing.FilterMode.FILTER_MODE_LINEAR));
    this.width = width;
    this.height = height;
    this.positions = mesh.positions.map((p): common2D.Point => ({ x: p.x, y: p.y }));
    this.samples = mesh.samples.map((p): common2D.Point => ({ x: p.x * pixels.width, y: p.y * pixels.height }));
    this.indices = mesh.indices;
    this.shader = shader;
    this.invalidate();
  }

  clear(): void {
    if (!this.shader) { return; }
    this.shader = undefined;
    this.positions = [];
    this.samples = [];
    this.indices = [];
    this.invalidate();
  }

  drawBehind(context: DrawContext): void {
    if (!this.shader || Math.abs(context.size.width - this.width) > .5 ||
      Math.abs(context.size.height - this.height) > .5) { return; }
    const canvas = context.canvas;
    const width = context.sizeInPixel.width;
    const height = context.sizeInPixel.height;
    const corner = Math.min(canvasLiquidRadius * width / this.width, width / 2, height / 2);
    const brush = new drawing.Brush();
    brush.setShaderEffect(this.shader);
    canvas.save();
    try {
      canvas.clipRoundRect(new drawing.RoundRect({ left: 0, top: 0, right: width, bottom: height }, corner, corner),
        drawing.ClipOp.INTERSECT, true);
      canvas.scale(width, height);
      canvas.attachBrush(brush);
      canvas.drawVertices(drawing.VertexMode.TRIANGLES_VERTEXMODE, this.positions.length, this.positions,
        this.samples, null, this.indices.length, this.indices, drawing.BlendMode.SRC);
    } catch (_) {
      // The source is still drawn under the refraction layer.
    } finally {
      canvas.detachBrush();
      canvas.restore();
    }
  }
}

@Component
export struct CanvasBackdrop {
  @Prop @Watch('sourceChanged') sampleKey: string = '';
  @Prop fill: ResourceColor = Color.Transparent;
  @BuilderParam content: () => void;
  private readonly painter: CanvasRefractionPainter = new CanvasRefractionPainter();
  private map?: image.PixelMap;
  private alive: boolean = false;
  private canvasWidth: number = 0;
  private canvasHeight: number = 0;
  private generation: number = 0;
  private capturing: boolean = false;
  private scheduled: number = -1;

  aboutToAppear(): void { this.alive = true; }

  aboutToDisappear(): void {
    this.alive = false;
    if (this.scheduled !== -1) { clearTimeout(this.scheduled); this.scheduled = -1; }
    this.sourceChanged();
  }

  private resized(area: Area): void {
    const width = Number(area.width), height = Number(area.height);
    if (width === this.canvasWidth && height === this.canvasHeight) { return; }
    this.canvasWidth = width;
    this.canvasHeight = height;
    this.sourceChanged();
  }

  private disposeMap(map: image.PixelMap | undefined): void {
    if (map) { map.release().catch((): void => {}); }
  }

  private sourceChanged(): void {
    this.generation++;
    this.painter.clear();
    this.disposeMap(this.map);
    this.map = undefined;
    this.schedule();
  }

  private canCapture(): boolean {
    return this.alive && this.sampleKey.length > 0 && this.canvasWidth > 0 && this.canvasHeight > 0;
  }

  private schedule(): void {
    if (!this.canCapture() || this.capturing || this.scheduled !== -1) { return; }
    this.scheduled = setTimeout((): void => {
      this.scheduled = -1;
      if (this.canCapture()) { this.capture(); }
    }, 16);
  }

  private async capture(): Promise<void> {
    const generation = this.generation;
    const width = this.canvasWidth, height = this.canvasHeight;
    this.capturing = true;
    let map: image.PixelMap | undefined = undefined;
    try {
      const context = this.getUIContext();
      const density = context.vp2px(1);
      const scale = Math.min(1, Math.sqrt(samplePixelLimit / (width * height * density * density)));
      map = await context.getComponentSnapshot().get(sourceId, { scale, waitUntilRenderFinished: true });
      if (generation === this.generation && this.canCapture()) {
        this.painter.setSource(map, width, height);
        this.map = map;
        map = undefined;
      }
    } catch (_) {
      // If the compositor declines a snapshot, the live backdrop remains visible.
    } finally {
      this.disposeMap(map);
      this.capturing = false;
      if (generation !== this.generation) { this.schedule(); }
    }
  }

  build() {
    Stack() {
      Stack() { this.content() }
        .width('100%').height('100%').backgroundColor(this.fill).id(sourceId)
      if (this.sampleKey.length > 0) {
        Stack() {}.width('100%').height('100%').drawModifier(this.painter)
          .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
      }
    }.width('100%').height('100%').hitTestBehavior(HitTestMode.None)
      .onAreaChange((_, area: Area) => this.resized(area))
  }
}
