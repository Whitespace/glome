import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { artDmx, packUniverses } from '../lib/artnet.mjs';
import { COLORS, maskBroken, neighbours, renderTest, setBroken, validateBroken } from '../lib/broken.mjs';
import {
  buildDome, defaultMapping, exportPixels, orient, sideSeams, updatePanel, validateMapping, wirePositions,
} from '../lib/geometry.mjs';
import { PATTERNS, SEAM_COLORS, layoutPanel, renderPanel } from '../lib/patterns.mjs';
import { parsePollReply, recommend } from '../lib/pixlite.mjs';

const load = (name) => JSON.parse(readFileSync(new URL(`../../LXStudio/data/${name}`, import.meta.url)));
const source = load('pixels2.json');
const dome = buildDome(source);
const config = () => parsePollReply(readFileSync(new URL('./fixtures/pixlite-poll-reply.bin', import.meta.url)));
const distance = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
const xyz = (p) => [p.x, p.y, p.z];

test('the default mapping exports the original coordinates', () => {
  const out = exportPixels(dome, defaultMapping(dome));
  source.Pixels.forEach((panel, i) => {
    assert.equal(out.Pixels[i].length, panel.length);
    panel.forEach((p, k) => {
      assert.equal(out.Pixels[i][k].k, p.k);
      assert.ok(distance(xyz(out.Pixels[i][k]), xyz(p)) < 0.01);
    });
  });
});

test('rotations reproduce the hand-made pixels.json', () => {
  // pixels.json lists panels 9, 7, 8, 10, then 1-6, with 1 and 2 turned one step clockwise and 3 one step back.
  const old = load('pixels.json').Pixels.map(xyz);
  const turns = { 1: 5, 2: 5, 3: 1 };
  let at = 0;
  for (const id of [9, 7, 8, 10, 1, 2, 3, 4, 5, 6]) {
    for (const p of wirePositions(dome.panels[id - 1], { turns: turns[id] ?? 0, flip: false })) {
      assert.ok(distance(p, old[at++]) < 0.01);
    }
  }
  assert.equal(at, 4368);
});

test('every orientation puts LEDs where LEDs really are', () => {
  for (const panel of [dome.panels[0], dome.panels[6]]) {
    for (const flip of [false, true]) {
      for (let turns = 0; turns < panel.sides; turns++) {
        for (const p of panel.local) {
          const q = orient(p, panel.sides, turns, flip);
          const nearest = Math.min(...panel.local.map((l) => Math.hypot(l[0] - q[0], l[1] - q[1])));
          assert.ok(nearest < 0.05, `off by ${nearest}`);
        }
      }
    }
  }
});

test('every seam has a unique color, and both panels show it along that seam', () => {
  assert.equal(dome.seams.length, 19);
  assert.equal(new Set(SEAM_COLORS.map(String)).size, 19);
  const colors = defaultMapping(dome).map((e) => renderPanel(layoutPanel(dome, e), 'edges', 0));
  for (const [i, { a, b }] of dome.seams.entries()) {
    for (const id of [a, b]) {
      const share = colors[id - 1].filter((c) => String(c) === String(SEAM_COLORS[i])).length;
      const { count, sides } = dome.panels[id - 1];
      assert.ok(Math.abs(share - count / sides) < 3, `panel ${id} seam ${i}: ${share}`);
    }
  }
});

test('a wrong orientation leaves at most two sides of a panel matching', () => {
  for (const panel of dome.panels) {
    const want = sideSeams(dome, panel.id);
    for (const flip of [false, true]) {
      for (let turns = 0; turns < panel.sides; turns++) {
        if (!flip && turns === 0) continue;
        // Side s runs between corners s and s+1; a mirrored panel reverses their order.
        const seen = want.map((_, s) => want[(((flip ? turns - 1 - s : turns + s) % panel.sides) + panel.sides) % panel.sides]);
        const matching = want.filter((c, s) => c !== null && c === seen[s]).length;
        assert.ok(matching <= 2 && String(seen) !== String(want), `panel ${panel.id} turns ${turns} flip ${flip}`);
      }
    }
  }
});

test('wiring lights only the start of the wire', () => {
  const colors = renderPanel(layoutPanel(dome, defaultMapping(dome)[0]), 'wiring', 0);
  assert.deepEqual(colors.slice(0, 3), Array(3).fill([1, 1, 1]));
  assert.ok(colors[3][1] > colors[12][1] && colors[12][1] > colors[23][1] && colors[23][1] > 0);
  assert.ok(colors.slice(24).flat().every((v) => v === 0));
});

test('the panel layout is its own mirror image, so a mirrored dome needs no extra setting', () => {
  for (const axis of [0, 1]) {
    for (const p of dome.panels) {
      const m = p.center.map((v, i) => (i === axis ? 2 * dome.origin[i] - v : v));
      const twin = dome.panels.find((q) => distance(q.center, m) < 3 /* the model is turned by half a degree */);
      assert.ok(twin && twin.sides === p.sides);
    }
  }
});

test('flipping keeps the first LED in its corner', () => {
  for (const panel of dome.panels) {
    const a = wirePositions(panel, { turns: 2, flip: false });
    const b = wirePositions(panel, { turns: 2, flip: true });
    assert.ok(distance(a[0], b[0]) < 3); // the other LED in the same corner
    assert.ok(distance(a[5], b[5]) > 5);
  }
});

test('taking an output that is in use swaps the panels', () => {
  const m = updatePanel(dome, defaultMapping(dome), 3, { output: 7 });
  assert.equal(m[2].output, 7);
  assert.equal(m[6].output, 3);
  const sizes = exportPixels(dome, m).Pixels.map((p) => p.length);
  assert.deepEqual(sizes, [468, 468, 390, 468, 468, 468, 468, 390, 390, 390]);
  assert.deepEqual(validateMapping(dome, m), m);
});

test('bad mappings are refused', () => {
  const m = defaultMapping(dome);
  assert.throws(() => updatePanel(dome, m, 1, { output: 17 }));
  assert.throws(() => updatePanel(dome, m, 1, { turns: 0.5 }));
  assert.throws(() => validateMapping(dome, m.map((e) => ({ ...e, output: 1 }))), /used twice/);
  assert.throws(() => validateMapping(dome, m.map(({ flip, ...e }) => e)), /incomplete/);
});

test('every pattern gives every LED a valid color', () => {
  for (const entry of defaultMapping(dome)) {
    const layout = layoutPanel(dome, entry);
    for (const pattern of Object.keys(PATTERNS)) {
      for (const t of [0, 1.7, 5, 9.3]) {
        const colors = renderPanel(layout, pattern, t);
        assert.equal(colors.length, layout.leds.length);
        assert.ok(colors.flat().every((v) => v >= 0 && v <= 1));
      }
    }
  }
});

test('the captured controller reply decodes', () => {
  const c = config();
  assert.equal(c.model, 'PixLite 16 MkII');
  assert.equal(c.nickname, 'Glome Brain');
  assert.equal(c.driver, 'WS2801');
  assert.equal(c.outputs.length, 16);
  assert.deepEqual(c.outputs.slice(0, 10).map((o) => o.universe), [1, 4, 7, 10, 13, 16, 19, 22, 25, 28]);
  assert.deepEqual(c.voltages, [5.1, 0.2]);
});

test('a cut-off reply is an error, not a wrong config', () => {
  const buf = readFileSync(new URL('./fixtures/pixlite-poll-reply.bin', import.meta.url));
  assert.throws(() => parsePollReply(buf.subarray(0, 300)));
});

test('recommendations: none by default, pixel count for a mixed swap, universes for a spare output', () => {
  const m = defaultMapping(dome);
  assert.deepEqual(recommend(dome, m, config()), []);
  assert.deepEqual(recommend(dome, updatePanel(dome, m, 1, { output: 4 }), config()), []);
  assert.deepEqual(recommend(dome, updatePanel(dome, m, 3, { output: 7 }), config()), [
    'Output 7: Num Pixels 390 → 468',
  ]);
  assert.deepEqual(recommend(dome, updatePanel(dome, m, 10, { output: 12 }), config()), [
    'Output 12: Start Universe 1 → 28',
  ]);
});

test('universe packing matches what LXStudio.pde sends', () => {
  const frames = config().outputs.slice(0, 10).map((o, i) => ({
    start: o,
    colors: Array(dome.panels[i].count).fill([1, 1, 1]),
  }));
  const u = packUniverses(frames, 1);
  const lit = [...u].sort((a, b) => a[0] - b[0]).map(([, d]) => d.filter(Boolean).length / 3);
  const lx = [170, 170, 128];
  const pent = [170, 170, 50];
  assert.deepEqual(lit, [lx, lx, lx, lx, lx, lx, pent, pent, pent, pent].flat());
});

test('Art-Net packets have the right header', () => {
  const p = artDmx(258, new Uint8Array([9, 8]));
  assert.equal(p.toString('latin1', 0, 8), 'Art-Net\0');
  assert.deepEqual([...p.subarray(8)], [0, 0x50, 0, 14, 0, 0, 2, 1, 0, 2, 9, 8]);
});

test('a broken color darkens an LED only when that color is used', () => {
  const list = [
    { panel: 1, led: 1, colors: ['red'] },
    { panel: 1, led: 2, colors: ['red'] },
    { panel: 1, led: 3, colors: COLORS },
    { panel: 2, led: 4, colors: COLORS },
  ];
  const colors = [[0.5, 1, 0], [0, 1, 0.5], [0, 0, 1], [1, 1, 1]];
  const before = structuredClone(colors);
  assert.deepEqual(maskBroken(colors, 1, list), [[0, 0, 0], [0, 1, 0.5], [0, 0, 0], [1, 1, 1]]);
  assert.deepEqual(colors, before);
  // Too little to light the LED at all doesn't count.
  assert.deepEqual(maskBroken([[0.01, 1, 0]], 1, list.slice(0, 1), 0.1), [[0.01, 1, 0]]);
});

test('the broken list stays sorted, without repeats, and drops LEDs that work', () => {
  let list = setBroken(dome, [], { panel: 3, led: 7, colors: ['blue', 'red'] });
  list = setBroken(dome, list, { panel: 1, led: 468, colors: ['green'] });
  list = setBroken(dome, list, { panel: 3, led: 7, colors: ['blue'] });
  assert.deepEqual(list, [{ panel: 1, led: 468, colors: ['green'] }, { panel: 3, led: 7, colors: ['blue'] }]);
  assert.deepEqual(validateBroken(dome, list), list);
  assert.equal(setBroken(dome, list, { panel: 3, led: 7, colors: [] }).length, 1);
  assert.throws(() => setBroken(dome, list, { panel: 7, led: 391, colors: ['red'] }));
  assert.throws(() => setBroken(dome, list, { panel: 3, led: 0, colors: ['red'] }));
  assert.throws(() => validateBroken(dome, [list[0], list[0]]));
  assert.deepEqual(validateBroken(dome, undefined), []); // files from before this existed
});

test('the test screen rings the selected LED', () => {
  const panel = dome.panels[2];
  const middle = 1 + panel.local.findIndex(([x, y]) => Math.hypot(x, y) < 5);
  const ring = neighbours(panel, middle);
  assert.ok(ring.length >= 4 && ring.length <= 8, `${ring.length} neighbours`);
  const test = { color: 'red', scope: 'dome', panel: 3, led: middle, fixed: false };
  const lit = renderTest(panel, test, [], 0);
  assert.deepEqual(lit[middle - 1], [1, 0, 0]);
  assert.equal(lit.filter((c) => String(c) === '0,0,0').length, ring.length);
  const alone = renderTest(panel, { ...test, scope: 'led' }, [], 0);
  assert.equal(alone.filter((c) => Math.max(...c) > 0).length, ring.length + 1);
  assert.ok(renderTest(dome.panels[0], { ...test, scope: 'led' }, [], 0).flat().every((v) => v === 0));
  const list = [{ panel: 1, led: 9, colors: COLORS }, { panel: 2, led: 1, colors: COLORS }];
  const repaired = renderTest(dome.panels[0], { ...test, scope: 'broken' }, list, 0);
  assert.deepEqual(repaired.flatMap((c, i) => (c[0] ? [i + 1] : [])), [9]);
});
