// Maelstrom Weapon must look the same in a fight, where the game's display draws it,
// as at rest. Plays the same stacks through both and compares every frame.
process.chdir(__dirname);
const fs = require("fs"), { execFileSync } = require("child_process");
fs.mkdirSync("out", { recursive: true });
const film = mode => {
  const file = `out/same_${mode}.json`;
  execFileSync(process.execPath, ["preview_storm.js", "maelstrom", "--frames", file, mode], { stdio: "inherit" });
  // Sprites keep their alpha in column 7 and lines in 9; invisible ones do not count.
  return JSON.parse(fs.readFileSync(file)).map(frame => frame.filter(r => r[r[0] === "line" ? 9 : 7] > 0.004));
};
const rest = film("rest"), fight = film("fight");
const key = r => r.map(v => typeof v === "number" ? v.toFixed(1) : v).join(" ");
let worst = 0, pieces = 0;
const close = (a, b) => a.length === b.length && a.every((v, i) => typeof v !== "number" ? v === b[i] : Math.abs(v - b[i]) <= 0.021);
rest.forEach((frame, i) => {
  const left = fight[i].slice();
  for (const r of frame) {
    const at = left.findIndex(o => close(r, o));
    if (at < 0) { console.log(`FAIL: frame ${i}: only at rest: ${key(r)}`); process.exit(1); }
    left.splice(at, 1);
    pieces++;
  }
  if (left.length) { console.log(`FAIL: frame ${i}: only in a fight: ${key(left[0])}`); process.exit(1); }
});
console.log(`ok  Maelstrom Weapon is the same in a fight: ${rest.length} frames, ${pieces} pieces`);
