// Generates the CastRing textures. Run: node tools/make_cast_textures.js
const fs = require("fs");
const path = require("path");
const { writeTga, flame, rock, drop, bolt, gusts, flake, head, eye, nose,
  stormshield } =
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
      const x = ((col + 0.5) / size) * 2 - 1;
      const y = ((row + 0.5) / size) * 2 - 1;
      pixels[(row * size + col) * 4 + 3] = Math.round(255 * Math.min(1, Math.max(0, alpha(Math.hypot(x, y), x, y))));
    }
  }
  fs.writeFileSync(path.join(OUT, name), Buffer.concat([header, pixels]));
  console.log("wrote", name);
}
writeSoft("spark.tga", 64, (r) => (r >= 1 ? 0 : (1 - r) ** 2 + (r < 0.22 ? 1 - r / 0.22 : 0)));
writeSoft("glow.tga", 128, (r) => (r >= 1 ? 0 : (1 - r * r) ** 2));
writeSoft("shock.tga", 256, (r) => (r >= 1 ? 0 : Math.exp(-(((r - 0.84) / 0.07) ** 2))));

// One straight piece of lightning, pointing up: a hot line in a soft halo, from
// -0.8 to 0.8 so that it survives being turned.
writeSoft("streak.tga", 128, (r, x, y) => {
  const d = Math.hypot(x, Math.max(0, Math.abs(y) - 0.8));
  return r >= 1 ? 0 : Math.exp(-((d / 0.07) ** 2)) + 0.4 * Math.exp(-((d / 0.2) ** 2));
});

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

// Icons for the specials: the dark shape in the middle of the ring, and beside
// each variant on the settings window's Specials page.
const icon = (name, ...parts) => write(name, (r, y, x) => parts.some((part) => part(x, y)));
const dot = (cx, cy, radius) => (x, y) => Math.hypot(x - cx, y - cy) <= radius;
const box = (x0, x1, y0, y1) => (x, y) => x >= x0 && x <= x1 && y >= y0 && y <= y1;
const at = (shape, cx, cy, scale) => (x, y) => shape((x - cx) / scale, (y - cy) / scale);
const polar = (radius, angle) => [radius * Math.cos(angle), radius * Math.sin(angle)];

// Skyfall: a storm cloud with a bolt dropping out of it.
icon("cloud.tga", dot(-0.36, 0.2, 0.26), dot(0, 0.38, 0.35), dot(0.38, 0.22, 0.26),
  box(-0.36, 0.38, -0.04, 0.22),
  polygon([[-0.02, 0], [-0.3, -0.46], [-0.08, -0.46], [-0.2, -0.82], [0.28, -0.3], [0.06, -0.3], [0.22, 0]]));

// Overload: a chain of two links with a bolt for the one between them.
// A link is the band round a capsule; its hole cuts off the tip of the bolt.
const capsule = (cx, cy, angle, half) => (x, y) => {
  const u = (x - cx) * Math.cos(angle) + (y - cy) * Math.sin(angle);
  const v = (y - cy) * Math.cos(angle) - (x - cx) * Math.sin(angle);
  return Math.hypot(Math.max(0, Math.abs(u) - half), v);
};
const lean = (62 * Math.PI) / 180;
const ends = [1, -1].map((way) => capsule(...polar(0.56 * way, lean), lean, 0.075));
const spark = at(bolt, 0, 0, 0.74);
icon("overload.tga", (x, y) => {
  const near = Math.min(...ends.map((link) => link(x, y)));
  return near >= 0.145 && (near <= 0.32 || spark(x, y));
});

// Three Links: three nodes wired into a triangle.
icon("links.tga", dot(0, 0.54, 0.19), dot(-0.54, -0.36, 0.19), dot(0.54, -0.36, 0.19),
  stroke([[0, 0.54], [-0.3, 0.24], [-0.22, 0.04], [-0.54, -0.36]], 0.07),
  stroke([[-0.54, -0.36], [-0.14, -0.28], [0.08, -0.46], [0.54, -0.36]], 0.07),
  stroke([[0.54, -0.36], [0.46, 0.02], [0.24, 0.14], [0, 0.54]], 0.07));

// Forked Storm: jagged cracks splitting out from the middle, deliberately
// uneven so that it does not pass for the snowflake.
const crack = (points, width) => stroke(points, width);
icon("forks.tga", dot(0, 0, 0.16),
  crack([[0, 0], [-0.12, 0.3], [0.08, 0.46], [-0.04, 0.82]], 0.085),
  crack([[0.08, 0.46], [0.36, 0.56], [0.4, 0.74]], 0.055),
  crack([[0, 0], [0.34, 0.02], [0.44, -0.2], [0.82, -0.18]], 0.085),
  crack([[0.34, 0.02], [0.52, 0.26], [0.74, 0.3]], 0.055),
  crack([[0, 0], [-0.16, -0.3], [-0.46, -0.3], [-0.6, -0.62]], 0.085),
  crack([[-0.16, -0.3], [0.04, -0.52], [-0.04, -0.74]], 0.055),
  crack([[0, 0], [-0.44, 0.12], [-0.74, 0.02]], 0.065));

// Four Pillars: a carved totem.
const eyes = (x, y) => Math.hypot(Math.abs(x) - 0.13, y - 0.43) <= 0.075;
const mouth = box(-0.17, 0.17, -0.09, 0.01);
const notch = polygon([[0, -0.32], [0.13, -0.48], [0, -0.64], [-0.13, -0.48]]);
const wing = polygon([[0.2, 0.52], [0.74, 0.62], [0.56, 0.42], [0.66, 0.3], [0.2, 0.24]]);
icon("totem.tga",
  (x, y) => box(-0.3, 0.3, 0.2, 0.7)(x, y) && !eyes(x, y),
  (x, y) => wing(Math.abs(x), y),
  (x, y) => box(-0.26, 0.26, -0.2, 0.14)(x, y) && !mouth(x, y),
  (x, y) => box(-0.38, 0.38, -0.74, -0.26)(x, y) && !notch(x, y));

// Elemental Gods: the four elements round a centre.
icon("sigil.tga", at(flame, 0, 0.49, 0.56), at(drop, -0.5, 0, 0.56),
  at((x, y) => gusts.some((gust) => gust(x, y)), 0.52, 0, 0.56), at(rock, 0, -0.49, 0.56),
  dot(0, 0, 0.11));

// Hammer and Anvil: two crossed hammers and the spark where they meet.
const hammer = [
  stroke([[-0.52, -0.6], [0.26, 0.2]], 0.085),
  polygon([[0.06, 0.46], [0.28, 0.68], [0.7, 0.26], [0.48, 0.04]]),
];
const star = polygon([[0, 0.86], [0.07, 0.63], [0.24, 0.56], [0.07, 0.49], [0, 0.26],
  [-0.07, 0.49], [-0.24, 0.56], [-0.07, 0.63]]);
icon("hammers.tga", (x, y) => hammer.some((part) => part(x, y) || part(-x, y)), star);

// Storm Brand: the mark the effect stamps, a broken circle with three spikes
// driven through the gaps.
const brand = [at(bolt, 0, 0, 0.72)];
for (let i = 0; i < 3; i++) {
  const a = Math.PI / 2 + (i * 2 * Math.PI) / 3;
  const side = (radius, off) => polar(radius, a + off);
  brand.push(polygon([side(0.34, 0), side(0.62, 0.24), side(0.92, 0), side(0.62, -0.24)]));
  brand.push(stroke([0, 1, 2, 3, 4].map((k) => polar(0.62, a + 0.52 + k * 0.26)), 0.075));
}
icon("brand.tga", ...brand);

// Reel In: four chevrons hauling in on the middle.
const chevron = polygon([[0, 0.3], [-0.42, 0.66], [-0.42, 0.94], [0, 0.6], [0.42, 0.94], [0.42, 0.66]]);
icon("reel.tga", dot(0, 0, 0.15),
  (x, y) => chevron(x, y) || chevron(x, -y) || chevron(y, x) || chevron(y, -x));

// Spirit Step: three arms spiralling into a centre.
icon("spirit.tga", (x, y) => {
  const r = Math.hypot(x, y), third = (2 * Math.PI) / 3;
  const turn = (((Math.atan2(y, x) - r * 3.4) % third) + third) % third;
  return r <= 0.17 || (r <= 0.9 && turn < 1.05 * (1 - 0.55 * r));
});

// Healing Wave, "Great Swell": a ring of water with every crest leaning the same
// way, in three heights, each as a body and the foam along its edge.
const clamp = (v) => Math.min(1, Math.max(0, v));
for (const [n, crests, height] of [[1, 7, 0.07], [2, 6, 0.17], [3, 5, 0.27]]) {
  const edge = (r, x, y) => {
    let k = ((Math.atan2(-y, x) + (r - 0.62) * 3.2) * crests / (2 * Math.PI)) % 1;
    if (k < 0) k += 1;
    return 0.62 + height * (k < 0.78 ? (k / 0.78) ** 2.2 : ((1 - k) / 0.22) ** 0.6);
  };
  writeSoft(`swell${n}.tga`, 256, (r, x, y) => {
    const e = edge(r, x, y);
    const u = clamp((r - 0.58) / (e - 0.58));
    return (0.08 + 0.85 * u ** 3) * clamp((e - r) / 0.012) * clamp((r - 0.58) / 0.02);
  });
  writeSoft(`swell${n}edge.tga`, 256, (r, x, y) => clamp(1 - Math.abs(r - edge(r, x, y) + 0.02) / 0.028));
}
// The front a swell pushes out: a sharp leading edge and a soft wake behind.
writeSoft("front.tga", 256, (r) => (r > 0.94 ? clamp((0.97 - r) / 0.03) : clamp((r - 0.55) / 0.39) ** 3));

// Great Swell's icon: a wave curled into a spiral on a waterline.
const coil = Array.from({ length: 41 }, (_, i) => {
  const t = i / 40;
  const [x, y] = polar(0.5 * (1 - 0.78 * t), -Math.PI * (1 + 2.5 * t));
  return [x + 0.06, y + 0.02];
});
icon("curl.tga", stroke(coil, 0.1), stroke([[-0.66, -0.42], [-0.52, -0.16], coil[0]], 0.1),
  stroke([[-0.66, -0.46], [0.56, -0.46]], 0.08));

// Surge's icon (Lesser Healing Wave): a drop over two ripples.
const bowl = (radius, y0) => Array.from({ length: 25 }, (_, i) => {
  const a = Math.PI * (0.12 + (0.76 * i) / 24);
  return [radius * Math.cos(a), -(y0 + radius * 0.55 * Math.sin(a))];
});
icon("ripple.tga",
  polygon([[0, 0.7], [0.1, 0.52], [0.2, 0.34], [0.24, 0.18], [0.18, 0.03], [0, -0.06],
    [-0.18, 0.03], [-0.24, 0.18], [-0.2, 0.34], [-0.1, 0.52]]),
  stroke(bowl(0.38, 0.08), 0.07), stroke(bowl(0.64, 0.12), 0.08));

// Fault Line (Earth Shock): a boulder split down the middle.
const boulder = polygon([[-0.34, 0.72], [0.36, 0.7], [0.82, 0.14], [0.66, -0.56], [0.02, -0.78],
  [-0.66, -0.56], [-0.82, 0.1]]);
const split = stroke([[0.06, 0.9], [-0.16, 0.34], [0.14, 0.04], [-0.12, -0.36], [0.04, -0.95]], 0.085);
icon("fault.tga", (x, y) => boulder(x, y) && !split(x, y));

// Flash Freeze (Frost Shock): a cluster of ice crystals.
icon("crystal.tga",
  polygon([[0, 0.86], [0.2, 0.52], [0.16, -0.54], [-0.16, -0.54], [-0.2, 0.52]]),
  polygon([[-0.7, 0.36], [-0.42, 0.24], [-0.14, -0.54], [-0.4, -0.54], [-0.66, 0.02]]),
  polygon([[0.7, 0.36], [0.42, 0.24], [0.14, -0.54], [0.4, -0.54], [0.66, 0.02]]),
  box(-0.6, 0.6, -0.74, -0.62));

// Flash Burn (Flame Shock): a flame in a burst of rays.
const rays = Array.from({ length: 8 }, (_, i) => {
  const a = Math.PI / 8 + (i * Math.PI) / 4;
  return stroke([polar(0.66, a), polar(0.86, a)], 0.075);
});
icon("blaze.tga", at(flame, 0, 0, 0.62), ...rays);

// Faraday Cage (Lightning Shield): the same shield TotemCross wears.
icon("stormshield.tga", stormshield);

// Hearthstrings: a harp icon, two kinds of note, a harp string, a flame tongue
// and a log with the cracks its embers show through.
const oval = (cx, cy, rx, ry, lean) => (x, y) => {
  const u = (x - cx) * Math.cos(lean) + (y - cy) * Math.sin(lean), v = (y - cy) * Math.cos(lean) - (x - cx) * Math.sin(lean);
  return (u / rx) ** 2 + (v / ry) ** 2 <= 1;
};
icon("harp.tga",
  stroke([[-0.45, -0.68], [-0.45, 0.62]], 0.09),
  stroke([[-0.45, 0.62], [-0.14, 0.76], [0.14, 0.5], [0.46, 0.52], [0.6, 0.68]], 0.09),
  stroke([[0.6, 0.68], [0.44, 0.02], [-0.02, -0.52], [-0.45, -0.68]], 0.09),
  stroke([[-0.18, -0.5], [-0.18, 0.62]], 0.035), stroke([[0.08, -0.34], [0.08, 0.46]], 0.035),
  stroke([[0.32, -0.02], [0.32, 0.46]], 0.035));
icon("note1.tga", oval(-0.2, -0.46, 0.27, 0.19, 0.45), stroke([[0.02, -0.4], [0.02, 0.62]], 0.065),
  stroke([[0.02, 0.62], [0.32, 0.36], [0.38, 0.14], [0.3, -0.04]], 0.075));
icon("note2.tga", oval(-0.45, -0.46, 0.23, 0.17, 0.45), oval(0.32, -0.34, 0.23, 0.17, 0.45),
  stroke([[-0.26, -0.42], [-0.26, 0.44]], 0.06), stroke([[0.51, -0.3], [0.51, 0.56]], 0.06),
  polygon([[-0.32, 0.54], [0.57, 0.66], [0.57, 0.4], [-0.32, 0.28]]));
// The ends fade over the same stretch, so neighbouring pieces join seamlessly.
writeSoft("cord.tga", 64, (r, x, y) => (Math.exp(-((x / 0.14) ** 2)) + 0.35 * Math.exp(-((x / 0.36) ** 2)))
  * Math.min(1, Math.max(0, (0.88 - Math.abs(y)) / 0.16)));
// Round at the foot, curling to a point.
writeSoft("tongue.tga", 128, (r, x, y) => {
  const up = (y + 0.8) / 1.65;
  if (up <= 0 || up >= 1) return 0;
  const half = 0.44 * Math.sin(Math.PI * Math.min(1, up * 0.62 + 0.08)) * (1 - up ** 1.6);
  const off = Math.abs(x - 0.14 * Math.sin(up * 4.2) * up) / half;
  return (1 - off ** 4) * Math.min(1, up / 0.18) * (1 - 0.35 * up);
});
const trunk = (x, y) => Math.hypot(Math.max(0, Math.abs(x) - 0.68), y) <= 0.17;
icon("log.tga", trunk, stroke([[0.3, 0.1], [0.42, 0.3]], 0.07), stroke([[-0.4, -0.1], [-0.52, -0.27]], 0.06));
icon("logember.tga",
  stroke([[-0.6, 0.02], [-0.34, -0.06], [-0.18, 0.05], [0.06, -0.04]], 0.022),
  stroke([[-0.18, 0.05], [-0.06, 0.12]], 0.018),
  stroke([[0.16, 0.06], [0.34, -0.02], [0.5, 0.05], [0.62, -0.03]], 0.022),
  stroke([[0.34, -0.02], [0.4, -0.12]], 0.018),
  (x, y) => { const d = Math.hypot((x - 0.73) / 0.6, y); return d <= 0.13 && (d >= 0.095 || d <= 0.035); });
