// Generates the SpiritSight overlay textures. Run: node tools/make_textures.js
// Both are white with a shaped alpha channel; the addon colors them in game.
// veil.tga is the moonlight and shade.tga the dark corners.
const fs = require("fs");
const path = require("path");

const SIZE = 512; // WoW needs power-of-two texture dimensions
const OUT = path.join(__dirname, "..", "SpiritSight", "Media");

// Centre of the clear oval (0..1, from the top left). Slightly below the middle,
// where the character stands. SpiritSight.lua uses the same value.
const CENTRE_Y = 0.56;

const smoothstep = (a, b, x) => {
  const t = Math.min(1, Math.max(0, (x - a) / (b - a)));
  return t * t * (3 - 2 * t);
};

// Alpha 0.3 inside the oval, so the moonlight still touches the middle,
// feathering to 1 outside it.
function veil(u, v) {
  const d = Math.hypot((u - 0.5) / 0.12, (v - CENTRE_Y) / 0.19);
  return 0.3 + 0.7 * smoothstep(0.7, 2.2, d);
}

// Alpha 0 across the middle, rising into the screen corners.
function shade(u, v) {
  return smoothstep(0.25, 1, Math.hypot((u - 0.5) * 1.7, (v - 0.5) * 1.7));
}

// Uncompressed 32-bit TGA, bottom-left origin.
function writeTga(name, alphaAt) {
  const header = Buffer.alloc(18);
  header[2] = 2; // true color
  header.writeUInt16LE(SIZE, 12);
  header.writeUInt16LE(SIZE, 14);
  header[16] = 32; // bits per pixel
  header[17] = 8; // alpha bits
  const pixels = Buffer.alloc(SIZE * SIZE * 4, 255);
  for (let row = 0; row < SIZE; row++) {
    const v = (SIZE - 1 - row + 0.5) / SIZE; // first row in the file is the bottom
    for (let col = 0; col < SIZE; col++) {
      const u = (col + 0.5) / SIZE;
      pixels[(row * SIZE + col) * 4 + 3] = Math.round(alphaAt(u, v) * 255);
    }
  }
  fs.writeFileSync(path.join(OUT, name), Buffer.concat([header, pixels]));
  console.log("wrote", name);
}

fs.mkdirSync(OUT, { recursive: true });
writeTga("veil.tga", veil);
writeTga("shade.tga", shade);
