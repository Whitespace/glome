// Test patterns. Each returns the colour of every LED on a panel in wire order, as RGB values from 0 to 1.
// The server sends these to the PixLite and the browser draws the same thing on the model.

import { orient, sideOf, sideSeams, toWorld } from './geometry.mjs';

// One unique color per seam. This order keeps the seams around any one panel as far apart in color as possible.
const SEAM_ORDER = [12, 5, 17, 18, 3, 15, 9, 6, 4, 11, 13, 8, 2, 7, 0, 10, 16, 14, 1];
// Hues in roughly even steps to the eye. Evenly spaced degrees would give a long run of similar greens.
const HUES = [0, 18, 35, 55, 85, 120, 150, 175, 200, 220, 240, 262, 280, 300, 320, 340, 360];
export const SEAM_COLORS = SEAM_ORDER.map((n) => {
  const at = (n / SEAM_ORDER.length) * (HUES.length - 1);
  const i = Math.floor(at);
  return hue((HUES[i] + (HUES[i + 1] - HUES[i]) * (at - i)) / 360);
});
const OPEN_EDGE = [0.3, 0.3, 0.3];

export const PATTERNS = {
  edges: 'Edges',
  wiring: 'Wiring',
  outputs: 'Outputs',
  sweep: 'Sweep',
  chase: 'Chase',
  solid: 'Solid',
};

export function hue(h) {
  const f = (n) => {
    const k = (n + h * 6) % 6;
    return 1 - Math.max(0, Math.min(1, Math.min(k, 4 - k)));
  };
  return [f(5), f(3), f(1)];
}

/** Precompute what the patterns need for one panel in one orientation. */
export function layoutPanel(dome, entry) {
  const panel = dome.panels[entry.panel - 1];
  const seams = sideSeams(dome, panel.id);
  return {
    entry,
    leds: panel.local.map((p) => {
      const mapped = orient(p, panel.sides, entry.turns, entry.flip);
      const world = toWorld(panel, mapped);
      return {
        world,
        rel: world.map((v, i) => v - dome.origin[i]),
        seam: seams[sideOf(mapped, panel)],
      };
    }),
  };
}

/** Colours for one panel at time `t` (seconds). */
export function renderPanel({ entry, leds }, pattern, t) {
  switch (pattern) {
    case 'edges':
      return leds.map(({ seam }) => (seam === null ? OPEN_EDGE : SEAM_COLORS[seam]));
    case 'wiring':
      return leds.map((_, k) => (k < 3 ? [1, 1, 1] : [0, Math.max(0, 1 - (k - 3) / 21), 0]));
    case 'outputs': {
      const color = hue(((entry.output - 1) * 0.3) % 1);
      return leds.map(() => color);
    }
    case 'sweep': {
      const cycle = (t / 4) % 3;
      const axis = Math.floor(cycle);
      const p = cycle - axis;
      // X and Y run from edge to edge; Z runs from the ground to the top.
      const at = axis === 2 ? 15 + p * 105 : -120 + p * 240;
      return leds.map(({ rel }) => {
        const level = Math.max(0, 1 - Math.abs(rel[axis] - at) / 10);
        return [0, 1, 2].map((c) => (c === axis ? level : 0));
      });
    }
    case 'chase': {
      const head = (t * 60) % (leds.length + 20);
      return leds.map((_, k) => {
        const behind = head - k;
        const level = behind >= 0 && behind < 20 ? 1 - behind / 20 : 0;
        return [level, level, Math.max(level, 0.04)];
      });
    }
    case 'solid':
      return leds.map(() => [1, 1, 1]);
    default:
      throw new Error(`Unknown pattern ${pattern}`);
  }
}
