import { InputBorderPaint, ReliefFrame, mix, reliefFrame, visualStyles } from '../model/Appearance';

export interface InsetPaint {
  shade: string;
  light: string;
  shift: number;
  blur: number;
}

// Shared fill=false inset paint from Flutter NeumorphicSurface and
// ExperimentalSurfacePainter. The caller supplies its palette and signed
// widget depth: search -1 with styled Glass, music -.8 with global Appearance.
@Component
export struct RecessedGlassRelief {
  @Prop @Watch('draw') style: string = 'flat';
  @Prop @Watch('draw') depth: number = 1;
  @Prop @Watch('draw') depthMultiplier: number = -1;
  @Prop @Watch('draw') dark: boolean = false;
  @Prop @Watch('draw') surface: string = '#FFFFFF';
  @Prop @Watch('draw') frame: ReliefFrame | undefined = undefined;
  @Prop @Watch('draw') radius: number = 14;
  @Prop @Watch('draw') inputBorder: InputBorderPaint | undefined = undefined;
  @Prop @Watch('draw') insetPaint: InsetPaint | undefined = undefined;
  @Prop @Watch('draw') controlEnabled: boolean = true;
  @Prop @Watch('draw') labelGapStart: number = 0;
  @Prop @Watch('draw') labelGapWidth: number = 0;
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private resizeTimer: number = -1;
  private shape(inset: number = 0, dx: number = 0, dy: number = 0): Path2D {
    const c = this.ctx, x: number = inset + dx, y: number = inset + dy;
    const w: number = c.width - 2 * inset, h: number = c.height - 2 * inset;
    const radius: number = Number.isFinite(this.radius) ? this.radius : 0;
    const r: number = Math.max(0, Math.min(radius - inset, w / 2, h / 2));
    const path: Path2D = new Path2D();
    path.moveTo(x + r, y); path.lineTo(x + w - r, y);
    path.arcTo(x + w, y, x + w, y + r, r); path.lineTo(x + w, y + h - r);
    path.arcTo(x + w, y + h, x + w - r, y + h, r); path.lineTo(x + r, y + h);
    path.arcTo(x, y + h, x, y + h - r, r); path.lineTo(x, y + r);
    path.arcTo(x, y, x + r, y, r); path.closePath();
    return path;
  }
  private color(value: string, opacity: number): string {
    const rgb: number = parseInt(value.substring(1), 16);
    return `rgba(${(rgb >> 16) & 255},${(rgb >> 8) & 255},${rgb & 255},${opacity})`;
  }
  private stroke(inset: number, color: string, width: number): void {
    const c = this.ctx; c.strokeStyle = color; c.lineWidth = width; c.stroke(this.shape(inset));
  }
  private edge(inset: number, top: string, bottom: string, width: number): void {
    const c = this.ctx;
    const gradient: CanvasGradient = c.createLinearGradient(inset, inset, c.width - inset, c.height - inset);
    gradient.addColorStop(0, top); gradient.addColorStop(.5, 'rgba(0,0,0,0)'); gradient.addColorStop(1, bottom);
    c.strokeStyle = gradient; c.lineWidth = width; c.stroke(this.shape(inset));
  }
  private inset(shade: string, light: string, shift: number, blur: number): void {
    // A blurred complement of each shifted opening produces an inner shadow.
    // The unshifted rounded clip keeps the wall inside the exact child bounds.
    const c = this.ctx, margin: number = blur * 5 + shift + 2;
    c.save(); c.clip(this.shape()); c.filter = `blur(${blur}vp)`;
    for (let index: number = 0; index < 2; index++) {
      const offset: number = index === 0 ? shift : -shift;
      const wall: Path2D = new Path2D();
      wall.rect(-margin, -margin, c.width + 2 * margin, c.height + 2 * margin);
      wall.addPath(this.shape(0, offset, offset));
      c.fillStyle = index === 0 ? shade : light; c.fill(wall, 'evenodd');
    }
    c.restore();
  }
  private draw(): void {
    const c = this.ctx; c.clearRect(0, 0, c.width, c.height);
    if (!Number.isFinite(c.width) || !Number.isFinite(c.height) || c.width < 8 || c.height < 8) { return; }
    if (this.insetPaint) {
      this.inset(this.insetPaint.shade, this.insetPaint.light, this.insetPaint.shift, this.insetPaint.blur);
      return;
    }
    const input = this.inputBorder;
    const frame = this.frame ?? reliefFrame(this.style, this.depth, this.dark, this.surface);
    const gap = Math.min(this.labelGapWidth, c.width - this.labelGapStart);
    if (gap > 0) {
      // Match the floating label cutout in Flutter's StyledInputBorder.
      const outline = new Path2D();
      outline.rect(0, 0, c.width, c.height);
      outline.rect(this.labelGapStart, 0, gap, Math.min(7, c.height));
      c.save(); c.clip(outline, 'evenodd');
    }
    if (Number.isFinite(frame.depth) && frame.depth > 0 && Number.isFinite(this.depthMultiplier) && this.depthMultiplier < 0) {
      const strength = Math.min(2, -this.depthMultiplier * frame.depth);
      for (let index = 0; index < visualStyles.length; index++) {
        const style = visualStyles[index];
        const weight = frame.weights[index];
        if (style !== 'flat' && weight > (input ? 0 : .001) &&
          (!input || style === 'neumorphism' || style === 'clay' || style === 'industrial')) {
          this.drawRelief(style, strength, weight, frame, !!input);
        }
      }
    }
    if (input) {
      const opacity = input.color.length === 9 ? parseInt(input.color.slice(1, 3), 16) / 255 : 1;
      this.stroke(input.width / 2, this.color(input.color, opacity), input.width);
    }
    if (gap > 0) { c.restore(); }
  }
  private drawRelief(style: string, strength: number, weight: number, frame: ReliefFrame, input: boolean): void {
    const darkness = frame.darkness;
    const tone = (light: number, dark: number): number => light + (dark - light) * darkness;
    const fade = Math.min(1, strength) * weight, opacity = fade * (input && !this.controlEnabled ? .38 : 1);
    const darkRgb = mix('#37323D', '#000000', darkness);
    const darkEdge = this.color(darkRgb, tone(.52, .72) * opacity);
    const lightEdge = this.color('#FFFFFF', tone(.82, .34) * opacity);
    const shadow = this.color('#000000', tone(.18, .48) * opacity);
    switch (style) {
      case 'neumorphism': {
        if (input) {
          this.inset(this.color('#000000', tone(.20, .48) * fade), this.color('#FFFFFF', tone(.75, .14) * fade),
            2 * strength, 4);
          break;
        }
        const surface = /^#[0-9a-fA-F]{6}$/.test(frame.surface) ? frame.surface : mix('#FFFFFF', '#292634', darkness);
        const shade = this.color(mix(surface, '#000000', tone(.75, .85)), tone(.24, .52) * fade);
        const light = this.color(mix(surface, '#FFFFFF', tone(.80, .28)), tone(.82, .20) * fade);
        this.inset(shade, light, 1.25 * strength, 2); break;
      }
      case 'paper':
        this.stroke(0, this.color(darkRgb, tone(.28, .4) * fade), 1);
        this.edge(1, lightEdge, darkEdge, 1); break;
      case 'clay':
        this.inset(shadow, lightEdge, 1.5 * strength, 4);
        this.stroke(1, this.color('#FFFFFF', .3 * fade), 1); break;
      case 'fluent':
        this.stroke(0, this.color(darkRgb, .35 * fade), 1);
        this.edge(1, shadow, lightEdge, .8); break;
      case 'brutalist': {
        const ink = mix('#211E26', '#FFFFFF', darkness);
        this.stroke(0, this.color(ink, fade), 1.8);
        this.edge(1.4, this.color(ink, .45 * fade), 'rgba(0,0,0,0)', 1); break;
      }
      case 'industrial':
        this.stroke(0, darkEdge, 2 * strength);
        this.edge(1.5, shadow, lightEdge, 1.5);
        this.stroke(3, this.color('#FFFFFF', .2 * fade), .7); break;
    }
  }
  private resized(): void {
    if (this.resizeTimer !== -1) { clearTimeout(this.resizeTimer); }
    this.resizeTimer = setTimeout((): void => { this.resizeTimer = -1; this.draw(); }, 16);
  }
  aboutToDisappear(): void {
    if (this.resizeTimer !== -1) { clearTimeout(this.resizeTimer); this.resizeTimer = -1; }
  }
  build() {
    Canvas(this.ctx).width('100%').height('100%').onReady((): void => this.draw())
      .onAreaChange((): void => this.resized()).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }
}
