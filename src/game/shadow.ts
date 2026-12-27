import { TAU } from './core';

/**
 * Polar shadow maps. For every light, each of 512 directions remembers where
 * shadow begins and how tall the thing casting it is, so the shader can throw
 * shadows of the right height across the floor and up the walls.
 *
 * Four floats per direction: tall blocker distance, tall height, low blocker
 * distance, low height.
 */
export const BINS = 512;
export const ROWS = 24;
const FAR = 1e5;

export interface Occ {
  x: number;
  y: number;
  r: number;
  h: number;
}

export function clearRow(m: Float32Array, at = 0) {
  for (let i = 0, k = at; i < BINS; i++) {
    m[k++] = FAR;
    m[k++] = 0;
    m[k++] = FAR;
    m[k++] = 0;
  }
}

export function castRow(m: Float32Array, at: number, x: number, y: number, radius: number, occ: readonly Occ[], skip?: Occ) {
  for (const c of occ) {
    if (c === skip) continue;
    const dx = c.x - x;
    const dy = c.y - y;
    const d = Math.hypot(dx, dy);
    if (d < c.r + 2 || d - c.r > radius) continue;
    const a = (Math.atan2(dy, dx) / TAU) * BINS;
    const half = (Math.asin(c.r / d) / TAU) * BINS;
    // Shadow starts behind the body, so nothing shades its own drawing.
    const start = d + c.r;
    const lane = c.h >= 70 ? 0 : 2;
    for (let i = Math.ceil(a - half); i <= a + half; i++) {
      const k = at + (i & (BINS - 1)) * 4 + lane;
      if (start < m[k]) {
        m[k] = start;
        m[k + 1] = c.h;
      }
    }
  }
}

/** Is a floor point cut off from a light by something tall? */
export function blocked(m: Float32Array, dx: number, dy: number) {
  const i = Math.floor((Math.atan2(dy, dx) / TAU) * BINS) & (BINS - 1);
  return Math.hypot(dx, dy) > m[i * 4];
}
