// Writes MiniQ's one texture: a soft round glow, white with alpha, which the
// addon tints and stretches for the shade, the flashes, the line and the sparks.
const fs = require('fs');
const path = require('path');

const SIZE = 64;
const header = Buffer.alloc(18);
header[2] = 2;                    // uncompressed true colour
header.writeUInt16LE(SIZE, 12);
header.writeUInt16LE(SIZE, 14);
header[16] = 32;
header[17] = 0x28;                // 8 bits of alpha, rows from the top

const pixels = Buffer.alloc(SIZE * SIZE * 4, 255);
for (let y = 0; y < SIZE; y++) {
  for (let x = 0; x < SIZE; x++) {
    const d = Math.hypot(x + 0.5 - SIZE / 2, y + 0.5 - SIZE / 2) / (SIZE / 2);
    const a = Math.max(0, 1 - d * d) ** 2;
    pixels[(y * SIZE + x) * 4 + 3] = Math.round(a * 255);
  }
}

const out = path.join(__dirname, '..', 'MiniQ', 'Media');
fs.mkdirSync(out, { recursive: true });
fs.writeFileSync(path.join(out, 'glow.tga'), Buffer.concat([header, pixels]));
console.log('wrote MiniQ/Media/glow.tga');
