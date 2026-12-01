import { AnimatorResult } from '@kit.ArkUI';

// Design geometry ported from lib/main.dart AmbientPainter and OrbPainter.
// Keep these procedural: the Flutter source is the reference, not a screenshot asset.
@Component
export struct AmbientBackdrop {
  @Prop dark: boolean = false;
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private paint(): void {
    const c = this.ctx; const w = c.width; const h = c.height;
    c.clearRect(0, 0, w, h);
    const alpha = this.dark ? 0.25 : 0.42;
    this.glow(w * .53, h * .27, w * .44, `rgba(196,172,238,${alpha})`);
    this.glow(w * .95, h * .82, w * .37, `rgba(144,180,177,${alpha})`);
    this.glow(w * .35, h * 1.03, w * .37, `rgba(230,195,171,${alpha})`);
    c.strokeStyle = this.dark ? 'rgba(192,175,250,0.045)' : 'rgba(118,98,186,0.045)'; c.lineWidth = 1;
    for (let i = 0; i < 5; i++) {
      c.beginPath(); c.moveTo(w * .1, h * .88 + i * 22);
      c.bezierCurveTo(w * .48, h * .36 + i * 25, w * .72, h * 1.2 + i * 30, w * 1.1, h * .25 + i * 40); c.stroke();
    }
  }
  private glow(x: number, y: number, radius: number, color: string): void {
    const g = this.ctx.createRadialGradient(x, y, 0, x, y, radius);
    g.addColorStop(0, color); g.addColorStop(1, 'rgba(255,255,255,0)');
    this.ctx.fillStyle = g; this.ctx.fillRect(0, 0, this.ctx.width, this.ctx.height);
  }
  build() {
    Canvas(this.ctx).width('100%').height('100%').onReady(() => this.paint())
      .onAreaChange(() => this.paint()).hitTestBehavior(HitTestMode.None)
  }
}

@Component
export struct IdeaOrb {
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private paint(): void {
    const c = this.ctx; const x = c.width * .57; const y = c.height * .52;
    c.clearRect(0, 0, c.width, c.height); c.save(); c.translate(x, y); c.rotate(-.47);
    c.shadowColor = 'rgba(112,98,131,0.15)'; c.shadowBlur = 21; c.shadowOffsetY = 19;
    c.strokeStyle = 'rgba(112,98,131,0.15)'; c.lineWidth = 3;
    c.beginPath(); c.ellipse(0, 19, 98, 68, 0, 0, Math.PI * 2); c.stroke();
    c.shadowBlur = 0; c.shadowOffsetY = 0;
    for (let i = 0; i < 48; i++) {
      const t = i / 47; const rx = (202 - Math.sin(t * Math.PI) * 21) / 2;
      const ry = (133 - Math.sin(t * Math.PI) * 14) / 2;
      // Canvas has no sweep gradient: a continuous segmented gradient follows the same 48 ellipses.
      for (let j = 0; j < 96; j++) {
        const angle = j / 96 * Math.PI * 2;
        const light = (Math.sin(angle - t * .7) + 1) / 2;
        c.strokeStyle = `rgba(${150 + Math.round(light * 100)},${124 + Math.round(light * 129)},${175 + Math.round(light * 79)},${.48 + light * .4})`;
        c.lineWidth = 2.3; c.beginPath();
        c.ellipse(0, -10 + t * 23, rx, ry, 0, angle, angle + Math.PI * 2 / 96 + .007); c.stroke();
      }
    }
    c.strokeStyle = 'rgba(255,255,255,0.85)'; c.lineWidth = 1;
    c.beginPath(); c.ellipse(0, -8, 98, 64, 0, 0, Math.PI * 2); c.stroke(); c.restore();
    c.strokeStyle = 'rgba(118,98,186,0.5)'; c.beginPath();
    c.moveTo(x + 88, y - 91); c.lineTo(x + 88, y - 79);
    c.moveTo(x + 82, y - 85); c.lineTo(x + 94, y - 85); c.stroke();
  }
  build() { Canvas(this.ctx).width(340).height(354).onReady(() => this.paint()).hitTestBehavior(HitTestMode.None) }
}


// Flutter LiquidRimPainter geometry, with pointer-following lighting.
@Component
export struct GlassRim {
  @Prop @Watch('resized') dark: boolean = false;
  @Prop @Watch('resized') radius: number = 20;
  @Prop @Watch('motionChanged') interactive: boolean = false;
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
    if (w < 12 || h < 12) { return; }
    const centered = this.lightX * this.lightX + this.lightY * this.lightY < .0001;
    const dx = centered ? -.65 : this.lightX; const dy = centered ? -.8 : this.lightY;
    const inset = .8;
    const x = w / 2 + (w / 2 - inset) * dx; const y = h / 2 + (h / 2 - inset) * dy;
    const glow = 1 + .38 * this.press;
    const g = c.createLinearGradient(x, y, w - x, h - y);
    g.addColorStop(0, `rgba(255,255,255,${Math.min(1, (this.dark ? .70 : .94) * glow)})`);
    g.addColorStop(.36, 'rgba(255,255,255,0.08)'); g.addColorStop(.66, 'rgba(119,121,159,0.12)');
    g.addColorStop(1, `rgba(255,255,255,${.55 * glow})`);
    c.strokeStyle = g; c.lineWidth = 1.6; this.rimPath(.8, this.radius);
    const inner = c.createLinearGradient(x, y, w / 2, h / 2); inner.addColorStop(0, 'rgba(255,255,255,0.17)'); inner.addColorStop(1, 'rgba(255,255,255,0)');
    c.strokeStyle = inner; c.lineWidth = 3; this.rimPath(2.8, this.radius - 2);
    c.strokeStyle = 'rgba(255,255,255,0.1)'; c.lineWidth = .65; this.rimPath(5.8, this.radius - 5);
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

@Component
export struct PaperBackdrop {
  @Prop dark: boolean = false;
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private draw(): void {
    const c = this.ctx; c.clearRect(0, 0, c.width, c.height);
    c.fillStyle = this.dark ? 'rgba(255,255,255,0.05)' : 'rgba(48,45,67,0.045)';
    for (let y = 3; y < c.height; y += 6) { for (let x = 3; x < c.width; x += 6) { c.beginPath(); c.arc(x, y, .6, 0, Math.PI * 2); c.fill(); } }
  }
  build() { Canvas(this.ctx).width('100%').height('100%').onReady(() => this.draw()).onAreaChange(() => this.draw()).hitTestBehavior(HitTestMode.None) }
}
