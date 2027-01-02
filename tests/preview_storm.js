// Stills of TotemCross's Stormstrike effects, made by running the addon's own Lua
// against the stand-in and drawing what it asked for. One row per style, five
// moments each.
//   node preview_storm.js          becoming ready   -> out/storm_ready.jpg
//   node preview_storm.js cast     casting it       -> out/storm_cast.jpg
//   node preview_storm.js maelstrom  1 to 5 stacks, then the cast -> out/storm_maelstrom.jpg
//   node preview_storm.js discharge  Lightning Shield firing      -> out/storm_discharge.jpg
//   node preview_storm.js nova       Fire Nova ready             -> out/storm_nova.jpg
//   node preview_storm.js windfury   a Windfury proc              -> out/storm_windfury.jpg
process.chdir(__dirname);
const fs = require("fs"), jpeg = require("jpeg-js");
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require("fengari");

const kind = ["nova", "procs", "cast", "maelstrom", "discharge", "windfury"].includes(process.argv[2]) ? process.argv[2] : "ready";
const TIMES = kind === "nova" ? [0.1, 0.35, 0.6, 0.85, 1.1] : kind === "procs" ? [0.12, 0.3, 1.2, 0.1, 0.3] : kind === "windfury" ? [0.04, 0.1, 0.24, 0.36, 0.55] : kind === "discharge" ? [0.05, 0.12, 0.25, 0.4, 0.55] : kind === "cast" ? [0.06, 0.13, 0.2, 0.32, 0.8] : [0.08, 0.18, 0.3, 0.5, 1.6];
const STYLES = kind === "nova" ? ["rings"] : kind === "procs" ? ["own drawing", "game display"] : kind === "windfury" ? ["cyclone", "gale", "both"] : kind === "maelstrom" ? ["stacks", "spend"] : kind === "discharge" ? ["lash", "orb", "ring"] : ["conduit", "thunderclap", "drums"];
const CW = kind === "procs" ? 640 : 440, CH = 400, ZOOM = 2, W = CW * TIMES.length, H = CH * STYLES.length;

const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
function run(src) {
  if (lauxlib.luaL_loadstring(L, to_luastring(src)) !== 0 || lua.lua_pcall(L, 0, 1, 0) !== 0) {
    console.log(to_jsstring(lua.lua_tostring(L, -1)));
    process.exit(1);
  }
  const out = lua.lua_isstring(L, -1) ? to_jsstring(lua.lua_tostring(L, -1)) : undefined;
  lua.lua_pop(L, 1);
  return out;
}
const q = s => "[==[" + s + "]==]";

run(fs.readFileSync("tc_mock.lua", "utf8"));
// Frames and textures that remember what they were told.
run(`CROSS_Y = ${kind === "procs" ? -180 : 0}`);
run(`
ALL = {}
local order = 0
local methods = {}
local function new(kind, parent)
  order = order + 1
  local o = setmetatable({ kind = kind, parent = parent, shown = true, scripts = {}, alpha = 1, scale = 1,
    level = parent and parent.level or 0, order = order, rot = 0, color = { 1, 1, 1, 1 } }, { __index = function(_, k)
      return methods[k] or (k:match("^%u") and function() end or nil) end })
  ALL[#ALL + 1] = o
  return o
end
function methods:Show() local was = self.shown; self.shown = true; if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
function methods:Hide() local was = self.shown; self.shown = false; if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
function methods:SetShown(v) if v then self:Show() else self:Hide() end end
function methods:IsShown() return self.shown end
function methods:IsProtected() return false end
function methods:SetScript(n, f) self.scripts[n] = f end
function methods:SetAlpha(a) self.alpha = a end
function methods:SetScale(s) self.scale = s end
function methods:GetScale() return self.scale end
function methods:GetPoint() if self.anchor then return "CENTER", self.anchor, "CENTER", self.x, self.y end end
function methods:SetIgnoreParentAlpha(v) self.solo = v end
function methods:SetSize(w, h) self.w, self.h = w, h end
function methods:ClearAllPoints() self.anchor, self.all = nil, nil end
function methods:SetPoint(_, anchor, _, x, y)
  if type(anchor) == "table" then self.anchor, self.x, self.y = anchor, x or 0, y or 0 end
end
function methods:SetAllPoints(other) self.all = other or self.parent end
function methods:SetFrameLevel(n) self.level = n end
function methods:GetFrameLevel() return self.level end
function methods:SetTexture(f) self.file = f end
function methods:SetSwipeTexture(f) self.file = f end
function methods:SetSwipeColor(r, g, b, a) self.color = { r, g, b, a } end
function methods:SetCooldown(start, duration) self.start, self.duration = start, duration end
function methods:SetCooldownFromDurationObject() self.start, self.duration = T - 0.6, 8 end
function methods:SetVertexColor(r, g, b) self.color = { r, g, b, 1 } end
function methods:SetColorTexture(r, g, b, a) self.color = { r, g, b, a or 1 } end
function methods:SetRotation(r) self.rot = r end
function methods:SetTexCoord(a, b) self.flip = a > b end
function methods:SetThickness(t) self.thickness = t end
function methods:SetStartPoint(_, anchor, x, y) self.anchor, self.ax, self.ay = anchor, x, y end
function methods:SetEndPoint(_, anchor, x, y) self.banchor, self.bx, self.by = anchor, x, y end
function methods:SetClipsChildren(v) self.clips = v end
function methods:CreateTexture(_, layer, _, sub)
  local t = new("Texture", self); t.layer, t.sub = layer or "ARTWORK", sub or 0; return t
end
function methods:CreateLine(_, layer) local t = new("Line", self); t.layer, t.sub = layer or "OVERLAY", 0; return t end
methods.CreateFontString = function(self) return new("Text", self) end
methods.CreateMaskTexture = function(self) return new("Mask", self) end
methods.GetStatusBarTexture = function(self) local m = new("Mask", self); m.bar = self; return m end
methods.SetApplicationBar = function(_, bar, o) bar.max = o.maxApplications end
function methods:AddMaskTexture(m) self.mask = m end
STACKS = 0
-- Whether a texture lies in its mask, which rides the end of a bar filled to STACKS.
local function unmasked(o)
  local mask = o.mask
  local up = o.parent
  while up and not mask do
    if up.clips and up.anchor and up.anchor.bar then mask = up end
    up = up.parent
  end
  local fill = mask and mask.anchor
  local bar = fill and fill.bar
  if not bar or not bar.max then return true end
  local right = bar.x + bar.w * STACKS / bar.max
  return STACKS > 0 and right > 1 and right - mask.w < -1 and not (o.kind == "Line" and o.anchor.x > mask.w)
end
function CreateFrame(kind, name, parent)
  local f = new(kind, parent)
  f.name = name
  f.level = parent and (parent.level or 0) + 1 or 0
  if kind == "AuraContainer" then f.shown = false; f.AddAuraSlot = function(_, key, _, o)
    if key == "maelstrom" then f.shown = true; o.initializeFrame(CreateFrame("Button", nil, f)) end end end
  return f
end
UIParent = new("Frame")

local function effective(o, key)
  local v = 1
  while o and o ~= UIParent do
    v = v * o[key]
    if key == "alpha" and o.solo then break end
    o = o.parent
  end
  return v
end
local function centre(o)
  if o.all then return centre(o.all) end
  if o.name == "TotemCrossFrame" then return 0, CROSS_Y end
  if o.anchor == UIParent and o.name and o.name:find("^TotemCrossProc") then return o.x * o.scale, o.y * o.scale end
  if not o.anchor or o.anchor == UIParent then return 0, 0 end
  local x, y = centre(o.anchor)
  local s = effective(o, "scale")
  return x + o.x * s, y + o.y * s
end
local function width(o)
  if o.all then return width(o.all) end
  return (o.w or 0) * effective(o, "scale")
end
local function visible(o)
  while o and o ~= UIParent do
    if not o.shown then return false end
    o = o.parent
  end
  return true
end
local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4 }

function dump()
  local list = {}
  for _, o in ipairs(ALL) do
    local drawn = o.kind == "Texture" or o.kind == "Line" or o.kind == "Cooldown"
    if drawn and visible(o) and unmasked(o) then
      local frame = o.kind == "Cooldown" and o or o.parent
      list[#list + 1] = { o = o, key = frame.level * 1e8 + (LAYERS[o.layer] or 3) * 1e6 + ((o.sub or 0) + 8) * 1e4 + o.order / 100 }
    end
  end
  table.sort(list, function(a, b) return a.key < b.key end)
  local out = {}
  for _, entry in ipairs(list) do
    local o = entry.o
    local r, g, b, a = o.color[1], o.color[2], o.color[3], o.color[4] or 1
    local alpha = a * effective(o, "alpha")
    if o.kind == "Line" then
      local x, y = centre(o.anchor)
      local u, v = centre(o.banchor)
      out[#out + 1] = table.concat({ "line", x + o.ax, y + o.ay, u + o.bx, v + o.by, o.thickness, r, g, b, alpha }, " ")
    elseif o.file then
      local x, y = centre(o)
      local part = 1
      if o.kind == "Cooldown" then part = o.start and math.min(1, (T - o.start) / o.duration) or 0 end
      -- Pieces parked far off lie outside their mask.
      if not (o.mask and x > 1000) then out[#out + 1] = table.concat({ o.file:match("[^\\\\]+$"), x, y, width(o), r, g, b, alpha, o.rot, part, o.flip and 1 or 0 }, " ") end
    end
  end
  return table.concat(out, "\\n")
end
`);
for (const f of ["Data.lua", "TotemCross.lua", "Cooldown.lua","Storm.lua", "Maelstrom.lua", "Discharge.lua", "Windfury.lua", "Wolf.lua", "Procs.lua","FireNova.lua","Shocks.lua","StrikeDebuff.lua", "Options.lua", "ProcsOptions.lua"]) {
  run(`assert(load(${q(fs.readFileSync("../TotemCross/" + f, "utf8"))},"@${f}"))("TotemCross",NS)`);
}
run(`
for _, f in ipairs(ALL) do if f.scripts.OnUpdate then driver = f end end
function fire(...) driver.scripts.OnEvent(driver, ...) end
function tick(s)
  for _ = 1, math.floor(s / 0.01 + 0.5) do T = T + 0.01; driver.scripts.OnUpdate(driver, 0.01) end
end
W.combat = true
W.auras = { [324] = { applications = 3 } }
W.combat = false
fire("ADDON_LOADED", "TotemCross"); fire("PLAYER_ENTERING_WORLD")
W.slots = { [1] = { 3599, T, 55 }, [2] = { 8075, T, 120 }, [3] = { 5394, T, 60 }, [4] = { 8512, T, 120 } }
W.auras[8076] = {}; W.auras[8515] = {}
for _, id in ipairs({ 3599, 8075, 5394, 8512, 8024 }) do fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", id) end
W.imbue = 5
W.combat = true
tick(1)
`);

// procs --frames <file>: the proc widgets through a short fight, the cross under
// them, for an animated page.
if (kind === "procs" && process.argv[3] === "--frames") {
  const list = [];
  const film = seconds => {
    for (let i = 0; i < Math.round(seconds / 0.04); i++) {
      list.push(run("tick(0.04) return dump()").split("\n").map(row => row.split(" ").map(v => isNaN(v) ? v.replace(".tga", "") : +(+v).toFixed(2))));
    }
  };
  const gain = n => run(`STACKS = ${n}; W.auras[408498] = { applications = ${n} }
    fire("UNIT_AURA", "player", { ${n === 1 ? "addedAuras" : "updatedAuraInstanceIDs"} = { 7 } }); fire("PLAYER_SWING", 3, 0)`);
  run(`NAMES[403] = "Lightning Bolt"; W.combat = false; TotemCrossDB.maelstrom.buffID = 408498; W.auras[408498] = nil
    C_Secrets.ShouldSpellAuraBeSecret = function(id) return id == 408498 and W.combat end
    W.ss.active = false; fire("PLAYER_REGEN_ENABLED"); fire("SPELL_UPDATE_COOLDOWN"); tick(2)`);
  film(0.6);
  run('fire("PLAYER_REGEN_DISABLED") W.combat = true');
  film(0.6);
  for (let n = 1; n <= 5; n++) { gain(n); film(n === 5 ? 1.4 : 0.4); }
  run('W.ss.active = true; fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 17364); fire("SPELL_UPDATE_COOLDOWN")');
  film(1.3);
  run(`STACKS = 0; W.auras[408498] = nil; fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 403)
    fire("UNIT_AURA", "player", { removedAuraInstanceIDs = { 7 } })`);
  film(1.2);
  run('W.ss.active = false; fire("SPELL_UPDATE_COOLDOWN")');
  film(1.2);
  run('W.combat = false; fire("PLAYER_REGEN_ENABLED")');
  film(0.8);
  fs.writeFileSync(process.argv[4], JSON.stringify(list));
  process.exit(0);
}

// --frames <file> rest|fight: every frame of 1 to 5 stacks and the cast that spends
// them, drawn by the addon (rest) or through the game's display (fight). The same
// things happen at the same times in both; tc_same.js checks they look the same.
if (process.argv[3] === "--frames") {
  const fight = process.argv[5] === "fight", list = [];
  run(`NAMES[403] = "Lightning Bolt"; W.combat = false; TotemCrossDB.maelstrom.buffID = 408498; W.auras[408498] = nil
    C_Secrets.ShouldSpellAuraBeSecret = function(id) return id == 408498 and W.combat and ${fight} end
    fire("PLAYER_REGEN_ENABLED"); tick(1)
    ${fight ? 'fire("PLAYER_REGEN_DISABLED")' : ""} W.combat = true; tick(1)`);
  const film = n => { for (let i = 0; i < n; i++) list.push(run("tick(0.04) return dump()").split("\n").map(row => row.split(" ").map((v, j) => isNaN(v) ? v.replace(".tga", "") : +(+v).toFixed(2)))); };
  for (let n = 1; n <= 5; n++) {
    run(`STACKS = ${n}; W.auras[408498] = { applications = ${n} }
      fire("UNIT_AURA", "player", { ${n === 1 ? "addedAuras" : "updatedAuraInstanceIDs"} = { 7 } }); fire("PLAYER_SWING", 3, 0)`);
    film(n === 5 ? 45 : 30);
  }
  run(`STACKS = 0; W.auras[408498] = nil; fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 403)
    fire("UNIT_AURA", "player", { removedAuraInstanceIDs = { 7 } })`);
  film(35);
  fs.writeFileSync(process.argv[4], JSON.stringify(list));
  process.exit(0);
}

const textures = {};
const load = n => textures[n] || (textures[n] = (b => ({ s: b.readUInt16LE(12), p: b.subarray(18) }))(fs.readFileSync("../TotemCross/Media/" + n)));
const o = Buffer.alloc(W * H * 4, 255);
for (let i = 0; i < W * H; i++) { o[i * 4] = 62; o[i * 4 + 1] = 74; o[i * 4 + 2] = 54; }

function paint(X, Y, col, a) {
  const i = (Y * W + X) * 4;
  for (let k = 0; k < 3; k++) o[i + k] = o[i + k] * (1 - a) + col[k] * 255 * a;
}
function each(cell, x0, y0, x1, y1, fn) {
  for (let Y = Math.max(cell[1], Math.floor(y0)); Y < Math.min(cell[1] + CH, Math.ceil(y1)); Y++)
    for (let X = Math.max(cell[0], Math.floor(x0)); X < Math.min(cell[0] + CW, Math.ceil(x1)); X++) fn(X, Y);
}
function sprite(cell, file, cx, cy, d, col, al, rot, part, flip) {
  const t = load(file), half = d * 0.75;
  each(cell, cx - half, cy - half, cx + half, cy + half, (X, Y) => {
    const dx = X + 0.5 - cx, dy = cy - Y - 0.5;
    // A cooldown swipe shows only the part already swept, clockwise from the top.
    if (part < 1 && ((Math.atan2(dx, dy) / (2 * Math.PI)) + 1) % 1 > part) return;
    const u = (Math.cos(rot) * dx + Math.sin(rot) * dy) / d + 0.5, v = (-Math.sin(rot) * dx + Math.cos(rot) * dy) / d + 0.5; // TGA rows run bottom up
    if (u < 0 || u >= 1 || v < 0 || v >= 1) return;
    const a = t.p[((v * t.s | 0) * t.s + ((flip ? 1 - u : u) * t.s | 0)) * 4 + 3] / 255 * al;
    if (a > 0) paint(X, Y, col, a);
  });
}
function line(cell, ax, ay, bx, by, w, col, al) {
  const dx = bx - ax, dy = by - ay, len2 = dx * dx + dy * dy || 1;
  each(cell, Math.min(ax, bx) - w, Math.min(ay, by) - w, Math.max(ax, bx) + w, Math.max(ay, by) + w, (X, Y) => {
    const k = Math.max(0, Math.min(1, ((X + 0.5 - ax) * dx + (Y + 0.5 - ay) * dy) / len2));
    if (Math.hypot(X + 0.5 - ax - dx * k, Y + 0.5 - ay - dy * k) <= w / 2) paint(X, Y, col, al);
  });
}

STYLES.forEach((style, row) => {
  TIMES.forEach((at, col) => {
    run(kind === "nova" ? `
      W.nova.known = true; W.nova.active = false; TotemCrossDB.procs.strike.enabled = false; tick(2 + ${at})
    ` : kind === "procs" ? `
      NAMES[403] = "Lightning Bolt"; W.combat = false; TotemCrossDB.maelstrom.buffID = 408498; W.auras[408498] = nil
      C_Secrets.ShouldSpellAuraBeSecret = function() return ${row === 1} and W.combat end
      W.ss.active = false; tick(2); fire("PLAYER_REGEN_ENABLED"); fire("SPELL_UPDATE_COOLDOWN"); tick(1)
      STACKS = 5; W.auras[408498] = { applications = 5 }; fire("UNIT_AURA", "player"); tick(0.1)
      ${row ? 'fire("PLAYER_REGEN_DISABLED")' : ""} W.combat = true
      ${row ? `for n = 1, 5 do fire("UNIT_AURA", "player", { [n == 1 and "addedAuras" or "updatedAuraInstanceIDs"] = { 7 } }); fire("PLAYER_SWING", 3, 0); if n < 5 then tick(0.3) end end` : ""}
      ${col < 3 ? `tick(${at})` : `tick(1.5); STACKS = 0; W.auras[408498] = nil; fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 403); fire("UNIT_AURA", "player", { removedAuraInstanceIDs = { 7 } }); W.ss.active = true; fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 17364); fire("SPELL_UPDATE_COOLDOWN"); tick(${at})`}
    ` : kind === "maelstrom" ? `
      NAMES[403] = "Lightning Bolt"; W.combat = true; C_Secrets.ShouldSpellAuraBeSecret = function() return false end; W.auras[408498] = nil; tick(2)
      for n = 1, ${row ? 5 : col + 1} do W.auras[408498] = { applications = n }; tick(0.5) end
      tick(1)
      ${row ? `fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 403); W.auras[408498] = nil; fire("UNIT_AURA", "player"); tick(${[0.06, 0.14, 0.2, 0.32, 0.6][col]})` : ""}
    ` : kind === "windfury" ? `
      NAMES[25504] = "Windfury Attack"; W.combat = true
      TotemCrossDB.windfury.cyclone, TotemCrossDB.windfury.gale = ${style !== "gale"}, ${style !== "cyclone"}
      tick(2)
      fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 25504)
      tick(${at})
    ` : kind === "discharge" ? `
      NAMES[26364] = "Lightning Shield"; W.combat = true; TotemCrossDB.discharge.style = "${style}"
      tick(2)
      fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 26364)
      tick(${at})
    ` : `
      TotemCrossDB.storm.ready, TotemCrossDB.storm.cast = "${style}", "${style}"
      W.ss.active, W.ss.gcd = false, false
      tick(2)
      W.ss.active = true; fire("SPELL_UPDATE_COOLDOWN"); tick(3)
      W.ss.active = false; fire("SPELL_UPDATE_COOLDOWN")
      ${kind === "cast" ? 'tick(2); W.ss.active = true; fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 17364)' : ""}
      tick(${at})
    `);
    const cell = [col * CW, row * CH], cx = cell[0] + CW / 2, cy = cell[1] + CH / 2;
    // The proc widgets stand apart: leave the cross, in the middle, out of their sheet.
    if (kind === "procs") run("TotemCrossFrame = nil; for _, f in ipairs(ALL) do if f.name == 'TotemCrossFrame' then f.shown = false end end");
    for (const item of run("return dump()").split("\n")) {
      const [name, ...v] = item.split(" ");
      const n = v.map(Number);
      if (name === "line") {
        const [ax, ay, bx, by, w, r, g, b, al] = n;
        line(cell, cx + ax * ZOOM, cy - ay * ZOOM, cx + bx * ZOOM, cy - by * ZOOM, w * ZOOM, [r, g, b], al);
      } else {
        const [x, y, size, r, g, b, al, rot, part, flip] = n;
        sprite(cell, name, cx + x * ZOOM, cy - y * ZOOM, size * ZOOM, [r, g, b], Math.min(1, al), rot, part, flip);
      }
    }
  });
});
fs.mkdirSync("out", { recursive: true });
fs.writeFileSync(`out/storm_${kind}.jpg`, jpeg.encode({ data: o, width: W, height: H }, 92).data);
console.log(`wrote tests/out/storm_${kind}.jpg (rows: ${STYLES.join(", ")}; seconds: ${kind === "maelstrom" ? "stacks 1-5; spend .06 .14 .2 .32 .6" : TIMES.join(", ")})`);
