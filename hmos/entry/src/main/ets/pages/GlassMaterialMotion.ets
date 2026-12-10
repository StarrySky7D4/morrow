import { AnimatorResult, UIContext, curves } from '@kit.ArkUI';
import { InputAppearance, InputBorderPaint, ReliefFrame, blendReliefFrame, inputBorderPaint, mix, reliefFrame, sameReliefFrame } from '../model/Appearance';
import { GlassRim } from './StudioArtwork';

const duration: number = 360;
const curve = curves.cubicBezierCurve(.645, .045, .355, 1);

export interface GlassPaint {
  blur: number;
  gradient: LinearGradientOptions;
  border: GlassBorderPaint;
  liquid: number;
  radius: number;
  relief: ReliefFrame;
  shadows: GlassShadowPaint[];
}

export interface GlassBorderPaint extends BorderOptions {
  width: number;
  color: string;
}

export interface GlassShadowPaint {
  radius: number;
  offsetX: number;
  offsetY: number;
  color: string;
  blurStyle: 'normal' | 'outer';
}

export function glassShadowOptions(shadow: GlassShadowPaint | undefined, context: UIContext): ShadowOptions {
  if (!shadow) { return { radius: 0, color: Color.Transparent, fill: false }; }
  // ArkUI shadow geometry uses physical pixels.
  return { radius: context.vp2px(shadow.radius), offsetX: context.vp2px(shadow.offsetX),
    offsetY: context.vp2px(shadow.offsetY), color: shadow.color, fill: false };
}

function blendGlassColor(from: string, to: string, t: number): string {
  if (from === to) { return to; }
  const a = parseInt(from.substring(1), 16) + (from.length === 7 ? 0xFF000000 : 0);
  const b = parseInt(to.substring(1), 16) + (to.length === 7 ? 0xFF000000 : 0);
  let color = '#';
  for (let shift = 24; shift >= 0; shift -= 8) {
    const start = (a >>> shift) & 255, end = (b >>> shift) & 255;
    color += Math.round(start + (end - start) * t).toString(16).padStart(2, '0');
  }
  return color;
}

function blendBorder(from: InputBorderPaint, to: InputBorderPaint, t: number): InputBorderPaint {
  return { width: from.width + (to.width - from.width) * t, color: blendGlassColor(from.color, to.color, t) };
}

function scaleShadow(shadow: GlassShadowPaint, scale: number): GlassShadowPaint {
  // BoxShadow.scale shrinks the cast toward the clipped panel outline.
  return { radius: shadow.radius * scale, offsetX: shadow.offsetX * scale, offsetY: shadow.offsetY * scale,
    color: shadow.color, blurStyle: shadow.blurStyle };
}

function blendShadows(from: GlassShadowPaint[], to: GlassShadowPaint[], t: number): GlassShadowPaint[] {
  const shadows: GlassShadowPaint[] = [];
  const shared = Math.min(from.length, to.length);
  for (let i = 0; i < shared; i++) {
    const a = from[i], b = to[i];
    shadows.push({ radius: a.radius + (b.radius - a.radius) * t,
      offsetX: a.offsetX + (b.offsetX - a.offsetX) * t, offsetY: a.offsetY + (b.offsetY - a.offsetY) * t,
      color: blendGlassColor(a.color, b.color, t), blurStyle: a.blurStyle === 'normal' ? b.blurStyle : a.blurStyle });
  }
  for (let i = shared; i < from.length; i++) { shadows.push(scaleShadow(from[i], 1 - t)); }
  for (let i = shared; i < to.length; i++) { shadows.push(scaleShadow(to[i], t)); }
  return shadows;
}

function sameShadows(a: GlassShadowPaint[], b: GlassShadowPaint[]): boolean {
  return a.length === b.length && a.every((shadow: GlassShadowPaint, index: number): boolean =>
    shadow.radius === b[index].radius && shadow.offsetX === b[index].offsetX &&
    shadow.offsetY === b[index].offsetY && shadow.color === b[index].color && shadow.blurStyle === b[index].blurStyle);
}

export function blendInputAppearance(from: InputAppearance, to: InputAppearance, t: number): InputAppearance {
  if (t <= 0) { return from; }
  if (t >= 1) { return to; }
  const relief = blendReliefFrame(from.relief ?? reliefFrame(from.style, from.depth, from.dark, from.surface),
    to.relief ?? reliefFrame(to.style, to.depth, to.dark, to.surface), t);
  return { style: to.style, depth: relief.depth, dark: relief.darkness >= .5, surface: relief.surface,
    radius: from.radius + (to.radius - from.radius) * t, line: blendGlassColor(from.line, to.line, t),
    accent: mix(from.accent, to.accent, t), relief,
    borders: {
      normal: blendBorder(inputBorderPaint(from, false, true), inputBorderPaint(to, false, true), t),
      focused: blendBorder(inputBorderPaint(from, true, true), inputBorderPaint(to, true, true), t),
      disabled: blendBorder(inputBorderPaint(from, false, false), inputBorderPaint(to, false, false), t)
    }
  };
}

export function blendGlassPaint(from: GlassPaint, to: GlassPaint, t: number): GlassPaint {
  if (t <= 0) { return from; }
  if (t >= 1) { return to; }
  const colors = to.gradient.colors.map((stop: [ResourceColor, number], index: number): [ResourceColor, number] => {
    const prior = from.gradient.colors[index][0], next = stop[0];
    if (typeof prior !== 'string' || typeof next !== 'string') { return stop; }
    return [blendGlassColor(prior, next, t), stop[1]];
  });
  return {
    blur: from.blur + (to.blur - from.blur) * t,
    gradient: { direction: GradientDirection.RightBottom, colors },
    border: { width: from.border.width + (to.border.width - from.border.width) * t,
      color: blendGlassColor(from.border.color, to.border.color, t) },
    liquid: from.liquid + (to.liquid - from.liquid) * t,
    radius: from.radius + (to.radius - from.radius) * t,
    relief: blendReliefFrame(from.relief, to.relief, t),
    shadows: blendShadows(from.shadows, to.shadows, t)
  };
}

export class GlassPaintScene {
  readonly standard: GlassPaint;
  readonly specific: Map<string, GlassPaint>;
  readonly input: InputAppearance;

  constructor(standard: GlassPaint, specific: Map<string, GlassPaint>, input: InputAppearance) {
    this.standard = standard;
    this.specific = specific;
    this.input = input;
  }

  get(id: string): GlassPaint { return this.specific.get(id) ?? this.standard; }

  same(other: GlassPaintScene): boolean {
    const samePaint = (a: GlassPaint, b: GlassPaint): boolean => a.blur === b.blur && a.liquid === b.liquid && a.radius === b.radius &&
      a.border.width === b.border.width && a.border.color === b.border.color &&
      sameReliefFrame(a.relief, b.relief) && sameShadows(a.shadows, b.shadows) &&
      a.gradient.colors.every((stop: [ResourceColor, number], index: number): boolean => stop[0] === b.gradient.colors[index][0]);
    if (!samePaint(this.standard, other.standard) || this.specific.size !== other.specific.size ||
      this.input.line !== other.input.line || this.input.accent !== other.input.accent) { return false; }
    for (const id of this.specific.keys()) {
      if (!other.specific.has(id) || !samePaint(this.get(id), other.get(id))) { return false; }
    }
    return true;
  }

  blend(other: GlassPaintScene, t: number): GlassPaintScene {
    const specific = new Map<string, GlassPaint>();
    for (const id of this.specific.keys()) {
      specific.set(id, blendGlassPaint(this.get(id), other.get(id), t));
    }
    for (const id of other.specific.keys()) {
      if (!specific.has(id)) { specific.set(id, blendGlassPaint(this.standard, other.get(id), t)); }
    }
    return new GlassPaintScene(blendGlassPaint(this.standard, other.standard, t), specific,
      blendInputAppearance(this.input, other.input, t));
  }
}

export class GlassMaterialAnimator {
  private revision: number = 0;
  private animator: AnimatorResult | undefined = undefined;

  cancel(): void {
    this.revision++;
    const animator = this.animator;
    this.animator = undefined;
    if (animator) {
      try { animator.cancel(); } catch (_) { /* Its callbacks no longer own the frame. */ }
    }
  }

  play(context: UIContext, frame: (t: number) => void, completed: () => void): void {
    this.cancel();
    const revision = this.revision;
    try {
      const animator = context.createAnimator({
        duration, easing: 'linear', delay: 0, fill: 'forwards', direction: 'normal', iterations: 1, begin: 0, end: 1
      });
      this.animator = animator;
      animator.onFrame = (t: number): void => { if (revision === this.revision) { frame(curve.interpolate(t)); } };
      const finish = (): void => {
        if (revision !== this.revision) { return; }
        this.animator = undefined;
        completed();
      };
      animator.onFinish = finish;
      animator.onCancel = finish;
      animator.play();
    } catch (_) {
      this.cancel();
      completed();
    }
  }
}

@Component
export struct GlassMaterialRim {
  @Prop intensity: number = 0;
  @Prop motion: boolean = true;
  @Prop dark: boolean = false;
  @Prop radius: number = 20;
  onOptics: (x: number, y: number, press: number) => void = (_x: number, _y: number, _press: number): void => {};

  build() {
    if (this.intensity > .001) {
      GlassRim({ dark: this.dark, radius: this.radius, intensity: this.intensity, interactive: this.motion,
        onOptics: this.onOptics })
    }
  }
}
