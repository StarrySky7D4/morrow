import { InputAppearance, alpha, contrast, mix, reliefFrame, visualStyles } from './Appearance';

export interface SwitchPaint {
  track: string;
  outline: string;
  outlineWidth: number;
  thumb: string;
  glyph: number;
  glyphColor: string;
  recess: number;
  darkness: number;
  insetDepth: number;
}

export function switchPaint(theme: InputAppearance, background: string, ink: string, muted: string,
  checked: boolean, enabled: boolean): SwitchPaint {
  const frame = theme.relief ?? reliefFrame(theme.style, theme.depth, theme.dark, theme.surface);
  const recess = frame.weights[visualStyles.indexOf('neumorphism')];
  const flat = theme.style === 'flat';
  const brutalist = theme.style === 'brutalist';
  const industrial = theme.style === 'industrial';
  const surface = frame.surface;
  const active = theme.accent;
  const styledTrack = checked ? mix(surface, active, .58) : mix(surface, background, .42);
  const flatTrack = checked ? active : mix(surface, muted, theme.dark ? .23 : .22);
  const insetTrack = mix(mix(surface, '#000000', .02 + .10 * frame.darkness), active, checked ? .55 : 0);
  const track = mix(flat ? flatTrack : styledTrack, insetTrack, recess);
  const normalThumb = checked ?
    (contrast(active, '#FFFFFF') >= contrast(active, '#000000') ? '#FFFFFF' : '#000000') : muted;
  const styleThumb = brutalist && enabled ? ink : surface;
  const raisedThumb = mix(surface, '#FFFFFF', .5 - .36 * frame.darkness);
  const thumb = mix(flat ? normalThumb : styleThumb, raisedThumb, recess);

  const outlineWidth = flat ? (checked ? 0 : 2) : industrial ? 2.5 : brutalist || theme.style === 'neumorphism' ? 2 : 1;
  const stroke = brutalist ? alpha(ink, .8) : flat ? muted : theme.dark && theme.style === 'neumorphism' ? alpha('#000000', .45) : theme.line;
  const strokeAlpha = stroke.length === 9 ? parseInt(stroke.slice(1, 3), 16) / 255 : 1;
  return {
    track: alpha(track, enabled ? 1 : (flat ? .12 : .4 + .02 * recess)),
    outline: alpha(stroke.length === 9 ? '#' + stroke.slice(3) : stroke,
      strokeAlpha * (1 - recess) * (enabled || !flat ? 1 : .12)),
    outlineWidth: outlineWidth * (1 - recess),
    thumb: alpha(thumb, enabled ? 1 : flat ? (checked ? 1 : .38) : .55),
    glyph: industrial ? 0xf00b8 : brutalist ? 0xf01dc : 0,
    glyphColor: alpha(brutalist ? surface : ink, enabled ? 1 : .38),
    recess: recess * Math.min(1, frame.depth) * (enabled ? 1 : .42),
    darkness: frame.darkness,
    insetDepth: 2 * frame.depth,
  };
}
