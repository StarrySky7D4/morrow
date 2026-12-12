import { common2D, drawing } from '@kit.ArkGraphics2D';
import { image } from '@kit.ImageKit';
import { canvasLiquidRadius, RefractionBounds, RefractionLightFrame, RefractionMotion,
  refractionMesh, restingRefractionLight } from '../model/CanvasRefraction';

const sourceId: string = 'canvas-refraction-source';
const samplePixelLimit: number = 2_000_000;
const animatedCanvasPixelLimit: number = 420_000;

export interface BackdropRefractionFrame {
  width: number;
  height: number;
  radius: number;
  depth: number;
  sample?: RefractionBounds;
  dim?: number;
  animated?: boolean;
}

export class BackdropRefractionPainter extends DrawModifier {
  private shader?: drawing.ShaderEffect;
  private shade?: drawing.ColorFilter;
  private frame?: BackdropRefractionFrame;
  private light: RefractionLightFrame = restingRefractionLight;
  private positions: common2D.Point[] = [];
  private samples: common2D.Point[] = [];
  private indices: number[] = [];
  private colors: number[] | null = null;
  private pixelWidth: number = 0;
  private pixelHeight: number = 0;

  setSource(map: image.PixelMap, frame: BackdropRefractionFrame): void {
    const pixels = map.getImageInfoSync().size;
    const prior = this.frame;
    const sameMesh = prior && prior.width === frame.width && prior.height === frame.height &&
      prior.radius === frame.radius && prior.depth === frame.depth && prior.animated === frame.animated &&
      prior.sample?.x === frame.sample?.x && prior.sample?.y === frame.sample?.y &&
      prior.sample?.width === frame.sample?.width && prior.sample?.height === frame.sample?.height &&
      this.pixelWidth === pixels.width && this.pixelHeight === pixels.height;
    const shader = drawing.ShaderEffect.createImageShader(map, drawing.TileMode.CLAMP, drawing.TileMode.CLAMP,
      new drawing.SamplingOptions(drawing.FilterMode.FILTER_MODE_LINEAR));
    if (prior?.dim !== frame.dim || prior?.animated !== frame.animated) {
      this.shade = undefined;
      if (frame.dim) {
        const brightness = 1 - (frame.dim >>> 24) / 255;
        // A black barrier darkens the sample without adding opacity to the fading vertices.
        this.shade = frame.animated ? drawing.ColorFilter.createMatrixColorFilter([
          brightness, 0, 0, 0, 0,
          0, brightness, 0, 0, 0,
          0, 0, brightness, 0, 0,
          0, 0, 0, 1, 0
        ]) : drawing.ColorFilter.createBlendModeColorFilter(frame.dim, drawing.BlendMode.SRC_OVER);
      }
    }
    this.pixelWidth = pixels.width;
    this.pixelHeight = pixels.height;
    this.frame = frame;
    this.shader = shader;
    if (sameMesh) { this.invalidate(); } else { this.updateMesh(); }
  }

  setLight(x: number, y: number, press: number): void {
    if (x === this.light.x && y === this.light.y && press === this.light.press) { return; }
    this.light = { x, y, press };
    this.updateMesh();
  }

  private updateMesh(): void {
    const frame = this.frame;
    if (!frame) { return; }
    const mesh = refractionMesh(frame.width, frame.height, frame.radius, frame.depth, this.light);
    const sample = frame.sample;
    const left = sample?.x ?? 0, top = sample?.y ?? 0;
    const width = sample?.width ?? 1, height = sample?.height ?? 1;
    this.positions = mesh.positions.map((p): common2D.Point => ({ x: p.x, y: p.y }));
    this.samples = mesh.samples.map((p): common2D.Point =>
      ({ x: (left + p.x * width) * this.pixelWidth, y: (top + p.y * height) * this.pixelHeight }));
    this.indices = mesh.indices;
    // Fade into the live image as displacement approaches zero, including when the next frame is already visible.
    this.colors = frame.animated ? mesh.coverage.map(alpha => Math.round(255 * alpha) * 0x1000000 + 0xffffff) : null;
    this.invalidate();
  }

  clear(): void {
    if (!this.shader) { return; }
    this.shader = undefined;
    this.shade = undefined;
    this.frame = undefined;
    this.positions = [];
    this.samples = [];
    this.indices = [];
    this.colors = null;
    this.invalidate();
  }

  drawBehind(context: DrawContext): void {
    const frame = this.frame;
    if (!this.shader || !frame || Math.abs(context.size.width - frame.width) > .5 ||
      Math.abs(context.size.height - frame.height) > .5) { return; }
    const canvas = context.canvas;
    const width = context.sizeInPixel.width;
    const height = context.sizeInPixel.height;
    const corner = Math.min(frame.radius * width / frame.width, width / 2, height / 2);
    const brush = new drawing.Brush();
    brush.setShaderEffect(this.shader);
    if (this.shade) { brush.setColorFilter(this.shade); }
    canvas.save();
    try {
      canvas.clipRoundRect(new drawing.RoundRect({ left: 0, top: 0, right: width, bottom: height }, corner, corner),
        drawing.ClipOp.INTERSECT, true);
      canvas.scale(width, height);
      canvas.attachBrush(brush);
      canvas.drawVertices(drawing.VertexMode.TRIANGLES_VERTEXMODE, this.positions.length, this.positions,
        this.samples, this.colors, this.indices.length, this.indices,
        this.colors ? drawing.BlendMode.MODULATE : drawing.BlendMode.SRC);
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
  @Prop fillDuration: number = 0;
  @BuilderParam content: () => void;
  motion?: RefractionMotion;
  private readonly painter: BackdropRefractionPainter = new BackdropRefractionPainter();
  private map?: image.PixelMap;
  private alive: boolean = false;
  private canvasWidth: number = 0;
  private canvasHeight: number = 0;
  private generation: number = 0;
  private capturing: boolean = false;
  private scheduled: number = -1;
  private refreshQueued: boolean = false;
  private unsubscribeMotion?: () => void;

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

  private clearFrame(): void {
    this.painter.clear();
    this.disposeMap(this.map);
    this.map = undefined;
  }

  private sourceChanged(): void {
    this.generation++;
    this.refreshQueued = false;
    this.clearFrame();
    this.unsubscribeMotion?.();
    this.unsubscribeMotion = this.canCapture() ? this.motion?.subscribe((): void => this.refresh()) : undefined;
    this.schedule();
  }

  private refresh(): void {
    if (!this.canCapture()) { return; }
    if (this.capturing) { this.refreshQueued = true; } else { this.schedule(); }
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
    const animated = this.motion?.animated() ?? false;
    let map: image.PixelMap | undefined = undefined;
    try {
      const context = this.getUIContext();
      const density = context.vp2px(1);
      const limit = animated ? animatedCanvasPixelLimit : samplePixelLimit;
      const scale = Math.min(1, Math.sqrt(limit / (width * height * density * density)));
      map = await context.getComponentSnapshot().get(sourceId, { scale, waitUntilRenderFinished: true });
      if (generation === this.generation && this.canCapture()) {
        const prior = this.map;
        this.painter.setSource(map, { width, height, radius: canvasLiquidRadius, depth: 4, animated });
        this.map = map;
        map = undefined;
        this.disposeMap(prior);
      }
    } catch (_) {
      if (animated && generation === this.generation) { this.clearFrame(); }
    } finally {
      this.disposeMap(map);
      this.capturing = false;
      if (generation !== this.generation || this.refreshQueued) {
        this.refreshQueued = false;
        this.schedule();
      }
    }
  }

  build() {
    Stack() {
      Stack() { this.content() }
        .width('100%').height('100%').backgroundColor(this.fill)
        .animation({ duration: this.fillDuration, curve: Curve.Linear }).id(sourceId)
      if (this.sampleKey.length > 0) {
        Stack() {}.width('100%').height('100%').drawModifier(this.painter)
          .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
      }
    }.width('100%').height('100%').hitTestBehavior(HitTestMode.None)
      .onAreaChange((_, area: Area) => this.resized(area))
  }
}
