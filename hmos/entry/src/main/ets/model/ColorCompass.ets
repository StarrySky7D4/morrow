export interface CompassColor {
  hue: number;
  saturation: number;
  value: number;
}

export function parseCompassHex(text: string): string | undefined {
  const value = text.trim();
  if (!/^#?[0-9a-f]{6}$/i.test(value)) { return undefined; }
  return '#' + value.replace(/^#/, '').toUpperCase();
}

export function hsvFromHex(hex: string): CompassColor {
  const rgb = parseInt((parseCompassHex(hex) ?? '#7662BA').slice(1), 16);
  const r = ((rgb >> 16) & 255) / 255;
  const g = ((rgb >> 8) & 255) / 255;
  const b = (rgb & 255) / 255;
  const value = Math.max(r, g, b);
  const chroma = value - Math.min(r, g, b);
  const sector = chroma === 0 ? 0 : value === r ? (g - b) / chroma :
    value === g ? 2 + (b - r) / chroma : 4 + (r - g) / chroma;
  return { hue: (sector * 60 + 360) % 360, saturation: value === 0 ? 0 : chroma / value, value: value };
}

export function hexFromHsv(color: CompassColor): string {
  const chroma = color.value * color.saturation;
  const part = chroma * (1 - Math.abs((color.hue / 60) % 2 - 1));
  const offset = color.value - chroma;
  const h = color.hue;
  const rgb = h < 60 ? [chroma, part, 0] : h < 120 ? [part, chroma, 0] :
    h < 180 ? [0, chroma, part] : h < 240 ? [0, part, chroma] : h < 300 ? [part, 0, chroma] : [chroma, 0, part];
  return '#' + rgb.map((channel: number) => Math.round((channel + offset) * 255)
    .toString(16).padStart(2, '0').toUpperCase()).join('');
}

export function colorWheelRadius(size: number): number {
  return Math.max(1, size / 2 - 10);
}

export function hsvFromWheel(current: CompassColor, x: number, y: number, size: number): CompassColor {
  const dx = x - size / 2;
  const dy = y - size / 2;
  const distance = Math.sqrt(dx * dx + dy * dy);
  return {
    hue: distance === 0 ? current.hue : (Math.atan2(dy, dx) * 180 / Math.PI + 360) % 360,
    saturation: Math.min(1, distance / colorWheelRadius(size)),
    value: current.value
  };
}
