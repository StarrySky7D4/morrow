import { image } from '@kit.ImageKit';
import { dialogRefractionCrop, DialogRefractionCrop, DialogRefractionLight, dialogRefractionSourceId,
  RefractionMotion } from '../model/CanvasRefraction';
import { BackdropRefractionPainter } from './CanvasBackdrop';

interface DialogPatch {
  x: number;
  y: number;
  width: number;
  height: number;
}

@Component
export struct DialogRefraction {
  @Prop @Watch('sourceChanged') sceneKey: string = '';
  @Prop @Watch('targetChanged') targetId: string = '';
  @Prop @Watch('sourceChanged') sourceId: string = dialogRefractionSourceId;
  @Prop @Watch('sourceChanged') radius: number = 28;
  @Prop @Watch('sourceChanged') dimColor: string = '#33000000';
  light?: DialogRefractionLight;
  motion?: RefractionMotion;
  onPatchChanged: () => void = (): void => {};

  @State private patch: DialogPatch | undefined = undefined;
  private readonly painter: BackdropRefractionPainter = new BackdropRefractionPainter();
  private removeListener?: () => void;
  private unsubscribeMotion?: () => void;
  private map?: image.PixelMap;
  private alive: boolean = false;
  private capturing: boolean = false;
  private scheduled: number = -1;
  private generation: number = 0;
  private refreshQueued: boolean = false;

  aboutToAppear(): void {
    this.alive = true;
    this.unsubscribeMotion = this.motion?.subscribe((): void => this.refresh());
    this.targetChanged();
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.removeListener?.();
    this.removeListener = undefined;
    this.unsubscribeMotion?.();
    this.unsubscribeMotion = undefined;
    if (this.scheduled !== -1) { clearTimeout(this.scheduled); this.scheduled = -1; }
    this.sourceChanged();
  }

  private targetChanged(): void {
    this.removeListener?.();
    this.removeListener = this.alive ? this.light?.attach(this.targetId,
      (x: number, y: number, press: number): void => this.painter.setLight(x, y, press)) : undefined;
    this.sourceChanged();
    this.painter.setLight(-.65, -.8, 0);
  }

  private disposeMap(map: image.PixelMap | undefined): void {
    if (map) { map.release().catch((): void => {}); }
  }

  private clearFrame(): void {
    this.painter.clear();
    const painted = this.patch !== undefined;
    this.patch = undefined;
    this.disposeMap(this.map);
    this.map = undefined;
    if (painted) { this.onPatchChanged(); }
  }

  private sourceChanged(): void {
    this.generation++;
    this.refreshQueued = false;
    this.clearFrame();
    this.schedule();
  }

  private refresh(): void {
    if (!this.canCapture()) { return; }
    if (this.capturing) { this.refreshQueued = true; } else { this.schedule(); }
  }

  private canCapture(): boolean {
    return this.alive && this.sceneKey.length > 0 && this.targetId.length > 0;
  }

  private schedule(): void {
    if (!this.canCapture() || this.capturing || this.scheduled !== -1) { return; }
    this.scheduled = setTimeout((): void => {
      this.scheduled = -1;
      if (this.canCapture()) { this.capture(); }
    }, 16);
  }

  private crop(): DialogRefractionCrop | undefined {
    const components = this.getUIContext().getComponentUtils();
    const scene = components.getRectangleById(this.sourceId);
    const panel = components.getRectangleById(this.targetId);
    return dialogRefractionCrop(
      { x: scene.windowOffset.x, y: scene.windowOffset.y, width: scene.size.width, height: scene.size.height },
      { x: panel.windowOffset.x, y: panel.windowOffset.y, width: panel.size.width, height: panel.size.height });
  }

  private async capture(): Promise<void> {
    const generation = this.generation;
    this.capturing = true;
    const animated = this.motion?.animated() ?? false;
    let map: image.PixelMap | undefined = undefined;
    try {
      const crop = this.crop();
      if (!crop) { this.clearFrame(); return; }
      const width = crop.right - crop.left, height = crop.bottom - crop.top;
      const context = this.getUIContext();
      const scale = Math.min(1, Math.sqrt((animated ? 230_000 : 2_000_000) / (width * height)));
      map = await context.getComponentSnapshot().get(this.sourceId, {
        region: { left: crop.left, top: crop.top, right: crop.right, bottom: crop.bottom },
        scale, waitUntilRenderFinished: true
      });
      if (generation !== this.generation || !this.canCapture()) { return; }
      const current = this.crop();
      if (!current || current.x !== crop.x || current.y !== crop.y ||
        current.width !== crop.width || current.height !== crop.height) {
        this.sourceChanged();
        return;
      }
      const patch: DialogPatch = { x: context.px2vp(crop.x), y: context.px2vp(crop.y),
        width: context.px2vp(crop.width), height: context.px2vp(crop.height) };
      const priorMap = this.map;
      this.painter.setSource(map, { width: patch.width, height: patch.height, radius: this.radius, depth: 9, animated,
        sample: { x: (crop.x - crop.left) / width, y: (crop.y - crop.top) / height,
          width: crop.width / width, height: crop.height / height },
        dim: Number.parseInt(this.dimColor.substring(1), 16) });
      this.map = map;
      map = undefined;
      this.disposeMap(priorMap);
      const prior = this.patch;
      if (!prior || prior.x !== patch.x || prior.y !== patch.y || prior.width !== patch.width || prior.height !== patch.height) {
        this.patch = patch;
        this.onPatchChanged();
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
    Stack() {}.width(this.patch?.width ?? 0).height(this.patch?.height ?? 0)
      .position({ x: this.patch?.x ?? 0, y: this.patch?.y ?? 0 }).drawModifier(this.painter)
      .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }
}
