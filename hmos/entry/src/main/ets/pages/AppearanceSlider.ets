import { AnimatorResult } from '@kit.ArkUI';
import { mix } from '../model/Appearance';

interface SliderFrame {
  thumb: number;
  radius: number;
  outline: number;
  outlineInset: number;
  track: number;
  roundness: number;
  activeGrowth: number;
  flat: number;
  recessed: number;
  clay: number;
  brutalist: number;
  industrial: number;
}

// Geometry from Flutter's SliderStyleFrame. The native Slider below owns input.
function sliderFrame(style: string, compact: boolean, transport: boolean = false): SliderFrame {
  const flat = style === 'flat', recessed = style === 'neumorphism', clay = style === 'clay';
  const brutalist = style === 'brutalist', industrial = style === 'industrial';
  const square = brutalist || industrial;
  const thumb = flat ? (transport ? 8 : compact ? 12 : 20) : clay ? 22 : 20;
  return {
    thumb, radius: square ? 1 : style === 'paper' ? 3 : thumb / 2,
    outline: flat ? 0 : brutalist ? 2 : 1, outlineInset: recessed ? .6 : .7,
    track: flat ? (transport ? 2 : compact ? 3 : 4) : recessed && transport ? 6 : brutalist ? 6 : (recessed || clay || industrial) ? 7 : 5,
    roundness: square ? 0 : 1, activeGrowth: recessed || square ? 0 : 2,
    flat: flat ? 1 : 0, recessed: recessed ? 1 : 0, clay: clay ? 1 : 0,
    brutalist: brutalist ? 1 : 0, industrial: industrial ? 1 : 0
  };
}

function blendSliderFrame(from: SliderFrame, to: SliderFrame, t: number): SliderFrame {
  const blend = (a: number, b: number): number => a + (b - a) * t;
  return {
    thumb: blend(from.thumb, to.thumb), radius: blend(from.radius, to.radius),
    outline: blend(from.outline, to.outline), outlineInset: blend(from.outlineInset, to.outlineInset),
    track: blend(from.track, to.track), roundness: blend(from.roundness, to.roundness),
    activeGrowth: blend(from.activeGrowth, to.activeGrowth), flat: blend(from.flat, to.flat),
    recessed: blend(from.recessed, to.recessed), clay: blend(from.clay, to.clay),
    brutalist: blend(from.brutalist, to.brutalist), industrial: blend(from.industrial, to.industrial)
  };
}

function rgba(color: string, opacity: number): string {
  const rgb = parseInt(color.substring(1), 16);
  return `rgba(${(rgb >> 16) & 255},${(rgb >> 8) & 255},${rgb & 255},${opacity})`;
}

function roundedRect(x: number, y: number, width: number, height: number, radius: number): Path2D {
  const path = new Path2D();
  path.roundRect(x, y, width, height, Math.max(0, Math.min(radius, width / 2, height / 2)));
  return path;
}

@Component
export struct AppearanceSlider {
  sliderId: string = '';
  @Prop label: string = '';
  @Prop @Watch('valueChanged') value: number = 0;
  @Prop min: number = 0;
  @Prop max: number = 100;
  @Prop step: number = 1;
  @Prop @Watch('styleChanged') transport: boolean = false;
  @Prop @Watch('inputChanged') acceptInput: boolean = true;
  @Prop @Watch('styleChanged') compact: boolean = false;
  @Prop @Watch('draw') tight: boolean = false;
  @Prop @Watch('styleChanged') visualStyle: string = 'flat';
  @Prop @Watch('styleChanged') motion: boolean = true;
  @Prop @Watch('draw') depth: number = 1;
  @Prop @Watch('draw') dark: boolean = false;
  @Prop @Watch('draw') surface: string = '#FFFFFF';
  @Prop @Watch('draw') ink: string = '#302D43';
  @Prop @Watch('draw') accent: string = '#7662BA';
  onPreview: (value: number) => void = (_: number): void => {};
  onCommit: (value: number) => void = (_: number): void => {};
  onCancel: () => void = (): void => {};

  private readonly context = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private frame: SliderFrame = sliderFrame('flat', false);
  private displayedValue: number = 0;
  private ready: boolean = false;
  private pointer: boolean = false;
  private edited: boolean = false;
  private animator: AnimatorResult | undefined = undefined;
  private animationRevision: number = 0;

  aboutToAppear(): void {
    this.frame = sliderFrame(this.visualStyle, this.compact, this.transport);
    this.displayedValue = this.value;
  }

  aboutToDisappear(): void {
    this.ready = false;
    this.cancelAnimation();
    this.cancelOrFinishChange();
  }

  private cancelAnimation(): void {
    this.animationRevision++;
    const animator = this.animator;
    this.animator = undefined;
    if (animator) {
      try { animator.cancel(); } catch (_) { /* Its callbacks no longer own the slider. */ }
    }
  }

  private styleChanged(): void {
    const from = this.frame, target = sliderFrame(this.visualStyle, this.compact, this.transport);
    this.cancelAnimation();
    if (!this.ready || !this.motion) { this.frame = target; this.draw(); return; }
    const revision = this.animationRevision;
    try {
      const animator = this.getUIContext().createAnimator({
        duration: 180, easing: 'linear', delay: 0, fill: 'forwards', direction: 'normal', iterations: 1, begin: 0, end: 1
      });
      this.animator = animator;
      animator.onFrame = (value: number): void => {
        if (revision !== this.animationRevision) { return; }
        this.frame = blendSliderFrame(from, target, 1 - Math.pow(1 - value, 3));
        this.draw();
      };
      const finish = (): void => {
        if (revision !== this.animationRevision) { return; }
        this.animator = undefined;
        this.frame = target;
        this.draw();
      };
      animator.onFinish = finish;
      animator.onCancel = finish;
      animator.play();
    } catch (_) {
      this.cancelAnimation();
      this.frame = target;
      this.draw();
    }
  }

  private valueChanged(): void {
    if (this.transport && this.pointer) { return; }
    this.displayedValue = this.value;
    this.draw();
  }

  private change(value: number, mode: SliderChangeMode): void {
    if (!this.acceptInput || (this.transport && (!this.ready || mode === SliderChangeMode.End && !this.pointer))) { return; }
    if (mode === SliderChangeMode.Begin) { this.pointer = true; }
    if (Number.isFinite(value) && Math.abs(value - this.displayedValue) > 1e-8) {
      const dragging = this.pointer;
      if (dragging) { this.edited = true; }
      this.displayedValue = value;
      this.onPreview(value);
      if (!dragging && (!this.transport || (this.acceptInput && this.ready))) { this.commitChange(); }
    }
    if (mode === SliderChangeMode.End) { this.endChange(); }
    this.draw();
  }

  private endChange(): void {
    const save = this.edited;
    this.pointer = false;
    this.edited = false;
    if (save) { this.commitChange(); }
  }

  private commitChange(): void {
    this.onCommit(this.displayedValue);
    if (this.transport) { this.displayedValue = this.value; }
  }

  private cancelOrFinishChange(): void {
    if (!this.transport) { this.endChange(); return; }
    const abandon = this.pointer && this.edited;
    this.pointer = false;
    this.edited = false;
    if (abandon) { this.onCancel(); }
    this.valueChanged();
  }

  private inputChanged(): void {
    if (!this.acceptInput) { this.cancelOrFinishChange(); }
  }

  private inset(): number { return this.transport ? 10 : this.tight ? 12 : 24; }

  private draw(): void {
    if (!this.ready) { return; }
    const c = this.context, width = c.width, height = c.height, f = this.frame, left = this.inset();
    c.clearRect(0, 0, width, height);
    if (width <= 2 * left || height <= 0) { return; }
    const right = width - left, y = height / 2;
    const fraction = Math.max(0, Math.min(1, (this.displayedValue - this.min) / (this.max - this.min)));
    const x = left + fraction * (right - left);
    const recessColor = mix(this.surface, this.accent, .18 * f.flat);
    const trackTop = y - f.track / 2, trackRadius = f.track * f.roundness / 2;
    const track = roundedRect(left, trackTop, right - left, f.track, trackRadius);
    c.fillStyle = recessColor;
    c.fill(track);
    if (x > left) {
      const active = f.track + f.activeGrowth;
      c.fillStyle = rgba(this.accent, 1 - .24 * f.recessed);
      c.fill(roundedRect(left, y - active / 2, x - left, active, active * f.roundness / 2));
    }
    const depth = Math.max(0, Math.min(2, this.depth));
    if (f.recessed > 0 && depth > 0) {
      const shift = 1.5 * depth, opacity = f.recessed * Math.min(1, depth);
      const shade = rgba('#000000', (this.dark ? .48 : .24) * opacity);
      const light = rgba('#FFFFFF', (this.dark ? .12 : .72) * opacity);
      c.save(); c.clip(track); c.filter = 'blur(2.5vp)';
      for (let index = 0; index < 2; index++) {
        const offset = index === 0 ? shift : -shift;
        const wall = new Path2D();
        wall.rect(left - 18, trackTop - 18, right - left + 36, f.track + 36);
        wall.addPath(roundedRect(left + offset, trackTop + offset, right - left, f.track, trackRadius));
        c.fillStyle = index === 0 ? shade : light;
        c.fill(wall, 'evenodd');
      }
      c.restore();
    }
    this.drawThumb(x, y, depth);
  }

  private drawThumb(x: number, y: number, depth: number): void {
    const c = this.context, f = this.frame, left = x - f.thumb / 2, top = y - f.thumb / 2;
    if (this.pointer) {
      c.fillStyle = rgba(this.accent, .12);
      c.fill(roundedRect(x - this.inset(), y - this.inset(), 2 * this.inset(), 2 * this.inset(), this.inset()));
    }
    const shadow = (dx: number, dy: number, color: string, opacity: number, blur: number): void => {
      if (opacity === 0) { return; }
      c.save();
      if (blur > 0) { c.filter = `blur(${blur}vp)`; }
      c.fillStyle = rgba(color, opacity);
      c.fill(roundedRect(left + dx, top + dy, f.thumb, f.thumb, f.radius));
      c.restore();
    };
    const relief = Math.min(1, depth), shift = 1.5 * depth;
    shadow(0, this.pointer ? 2 : 1, '#000000', f.flat * .2, this.pointer ? 3 : 1);
    shadow(-shift, -shift, '#FFFFFF', (this.dark ? .16 : .8) * f.recessed * relief, 3);
    shadow(shift, shift, '#000000', (this.dark ? .55 : .25) * f.recessed * relief, 3);
    shadow(depth, 2 * depth, '#000000', .22 * f.clay * relief, 4);
    shadow(2 * depth, 2 * depth, this.ink, f.brutalist * relief, 0);
    c.fillStyle = mix(this.surface, this.accent, f.flat);
    c.fill(roundedRect(left, top, f.thumb, f.thumb, f.radius));
    if (f.outline > 0) {
      const inset = f.outlineInset;
      c.lineWidth = f.outline;
      c.strokeStyle = rgba(this.ink, f.brutalist + (1 - f.flat - f.brutalist) * (this.dark ? .13 : .075));
      c.stroke(roundedRect(left + inset, top + inset, f.thumb - 2 * inset, f.thumb - 2 * inset, f.radius - inset));
    }
    if (f.industrial > 0) {
      c.fillStyle = rgba(this.accent, f.industrial);
      c.fillRect(x - 1, y - 5, 2, 10);
    }
  }

  build() {
    Stack() {
      Canvas(this.context).width('100%').height('100%').hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
        .opacity(this.acceptInput ? 1 : .45)
        .onReady((): void => { this.ready = true; this.draw(); })
        .onAreaChange((): void => this.draw())
      Slider({ value: this.value, min: this.min, max: this.max, step: this.step, style: SliderStyle.NONE })
        .id(this.sliderId).accessibilityText(this.label).focusOnTouch(true).width('100%').height('100%').enabled(this.acceptInput)
        .padding({ left: this.inset(), right: this.inset() })
        .trackColor(Color.Transparent).selectedColor(Color.Transparent)
        .onChange((value: number, mode: SliderChangeMode): void => this.change(value, mode))
        .onTouch((event: TouchEvent): void => {
          if (event.type === TouchType.Cancel) { this.cancelOrFinishChange(); this.draw(); }
        })
    }.width('100%').height(this.transport ? 40 : this.tight ? 32 : 48)
  }
}
