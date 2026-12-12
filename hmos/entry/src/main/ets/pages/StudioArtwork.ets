import { AnimatorResult } from '@kit.ArkUI';
import { themeTint } from '../model/Appearance';

function canvasColor(color: string, opacity: number): string {
  const rgb = parseInt(color.substring(1), 16);
  return `rgba(${(rgb >> 16) & 255},${(rgb >> 8) & 255},${rgb & 255},${opacity})`;
}

// Design geometry ported from lib/main.dart AmbientPainter and OrbPainter.
// Keep these procedural: the Flutter source is the reference, not a screenshot asset.
@Component
export struct AmbientBackdrop {
  @Prop @Watch('paint') dark: boolean = false;
  @Prop @Watch('paint') clear: boolean = false;
  @Prop @Watch('paint') themeColor: string = '';
  @Prop @Watch('paint') toneGray: number | undefined = undefined;
  @Prop @Watch('paint') accent: string = '#7662BA';
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private paint(): void {
    const c = this.ctx; const w = c.width; const h = c.height;
    if (w <= 0 || h <= 0) { return; }
    c.clearRect(0, 0, w, h);
    this.glow(w * .53, h * .27, w * .44, '#C4ACEE');
    this.glow(w * .95, h * .82, w * .37, '#90B4B1');
    this.glow(w * .35, h * 1.03, w * .37, '#E6C3AB');
    c.strokeStyle = canvasColor(this.accent, this.clear ? .10 : .045);
    c.lineWidth = 1;
    for (let i = 0; i < 5; i++) {
      c.beginPath(); c.moveTo(w * .1, h * .88 + i * 22);
      c.bezierCurveTo(w * .48, h * .36 + i * 25, w * .72, h * 1.2 + i * 30, w * 1.1, h * .25 + i * 40); c.stroke();
    }
  }
  private glow(x: number, y: number, radius: number, color: string): void {
    const c = this.ctx;
    const g = c.createRadialGradient(x, y, 0, x, y, radius);
    g.addColorStop(0, canvasColor(themeTint(color, this.themeColor, this.toneGray, .6), this.dark ? .25 : .42));
    g.addColorStop(1, canvasColor(color, 0));
    c.fillStyle = g;
    c.beginPath();
    c.arc(x, y, radius, 0, Math.PI * 2);
    c.fill();
  }
  build() {
    Canvas(this.ctx).width('100%').height('100%').onReady(() => this.paint())
      .onAreaChange(() => this.paint()).hitTestBehavior(HitTestMode.None)
  }
}

@Component
export struct IdeaOrb {
  @Prop @Watch('paint') themeColor: string = '';
  @Prop @Watch('paint') toneGray: number | undefined = undefined;
  @Prop @Watch('paint') accent: string = '#7662BA';
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private tint(color: string, opacity: number): string {
    return canvasColor(themeTint(color, this.themeColor, this.toneGray, .6), opacity);
  }
  private paint(): void {
    const c = this.ctx;
    if (c.width <= 0 || c.height <= 0) { return; }
    // Flutter anchors a 340-wide painting on the right and extends it 70
    // above and below the card. ArkUI can clamp its width on folded screens.
    // Draw only the visible height, retaining the virtual painting's center.
    const x = c.width - 340 * (1 - .57);
    const y = (c.height + 140) * .52 - 70;
    c.clearRect(0, 0, c.width, c.height); c.save(); c.translate(x, y); c.rotate(-.47);
    c.save();
    c.filter = 'blur(21px)';
    c.fillStyle = this.tint('#706283', .15);
    c.beginPath(); c.ellipse(0, 19, 98, 68, 0, 0, Math.PI * 2); c.fill();
    c.restore();
    const lilac = this.tint('#E5DBF0', .65);
    const stops = [lilac, this.tint('#967CAF', .48), this.tint('#D8E4DC', .83), 'rgba(255,255,255,0.94)',
      this.tint('#B1A1CA', .60), lilac];
    c.lineWidth = 2.3;
    for (let i = 0; i < 48; i++) {
      const t = i / 47;
      const rx = (202 - Math.sin(t * Math.PI) * 21) / 2;
      const ry = (133 - Math.sin(t * Math.PI) * 14) / 2;
      const cy = -10 + t * 23;
      const g = c.createConicGradient(t * .7, 0, cy);
      stops.forEach((color: string, index: number) => g.addColorStop(index / (stops.length - 1), color));
      c.strokeStyle = g;
      c.beginPath(); c.ellipse(0, cy, rx, ry, 0, 0, Math.PI * 2); c.stroke();
    }
    c.strokeStyle = 'rgba(255,255,255,0.85)'; c.lineWidth = 1;
    c.beginPath(); c.ellipse(0, -8, 98, 64, 0, 0, Math.PI * 2); c.stroke(); c.restore();
    c.strokeStyle = canvasColor(this.accent, .5);
    c.lineWidth = 1;
    c.beginPath();
    c.moveTo(x + 88, y - 91); c.lineTo(x + 88, y - 79);
    c.moveTo(x + 82, y - 85); c.lineTo(x + 94, y - 85); c.stroke();
  }
  build() {
    Canvas(this.ctx).width(340).height('100%').onReady(() => this.paint())
      .onSizeChange(() => this.paint()).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }
}


// Flutter LiquidRimPainter geometry, with pointer-following lighting.
@Component
export struct GlassRim {
  @Prop @Watch('resized') dark: boolean = false;
  @Prop @Watch('resized') radius: number = 20;
  @Prop @Watch('resized') intensity: number = 1;
  @Prop @Watch('motionChanged') interactive: boolean = false;
  onOptics: (x: number, y: number, press: number) => void = (_x: number, _y: number, _press: number): void => {};
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private paintTimer: number = -1;
  private canvasReady: boolean = false;
  private lightX: number = -.65;
  private lightY: number = -.8;
  private press: number = 0;
  private generation: number = 0;
  private animator: AnimatorResult | undefined = undefined;

  private resized(): void {
    // Coalesce size and pointer updates. Draw against the current canvas size.
    if (!this.canvasReady || this.paintTimer !== -1) { return; }
    this.paintTimer = setTimeout((): void => {
      this.paintTimer = -1;
      if (this.canvasReady) { this.draw(); }
    }, 16);
  }

  aboutToDisappear(): void {
    this.canvasReady = false;
    if (this.paintTimer !== -1) { clearTimeout(this.paintTimer); this.paintTimer = -1; }
    this.resetInteraction();
  }

  private motionChanged(): void {
    if (!this.interactive) { this.resetInteraction(); }
  }

  private resetLight(): void {
    this.lightX = -.65; this.lightY = -.8;
    this.resized();
  }

  private cancelPulse(): void {
    this.generation++;
    const animator = this.animator;
    this.animator = undefined;
    if (animator) {
      try { animator.cancel(); } catch (_) { /* This pulse no longer owns the canvas. */ }
    }
  }

  private resetInteraction(): void {
    this.cancelPulse();
    this.press = 0;
    this.resetLight();
  }

  private pointLightAt(x: number, y: number): void {
    const w = this.ctx.width; const h = this.ctx.height;
    if (!this.interactive || !this.canvasReady || w <= 0 || h <= 0 || !Number.isFinite(x) || !Number.isFinite(y)) { return; }
    const nextX = Math.max(-1, Math.min(1, x / w * 2 - 1));
    const nextY = Math.max(-1, Math.min(1, y / h * 2 - 1));
    if ((this.lightX - nextX) ** 2 + (this.lightY - nextY) ** 2 <= .0004) { return; }
    this.lightX = nextX; this.lightY = nextY;
    this.resized();
  }

  private runPulse(rising: boolean, generation: number): void {
    const owns = (): boolean => this.canvasReady && this.interactive && generation === this.generation;
    if (!owns()) { return; }
    try {
      const animator = this.getUIContext().createAnimator({
        duration: rising ? 180 : 320, begin: rising ? 0 : 1, end: rising ? 1 : 0,
        easing: 'linear', delay: 0, fill: 'forwards', direction: 'normal', iterations: 1
      });
      this.animator = animator;
      animator.onFrame = (value: number): void => {
        if (owns()) { this.press = Math.max(0, Math.min(1, value)); this.resized(); }
      };
      const clear = (): void => {
        if (owns()) { this.animator = undefined; this.press = 0; this.resized(); }
      };
      animator.onFinish = (): void => {
        if (!owns()) { return; }
        if (rising) { this.runPulse(false, generation); }
        else { clear(); }
      };
      animator.onCancel = clear;
      animator.play();
    } catch (_) {
      this.cancelPulse();
      this.press = 0;
      this.resized();
    }
  }

  private pressAt(x: number, y: number): void {
    if (!this.interactive || !this.canvasReady) { return; }
    this.pointLightAt(x, y);
    this.cancelPulse();
    this.press = 0;
    this.runPulse(true, this.generation);
  }

  private mouse(event: MouseEvent): void {
    if (event.action === MouseAction.Move) { this.pointLightAt(event.x, event.y); }
    if (event.action === MouseAction.Press && event.button === MouseButton.Left) { this.pressAt(event.x, event.y); }
  }

  private touch(event: TouchEvent): void {
    if (event.source === SourceType.Mouse || !this.interactive) { return; }
    if (event.type === TouchType.Cancel) { this.resetInteraction(); return; }
    if (event.type === TouchType.Down && event.changedTouches.length > 0) {
      const point = event.changedTouches[0];
      this.pressAt(point.x, point.y);
    }
  }

  private rimPath(inset: number, radius: number): void {
    const c = this.ctx; const w = c.width - inset * 2; const h = c.height - inset * 2;
    const r = Math.max(0, Math.min(radius, w / 2, h / 2));
    c.beginPath(); c.moveTo(inset + r, inset); c.lineTo(inset + w - r, inset);
    c.arcTo(inset + w, inset, inset + w, inset + r, r); c.lineTo(inset + w, inset + h - r);
    c.arcTo(inset + w, inset + h, inset + w - r, inset + h, r); c.lineTo(inset + r, inset + h);
    c.arcTo(inset, inset + h, inset, inset + h - r, r); c.lineTo(inset, inset + r);
    c.arcTo(inset, inset, inset + r, inset, r); c.closePath(); c.stroke();
  }
  private draw(): void {
    const c = this.ctx; const w = c.width; const h = c.height;
    c.clearRect(0, 0, w, h);
    if (w < 12 || h < 12 || this.intensity <= 0) { return; }
    this.onOptics(this.lightX, this.lightY, this.press);
    const centered = this.lightX * this.lightX + this.lightY * this.lightY < .0001;
    const dx = centered ? -.65 : this.lightX; const dy = centered ? -.8 : this.lightY;
    const inset = .8;
    const x = w / 2 + (w / 2 - inset) * dx; const y = h / 2 + (h / 2 - inset) * dy;
    const strength = this.intensity, glow = 1 + .38 * this.press;
    const g = c.createLinearGradient(x, y, w - x, h - y);
    g.addColorStop(0, `rgba(255,255,255,${Math.min(1, (this.dark ? .70 : .94) * glow * strength)})`);
    g.addColorStop(.36, `rgba(255,255,255,${.08 * strength})`);
    g.addColorStop(.66, `rgba(119,121,159,${.12 * strength})`);
    g.addColorStop(1, `rgba(255,255,255,${.55 * glow * strength})`);
    c.strokeStyle = g; c.lineWidth = 1.6; this.rimPath(.8, this.radius);
    const inner = c.createLinearGradient(x, y, w / 2, h / 2);
    inner.addColorStop(0, `rgba(255,255,255,${.17 * strength})`); inner.addColorStop(1, 'rgba(255,255,255,0)');
    c.strokeStyle = inner; c.lineWidth = 3; this.rimPath(2.8, this.radius - 2);
    c.strokeStyle = `rgba(255,255,255,${.1 * strength})`; c.lineWidth = .65; this.rimPath(5.8, this.radius - 5);
  }
  build() {
    Canvas(this.ctx).width('100%').height('100%')
      .onReady((): void => { this.canvasReady = true; this.draw(); })
      .onAreaChange(() => this.resized())
      .onMouse((event: MouseEvent) => this.mouse(event)).onTouch((event: TouchEvent) => this.touch(event))
      .onHover((hovered: boolean) => { if (!hovered && this.interactive) { this.resetLight(); } })
      .hitTestBehavior(this.interactive ? HitTestMode.Transparent : HitTestMode.None).accessibilityLevel('no')
  }
}

// Dart VM Random(19) after seed mixing and four warm-up steps. AmbientPainter
// restarts this sequence for each full canvas, including after a resize.
class PaperGrain {
  private low: number = 0xb350d98e;
  private carry: number = 0x421cb2a6;

  private step(): number {
    // Multiply with carry by 2^32 - 9631 without rounding a 64-bit product.
    const delta = this.carry - this.low * 9631;
    this.carry = this.low + Math.floor(delta / 4294967296);
    this.low = delta >>> 0;
    return this.low;
  }

  next(): number {
    return ((this.step() & 0x3ffffff) * 134217728 + (this.step() & 0x7ffffff)) / 9007199254740992;
  }
}

@Component
export struct PaperBackdrop {
  @Prop @Watch('draw') dark: boolean = false;
  @Prop @Watch('draw') ink: string = '#302D43';
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));

  private draw(): void {
    const c = this.ctx, width = c.width, height = c.height;
    if (width <= 0 || height <= 0) { return; }
    c.clearRect(0, 0, width, height);
    c.fillStyle = canvasColor(this.ink, this.dark ? .075 : .085);
    const grain = new PaperGrain();
    // Circles never overlap. One path per row avoids a fill per dot. Start a
    // fresh subpath at each circle so the canvas does not connect the edges.
    for (let y = 2; y < height; y += 7) {
      c.beginPath();
      for (let x = 2; x < width; x += 7) {
        const cx = x + grain.next() * 2, cy = y + grain.next() * 2;
        const r = .45 + grain.next() * .25;
        c.moveTo(cx + r, cy);
        c.arc(cx, cy, r, 0, Math.PI * 2);
      }
      c.fill();
    }
  }

  build() {
    Canvas(this.ctx).width('100%').height('100%').onReady(() => this.draw())
      .onAreaChange(() => this.draw()).hitTestBehavior(HitTestMode.None).accessibilityLevel('no').id('canvas-paper-grain')
  }
}
