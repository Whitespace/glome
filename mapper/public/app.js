import * as THREE from 'three';
import { buildDome, toWorld } from '/lib/geometry.mjs';
import { COLORS, SCOPES, TEST_COLORS, maskBroken, renderTest } from '/lib/broken.mjs';
import { PATTERNS, layoutPanel, renderPanel } from '/lib/patterns.mjs';

const $ = (id) => document.getElementById(id);
const dome = buildDome(await (await fetch('/api/pixels')).json());
let state = null;
let layouts = [];
let selected = 1;

// ---- Talking to the server ----

async function send(action, body = {}) {
  try {
    const res = await fetch(`/api/${action}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    });
    const result = await res.json();
    if (!res.ok) throw new Error(result.error);
    showError(null);
    apply(result);
    return true;
  } catch (err) {
    showError(err instanceof TypeError ? 'Server not running' : err.message);
    return false;
  }
}

function showError(message) {
  $('error').hidden = !message;
  $('error').textContent = message ?? '';
}

const events = new EventSource('/api/events');
events.onmessage = (e) => {
  if (events.lost) showError(null);
  events.lost = false;
  apply(JSON.parse(e.data));
};
events.onerror = () => {
  events.lost = true;
  showError('Server not running');
};

// ---- 3D model ----

const view = $('view');
const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setPixelRatio(devicePixelRatio);
view.append(renderer.domElement);
const scene = new THREE.Scene();
scene.background = new THREE.Color(0x0d0f12);
const camera = new THREE.PerspectiveCamera(50, 1, 1, 2000);
camera.up.set(0, 0, 1);
const world = new THREE.Group();
world.position.set(...dome.origin.map((v) => -v));
scene.add(world);

// Labels are plain text on a plate, and stay the same size on screen however far away they are.
const LABEL = { width: 220, height: 104 };
const labels = [];
function makeLabel() {
  const canvas = document.createElement('canvas');
  canvas.width = LABEL.width * 2;
  canvas.height = LABEL.height * 2;
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  const sprite = new THREE.Sprite(new THREE.SpriteMaterial({ map: texture, depthTest: false, sizeAttenuation: false }));
  sprite.renderOrder = 1; // on top of the LEDs
  sprite.setText = (lines, selected = false) => {
    const key = `${lines} ${selected}`;
    if (sprite.key === key) return;
    sprite.key = key;
    const ctx = canvas.getContext('2d');
    ctx.setTransform(2, 0, 0, 2, 0, 0);
    ctx.clearRect(0, 0, LABEL.width, LABEL.height);
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    const fonts = ['600 34px system-ui', '26px system-ui'];
    const width = Math.max(...lines.map((line, i) => ((ctx.font = fonts[i]), ctx.measureText(line).width))) + 28;
    const height = lines.length * 40 + 14;
    ctx.fillStyle = selected ? '#5fc98b' : '#0d0f12';
    ctx.beginPath();
    ctx.roundRect((LABEL.width - width) / 2, (LABEL.height - height) / 2, width, height, 10);
    ctx.fill();
    lines.forEach((line, i) => {
      ctx.font = fonts[i];
      ctx.fillStyle = selected ? '#08130c' : i ? '#b4bcc6' : '#e8eaed';
      ctx.fillText(line, LABEL.width / 2, LABEL.height / 2 + (i - (lines.length - 1) / 2) * 38);
    });
    texture.needsUpdate = true;
  };
  labels.push(sprite);
  return sprite;
}

// LEDs are drawn as round dots.
const dot = document.createElement('canvas');
dot.width = dot.height = 64;
const dotContext = dot.getContext('2d');
dotContext.fillStyle = '#fff';
dotContext.arc(32, 32, 30, 0, 2 * Math.PI);
dotContext.fill();
const dotTexture = new THREE.CanvasTexture(dot);

// Just an outline where the dome meets the ground, so nothing hides the panels.
const ground = new THREE.LineLoop(
  new THREE.BufferGeometry().setFromPoints(
    Array.from({ length: 96 }, (_, i) => {
      const a = (2 * Math.PI * i) / 96;
      return new THREE.Vector3(dome.origin[0] + 114 * Math.cos(a), dome.origin[1] + 114 * Math.sin(a), dome.origin[2]);
    }),
  ),
  new THREE.LineBasicMaterial({ color: 0x3a414c }),
);
world.add(ground);
for (const [name, y] of [['Front', -1], ['Back', 1]]) {
  const label = makeLabel();
  label.setText([name]);
  label.position.set(dome.origin[0], dome.origin[1] + y * 104, dome.origin[2] + 10);
  world.add(label);
}

// The hubs of the frame sit further out than the LEDs. This ratio makes neighbouring hubs meet.
const HEX_FRAME = 46;
const views = dome.panels.map((panel) => {
  const size = panel.sides === 6 ? HEX_FRAME : HEX_FRAME * 0.8507;
  const corners = Array.from({ length: panel.sides }, (_, i) => {
    const a = (2 * Math.PI * i) / panel.sides;
    return new THREE.Vector3(...toWorld(panel, [size * Math.cos(a), size * Math.sin(a)]));
  });

  const fill = new THREE.BufferGeometry().setFromPoints(corners);
  fill.setIndex(corners.slice(2).flatMap((_, i) => [0, i + 1, i + 2]));
  const mesh = new THREE.Mesh(
    fill,
    new THREE.MeshBasicMaterial({
      transparent: true, side: THREE.DoubleSide, polygonOffset: true, polygonOffsetFactor: 2, polygonOffsetUnits: 2,
    }),
  );
  mesh.userData.panel = panel.id;
  mesh.renderOrder = -1; // before the LEDs, so a solid shell hides what is behind it

  const frame = new THREE.LineLoop(
    new THREE.BufferGeometry().setFromPoints(corners),
    new THREE.LineBasicMaterial({ color: 0x3a414c }),
  );

  const leds = new THREE.BufferGeometry();
  leds.setAttribute('position', new THREE.BufferAttribute(new Float32Array(panel.count * 3), 3));
  leds.setAttribute('color', new THREE.BufferAttribute(new Float32Array(panel.count * 3), 3));
  const points = new THREE.Points(leds, new THREE.PointsMaterial({ map: dotTexture, alphaTest: 0.05, transparent: true, vertexColors: true }));
  points.frustumCulled = false;

  const label = makeLabel();
  label.position.set(...panel.center);

  world.add(mesh, frame, points, label);
  return { panel, mesh, frame, points, label };
});

// Rings on the broken LED screen: one around the selected LED, and one around each broken LED.
function makeRings(color, width) {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = 64;
  const ctx = canvas.getContext('2d');
  ctx.strokeStyle = color;
  ctx.lineWidth = width;
  ctx.arc(32, 32, 31 - width / 2, 0, 2 * Math.PI);
  ctx.stroke();
  const map = new THREE.CanvasTexture(canvas);
  map.colorSpace = THREE.SRGBColorSpace;
  const rings = new THREE.Points(new THREE.BufferGeometry(), new THREE.PointsMaterial({ map, transparent: true, depthWrite: false }));
  rings.frustumCulled = false;
  rings.place = (positions) => {
    rings.geometry.dispose();
    rings.geometry = new THREE.BufferGeometry().setFromPoints(positions.map((p) => new THREE.Vector3(...p)));
  };
  world.add(rings);
  return rings;
}
const brokenRings = makeRings('#ff5a4d', 7);
const selectedRing = makeRings('#5fc98b', 9);

// ---- Camera ----
//
// One camera for everything. You stand at `x, y`, look along `yaw` and `pitch`, and `back` is how far you have
// pulled back from there: 0 is standing in the dome, about 210 shows the whole interior opened out flat.
// Below 0 it zooms in. Pulling back moves the camera, so the picture never stretches as it widens.
const EYE_HEIGHT = 45; // about 6 ft: the 30 ft dome is 224 units across
const WIDE = 62; // lens in degrees, about as wide as a flat screen can show without stretching
const LONG = 25; // lens for looking down on the dome from outside
const VIEWS = {
  interior: { pitch: 54, back: 210 },
  stand: { pitch: 35, back: 0 },
  above: { pitch: -70, back: 265 },
};
const eye = { x: 0, y: 0, yaw: 90, ...VIEWS.interior };

const radians = THREE.MathUtils.degToRad;
const { clamp, lerp, smoothstep } = THREE.MathUtils;
/** 0 for an inside view, 1 when looking down on the dome from outside, and in between on the way. */
const outsideness = () => smoothstep(-eye.pitch, 0, 25) * smoothstep(eye.back, 70, 130);

function aim() {
  const out = outsideness();
  const lens = eye.back < 0 ? lerp(WIDE, 15, -eye.back / 100) : lerp(WIDE, LONG, out);
  const half = Math.tan(radians(lens / 2));
  // As the lens gets longer, step back to match, so the dome stays the same size on screen.
  const distance = (Math.max(0, eye.back) * Math.tan(radians(WIDE / 2))) / half;
  const [yaw, pitch] = [radians(eye.yaw), radians(eye.pitch)];
  const forward = new THREE.Vector3(Math.cos(yaw) * Math.cos(pitch), Math.sin(yaw) * Math.cos(pitch), Math.sin(pitch));
  const stand = new THREE.Vector3(eye.x, eye.y, EYE_HEIGHT);
  camera.position.copy(stand).addScaledVector(forward, -distance);
  camera.lookAt(stand.addScaledVector(forward, 100));

  const tan = half / Math.min(1, camera.aspect);
  camera.fov = THREE.MathUtils.radToDeg(2 * Math.atan(tan));
  camera.updateProjectionMatrix();
  const perPixel = (2 * tan) / view.clientHeight;
  for (const label of labels) label.scale.set(LABEL.width * 0.38 * perPixel, LABEL.height * 0.38 * perPixel, 1);

  // Panels whose outer face is towards the camera form a solid shell from above. From an inside view they would
  // only be in the way, so they fade right back.
  const at = camera.position.toArray();
  for (const v of views) {
    const { center, normal, id } = v.panel;
    const outer = normal.reduce((sum, n, i) => sum + n * (at[i] - (center[i] - dome.origin[i])), 0) > 0;
    const { material } = v.mesh;
    v.seenFromInside = !outer;
    v.solid = !outer || out > 0.5;
    material.color.set(outer ? (id === selected ? 0x2f5a44 : 0x262b33) : 0x5fc98b);
    material.opacity = outer ? out : id === selected ? 0.14 : 0;
    material.depthWrite = outer && out > 0.95;
    // three.js sizes points without allowing for the lens, so do that here to keep them a fixed size on the dome.
    v.points.material.size = 2.3 / tan;
    v.points.material.opacity = outer ? lerp(0.12, 1, out) : 1;
    v.label.material.opacity = outer ? out : 1 - out;
  }
  brokenRings.material.size = 3.6 / tan;
  selectedRing.material.size = 5 / tan;
  for (const b of $('views').children) {
    const { pitch: p, back } = VIEWS[b.dataset.view];
    b.setAttribute('aria-pressed', Math.abs(eye.pitch - p) < 8 && Math.abs(eye.back - back) < 15);
  }
}

let gliding = 0;
/** Move smoothly to a view. The direction you face stays the same, so you keep your bearings. */
function glideTo(target) {
  const from = { ...eye };
  const to = { ...target, x: 0, y: 0 };
  const start = performance.now();
  const id = ++gliding;
  const step = (now) => {
    if (id !== gliding) return; // the user took over
    const t = smoothstep(now, start, start + 900);
    for (const key of Object.keys(to)) eye[key] = lerp(from[key], to[key], t);
    aim();
    if (t < 1) requestAnimationFrame(step);
  };
  requestAnimationFrame(step);
}

/** Turn the short way round to look straight at a panel from inside. */
function facePanel(panel) {
  const [x, y, z] = dome.panels[panel - 1].center.map((v, i) => v - dome.origin[i]);
  const yaw = THREE.MathUtils.radToDeg(Math.atan2(y, x));
  const pitch = THREE.MathUtils.radToDeg(Math.atan2(z - EYE_HEIGHT, Math.hypot(x, y)));
  glideTo({ yaw: eye.yaw + THREE.MathUtils.euclideanModulo(yaw - eye.yaw + 180, 360) - 180, pitch, back: -8 });
}

/** Drag the surface you are looking at, so it follows the pointer. */
function drag(dx, dy, outer) {
  gliding++;
  const perPixel = outer ? 0.35 : camera.fov / view.clientHeight + 0.0006 * Math.max(0, eye.back);
  const sign = outer ? -1 : 1; // from outside you are holding the near side of the dome, not the far side
  eye.yaw += sign * dx * perPixel;
  eye.pitch = clamp(eye.pitch + sign * dy * perPixel, -89, 89);
  aim();
}

function zoom(delta) {
  gliding++;
  // Small steps close in, bigger ones further away.
  eye.back = clamp(eye.back + delta * (0.12 + 0.001 * Math.max(0, eye.back)), -100, 700);
  aim();
}

function walk(forward, right) {
  gliding++;
  const yaw = radians(eye.yaw);
  eye.x += forward * Math.cos(yaw) + right * Math.sin(yaw);
  eye.y += forward * Math.sin(yaw) - right * Math.cos(yaw);
  const limit = Math.min(1, 85 / Math.hypot(eye.x, eye.y)); // stay off the walls
  eye.x *= limit;
  eye.y *= limit;
  aim();
}

new ResizeObserver(() => {
  const { clientWidth: w, clientHeight: h } = view;
  renderer.setSize(w, h);
  camera.aspect = w / h;
  aim();
}).observe(view);

const UNLIT = [0.035, 0.038, 0.045]; // LEDs that are off still show as dim dots
renderer.setAnimationLoop(() => {
  if (state) {
    const t = Date.now() / 1000;
    const { identify, pattern, test, brightness } = state.session;
    const { broken } = state.config;
    views.forEach(({ panel, points }, i) => {
      const { entry, leds } = layouts[i];
      const color = points.geometry.attributes.color;
      let lit;
      if (test) lit = renderTest(panel, test, broken, t);
      else if (identify !== null) lit = leds.map(() => (identify === entry.output ? [1, 1, 1] : [0, 0, 0]));
      else if (entry.on) lit = renderPanel(layouts[i], pattern, t);
      if (lit && test?.fixed !== false) lit = maskBroken(lit, panel.id, broken, brightness);
      for (let k = 0; k < leds.length; k++) {
        const [r, g, b] = lit && Math.max(...lit[k]) > UNLIT[2] ? lit[k] : UNLIT;
        color.setXYZ(k, Math.max(r, b * 0.1), Math.max(g, b * 0.22), b); // pure blue is too dark to see on a screen
      }
      color.needsUpdate = true;
    });
  }
  renderer.render(scene, camera);
});

let down = null;
let grip = null; // decided when a drag starts, so crossing from inside to outside mid-drag doesn't reverse it
renderer.domElement.addEventListener('pointerdown', (e) => {
  down = e.button === 0 ? [e.clientX, e.clientY] : null;
  grip = { outer: outsideness() > 0.5 };
  renderer.domElement.setPointerCapture(e.pointerId);
});
renderer.domElement.addEventListener('pointermove', (e) => {
  if (!grip) return;
  if (e.buttons === 1) drag(e.movementX, e.movementY, grip.outer);
  if (e.buttons === 2) walk(e.movementY * 0.3, -e.movementX * 0.3);
});
renderer.domElement.addEventListener('contextmenu', (e) => e.preventDefault());
renderer.domElement.addEventListener('wheel', (e) => {
  e.preventDefault();
  zoom(clamp(e.deltaY, -120, 120));
}, { passive: false });
renderer.domElement.addEventListener('pointerup', (e) => {
  if (!down || Math.hypot(e.clientX - down[0], e.clientY - down[1]) > 5) return;
  const box = renderer.domElement.getBoundingClientRect();
  const at = new THREE.Vector2(
    ((e.clientX - box.left) / box.width) * 2 - 1,
    1 - ((e.clientY - box.top) / box.height) * 2,
  );
  const ray = new THREE.Raycaster();
  ray.setFromCamera(at, camera);
  const [hit] = ray.intersectObjects(views.filter((v) => v.solid).map((v) => v.mesh));
  if (!hit) return;
  const { panel } = hit.object.userData;
  if (state.session.test) pickLed(panel, nearestLed(panel, world.worldToLocal(hit.point.clone()).toArray()));
  else pick(panel);
});

async function pick(panel) {
  selected = panel;
  const output = state.session.identify;
  if (output === null) return render();
  if (await send('panel', { panel, output })) await stepIdentify(1);
}

// ---- Broken LEDs ----

const ledsOf = (panel) => layouts[panel - 1].leds.map(({ world: p }) => p);
const brokenColors = (panel, led) => state.config.broken.find((b) => b.panel === panel && b.led === led)?.colors ?? [];

function nearestLed(panel, at) {
  const gaps = ledsOf(panel).map((p) => Math.hypot(...p.map((v, i) => v - at[i])));
  return gaps.indexOf(Math.min(...gaps)) + 1;
}

function setTest(change) {
  // Straight away, so holding down an arrow key doesn't have to wait for the server.
  state.session.test = { ...state.session.test, ...change };
  return send('session', { test: state.session.test });
}

function pickLed(panel, led, change) {
  if (panel !== state.session.test.panel || eye.back > 0) facePanel(panel);
  return setTest({ panel, led, ...change });
}

function stepLed(by) {
  const { panel, led } = state.session.test;
  const { count } = dome.panels[panel - 1];
  return pickLed(panel, led === null ? 1 : ((led - 1 + by + count) % count) + 1);
}

/** Move to the next LED in a direction on screen. */
function moveLed(right, up) {
  const { panel, led } = state.session.test;
  if (led === null) return stepLed(0);
  camera.updateMatrixWorld();
  const flat = ledsOf(panel).map((p) => {
    const at = world.localToWorld(new THREE.Vector3(...p)).project(camera);
    return [at.x * camera.aspect, at.y];
  });
  const [x, y] = flat[led - 1];
  let best = null;
  flat.forEach(([a, b], i) => {
    const gap = Math.hypot(a - x, b - y);
    const along = ((a - x) * right + (b - y) * up) / gap;
    if (!(along > 0.5)) return;
    const cost = gap / along ** 2; // near, and close to straight ahead
    if (!best || cost < best.cost) best = { led: i + 1, cost };
  });
  if (best) return pickLed(panel, best.led);
}

function setColors(colors) {
  const { panel, led } = state.session.test;
  if (led !== null) return send('broken', { panel, led, colors });
}
function toggleColor(color) {
  const { panel, led } = state.session.test;
  const now = brokenColors(panel, led);
  return setColors(now.includes(color) ? now.filter((c) => c !== color) : [...now, color]);
}
const isOff = (colors) => colors.length === COLORS.length;
const toggleOff = () => {
  const { panel, led } = state.session.test;
  return setColors(isOff(brokenColors(panel, led)) ? [] : COLORS);
};

function openScreen(name) {
  if (name === 'mapping') return send('session', { test: null });
  if (state.session.test) return;
  return send('session', { test: { color: 'white', scope: 'dome', panel: selected, led: null, fixed: false } });
}

const capital = (word) => word[0].toUpperCase() + word.slice(1);
function addButtons(parent, names, onclick) {
  for (const [value, text] of names) {
    const b = Object.assign(document.createElement('button'), { textContent: text, onclick: () => onclick(value) });
    b.dataset.value = value;
    $(parent).append(b);
  }
}
const press = (parent, isPressed) => {
  for (const b of $(parent).children) b.setAttribute('aria-pressed', isPressed(b.dataset.value));
};
addButtons('test-scopes', Object.entries(SCOPES), (scope) => setTest({ scope }));
addButtons('test-colors', Object.keys(TEST_COLORS).map((c) => [c, capital(c)]), (color) => setTest({ color }));
addButtons('led-colors', COLORS.map((c) => [c, capital(c)]), toggleColor);
for (const b of $('screens').children) b.onclick = () => openScreen(b.dataset.screen);
$('test-fixed').onclick = () => setTest({ fixed: !state.session.test.fixed });
$('led-first').onclick = () => pickLed(state.session.test.panel, 1);
$('led-prev').onclick = () => stepLed(-1);
$('led-next').onclick = () => stepLed(1);
$('led-off').onclick = toggleOff;
$('led-works').onclick = () => setColors([]);

const firstsOff = () => dome.panels.every(({ id }) => isOff(brokenColors(id, 1)));
$('first-leds').onclick = () => send('firstLeds', { off: !firstsOff() });

function renderBroken() {
  const { config: { broken }, session: { test } } = state;
  const screen = test ? 'broken' : 'mapping';
  for (const el of document.querySelectorAll('.screen')) el.hidden = el.dataset.screen !== screen;
  for (const b of $('screens').children) b.setAttribute('aria-pressed', b.dataset.screen === screen);
  brokenRings.visible = selectedRing.visible = Boolean(test);
  if (!test) return;

  const { panel, led } = test;
  brokenRings.place(broken.map((b) => ledsOf(b.panel)[b.led - 1]));
  selectedRing.place(led === null ? [] : [ledsOf(panel)[led - 1]]);
  press('test-scopes', (v) => v === test.scope);
  press('test-colors', (v) => v === test.color);
  $('test-fixed').setAttribute('aria-pressed', test.fixed);

  const colors = brokenColors(panel, led);
  $('led-title').textContent = led === null ? `Panel ${panel}` : `Panel ${panel}, LED ${led}`;
  $('led-state').hidden = led === null;
  press('led-colors', (v) => colors.includes(v));
  $('led-off').setAttribute('aria-pressed', isOff(colors));
  $('led-works').disabled = !colors.length;

  $('broken-title').textContent = `Broken LEDs: ${broken.length}`;
  $('broken-table').hidden = !broken.length;
  $('broken-list').replaceChildren(
    ...broken.map((b) => {
      const row = document.createElement('tr');
      row.setAttribute('aria-selected', b.panel === panel && b.led === led);
      row.onclick = () => pickLed(b.panel, b.led, { fixed: false });
      for (const text of [b.panel, b.led, isOff(b.colors) ? 'Off' : b.colors.map(capital).join(', ')]) {
        row.insertCell().textContent = text;
      }
      const works = Object.assign(document.createElement('button'), { textContent: 'Works' });
      works.onclick = (e) => {
        e.stopPropagation();
        send('broken', { panel: b.panel, led: b.led, colors: [] });
      };
      row.insertCell().append(works);
      return row;
    }),
  );
  $('first-leds').setAttribute('aria-pressed', firstsOff());
}

// ---- Controls ----

const entryOf = (panel) => state.config.mapping.find((m) => m.panel === panel);


function apply(next) {
  state = next;
  if (state.session.test) selected = state.session.test.panel;
  layouts = state.config.mapping.map((entry) => layoutPanel(dome, entry));
  views.forEach(({ points }, i) => {
    const position = points.geometry.attributes.position;
    layouts[i].leds.forEach(({ world: p }, k) => position.setXYZ(k, ...p));
    position.needsUpdate = true;
  });
  render();
}

function render() {
  const { config, session, status, recommendations } = state;
  const { pixlite } = status;
  renderBroken();

  views.forEach(({ panel, frame, label }) => {
    const active = panel.id === selected;
    frame.material.color.set(active ? 0x5fc98b : 0x3a414c);
    label.visible = !(session.test && active); // it would cover the LEDs in the middle
    label.setText([`Panel ${panel.id}`, `Output ${entryOf(panel.id).output}`], active);
  });
  aim(); // panel highlight

  $('live').setAttribute('aria-pressed', session.live);
  $('live').textContent = session.live ? 'Stop sending' : 'Send to Glome';
  $('connection').textContent = status.sendError ?? status.pixliteError ?? '';
  $('brightness').value = Math.round(session.brightness * 100);
  $('brightness-value').textContent = `${Math.round(session.brightness * 100)}%`;

  const finding = session.identify !== null;
  $('identify-start').hidden = finding;
  $('identify-on').hidden = !finding;
  $('identify-now').textContent = `Output ${session.identify}`;

  for (const b of $('patterns').children) b.setAttribute('aria-pressed', b.dataset.pattern === session.pattern);

  const entry = entryOf(selected);
  $('panel-title').textContent = `Panel ${selected}`;
  $('flip').setAttribute('aria-pressed', entry.flip);
  $('on').setAttribute('aria-pressed', entry.on);
  $('output').value = entry.output;

  $('table').replaceChildren(
    ...config.mapping.map((m) => {
      const row = document.createElement('tr');
      row.setAttribute('aria-selected', m.panel === selected);
      row.onclick = () => ((selected = m.panel), render());
      const { sides } = dome.panels[m.panel - 1];
      const turn = (360 / sides) * ((sides - m.turns) % sides); // the mapping counts from outside
      for (const text of [m.panel, m.output, `${turn}°`, m.flip ? 'Yes' : '', m.on ? 'Yes' : '']) {
        row.insertCell().textContent = text;
      }
      return row;
    }),
  );

  for (const b of document.querySelectorAll('.save, .revert')) b.disabled = !status.dirty;

  // Live readings, then only what needs fixing.
  const lines = [];
  const say = (text, warn) => lines.push(Object.assign(document.createElement('p'), { textContent: text, className: warn ? 'warn' : '' }));
  if (pixlite) say(`${pixlite.voltages.map((v) => `${v} V`).join(', ')}, ${pixlite.temperature} °C`);
  for (const r of recommendations ?? []) say(r, true);
  $('pixlite').replaceChildren(...lines);
  if (document.activeElement !== $('host')) $('host').value = config.host;
}

for (const [id, label] of Object.entries(PATTERNS)) {
  const b = Object.assign(document.createElement('button'), { textContent: label });
  b.dataset.pattern = id;
  b.onclick = () => send('session', { pattern: id, identify: null });
  $('patterns').append(b);
}
for (let i = 1; i <= 16; i++) $('output').add(new Option(i, i));
for (const b of $('views').children) b.onclick = () => glideTo(VIEWS[b.dataset.view]);

const change = (fields) => send('panel', { panel: selected, ...fields });
// `by` is counter-clockwise on screen. The mapping counts from outside, which is the other way round from inside.
const turn = (by) => change({ turns: entryOf(selected).turns + (views[selected - 1].seenFromInside ? -by : by) });
const toggle = (key) => change({ [key]: !entryOf(selected)[key] });

$('live').onclick = () => send('session', { live: !state.session.live });
$('brightness').oninput = (e) => send('session', { brightness: Number(e.target.value) / 100 });
$('turn-ccw').onclick = () => turn(1);
$('turn-cw').onclick = () => turn(-1);
$('flip').onclick = () => toggle('flip');
$('on').onclick = () => toggle('on');
$('output').onchange = (e) => change({ output: Number(e.target.value) });
$('all-on').onclick = () => send('allOn', { on: true });
$('all-off').onclick = () => send('allOn', { on: false });
for (const b of document.querySelectorAll('.save')) b.onclick = () => send('save');
for (const b of document.querySelectorAll('.revert')) b.onclick = () => confirm('Discard unsaved changes?') && send('revert');
$('host').onchange = (e) => send('settings', { host: e.target.value.trim() });

function stepIdentify(by) {
  const outputs = state.config.mapping.map((m) => m.output).sort((a, b) => a - b);
  const next = outputs[outputs.indexOf(state.session.identify) + by];
  return send('session', { identify: next ?? null });
}
$('identify-start').onclick = () => {
  const first = Math.min(...state.config.mapping.map((m) => m.output));
  send('session', { identify: first });
};
$('identify-prev').onclick = () => stepIdentify(-1);
$('identify-next').onclick = () => stepIdentify(1);
$('identify-stop').onclick = () => send('session', { identify: null });

addEventListener('keydown', (e) => {
  if (!state || e.metaKey || e.ctrlKey || e.altKey || e.target.closest('input, select')) return;
  const step = { w: [1, 0], s: [-1, 0], a: [0, -1], d: [0, 1] }[e.key];
  if (step) return walk(step[0] * 6, step[1] * 6);
  const mappingKeys = { ArrowLeft: () => turn(1), ArrowRight: () => turn(-1), f: () => toggle('flip'), ' ': () => toggle('on') };
  const brokenKeys = {
    ArrowLeft: () => moveLed(-1, 0), ArrowRight: () => moveLed(1, 0), ArrowUp: () => moveLed(0, 1), ArrowDown: () => moveLed(0, -1),
    '[': () => stepLed(-1), ']': () => stepLed(1),
    r: () => toggleColor('red'), g: () => toggleColor('green'), b: () => toggleColor('blue'), x: toggleOff,
  };
  const action = (state.session.test ? brokenKeys : mappingKeys)[e.key];
  // Space on a focused button should press that button.
  if (!action || (e.key === ' ' && e.target.closest('button'))) return;
  e.preventDefault();
  action();
});
