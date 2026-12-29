// Generates the CastRing textures. Run: node tools/make_cast_textures.js
const fs = require("fs");
const path = require("path");
const { writeTga, flame, rock, drop, bolt, gusts, flake, head, eye, nose } =
  require("./make_totem_textures.js");

const OUT = path.join(__dirname, "..", "CastRing", "Media");
fs.mkdirSync(OUT, { recursive: true });
const write = (name, inside, size = 128) => writeTga(name, inside, size, OUT);

write("disc.tga", (r) => r <= 0.96);
// Right half of a ring, one per thickness (percent of the radius).
for (let t = 6; t <= 38; t += 4) {
  write(`ring${t}.tga`, (r, y, x) => x >= 0 && r <= 0.98 && r >= 0.98 - t / 100, 256);
}
write("flame.tga", (r, y, x) => flame(x, y));
write("rock.tga", (r, y, x) => rock(x, y));
write("drop.tga", (r, y, x) => drop(x, y));
write("bolt.tga", (r, y, x) => bolt(x, y));
write("wind.tga", (r, y, x) => gusts.some((gust) => gust(x, y)));
write("frost.tga", (r, y, x) => flake.some((part) => part(x, y)));
write("wolf.tga", (r, y, x) => head(x, y) && !eye(Math.abs(x), y) && !nose(x, y));

// Effect pieces. The soft ones fade smoothly, so they give alpha directly.
function writeSoft(name, size, alpha) {
  const header = Buffer.alloc(18);
  header[2] = 2;
  header.writeUInt16LE(size, 12);
  header.writeUInt16LE(size, 14);
  header[16] = 32;
  header[17] = 8;
  const pixels = Buffer.alloc(size * size * 4, 255);
  for (let row = 0; row < size; row++) {
    for (let col = 0; col < size; col++) {
      const r = Math.hypot(((col + 0.5) / size) * 2 - 1, ((row + 0.5) / size) * 2 - 1);
      pixels[(row * size + col) * 4 + 3] = Math.round(255 * Math.min(1, Math.max(0, alpha(r))));
    }
  }
  fs.writeFileSync(path.join(OUT, name), Buffer.concat([header, pixels]));
  console.log("wrote", name);
}
writeSoft("spark.tga", 64, (r) => (r >= 1 ? 0 : (1 - r) ** 2 + (r < 0.22 ? 1 - r / 0.22 : 0)));
writeSoft("glow.tga", 128, (r) => (r >= 1 ? 0 : (1 - r * r) ** 2));
writeSoft("shock.tga", 256, (r) => (r >= 1 ? 0 : Math.exp(-(((r - 0.84) / 0.07) ** 2))));

const { polygon, stroke } = require("./make_totem_textures.js");
const zap = stroke([[0.05, -0.9], [-0.18, -0.3], [0.16, -0.05], [-0.12, 0.45], [0.04, 0.9]], 0.075);
const shard = polygon([[0, 0.9], [0.24, 0], [0, -0.55], [-0.24, 0]]);
const chunk = polygon([[-0.2, 0.75], [0.55, 0.5], [0.75, -0.2], [0.2, -0.7], [-0.6, -0.45], [-0.7, 0.25]]);
write("zap.tga", (r, y, x) => zap(x, y), 64);
write("shard.tga", (r, y, x) => shard(x, y), 64);
write("chunk.tga", (r, y, x) => chunk(x, y), 64);
// A crescent that thins toward its tail.
write("swirl.tga", (r, y, x) => {
  const turn = (Math.atan2(y, x) + 2 * Math.PI) % (2 * Math.PI);
  return turn < 4.2 && Math.abs(r - 0.62) <= 0.17 * (turn / 4.2);
}, 64);
