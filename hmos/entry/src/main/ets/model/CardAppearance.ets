import { alpha, mix, themeTint } from './Appearance';
import { defaultCardColor } from './CardDefaults';

// Flutter Idea.icons order, using the same MaterialIcons font.
const cardGlyphs: number[] = [0xeea9, 0xf3bb, 0xf5c9, 0xf4c7];

export function cardGlyph(index?: number): number {
  return index !== undefined && Number.isInteger(index) && index >= 0 && index < cardGlyphs.length ?
    cardGlyphs[index] : cardGlyphs[0];
}

export interface CardBadgePaint {
  icon: string;
  iconBackground: string;
  category: string;
  categoryBackground: string;
}

export function cardBadgePaint(color: number | undefined, dark: boolean, secondary?: string,
  customAccent?: string, grayscale?: number): CardBadgePaint {
  // Older HMOS cards used the zero default for an unset ARGB field.
  const argb = color !== undefined && Number.isInteger(color) && color > 0 && color <= 0xffffffff ? color : defaultCardColor;
  const override = secondary ?? customAccent;
  const rgb = override ?? themeTint('#' + (argb & 0xffffff).toString(16).padStart(6, '0'), '', grayscale);
  const opacity = override === undefined ? (argb >>> 24) / 255 : 1;
  const foreground = (target: string, amount: number): string =>
    alpha(mix(rgb, target, amount), opacity + (1 - opacity) * amount);
  return {
    icon: dark ? foreground('#ffffff', .3) : alpha(rgb, opacity),
    iconBackground: alpha(rgb, .15),
    category: dark ? foreground('#ffffff', .4) : foreground('#000000', .16),
    categoryBackground: alpha(rgb, .1)
  };
}
