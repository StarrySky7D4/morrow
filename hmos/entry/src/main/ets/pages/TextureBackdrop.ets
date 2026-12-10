import { TextureKind } from '../model/TextureSource';
import { TextureGif } from './TextureGif';

class TextureSurfaceController extends XComponentController {
  private created: (id: string) => void;
  private destroyed: (id: string) => void;

  constructor(created: (id: string) => void, destroyed: (id: string) => void) {
    super();
    this.created = created;
    this.destroyed = destroyed;
  }

  onSurfaceCreated(id: string): void { this.created(id); }
  onSurfaceDestroyed(id: string): void { this.destroyed(id); }
}

@Component
export struct TextureBackdrop {
  @Prop token: number = 0;
  @Prop uri: string = '';
  @Prop kind: TextureKind = 'image';
  @Prop online: boolean = false;
  @Prop playing: boolean = false;
  @Prop frame: boolean = false;
  @Prop @Watch('fitSurface') videoRatio: number = 0;
  onSurface: (id: string) => void = (_id: string): void => {};
  onSurfaceLost: (id: string) => void = (_id: string): void => {};
  onImageReady: (token: number) => void = (_token: number): void => {};
  onGifFrame: (token: number) => void = (_token: number): void => {};
  onFailure: () => void = (): void => {};
  private alive: boolean = false;
  private widthPx: number = 0;
  private heightPx: number = 0;
  private controller: TextureSurfaceController = new TextureSurfaceController(
    (id: string): void => { if (this.alive) { this.onSurface(id); } },
    (id: string): void => this.onSurfaceLost(id)
  );

  aboutToAppear(): void { this.alive = true; }
  aboutToDisappear(): void { this.alive = false; }

  private fitSurface(): void {
    if (this.widthPx <= 0 || this.heightPx <= 0 || !Number.isFinite(this.videoRatio) || this.videoRatio <= 0) { return; }
    const width = Math.max(this.widthPx, this.heightPx * this.videoRatio);
    const height = Math.max(this.heightPx, this.widthPx / this.videoRatio);
    const scale = Math.min(1, 8192 / Math.max(width, height));
    this.controller.setXComponentSurfaceRect({
      surfaceWidth: Math.max(1, Math.round(width * scale)),
      surfaceHeight: Math.max(1, Math.round(height * scale))
    });
  }

  build() {
    Stack() {
      if (this.kind === 'video') {
        XComponent({ id: 'canvas-video-' + this.token.toString(), type: XComponentType.TEXTURE, controller: this.controller })
          .width('100%').height('100%').opacity(this.frame && this.videoRatio > 0 ? 1 : 0)
          .hitTestBehavior(HitTestMode.None)
          .onSizeChange((_prior: SizeOptions, size: SizeOptions): void => {
            this.widthPx = this.getUIContext().vp2px(Number(size.width));
            this.heightPx = this.getUIContext().vp2px(Number(size.height));
            this.fitSurface();
          })
      } else if (this.kind === 'gif') {
        TextureGif({ uri: this.uri, online: this.online, playing: this.playing,
          onFrame: (): void => { if (this.alive) { this.onGifFrame(this.token); } },
          onFailure: (): void => { if (this.alive) { this.onFailure(); } } })
      } else {
        Image(this.uri).width('100%').height('100%').objectFit(ImageFit.Cover).autoResize(true)
          .onComplete(event => {
            if (this.alive && event?.loadingStatus === 1) { this.onImageReady(this.token); }
          })
          .onError((): void => { if (this.alive) { this.onFailure(); } })
      }
    }.width('100%').height('100%').clip(true).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }
}
