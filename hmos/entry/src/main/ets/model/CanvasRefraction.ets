export const canvasLiquidRadius: number = 20;

export interface RefractionPoint {
  x: number;
  y: number;
}

export interface RefractionMesh {
  positions: RefractionPoint[];
  samples: RefractionPoint[];
  indices: number[];
}

// The canvas uses Flutter's static light, 4 vp of depth and no press pulse.
const lightX: number = -.649 / Math.hypot(.649, .799);
const lightY: number = -.799 / Math.hypot(.649, .799);

function edgeCoordinates(length: number, band: number): number[] {
  const span = Math.min(length / 2, band);
  const count = Math.ceil(span / 2);
  const axis: number[] = [];
  for (let i = 0; i <= count; i++) { axis.push(span * i / count); }
  if (span < length / 2) { axis.push(length - span); }
  for (let i = count - 1; i >= 0; i--) { axis.push(length - span * i / count); }
  return axis;
}

export function canvasRefractionMesh(width: number, height: number): RefractionMesh {
  const halfX = width / 2;
  const halfY = height / 2;
  const radius = Math.min(canvasLiquidRadius, halfX, halfY);
  const edgeWidth = Math.max(1, Math.min(18, Math.min(halfX, halfY) * .42));
  const band = radius + edgeWidth;
  const xs = edgeCoordinates(width, band);
  const ys = edgeCoordinates(height, band);
  const positions: RefractionPoint[] = [];
  const samples: RefractionPoint[] = [];
  const indices: number[] = [];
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
      const bend = 4 * edge * edge * (1 + .10 * facing);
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
