import { display } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { TextureGifDownload, TextureGifFrames } from '../model/TextureGifFiles';

@Component
export struct TextureGif {
  @Prop uri: string = '';
  @Prop online: boolean = false;
  @Prop @Watch('syncPlayback') playing: boolean = false;
  @State frame: image.PixelMap | undefined = undefined;
  onFrame: () => void = (): void => {};
  onFailure: () => void = (): void => {};

  private frames: TextureGifFrames = new TextureGifFrames();
  private download: TextureGifDownload | undefined;
  private work: Promise<void> | undefined;
  private retired: image.PixelMap | undefined;
  private next: image.PixelMap | undefined;
  private index: number = 0;
  private iterations: number = 1;
  private timer: number = -1;
  private due: number = 0;
  private remaining: number = 0;
  private alive: boolean = false;
  private decoding: boolean = false;
  private failed: boolean = false;

  aboutToAppear(): void {
    this.alive = true;
    this.work = this.load();
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.stopTimer();
    this.release().catch((): void => {});
  }

  private async load(): Promise<void> {
    try {
      let uri = this.uri;
      if (this.online) {
        const context = this.getUIContext().getHostContext();
        if (!context) { throw new Error('Texture cache unavailable'); }
        this.download = new TextureGifDownload();
        uri = await this.download.open(uri, context.cacheDir);
      }
      if (!this.alive) { return; }
      const screen = display.getDefaultDisplaySync();
      await this.frames.open(uri, { width: screen.width, height: screen.height });
      if (!this.alive) { return; }
      this.iterations = this.frames.iterations;
      const first = await this.frames.frame(0);
      if (this.alive) { this.show(first, 0); } else { this.releaseFrame(first); }
    } catch (_) { this.fail(); }
  }

  private show(frame: image.PixelMap, index: number): void {
    if (this.frame && index === 0 && this.iterations > 1) { this.iterations--; }
    this.releaseFrame(this.retired);
    this.retired = this.frame;
    this.frame = frame;
    this.onFrame();
    this.index = index;
    this.remaining = Math.max(16, this.frames.delays[index] || 100);
    this.schedule();
  }

  private async prefetch(index: number): Promise<void> {
    try {
      const frame = await this.frames.frame(index);
      if (this.alive) { this.next = frame; } else { this.releaseFrame(frame); }
    } catch (_) { this.fail(); }
    finally { this.decoding = false; }
    this.schedule();
  }

  private schedule(): void {
    if (!this.alive || this.failed || !this.playing || !this.frame || this.frames.frameCount < 2) { return; }
    const index = (this.index + 1) % this.frames.frameCount;
    if (index === 0 && this.iterations === 1) { return; }
    if (this.remaining === 0 && this.next) {
      const frame = this.next;
      this.next = undefined;
      this.show(frame, index);
      return;
    }
    if (!this.next && !this.decoding) {
      this.decoding = true;
      this.work = this.prefetch(index);
    }
    if (this.timer === -1 && this.remaining > 0) {
      this.due = Date.now() + this.remaining;
      this.timer = setTimeout((): void => {
        this.timer = -1;
        this.remaining = 0;
        this.schedule();
      }, this.remaining);
    }
  }

  private syncPlayback(): void {
    if (this.playing) { this.schedule(); } else { this.stopTimer(); }
  }

  private stopTimer(): void {
    if (this.timer === -1) { return; }
    clearTimeout(this.timer);
    this.timer = -1;
    this.remaining = Math.min(this.remaining, Math.max(0, this.due - Date.now()));
  }

  private fail(): void {
    if (!this.alive || this.failed) { return; }
    this.failed = true;
    this.stopTimer();
    this.onFailure();
  }

  private releaseFrame(frame?: image.PixelMap): void {
    frame?.release().catch((): void => {});
  }

  private async release(): Promise<void> {
    const cleanup = this.download?.dispose().catch((): void => {});
    try {
      await this.work;
      await this.frames.close();
    } finally {
      this.releaseFrame(this.frame);
      this.releaseFrame(this.retired);
      this.releaseFrame(this.next);
      await cleanup;
    }
  }

  build() {
    if (this.frame) {
      Image(this.frame).width('100%').height('100%').objectFit(ImageFit.Cover)
        .onError((): void => this.fail())
    }
  }
}
