import { alpha, mix } from '../model/Appearance';
import { GlassShadowPaint } from './GlassMaterialMotion';
import { GlassShadows } from './GlassShadows';

export interface StyleSwatchPalette {
  background: string;
  surface: string;
  ink: string;
  muted: string;
  accent: string;
  line: string;
  dark: boolean;
  inheritedRadius: number;
}

export interface StyleSwatchPaint {
  fill: string;
  end: string;
  radius: number;
  border: number;
  line: string;
  icon: number;
  shadows: GlassShadowPaint[];
}

function cast(radius: number, offsetX: number, offsetY: number, color: string): GlassShadowPaint {
  return { radius, offsetX, offsetY, color, blurStyle: 'normal' };
}

// The seven designs use the current palette but keep their own materials,
// icons and geometry from Flutter's VisualStylePicker.
export function styleSwatchPaint(style: string, p: StyleSwatchPalette): StyleSwatchPaint {
  const tint = mix(p.surface, p.accent, .18);
  switch (style) {
    case 'neumorphism':
      return { fill: p.background, end: p.background, radius: p.inheritedRadius, border: 0, line: p.line, icon: 0xf157,
        shadows: [cast(5, 3, 3, alpha('#000000', p.dark ? .38 : .14)), cast(5, -3, -3, alpha('#FFFFFF', p.dark ? .08 : .9))] };
    case 'paper':
      return { fill: p.surface, end: p.surface, radius: 0, border: 1, line: p.line, icon: 0xee93,
        shadows: [cast(1, 1, 2, alpha(p.ink, .12))] };
    case 'clay':
      return { fill: tint, end: tint, radius: 13, border: 0, line: p.line, icon: 0xe163,
        shadows: [cast(5, 2, 4, alpha(p.accent, .25))] };
    case 'fluent':
      return { fill: p.surface, end: tint, radius: 7, border: 1, line: alpha(p.accent, .45), icon: 0xf02c3, shadows: [] };
    case 'brutalist':
      return { fill: p.surface, end: p.surface, radius: 0, border: 2, line: p.ink, icon: 0xe1ae,
        shadows: [cast(0, 3, 3, p.accent)] };
    case 'industrial': {
      const fill = mix(p.background, p.surface, .5);
      return { fill, end: fill, radius: 2, border: 1.5, line: p.muted, icon: 0xf36e, shadows: [] };
    }
    default:
      return { fill: p.surface, end: p.surface, radius: p.inheritedRadius, border: 1, line: p.line, icon: 0xe0b7, shadows: [] };
  }
}

@Component
export struct VisualStyleSwatch {
  @Prop style: string = 'flat';
  @Prop outerRadius: number = 12;
  @Prop palette: StyleSwatchPalette = { background: '#F9F8FC', surface: '#FFFFFF', ink: '#302D43', muted: '#777184',
    accent: '#7662BA', line: '#13302D43', dark: false, inheritedRadius: 8 };

  @Builder
  private Sample(paint: StyleSwatchPaint) {
    Stack() {
      GlassShadows({ panelWidth: 24, panelHeight: 24, corner: paint.radius, shadows: paint.shadows })
      Text(String.fromCodePoint(paint.icon)).fontFamily('MorrowIcons').fontSize(12).fontColor(this.palette.accent)
    }.width(24).height(24).borderRadius(paint.radius)
      .linearGradient({ direction: GradientDirection.Right, colors: [[paint.fill, 0], [paint.end, 1]] })
      .border({ width: paint.border, color: paint.line }).clip(false)
      .id('visual-style-glyph-' + this.style)
  }

  build() {
    Stack() {
      this.Sample(styleSwatchPaint(this.style, this.palette))
    }.width(42).height(42).backgroundColor(this.palette.background).borderRadius(this.outerRadius)
      .hitTestBehavior(HitTestMode.None).accessibilityLevel('no').id('visual-style-swatch-' + this.style)
  }
}
