import { image } from '@kit.ImageKit';

@Component
export struct ThemeArtwork {
  picture?: image.PixelMap;
  sourceWidth: number = 0;
  sourceHeight: number = 0;
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));

  private paint(): void {
    const c = this.ctx;
    const width = c.width;
    const height = c.height;
    if (!this.picture || width <= 0 || height <= 0 || this.sourceWidth <= 0 || this.sourceHeight <= 0) { return; }
    const scale = Math.max(width / this.sourceWidth, height / this.sourceHeight);
    const fittedWidth = this.sourceWidth * scale;
    const fittedHeight = this.sourceHeight * scale;

    c.clearRect(0, 0, width, height);
    c.drawImage(this.picture, width - fittedWidth, (height - fittedHeight) / 2, fittedWidth, fittedHeight);
    const mask = c.createLinearGradient(0, 0, width, 0);
    mask.addColorStop(0, 'rgba(255,255,255,0)');
    mask.addColorStop(.28, '#FFFFFF');
    mask.addColorStop(1, '#FFFFFF');
    c.save();
    c.globalCompositeOperation = 'destination-in';
    c.fillStyle = mask;
    c.fillRect(0, 0, width, height);
    c.restore();
  }

  build() {
    Canvas(this.ctx).width('100%').height('100%').onReady((): void => this.paint())
      .onAreaChange((): void => this.paint()).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }
}
