// Broken LEDs. This is the last thing done to a frame before it is sent: patterns don't know about it.
//
// A broken LED is stored as { panel, led, colors }: `led` counts along the wire from 1, and `colors` lists the
// channels that don't work. An LED goes dark whenever it is asked for any of them, and is left alone otherwise.
// With all three broken it is always off.

export const COLORS = ['red', 'green', 'blue'];

const inOrder = (a, b) => a.panel - b.panel || a.led - b.led;

function check(dome, { panel, led, colors }) {
  const { count } = dome.panels[panel - 1] ?? {};
  if (!count) throw new Error(`No panel ${panel}`);
  if (!Number.isInteger(led) || led < 1 || led > count) throw new Error(`Panel ${panel} has LEDs 1 to ${count}`);
  if (!Array.isArray(colors) || colors.some((c) => !COLORS.includes(c))) throw new Error('colors must be red, green or blue');
  return { panel, led, colors: COLORS.filter((c) => colors.includes(c)) };
}

/** Check a list loaded from disk. */
export function validateBroken(dome, list = []) {
  if (!Array.isArray(list)) throw new Error('broken must be a list');
  const checked = list.map((entry) => check(dome, entry)).sort(inOrder);
  checked.forEach((b, i) => {
    if (!b.colors.length) throw new Error(`Panel ${b.panel} LED ${b.led} has no broken colors`);
    if (i && inOrder(checked[i - 1], b) === 0) throw new Error(`Panel ${b.panel} LED ${b.led} is listed twice`);
  });
  return checked;
}

/** Return a new list with one LED changed. No broken colors means it works, so it leaves the list. */
export function setBroken(dome, list, entry) {
  const next = check(dome, entry);
  const others = list.filter((b) => b.panel !== next.panel || b.led !== next.led);
  return (next.colors.length ? [...others, next] : others).sort(inOrder);
}

/** Black out one panel's broken LEDs. A color counts as used if it is at least one step once `brightness` is applied. */
export function maskBroken(colors, panel, list, brightness = 1) {
  const masked = [...colors];
  for (const b of list) {
    if (b.panel !== panel) continue;
    const rgb = masked[b.led - 1];
    if (b.colors.some((c) => Math.round(255 * brightness * rgb[COLORS.indexOf(c)]) > 0)) masked[b.led - 1] = [0, 0, 0];
  }
  return masked;
}

// ---- Finding them ----

export const TEST_COLORS = {
  red: [1, 0, 0],
  green: [0, 1, 0],
  blue: [0, 0, 1],
  white: [1, 1, 1],
  cycle: null,
  off: [0, 0, 0],
};
/** Which LEDs to light: `broken` is everything on the list, for checking repairs. */
export const SCOPES = { dome: 'Dome', panel: 'Panel', led: 'LED', broken: 'Broken' };

/** The LEDs right next to one, by position on the wire. */
export function neighbours(panel, led) {
  const [x, y] = panel.local[led - 1];
  const gaps = panel.local.map(([a, b]) => Math.hypot(a - x, b - y));
  const nearest = Math.min(...gaps.filter((_, i) => i !== led - 1));
  return gaps.flatMap((gap, i) => (i !== led - 1 && gap < nearest * 1.5 ? [i + 1] : []));
}

/** Check what the test screen asks for. */
export function validateTest(dome, { color, scope, panel, led, fixed }) {
  if (!Object.hasOwn(TEST_COLORS, color)) throw new Error('Unknown test color');
  if (!Object.hasOwn(SCOPES, scope)) throw new Error('Unknown test scope');
  check(dome, { panel, led: led ?? 1, colors: [] });
  if (typeof fixed !== 'boolean') throw new Error('fixed must be true or false');
  return { color, scope, panel, led: led ?? null, fixed };
}

/** Colors for one panel on the test screen: plain color, with a ring around the selected LED so it can be found. */
export function renderTest(panel, test, list, t) {
  const color = TEST_COLORS[test.color] ?? Object.values(TEST_COLORS)[Math.floor(t) % 4];
  const here = panel.id === test.panel;
  const lit = test.scope === 'dome' || (test.scope === 'panel' && here);
  const colors = Array(panel.count).fill(lit ? color : [0, 0, 0]);
  if (test.scope === 'broken') {
    for (const b of list) if (b.panel === panel.id) colors[b.led - 1] = color;
  }
  if (here && test.led !== null) {
    // Dark among lit LEDs, light among dark ones.
    const ring = lit && test.color !== 'off' ? [0, 0, 0] : [0.3, 0.3, 0.3];
    for (const n of neighbours(panel, test.led)) colors[n - 1] = ring;
    colors[test.led - 1] = color;
  }
  return colors;
}
