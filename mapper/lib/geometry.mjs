// Dome geometry and panel orientation maths. Pure functions, shared by the server and the browser.
//
// Vocabulary:
//   panel   a physical position on the dome (1-10), as laid out in pixels2.json
//   output  the PixLite output whose cable feeds that panel
//   turns   how many 60°/72° steps the panel's wiring is rotated, counter-clockwise seen from outside
//   flip    the panel is mirrored: the first LED stays in its corner, the wiring runs the other way round

const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [
  a[1] * b[2] - a[2] * b[1],
  a[2] * b[0] - a[0] * b[2],
  a[0] * b[1] - a[1] * b[0],
];
const scale = (a, s) => [a[0] * s, a[1] * s, a[2] * s];
const add = (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
const norm = (a) => Math.sqrt(dot(a, a));
const unit = (a) => scale(a, 1 / norm(a));

/** Solve the 3x3 system m x = v (Cramer's rule). */
function solve3(m, v) {
  const det = (a) => dot(a[0], cross(a[1], a[2]));
  const d = det(m);
  return [0, 1, 2].map((col) => det(m.map((row, i) => row.map((x, j) => (j === col ? v[i] : x)))) / d);
}

/** Build the dome from the contents of pixels2.json. */
export function buildDome(file) {
  const raw = file.Pixels.map((pixels) => pixels.map((p) => [p.x, p.y, p.z]));

  const flat = raw.map((points) => {
    const center = scale(points.reduce(add), 1 / points.length);
    const e1 = unit(sub(points[0], center));
    // Two LEDs about a quarter of the way round the outer ring give a well-conditioned normal.
    const normal = unit(cross(e1, sub(points[20], center)));
    return { points, center, e1, normal };
  });

  // The dome centre is the point closest to every panel's axis.
  const m = [[0, 0, 0], [0, 0, 0], [0, 0, 0]];
  const v = [0, 0, 0];
  for (const { center, normal } of flat) {
    for (let i = 0; i < 3; i++) {
      for (let j = 0; j < 3; j++) {
        const p = (i === j ? 1 : 0) - normal[i] * normal[j];
        m[i][j] += p;
        v[i] += p * center[j];
      }
    }
  }
  const origin = solve3(m, v);

  const panels = flat.map(({ points, center, e1, normal }, i) => {
    const outward = dot(normal, sub(center, origin)) > 0 ? normal : scale(normal, -1);
    const sides = points.length === 468 ? 6 : 5;

    // Two LEDs share each corner, one at the end of each side, so the first LED is about 2° past the true
    // corner. Side one ends at LED 11; half of what is left of the step is the offset. Measuring angles
    // from the true corner makes mirrored panels land exactly on real LED positions.
    const toLed11 = sub(points[11], center);
    const sideAngle = Math.atan2(dot(toLed11, cross(outward, e1)), dot(toLed11, e1));
    const offset = ((2 * Math.PI) / sides - sideAngle) / 2;
    const axis1 = add(scale(e1, Math.cos(offset)), scale(cross(outward, e1), -Math.sin(offset)));
    const axis2 = cross(outward, axis1);
    const local = points.map((p) => {
      const d = sub(p, center);
      return [dot(d, axis1), dot(d, axis2)];
    });
    return {
      id: i + 1,
      sides,
      count: points.length,
      center,
      normal: outward,
      e1: axis1,
      e2: axis2,
      local,
      radius: norm(sub(points[0], center)),
    };
  });

  return { origin, panels, seams: findSeams(panels) };
}

/** Position within a panel's plane of LED `k` along the wire, for an orientation. */
export function orient([x, y], sides, turns, flip) {
  const a = (2 * Math.PI * turns) / sides;
  const c = Math.cos(a);
  const s = Math.sin(a);
  const my = flip ? -y : y;
  return [x * c - my * s, x * s + my * c];
}

export function toWorld(panel, [x, y]) {
  return add(panel.center, add(scale(panel.e1, x), scale(panel.e2, y)));
}

/** World positions of a panel's LEDs in wire order, for an orientation. */
export function wirePositions(panel, { turns, flip }) {
  return panel.local.map((p) => toWorld(panel, orient(p, panel.sides, turns, flip)));
}

/** Which side of the polygon a point is nearest. */
export function sideOf([x, y], panel) {
  const angle = (Math.atan2(y, x) + 2 * Math.PI) % (2 * Math.PI);
  return Math.floor((angle * panel.sides) / (2 * Math.PI)) % panel.sides;
}

/** Every pair of panel sides that meet, in a fixed order. */
function findSeams(panels) {
  const seams = [];
  const sideFacing = (panel, other) => {
    const d = sub(other.center, panel.center);
    return sideOf([dot(d, panel.e1), dot(d, panel.e2)], panel);
  };
  for (const a of panels) {
    for (const b of panels) {
      // Neighbours are about 37° (hexagon-pentagon) or 42° (hexagon-hexagon) apart. The next closest is 63°.
      if (a.id < b.id && dot(a.normal, b.normal) > Math.cos((50 * Math.PI) / 180)) {
        seams.push({ a: a.id, aSide: sideFacing(a, b), b: b.id, bSide: sideFacing(b, a) });
      }
    }
  }
  return seams;
}

/** The seam on each side of a panel, as an index into dome.seams; null where there is no neighbour. */
export function sideSeams(dome, panelId) {
  const sides = Array(dome.panels[panelId - 1].sides).fill(null);
  dome.seams.forEach((s, i) => {
    if (s.a === panelId) sides[s.aSide] = i;
    if (s.b === panelId) sides[s.bSide] = i;
  });
  return sides;
}

export const defaultMapping = (dome) =>
  dome.panels.map((p) => ({ panel: p.id, output: p.id, turns: 0, flip: false, on: true }));

/** Mapping entries in the order LX Studio transmits them: lowest output first. */
export const inOutputOrder = (mapping) => [...mapping].sort((a, b) => a.output - b.output);

/** New pixel coordinates in the pixels2.json format, one array per output in output order. */
export function exportPixels(dome, mapping) {
  const round = (n) => Math.round(n * 1e4) / 1e4;
  return {
    Pixels: inOutputOrder(mapping).map((entry, i) =>
      wirePositions(dome.panels[entry.panel - 1], entry).map(([x, y, z]) => ({
        k: i + 1,
        x: round(x),
        y: round(y),
        z: round(z),
      })),
    ),
  };
}

/** Return a new mapping with one panel changed. Taking an output that is in use swaps the two panels. */
export function updatePanel(dome, mapping, panelId, change) {
  const current = mapping.find((m) => m.panel === panelId);
  if (!current) throw new Error(`No panel ${panelId}`);
  const { sides } = dome.panels[panelId - 1];
  const next = { ...current };
  if (change.turns !== undefined) {
    if (!Number.isInteger(change.turns)) throw new Error('turns must be a whole number');
    next.turns = ((change.turns % sides) + sides) % sides;
  }
  for (const key of ['flip', 'on']) {
    if (change[key] === undefined) continue;
    if (typeof change[key] !== 'boolean') throw new Error(`${key} must be true or false`);
    next[key] = change[key];
  }
  if (change.output !== undefined) {
    if (!Number.isInteger(change.output) || change.output < 1 || change.output > 16) {
      throw new Error('output must be from 1 to 16');
    }
    next.output = change.output;
  }
  return mapping.map((m) => {
    if (m.panel === panelId) return next;
    if (m.output === next.output) return { ...m, output: current.output };
    return m;
  });
}

/** Check a mapping loaded from disk. */
export function validateMapping(dome, mapping) {
  if (!Array.isArray(mapping) || mapping.length !== dome.panels.length) {
    throw new Error(`Expected ${dome.panels.length} panels in the mapping`);
  }
  let checked = defaultMapping(dome);
  const outputs = new Set();
  for (const p of dome.panels) {
    const { output, turns, flip, on } = mapping.find((m) => m.panel === p.id) ?? {};
    if (outputs.has(output)) throw new Error(`Output ${output} is used twice`);
    outputs.add(output);
    updatePanel(dome, checked, p.id, { output, turns, flip, on });
    if ([output, turns, flip, on].includes(undefined)) throw new Error(`Panel ${p.id} is incomplete`);
    checked = checked.map((m) => (m.panel === p.id ? { panel: p.id, output, turns, flip, on } : m));
  }
  return checked;
}
