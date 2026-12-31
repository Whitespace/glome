// Reads the configuration of an Advatek PixLite Mk2. This module never changes the controller.
//
// The controller sends its reply to UDP port 49150 whatever port we ask from, so we have to own that
// port. Advatek Assistant holds it exclusively while it is open.

import dgram from 'node:dgram';
import { inOutputOrder } from './geometry.mjs';

const PORT = 49150;
const POLL = Buffer.from('Advatech\0\0\x01\x08', 'latin1');
const POLL_REPLY = 2;

export function parsePollReply(buf) {
  if (buf.toString('latin1', 0, 9) !== 'Advatech\0' || buf.readUInt16BE(9) !== POLL_REPLY) {
    throw new Error('Not a PixLite config reply');
  }
  let p = 11;
  const u8 = () => buf.readUInt8(p++);
  const u16 = () => ((p += 2), buf.readUInt16BE(p - 2));
  const list = (n, read) => Array.from({ length: n }, read);
  const text = (n) => ((p += n), buf.toString('latin1', p - n, p).split('\0')[0]);
  const ip = () => list(4, u8).join('.');

  p += 2; // protocol versions
  p += 6; // MAC address
  const model = text(u8());
  p += 4; // hardware revision, minimum Assistant version
  const firmware = text(u8());
  p += 1; // brand
  const address = ip();
  p += 4 + 1 + 4 + 4; // current mask, DHCP, static address, static mask
  const protocol = u8() === 1 ? 'Art-Net' : 'sACN';
  const holdLastFrame = u8() === 1;
  p += 1; // simple or advanced
  const maxPixels = u16();

  const n = u8();
  const pixels = list(n, u16);
  const universe = list(n, u16);
  const channel = list(n, u16);
  const nulls = list(n, u8);
  const zigzag = list(n, u16);
  const reverse = list(n, u8);
  p += n; // color order: the numbering is not documented, so it is not shown
  const group = list(n, u16);
  const brightness = list(n, u8);

  const dmx = u8();
  p += 1 + dmx + dmx * 2;
  const drivers = u8();
  const nameLength = u8();
  p += drivers * 3;
  const names = list(drivers, () => text(nameLength));
  const driver = names[u8()];
  p += 2; // driver type and speed
  const expanded = u8() === 1;
  p += 4; // gamma
  const nickname = text(40);
  const temperature = u16() / 10;
  p += 1; // fan target
  const voltages = list(u8(), () => u16() / 10);
  const testMode = u8();

  return {
    model, firmware, nickname, address, protocol, holdLastFrame, maxPixels, driver, expanded,
    temperature, voltages, testMode,
    // Outputs 17-32 only exist in expanded mode.
    outputs: list(expanded ? n : Math.min(n, 16), (_, i) => i).map((i) => ({
      output: i + 1,
      universe: universe[i],
      channel: channel[i],
      pixels: pixels[i],
      nulls: nulls[i],
      zigzag: zigzag[i],
      reverse: reverse[i] === 1,
      group: group[i],
      brightness: brightness[i],
    })),
  };
}

/** Ask the controller at `host` for its configuration. */
export function readConfig(host, timeout = 1500) {
  return new Promise((resolve, reject) => {
    const socket = dgram.createSocket('udp4');
    let done = false;
    const finish = (settle, value) => {
      if (done) return;
      done = true;
      clearTimeout(timer);
      socket.close();
      settle(value);
    };
    const timer = setTimeout(
      () => finish(reject, new Error(`No reply from ${host}`)),
      timeout,
    );
    socket.on('error', (err) =>
      finish(
        reject,
        err.code === 'EADDRINUSE'
          ? new Error('Quit Advatek Assistant: it is blocking the PixLite connection')
          : new Error(`Can't reach ${host} (${err.code ?? err.message})`),
      ),
    );
    socket.on('message', (msg, from) => {
      if (from.address !== host || msg.length < 11 || msg.readUInt16BE(9) !== POLL_REPLY) return;
      try {
        finish(resolve, parsePollReply(msg));
      } catch (err) {
        finish(reject, new Error(`Couldn't understand the reply from ${host}: ${err.message}`));
      }
    });
    socket.bind(PORT, () => socket.send(POLL, PORT, host));
  });
}

/** How the outputs are set up when the controller can't be read: three universes each, in order. */
export const assumedOutputs = () =>
  Array.from({ length: 16 }, (_, i) => ({ output: i + 1, universe: i * 3 + 1, channel: 1, pixels: 468 }));

/**
 * Settings to change in Advatek Assistant so Chromatik's output lands on the right panels.
 * Chromatik sends the panels in output order, each starting three universes after the last.
 */
export function recommend(dome, mapping, config) {
  const changes = [];
  if (config.protocol !== 'Art-Net') changes.push('Ethernet Protocol: sACN → Art-Net');
  if (config.testMode !== 0) changes.push('Test mode is on: turn it off');

  inOutputOrder(mapping).forEach((entry, i) => {
    const out = config.outputs.find((o) => o.output === entry.output);
    const name = `Output ${entry.output}`;
    if (!out) {
      changes.push(`${name} does not exist on this PixLite`);
      return;
    }
    const { count } = dome.panels[entry.panel - 1];
    const universe = i * 3 + 1;
    const set = (label, from, to) => from !== to && changes.push(`${name}: ${label} ${from} → ${to}`);
    set('Start Universe', out.universe, universe);
    set('Start Channel', out.channel, 1);
    // Extra pixels are harmless. Too few leaves the end of the wire dark.
    if (out.pixels < count) set('Num Pixels', out.pixels, count);
    set('Null Pixels', out.nulls, 0);
    set('Zig Zag', out.zigzag, 0);
    set('Group', out.group, 1);
    if (out.reverse) changes.push(`${name}: Reversed on → off`);
  });
  return changes;
}
