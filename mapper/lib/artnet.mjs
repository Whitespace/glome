// Art-Net output. Universe numbers here are the ones the PixLite shows: its universe 1 is Art-Net universe 0.

const CHANNELS = 510; // 170 RGB pixels: the PixLite never splits a pixel across universes

/** Build one ArtDmx packet. `universe` is the number on the wire, which starts at 0. */
export function artDmx(universe, data) {
  const packet = Buffer.alloc(18 + data.length);
  packet.write('Art-Net\0', 'latin1');
  packet.writeUInt16LE(0x5000, 8);
  packet.writeUInt16BE(14, 10);
  packet.writeUInt16LE(universe, 14);
  packet.writeUInt16BE(data.length, 16);
  Buffer.from(data.buffer, data.byteOffset, data.length).copy(packet, 18);
  return packet;
}

/**
 * Lay out each output's colours in the universes the PixLite expects them in.
 * frames: [{ start: { universe, channel }, colors: [[r, g, b], ...] }]
 */
export function packUniverses(frames, brightness) {
  const universes = new Map();
  for (const { start, colors } of frames) {
    const base = (start.universe - 1) * CHANNELS + (start.channel - 1);
    colors.forEach((rgb, k) => {
      for (let c = 0; c < 3; c++) {
        const at = base + k * 3 + c;
        const universe = Math.floor(at / CHANNELS) + 1;
        let data = universes.get(universe);
        if (!data) universes.set(universe, (data = new Uint8Array(CHANNELS)));
        data[at % CHANNELS] = Math.round(255 * brightness * rgb[c]);
      }
    });
  }
  return universes;
}
