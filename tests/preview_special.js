// Stills of a special effect, made by running the addon's own Lua against the
// stand-in and drawing what it asked for. The top two rows are during the cast,
// the bottom row as it lands. An instant spell shows nine moments of its ending.
//   node preview_special.js "Call of the Elements"
//   node preview_special.js "Chain Lightning" "Forked Storm"
process.chdir(__dirname);
const fs = require("fs"), jpeg = require("jpeg-js");
const addon = require("./cr_load");

const spell = process.argv[2] || "Call of the Elements";
const variant = process.argv[3];
const M = "../CastRing/Media/";
const textures = {};
const load = n => textures[n] || (textures[n] = (b => ({ s: b.readUInt16LE(12), p: b.subarray(18) }))(fs.readFileSync(M + n)));

// Seconds into a 3 second cast; past 3 it is landing.
const CAST_STILLS = [0.36, 0.9, 1.65, 2.25, 2.7, 2.91], LAND_STILLS = [0.04, 0.18, 0.42];
const CELL = 600, W = CELL * 3, H = CELL * 3, ZOOM = +(process.env.ZOOM || 1);
const o = Buffer.alloc(W * H * 4, 255);
for (let i = 0; i < W * H; i++) { o[i * 4] = 60; o[i * 4 + 1] = 72; o[i * 4 + 2] = 52; }

function draw(file, cx, cy, d, col, al = 1, rot = 0, add = true, clip = 0, cell) {
  const t = load(file); d = Math.round(d);
  for (let y = 0; y < d; y++) for (let x = 0; x < d; x++) {
    const dx = x + .5 - d / 2, dy = d / 2 - y - .5;
    if ((clip < 0 && dx > 0) || (clip > 0 && dx < 0)) continue;
    const u = (Math.cos(rot) * dx + Math.sin(rot) * dy) / d + .5, v = (-Math.sin(rot) * dx + Math.cos(rot) * dy) / d + .5;
    if (u < 0 || u >= 1 || v < 0 || v >= 1) continue;
    const a = t.p[((v * t.s | 0) * t.s + (u * t.s | 0)) * 4 + 3] / 255 * al;
    const X = Math.round(cx - d / 2) + x, Y = Math.round(cy - d / 2) + y;
    if (X < 0 || Y < 0 || X >= W || Y >= H) continue;
    if (cell && (X < cell[0] || Y < cell[1] || X >= cell[0] + CELL || Y >= cell[1] + CELL)) continue;
    const i = (Y * W + X) * 4;
    for (let k = 0; k < 3; k++) o[i + k] = add ? Math.min(255, o[i + k] + col[k] * 255 * a) : o[i + k] * (1 - a) + col[k] * 255 * a;
  }
}

const run = addon();
run(`math.randomseed(7); fire("ADDON_LOADED", "CastRing")`);
if (variant) run(`for _, s in ipairs(NS.specials.list) do
  if s.variant == ${JSON.stringify(variant)} then NS.specials.pick(s.group, s.id) end
end`);
const lasts = +run(`local s = NS.specials.find(${JSON.stringify(spell)}) return tostring(s.lasts or 0.35)`);
const instant = run(`local s = NS.specials.find(${JSON.stringify(spell)}) return tostring(s.preview.instant)`) === "true";
// A special with a long preview cast is shown over its whole length.
const long = instant ? 3 : +run(`return tostring(NS.specials.find(${JSON.stringify(spell)}).preview[2])`);
const seconds = long > 5 ? long : 3;
const STILLS = [...CAST_STILLS.map(at => at / 3 * seconds), ...LAND_STILLS.map(at => seconds + at)];
const bare = run(`local s = NS.specials.find(${JSON.stringify(spell)}) return tostring(s.replaces and s.replaces.ring)`) === "true";
const MOMENTS = [0.03, 0.12, 0.18, 0.25, 0.34, 0.46, 0.62, 0.77, 0.9].map(f => f * lasts);
const symbol = run(`local s = NS.specials.find(${JSON.stringify(spell)}) return s.look and s.look.symbol or ""`);
(instant ? MOMENTS : STILLS).forEach((at, n) => {
  // A fresh cast run frame by frame up to the moment wanted.
  run(`math.randomseed(7); NS.try(${JSON.stringify(spell)}${instant ? "" : ", " + seconds}); tick(${at.toFixed(2)})`);
  const state = run(`
    local out = { NS.arc, NS.db.size, NS.center:GetWidth(), NS.shownColor[1], NS.shownColor[2], NS.shownColor[3],
      NS.shownCore[1], NS.shownCore[2], NS.shownCore[3], NS.anchor.alpha or 1 }
    local parts = { table.concat(out, " ") }
    for _, s in ipairs(NS.specials.drawn) do parts[#parts + 1] = table.concat(s, " ") end
    return table.concat(parts, "\\n")`).split("\n");
  const [arc, size, inner, r, g, b, cr, cg, cb, fade] = state[0].split(" ").map(Number);
  const cx = CELL * (n % 3) + CELL / 2, cy = CELL * (n / 3 | 0) + CELL / 2, S = size * ZOOM;
  if (!bare) {
  draw("ring14.tga", cx, cy, S, [0, 0, 0], .35, Math.PI, false, -1);
  draw("ring14.tga", cx, cy, S, [0, 0, 0], .35, 0, false, 1);
  draw("ring14.tga", cx, cy, S, [r, g, b], 1, Math.min(arc * 2 * Math.PI, Math.PI), false, -1);
  if (arc > .5) draw("ring14.tga", cx, cy, S, [r, g, b], 1, arc * 2 * Math.PI, false, 1);
  const bright = .4 + .6 * arc;
  draw("disc.tga", cx, cy, inner * (.9 + .1 * arc) * ZOOM, [cr * bright, cg * bright, cb * bright], 1, 0, false);
  if (symbol) draw(symbol, cx, cy, inner * (.9 + .1 * arc) * ZOOM, [.06, .06, .08], fade, 0, false);
  }
  for (const line of state.slice(1)) {
    const [file, ...v] = line.split(" ");
    const [x, y, sz, sr, sg, sb, al, rot] = v.map(Number);
    // Keep each still inside its own cell.
    draw(file.split("\\").pop(), cx + x * ZOOM, cy - y * ZOOM, sz * ZOOM, [sr, sg, sb], al * fade, rot, v[8] !== "BLEND", 0,
      [cx - CELL / 2, cy - CELL / 2]);
  }
});
fs.mkdirSync("out", { recursive: true });
const name = "out/special_" + (spell + (variant ? " " + variant : "")).toLowerCase().replace(/[^a-z0-9]+/g, "_") + ".jpg";
fs.writeFileSync(name, jpeg.encode({ data: o, width: W, height: H }, 93).data);
console.log("wrote tests/" + name);
