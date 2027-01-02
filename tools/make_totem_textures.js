// Generates the TotemCross circle textures. Run: node tools/make_totem_textures.js
// White with a shaped alpha channel; the addon colors them in game.
const fs = require("fs");
const path = require("path");

const SIZE = 64; // power of two, as WoW requires
const SAMPLES = 4; // per axis, for smooth edges
const OUT = path.join(__dirname, "..", "TotemCross", "Media");

function writeTga(name, inside, SIZE_ = SIZE, out = OUT) {
  const size = SIZE_;
  const header = Buffer.alloc(18);
  header[2] = 2; // uncompressed true color
  header.writeUInt16LE(size, 12);
  header.writeUInt16LE(size, 14);
  header[16] = 32;
  header[17] = 8; // alpha bits, bottom-left origin
  const pixels = Buffer.alloc(size * size * 4, 255);
  for (let row = 0; row < size; row++) {
    for (let col = 0; col < size; col++) {
      let hits = 0;
      for (let sy = 0; sy < SAMPLES; sy++) {
        for (let sx = 0; sx < SAMPLES; sx++) {
          const x = ((col + (sx + 0.5) / SAMPLES) / size) * 2 - 1;
          const y = ((row + (sy + 0.5) / SAMPLES) / size) * 2 - 1; // up is positive
          hits += Number(inside(Math.hypot(x, y), y, x)); // or a fraction
        }
      }
      pixels[(row * size + col) * 4 + 3] = Math.round((hits / (SAMPLES * SAMPLES)) * 255);
    }
  }
  fs.writeFileSync(path.join(out, name), Buffer.concat([header, pixels]));
  console.log("wrote", name);
}

fs.mkdirSync(OUT, { recursive: true });
writeTga("disc.tga", (r) => r <= 0.94);
writeTga("ring.tga", (r) => r <= 0.94 && r >= 0.72);
writeTga("half.tga", (r, y) => r <= 0.94 && y <= 0); // bottom half

// Element symbols for the weapon imbue circle. Coordinates run -1..1, y up.
const polygon = (points) => (x, y) => {
  let inside = false;
  for (let i = 0, j = points.length - 1; i < points.length; j = i++) {
    const [ax, ay] = points[i], [bx, by] = points[j];
    if (ay > y !== by > y && x < ((bx - ax) * (y - ay)) / (by - ay) + ax) inside = !inside;
  }
  return inside;
};

const stroke = (points, width) => (x, y) =>
  points.slice(1).some(([bx, by], i) => {
    const [ax, ay] = points[i];
    const dx = bx - ax, dy = by - ay;
    const t = Math.min(1, Math.max(0, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)));
    return Math.hypot(x - ax - t * dx, y - ay - t * dy) <= width;
  });

const flame = polygon([[0.05, 0.66], [0.22, 0.34], [0.2, 0.12], [0.4, 0.28], [0.5, -0.1],
  [0.38, -0.42], [0.12, -0.58], [-0.14, -0.58], [-0.4, -0.42], [-0.48, -0.14], [-0.36, 0.2],
  [-0.22, 0], [-0.2, 0.3]]);
const rock = polygon([[-0.66, -0.42], [-0.3, 0.3], [-0.08, 0.1], [0.18, 0.52], [0.66, -0.42]]);
const tip = polygon([[0, 0.66], [0.36, -0.02], [-0.36, -0.02]]);
const drop = (x, y) => Math.hypot(x, y + 0.17) <= 0.41 || tip(x, y);
const gusts = [
  stroke([[-0.6, 0.3], [0.14, 0.3], [0.3, 0.42], [0.22, 0.54], [0.08, 0.5]], 0.085),
  stroke([[-0.6, 0], [0.42, 0], [0.58, 0.12], [0.5, 0.26], [0.36, 0.22]], 0.085),
  stroke([[-0.48, -0.3], [0.2, -0.3], [0.36, -0.42], [0.28, -0.54], [0.14, -0.5]], 0.085),
];

// writeTga passes (radius, y), so symbols get their own x, y sampler.
writeTga("flame.tga", (r, y, x) => flame(x, y));
writeTga("rock.tga", (r, y, x) => rock(x, y));
writeTga("drop.tga", (r, y, x) => drop(x, y));
writeTga("wind.tga", (r, y, x) => gusts.some((gust) => gust(x, y)));

// Lightning bolt for Lightning Shield.
const bolt = polygon([[0.14, 0.66], [-0.34, -0.06], [-0.04, -0.06], [-0.18, -0.66],
  [0.36, 0.12], [0.06, 0.12], [0.3, 0.66]]);
writeTga("bolt.tga", (r, y, x) => bolt(x, y));

// Lightning Shield's icon: a bolt inside the rim of a shield. CastRing's Faraday
// Cage wears the same one.
const shield = polygon([[0, 0.92], [0.76, 0.68], [0.72, 0], [0.46, -0.52], [0, -0.92],
  [-0.46, -0.52], [-0.72, 0], [-0.76, 0.68]]);
const stormshield = (x, y) =>
  (shield(x, y) && !shield(x / 0.77, (y - 0.02) / 0.77)) || bolt(x / 0.62, (y - 0.04) / 0.62);
writeTga("stormshield.tga", (r, y, x) => stormshield(x, y));

// Shield charge arcs: one segment of an n-part ring, centred on the top.
for (let n = 1; n <= 9; n++) {
  const half = Math.PI / n - (n > 1 ? 0.13 : 0); // leaves a gap between arcs
  writeTga(`arc${n}.tga`, (r, y, x) => r >= 0.78 && r <= 0.97 && Math.abs(Math.atan2(x, y)) <= half);
}

// Snowflake for Frostbrand: six spokes, each with a pair of barbs.
const flake = [];
for (let k = 0; k < 6; k++) {
  const a = (k * Math.PI) / 3;
  const at = (r, turn = 0, len = 0) =>
    [r * Math.sin(a) + len * Math.sin(a + turn), r * Math.cos(a) + len * Math.cos(a + turn)];
  flake.push(stroke([[0, 0], at(0.66)], 0.07));
  for (const turn of [0.8, -0.8]) flake.push(stroke([at(0.38), at(0.38, turn, 0.22)], 0.055));
}
writeTga("frost.tga", (r, y, x) => flake.some((part) => part(x, y)));

// Wolf head, seen from the front: ears, cheek ruffs and muzzle, with the eyes
// and nose cut out.
const mirror = (half) => half.concat(half.slice().reverse().map(([x, y]) => [-x, y]));
const head = polygon(mirror([[0, 0.3], [0.2, 0.34], [0.5, 0.72], [0.55, 0.2], [0.48, 0.08],
  [0.68, -0.14], [0.45, -0.18], [0.54, -0.36], [0.26, -0.36], [0.15, -0.62], [0, -0.68]]));
const eye = polygon([[0.09, -0.04], [0.33, 0.12], [0.29, -0.06]]);
const nose = polygon([[-0.13, -0.42], [0.13, -0.42], [0, -0.55]]);
writeTga("wolf.tga", (r, y, x) => head(x, y) && !eye(Math.abs(x), y) && !nose(x, y));

// Thin outline for the totem and imbue circles.
writeTga("halo.tga", (r) => r <= 0.94 && r >= 0.8);

// Stormstrike. A thin ring for the cooldown sweep and the lit ring, a short
// piece of it for the glints, a soft band around it, a wider thin ring for the
// shockwaves, one round the circles, and a glow.
writeTga("sweep.tga", (r) => r >= 0.86 && r <= 0.97, 128);
writeTga("glint.tga", (r, y, x) => r >= 0.86 && r <= 0.97 && Math.abs(Math.atan2(x, y)) <= 0.22, 128);
writeTga("bloom.tga", (r) => Math.max(0, 1 - Math.abs(r - 0.86) / 0.13));
writeTga("wave.tga", (r) => r >= 0.9 && r <= 0.97, 128);
writeTga("rim.tga", (r) => r >= 0.87 && r <= 0.97);
writeTga("glow.tga", (r) => Math.max(0, 1 - r) ** 2);

// One hammer in three layers, head at the centre so it swings about its head,
// haft hanging below. The picture spans 36 units either side of the centre.
const bar = (ax, ay, bx, by, width) => stroke([[ax / 36, ay / 36], [bx / 36, by / 36]], width / 2 / 36);
const haft = bar(0, 0, 0, -32, 4), hammerHead = bar(-11, 0, 11, 0, 12);
const haftEdge = bar(0, 0, 0, -32, 7), headEdge = bar(-11, 0, 11, 0, 15);
writeTga("hammeredge.tga", (r, y, x) => haftEdge(x, y) || headEdge(x, y), 128);
writeTga("hammerhaft.tga", (r, y, x) => haft(x, y) && !headEdge(x, y), 128);
writeTga("hammerhead.tga", (r, y, x) => hammerHead(x, y), 128);

// Proc widgets: the short arc under each icon, drawn from its lower end up in
// steps. The picture is 64 units square with its middle 10 right of the icon and
// 27 below it; Procs.lua mirrors it for the right-hand widget. parc is the arc
// and its soft edge, parcin the thin line inside it.
const ARC_STEPS = 8;
const arcBand = (radius, width, from, to) => (x, y) => {
  const dx = x * 32 - 60, dy = y * 32 - 25; // from the arc's middle, in units
  const turn = (Math.atan2(dx, dy) / (2 * Math.PI) + 1) % 1; // clockwise from the top
  return turn >= from && turn <= to && Math.abs(Math.hypot(dx, dy) - radius) <= width / 2;
};
for (let k = 1; k <= ARC_STEPS; k++) {
  const from = 0.625, to = from + (0.125 * k) / ARC_STEPS, inset = (to - from) * 0.15;
  const core = arcBand(70, 4, from, to), soft = arcBand(70, 11, from, to);
  const inner = arcBand(65, 1.4, from + inset, to - inset);
  writeTga(`parc${k}.tga`, (r, y, x) => (core(x, y) ? 1 : soft(x, y) ? 0.25 : 0), 128);
  writeTga(`parcin${k}.tga`, (r, y, x) => inner(x, y), 128);
}

// Storm Brand's mark, the same shape as CastRing's brand.tga.
const polar = (radius, angle) => [radius * Math.cos(angle), radius * Math.sin(angle)];
const brand = [(x, y) => bolt(x / 0.72, y / 0.72)];
for (let i = 0; i < 3; i++) {
  const a = Math.PI / 2 + (i * 2 * Math.PI) / 3;
  const side = (radius, off) => polar(radius, a + off);
  brand.push(polygon([side(0.34, 0), side(0.62, 0.24), side(0.92, 0), side(0.62, -0.24)]));
  brand.push(stroke([0, 1, 2, 3, 4].map((k) => polar(0.62, a + 0.52 + k * 0.26)), 0.075));
}
writeTga("brand.tga", (r, y, x) => brand.some((part) => part(x, y)), 128);

// Shared with make_cast_textures.js.
module.exports = { polygon, stroke, writeTga, flame, rock, drop, bolt, gusts, flake, head, eye, nose,
  stormshield };
