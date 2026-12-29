// Glome Mapper: serves the 3D interface, sends test patterns over Art-Net and reads the PixLite config.

import dgram from 'node:dgram';
import { readFileSync } from 'node:fs';
import { readFile, rename, writeFile } from 'node:fs/promises';
import http from 'node:http';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
import { artDmx, packUniverses } from './lib/artnet.mjs';
import { COLORS, maskBroken, renderTest, setBroken, validateBroken, validateTest } from './lib/broken.mjs';
import { buildDome, defaultMapping, exportPixels, updatePanel, validateMapping } from './lib/geometry.mjs';
import { PATTERNS, layoutPanel, renderPanel } from './lib/patterns.mjs';
import { assumedOutputs, readConfig, recommend } from './lib/pixlite.mjs';

const ROOT = fileURLToPath(new URL('.', import.meta.url));
const SKETCH = join(ROOT, '../LXStudio');
const CONFIG_FILE = process.env.GLOME_CONFIG ?? join(SKETCH, 'data/glome-config.json');
const PORT = Number(process.env.PORT ?? 4680);
const ARTNET_PORT = Number(process.env.ARTNET_PORT ?? 6454);
const FPS = 30;
const RAW_PIXELS = 468; // identify lights a whole output, whatever panel it is mapped to

const source = readFileSync(join(SKETCH, 'data/pixels2.json'));
const dome = buildDome(JSON.parse(source));

// ---- State ----

// What gets saved to disk, along with the pixel positions LX Studio needs.
const defaults = () => ({
  host: '192.168.133.7',
  mapping: defaultMapping(dome),
  broken: [],
});
let config = defaults();
let saved; // config as JSON when last loaded or saved
// What doesn't. Live output always starts off. `test` is set while the broken LED screen is open.
const session = { live: false, pattern: 'edges', brightness: 0.2, identify: null, test: null };
const status = { pixlite: null, pixliteError: null, readAt: null, sendError: null };

let layouts = [];
const relayout = () => (layouts = config.mapping.map((entry) => layoutPanel(dome, entry)));

function checkConfig(c) {
  if (typeof c.host !== 'string' || !/^\d{1,3}(\.\d{1,3}){3}$/.test(c.host)) throw new Error('Not an IPv4 address');
  return { host: c.host, mapping: validateMapping(dome, c.mapping), broken: validateBroken(dome, c.broken) };
}

async function loadConfig() {
  try {
    config = checkConfig(JSON.parse(await readFile(CONFIG_FILE, 'utf8')));
  } catch (err) {
    // A damaged file must stop us: carrying on would let the next save overwrite it.
    if (err.code !== 'ENOENT') throw new Error(`${CONFIG_FILE}: ${err.message}`);
    config = defaults();
  }
  saved = JSON.stringify(config);
  relayout();
}

async function writeJson(file, value) {
  await writeFile(`${file}.tmp`, `${JSON.stringify(value, null, 2)}\n`);
  await rename(`${file}.tmp`, file);
}

// ---- Art-Net ----

const socket = dgram.createSocket('udp4');
const outputsInUse = () => status.pixlite?.outputs ?? assumedOutputs();

function sendUniverses(universes) {
  for (const [universe, data] of universes) {
    socket.send(artDmx(universe - 1, data), ARTNET_PORT, config.host, (err) => {
      const message = err ? `Can't send to ${config.host} (${err.code})` : null;
      if (message === status.sendError) return;
      status.sendError = message;
      broadcast();
    });
  }
}

function currentFrames(t) {
  const outputs = outputsInUse();
  const start = (n) => outputs.find((o) => o.output === n);
  // Every output in use gets data, so panels that are off go dark instead of holding their last color.
  const frames = config.mapping.flatMap((entry, i) => {
    if (!start(entry.output)) return [];
    let colors;
    if (session.test) {
      colors = renderTest(dome.panels[entry.panel - 1], session.test, config.broken, t);
    } else if (session.identify !== null) {
      colors = Array(RAW_PIXELS).fill(session.identify === entry.output ? [1, 1, 1] : [0, 0, 0]);
    } else {
      colors = entry.on ? renderPanel(layouts[i], session.pattern, t) : layouts[i].leds.map(() => [0, 0, 0]);
    }
    // The test screen has to show faults as they are, unless it is asked for the fixed picture.
    if (session.test?.fixed !== false) colors = maskBroken(colors, entry.panel, config.broken, session.brightness);
    return [{ start: start(entry.output), colors }];
  });
  return frames;
}

const tick = () => {
  if (session.live) sendUniverses(packUniverses(currentFrames(Date.now() / 1000), session.brightness));
};

/** WS2801s hold their last color, so send black several times in case a frame is lost. */
async function blackout() {
  const black = packUniverses(currentFrames(0), 0);
  for (let i = 0; i < 5; i++) {
    sendUniverses(black);
    await new Promise((r) => setTimeout(r, 40));
  }
}

async function setLive(live) {
  if (live === session.live) return;
  session.live = live;
  if (!live) await blackout();
}

// ---- PixLite ----

let reading = null;
function refreshPixlite() {
  reading ??= (async () => {
    const { host } = config;
    try {
      const result = await readConfig(host);
      if (host !== config.host) return;
      status.pixlite = result;
      status.pixliteError = null;
      status.readAt = Date.now();
    } catch (err) {
      // Keep the last good config: the controller drops off briefly when it restarts.
      status.pixliteError = err.message;
    } finally {
      reading = null;
    }
    broadcast();
  })();
  return reading;
}

// ---- HTTP ----

const clients = new Set();
const snapshot = () => ({
  config,
  session,
  status: { ...status, dirty: JSON.stringify(config) !== saved },
  recommendations: status.pixlite ? recommend(dome, config.mapping, status.pixlite) : null,
});
function broadcast() {
  const message = `data: ${JSON.stringify(snapshot())}\n\n`;
  for (const res of clients) res.write(message);
}

const actions = {
  async panel({ panel, ...change }) {
    config.mapping = updatePanel(dome, config.mapping, panel, change);
    relayout();
  },
  async allOn({ on }) {
    if (typeof on !== 'boolean') throw new Error('on must be true or false');
    config.mapping = config.mapping.map((m) => ({ ...m, on }));
    relayout();
  },
  async settings({ host }) {
    const next = checkConfig({ ...config, host });
    // Clear the LEDs at the old address before moving on.
    const wasLive = session.live;
    await setLive(false);
    if (next.host !== config.host) Object.assign(status, { pixlite: null, pixliteError: null, readAt: null });
    config = next;
    session.live = wasLive;
    refreshPixlite();
  },
  async broken(entry) {
    config.broken = setBroken(dome, config.broken, entry);
  },
  async firstLeds({ off }) {
    if (typeof off !== 'boolean') throw new Error('off must be true or false');
    for (const { id } of dome.panels) {
      config.broken = setBroken(dome, config.broken, { panel: id, led: 1, colors: off ? COLORS : [] });
    }
  },
  async session({ live, pattern, brightness, identify, test }) {
    if (pattern !== undefined) {
      if (!Object.hasOwn(PATTERNS, pattern)) throw new Error('Unknown pattern');
      session.pattern = pattern;
    }
    if (brightness !== undefined) {
      if (!(brightness >= 0 && brightness <= 1)) throw new Error('brightness must be from 0 to 1');
      session.brightness = brightness;
    }
    if (identify !== undefined) {
      if (identify !== null && !config.mapping.some((m) => m.output === identify)) throw new Error('Output not in use');
      session.identify = identify;
    }
    if (test !== undefined) {
      session.test = test && validateTest(dome, test);
      session.identify = null;
    }
    if (live !== undefined) await setLive(live === true);
  },
  async save() {
    const saving = JSON.stringify(config);
    await writeJson(CONFIG_FILE, { ...config, ...exportPixels(dome, config.mapping) });
    saved = saving;
  },
  async revert() {
    await setLive(false);
    const { host } = config;
    await loadConfig();
    if (host !== config.host) status.pixlite = null;
    refreshPixlite();
  },
};

const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.css': 'text/css' };
const STATIC = [
  ['/lib/', join(ROOT, 'lib')],
  ['/three/', join(ROOT, 'node_modules/three')],
  ['/', join(ROOT, 'public')],
];

async function readBody(req) {
  let body = '';
  for await (const chunk of req) {
    body += chunk;
    if (body.length > 1e5) throw new Error('Request too large');
  }
  return JSON.parse(body || '{}');
}

const server = http.createServer(async (req, res) => {
  const reply = (code, type, body) => res.writeHead(code, { 'Content-Type': type, 'Cache-Control': 'no-store' }).end(body);
  const json = (code, value) => reply(code, 'application/json', JSON.stringify(value));
  // Only this app's own page may drive the dome, not another site open in the browser.
  if (!/^(localhost|127\.0\.0\.1):\d+$/.test(req.headers.host ?? '')) return json(403, { error: 'Use localhost' });
  const { pathname } = new URL(req.url, 'http://localhost');

  if (req.method === 'POST') {
    const name = pathname.replace('/api/', '');
    if (!Object.hasOwn(actions, name)) return json(404, { error: 'Unknown action' });
    if (req.headers['content-type'] !== 'application/json') return json(415, { error: 'Send JSON' });
    try {
      await actions[name](await readBody(req));
      broadcast();
      return json(200, snapshot());
    } catch (err) {
      return json(400, { error: err.message });
    }
  }
  if (pathname === '/api/events') {
    res.writeHead(200, { 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store' });
    res.write(`data: ${JSON.stringify(snapshot())}\n\n`);
    clients.add(res);
    req.on('close', () => clients.delete(res));
    return;
  }
  if (pathname === '/api/pixels') return reply(200, 'application/json', source);

  const [prefix, dir] = STATIC.find(([p]) => pathname.startsWith(p));
  const file = normalize(join(dir, pathname.slice(prefix.length) || 'index.html'));
  if (!file.startsWith(dir)) return reply(404, 'text/plain', 'Not found');
  try {
    return reply(200, TYPES[extname(file)] ?? 'application/octet-stream', await readFile(file));
  } catch {
    return reply(404, 'text/plain', 'Not found');
  }
});

// ---- Start and stop ----

await loadConfig();
server.listen(PORT, '127.0.0.1', () => console.log(`Glome Mapper: http://localhost:${PORT}`));
setInterval(tick, 1000 / FPS);
setInterval(refreshPixlite, 10_000);
refreshPixlite();

let stopping = false;
for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP']) {
  process.on(signal, async () => {
    if (stopping) return;
    stopping = true;
    await setLive(false);
    process.exit(0);
  });
}
