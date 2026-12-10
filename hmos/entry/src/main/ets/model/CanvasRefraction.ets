export const canvasLiquidRadius: number = 20;
export const dialogRefractionSourceId: string = 'studio-dialog-underlay';

export interface RefractionPoint {
  x: number;
  y: number;
}

export interface RefractionMesh {
  positions: RefractionPoint[];
  samples: RefractionPoint[];
  indices: number[];
}

export interface RefractionLightFrame {
  x: number;
  y: number;
  press: number;
}

export const restingRefractionLight: RefractionLightFrame = { x: -.65, y: -.8, press: 0 };

export class DialogRefractionLight {
  private target: string = '';
  private listener?: (x: number, y: number, press: number) => void;

  attach(target: string, listener: (x: number, y: number, press: number) => void): () => void {
    this.target = target;
    this.listener = listener;
    return (): void => {
      if (this.listener === listener) { this.target = ''; this.listener = undefined; }
    };
  }

  move(target: string, x: number, y: number, press: number): void {
    if (target === this.target) { this.listener?.(x, y, press); }
  }
}

export interface RefractionBounds {
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface DialogRefractionCrop {
  left: number;
  top: number;
  right: number;
  bottom: number;
  x: number;
  y: number;
  width: number;
  height: number;
}

export function dialogRefractionCrop(source: RefractionBounds, panel: RefractionBounds): DialogRefractionCrop | undefined {
  const x = panel.x - source.x;
  const y = panel.y - source.y;
  const width = panel.width, height = panel.height;
  if (![x, y, width, height, source.width, source.height].every(Number.isFinite) ||
    x < 0 || y < 0 || width <= 0 || height <= 0 || x + width > source.width || y + height > source.height) {
    return undefined;
  }
  // ArkUI accepts integer pixel extents. Preserve the fractional origin when drawing the crop.
  return { left: Math.floor(x), top: Math.floor(y), right: Math.ceil(x + width), bottom: Math.ceil(y + height),
    x, y, width, height };
}

function edgeCoordinates(length: number, band: number): number[] {
  const span = Math.min(length / 2, band);
  const count = Math.ceil(span / 2);
  const axis: number[] = [];
  for (let i = 0; i <= count; i++) { axis.push(span * i / count); }
  if (span < length / 2) { axis.push(length - span); }
  for (let i = count - 1; i >= 0; i--) { axis.push(length - span * i / count); }
  return axis;
}

export function refractionMesh(width: number, height: number, corner: number, depth: number,
  light: RefractionLightFrame): RefractionMesh {
  const halfX = width / 2;
  const halfY = height / 2;
  const radius = Math.max(0, Math.min(corner, halfX, halfY));
  const edgeWidth = Math.max(1, Math.min(18, Math.min(halfX, halfY) * .42));
  const band = radius + edgeWidth;
  const xs = edgeCoordinates(width, band);
  const ys = edgeCoordinates(height, band);
  const positions: RefractionPoint[] = [];
  const samples: RefractionPoint[] = [];
  const indices: number[] = [];
  const lightLength = Math.hypot(light.x + .001, light.y + .001) || 1;
  const lightX = (light.x + .001) / lightLength, lightY = (light.y + .001) / lightLength;
  for (let row = 0; row < ys.length; row++) {
    for (let col = 0; col < xs.length; col++) {
      const x = xs[col], y = ys[row];
      const cx = x - halfX, cy = y - halfY;
      const qx = Math.abs(cx) - halfX + radius, qy = Math.abs(cy) - halfY + radius;
      const kx = Math.max(qx, 0), ky = Math.max(qy, 0);
      const length = Math.hypot(kx, ky);
      const distance = length + Math.min(Math.max(qx, qy), 0) - radius;
      const t = Math.max(0, Math.min(1, -distance / edgeWidth));
      const edge = 1 - t * t * (3 - 2 * t);
      const nx = length > .001 ? kx / length * Math.sign(cx) : qx > qy ? Math.sign(cx) : 0;
      const ny = length > .001 ? ky / length * Math.sign(cy) : qx <= qy ? Math.sign(cy) : 0;
      const facing = Math.max(0, nx * lightX + ny * lightY);
      const bend = depth * edge * edge * (1 + .24 * light.press + .10 * facing);
      positions.push({ x: x / width, y: y / height });
      samples.push({ x: Math.max(.001, Math.min(.999, (x - nx * bend) / width)),
        y: Math.max(.001, Math.min(.999, (y - ny * bend) / height)) });
      if (row + 1 === ys.length || col + 1 === xs.length) { continue; }
      // Keep the live center of the backdrop. Only the rim needs resampling.
      if (x >= band && xs[col + 1] <= width - band && y >= band && ys[row + 1] <= height - band) { continue; }
      const a = row * xs.length + col;
      const b = a + xs.length;
      indices.push(a, a + 1, b, b, a + 1, b + 1);
    }
  }
  return { positions, samples, indices };
}
