// A page that replays MiniQ: the addon's own Lua runs a short session
// against the stand-in, each frame is recorded, and the page draws them.
//   node preview_quests.js [out.html]     (default out/quests.html)
// ?t=<seconds> on the page freezes it at that moment.
process.chdir(__dirname);
const fs = require("fs"), path = require("path");
const run = require("./mq_load")();
const out = process.argv[2] || "out/quests.html";
const STEP = 0.04;

run(`
W.log = {
  { id = 1, level = 10, title = "Thinning the Pack", objectives = { { "Timber Wolf slain", 6, 8 } } },
  { id = 2, level = 12, title = "A Tool for the Job", item = 777, objectives = { { "Burrow collapsed", 1, 4 }, { "Miner's pick", 1, 1 } } },
  { id = 3, level = 15, title = "Supplies Gone Missing", region = "The Barrens", objectives = { { "Stolen crate", 2, 6 } } },
  { id = 6, level = 18, title = "Lost in the Oasis", region = "The Barrens", objectives = { { "Satchel found", 0, 1 }, { "Scout rescued", 0, 1 } } },
  { id = 5, level = 4, title = "Report to the Outpost", complete = true, objectives = { { "Report delivered", 1, 1 } } },
}
W.watched = { 2, 3, 1, 5, 6 }
W.dist = { [2] = 80, [3] = 900, [6] = 1200 }
fire("ADDON_LOADED", "MiniQ"); fire("PLAYER_ENTERING_WORLD"); tick(1)
`);

const step = (id, obj, n) => `W.log[${id}].objectives[${obj}][2] = ${n}; fire("QUEST_LOG_UPDATE")`;
const script = [
  [0.6, "Progress", step(1, 1, 7)],
  [3.4, "Objective finished, quest ready", step(1, 1, 8) + "; W.log[1].complete = true"],
  [8.0, "Two quick updates merge", step(3, 1, 3)],
  [8.8, "", step(3, 1, 4)],
  [11.6, "Turned in", `fire("QUEST_TURNED_IN", 1); table.remove(W.log, 1); table.remove(W.watched, 3); fire("QUEST_REMOVED", 1); fire("QUEST_WATCH_LIST_CHANGED")`],
  [15.2, "New quest", `W.log[#W.log+1] = { id = 4, level = 13, title = "Word from Afar", objectives = { { "Letter delivered", 0, 1 } } }; W.watched[#W.watched+1] = 4; fire("QUEST_ACCEPTED", 4)`],
  [16.6, "Open a greyed quest by hand", `for _, f in ipairs(ALL) do if f.questID == 6 and f.fold then f.fold.scripts.OnClick(f.fold) end end`],
  [18.6, "Combat: the list fades", `W.combat = true; fire("PLAYER_REGEN_DISABLED"); ` + step(1, 1, 2)],
  [21.4, "", `W.combat = false; fire("PLAYER_REGEN_ENABLED")`],
  [23.0, "Travel to the Barrens", `W.zone = "The Barrens"; W.dist = {}; fire("ZONE_CHANGED_NEW_AREA")`],
];
const END = 27;

const frames = [], marks = [];
let t = 0, next = 0;
while (t < END) {
  while (next < script.length && script[next][0] <= t) {
    const [at, name, code] = script[next++];
    if (name) marks.push([at, name]);
    run(code);
  }
  run(`tick(${STEP})`);
  t = +(t + STEP).toFixed(2);
  const frame = JSON.parse(run("return dump()"));
  // Quest item icons are the game's own art: stand in a plain tile.
  frames.push(frame);
}

const page = `<!DOCTYPE html>
<meta charset="utf-8">
<title>MiniQ preview</title>
<meta name="claude:search" content="An animated replay of a compact quest list and progress messages for a game addon, with buttons to jump between moments.">
<style>
  body { margin: 0; padding: 20px; background: #14161a; color: #cfd3da; font: 14px system-ui, sans-serif; }
  h1 { font-size: 18px; margin: 0 0 4px; }
  p { margin: 0 0 12px; max-width: 900px; }
  canvas { display: block; width: 100%; max-width: 1000px; border: 1px solid #333; }
  button { margin: 10px 6px 0 0; padding: 4px 10px; background: #262a31; color: inherit; border: 1px solid #444; border-radius: 4px; cursor: pointer; }
</style>
<h1>MiniQ: messages and quest list</h1>
<p>Drawn from the addon's own Lua, run against a stand-in for the game. The background, fonts and the item icon are placeholders: it is not a capture from the client.</p>
<canvas id="c" width="${1000}" height="${600}"></canvas>
<div id="b"></div>
<script>
const FRAMES = ${JSON.stringify(frames)}, MARKS = ${JSON.stringify(marks)}, STEP = ${STEP};
const g = document.getElementById("c").getContext("2d");
const glows = new Map();
const rgb = (r, g, b, a) => "rgba(" + Math.round(r * 255) + "," + Math.round(g * 255) + "," + Math.round(b * 255) + "," + a + ")";
function glow(r, gr, b) {
  const key = rgb(r, gr, b, 1);
  if (!glows.has(key)) {
    const c = document.createElement("canvas"); c.width = c.height = 64;
    const x = c.getContext("2d"), grad = x.createRadialGradient(32, 32, 0, 32, 32, 32);
    for (let i = 0; i <= 8; i++) { const d = i / 8; grad.addColorStop(d, rgb(r, gr, b, Math.pow(1 - d * d, 2))); }
    x.fillStyle = grad; x.fillRect(0, 0, 64, 64); glows.set(key, c);
  }
  return glows.get(key);
}
function scene() {
  const sky = g.createLinearGradient(0, 0, 0, 600);
  sky.addColorStop(0, "#5d7f9e"); sky.addColorStop(0.55, "#a9b39a"); sky.addColorStop(0.56, "#6d7b48"); sky.addColorStop(1, "#3c4a2a");
  g.fillStyle = sky; g.fillRect(0, 0, 1000, 600);
}
function draw(t) {
  scene();
  for (const d of FRAMES[Math.min(FRAMES.length - 1, Math.floor(t / STEP))]) {
    g.save();
    if (d[0] === "t") {
      const [, text, x, y, size, align, width, r, gr, b, a] = d;
      g.globalAlpha = a;
      g.font = "600 " + size + "px 'Friz Quadrata TT', 'Palatino Linotype', serif";
      g.textAlign = align === 0 ? "left" : align === 1 ? "right" : "center";
      g.textBaseline = "middle"; g.lineJoin = "round"; g.lineWidth = 3; g.strokeStyle = "rgba(0,0,0,.85)";
      let s = text, tag = "", tint;
      const code = /^\\|cff([0-9a-f]{6})(.*?)\\|r/.exec(s);
      if (code) { tint = "#" + code[1]; tag = code[2]; s = tag + s.slice(code[0].length); }
      if (width > 0) while (s.length > 1 && g.measureText(s).width > width) s = s.slice(0, -2) + "\\u2026";
      g.strokeText(s, x, y); g.fillStyle = rgb(r, gr, b, 1); g.fillText(s, x, y);
      if (tag) { g.fillStyle = tint; g.fillText(tag, x, y); }
    } else {
      const [file, x, y, w, h, r, gr, b, a, r2, g2, b2, a2, add] = d;
      if (add) g.globalCompositeOperation = "lighter";
      if (file === "glow") { g.globalAlpha = a; g.drawImage(glow(r, gr, b), x, y, w, h); }
      else if (file === "item_icon") { g.globalAlpha = a; g.fillStyle = "#7a5a34"; g.fillRect(x, y, w, h); g.strokeStyle = "#d8c9a0"; g.strokeRect(x + .5, y + .5, w - 1, h - 1); }
      else {
        const grad = g.createLinearGradient(x, 0, x + Math.max(w, 1), 0);
        grad.addColorStop(0, rgb(r, gr, b, a)); grad.addColorStop(1, rgb(r2, g2, b2, a2));
        g.fillStyle = grad; g.fillRect(x, y, w, h);
      }
    }
    g.restore();
  }
}
const frozen = new URLSearchParams(location.search).get("t");
let start = performance.now(), speed = 1, clock = 0, last = start;
function loop(now) {
  clock = (clock + (now - last) / 1000 * speed) % (FRAMES.length * STEP); last = now;
  draw(clock); requestAnimationFrame(loop);
}
if (frozen !== null) draw(+frozen); else requestAnimationFrame(loop);
const bar = document.getElementById("b");
const button = (label, fn) => { const b = document.createElement("button"); b.textContent = label; b.onclick = fn; bar.appendChild(b); return b; };
for (const [at, name] of MARKS) button(name, () => { clock = at - 0.2; });
const slow = button("Slow motion", () => { speed = speed === 1 ? 0.25 : 1; slow.textContent = speed === 1 ? "Slow motion" : "Normal speed"; });
</script>
`;
fs.mkdirSync(path.dirname(out), { recursive: true });
fs.writeFileSync(out, page);
console.log(out, (page.length / 1024 | 0) + " KB, " + frames.length + " frames");
