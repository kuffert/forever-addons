-- A stand-in for MiniQ: widgets that keep their anchors, so that positions
-- can be worked out and drawn, and a quest log the spec fills in.
T = 100
SEC = setmetatable({}, { __lt = function() error("compared secret") end, __le = function() error("compared secret") end })
SCREEN_W, SCREEN_H = 1000, 600
SlashCmdList, UISpecialFrames, STANDARD_TEXT_FONT = {}, {}, "font"
ALL, NS, SAID = {}, {}, {}
W = { log = {}, watched = {}, combat = false, items = {}, loaded = {} }

function print(line) SAID[#SAID + 1] = line end
function GetTime() return T end
function issecretvalue(v) return v == SEC end
function CreateColor(r, g, b, a) return { r, g, b, a or 1 } end

local order = 0
local methods = {}
local function new(kind, parent, name)
  order = order + 1
  local o = setmetatable({ kind = kind, parent = parent, shown = true, scripts = {}, events = {}, points = {},
    alpha = 1, scale = 1, order = order, color = { 1, 1, 1, 1 }, level = parent and (parent.level or 0) or 0 },
    { __index = function(_, k)
      if methods[k] then return methods[k] end
      if type(k) == "string" and k:match("^%u") then return function() end end
    end })
  ALL[#ALL + 1] = o
  if name then _G[name] = o end
  return o
end

function methods:Show() local was = self.shown; self.shown = true; if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
function methods:Hide() local was = self.shown; self.shown = false; if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
function methods:SetShown(v) if v then self:Show() else self:Hide() end end
function methods:IsShown() return self.shown end
function methods:RegisterForClicks(...) self.clicks = { ... } end
function methods:SetScript(n, f) self.scripts[n] = f end
function methods:RegisterEvent(e) self.events[e] = true end
function methods:UnregisterEvent(e) self.events[e] = nil end
function methods:SetAlpha(a) self.alpha = a end
function methods:SetScale(s) assert(s > 0, "bad scale"); self.scale = s end
function methods:GetScale() return self.scale end
function methods:SetSize(w, h) assert(w == w and w > 0 and h > 0, "bad size " .. w .. " " .. h); self.w, self.h = w, h end
function methods:SetWidth(w) self.w = w end
function methods:SetHeight(h) self.h = h end
function methods:SetParent(p) self.parent = p end
function methods:GetParent() return self.parent end
function methods:ClearAllPoints() self.points, self.all = {}, nil end
function methods:SetAllPoints(other) self.all = other or self.parent end
function methods:SetPoint(point, ...)
  local args = { ... }
  local rel, relPoint, x, y = self.parent, point, 0, 0
  if type(args[1]) == "table" then rel = table.remove(args, 1) end
  if type(args[1]) == "string" then relPoint = table.remove(args, 1) end
  x, y = args[1] or 0, args[2] or 0
  assert(x == x and y == y and math.abs(x) < 1e5 and math.abs(y) < 1e5, "bad offset")
  for i, p in ipairs(self.points) do
    if p[1] == point then self.points[i] = { point, rel, relPoint, x, y }; return end
  end
  self.points[#self.points + 1] = { point, rel, relPoint, x, y }
end
function methods:SetTexture(f) self.file = f end
function methods:SetVertexColor(r, g, b, a) self.color, self.gradient = { r, g, b, a or 1 }, nil end
function methods:SetGradient(_, a, b) self.gradient = { a, b } end
function methods:SetBlendMode(m) self.blend = m end
function methods:SetText(t) assert(t ~= SEC, "secret text"); self.text = t end
function methods:SetTextColor(r, g, b) self.color = { r, g, b, 1 } end
function methods:SetFont(_, size) self.size = size end
function methods:SetJustifyH(j) self.justify = j end
function methods:CreateTexture(_, layer) local t = new("Texture", self); t.layer = layer or "ARTWORK"; return t end
function methods:CreateFontString() local t = new("Text", self); t.layer = "OVERLAY"; return t end
function methods:SetAttribute(k, v) assert(not W.combat, "secure frame changed in combat"); self[k] = v end
function methods:SetChecked(v) self.checked = v end
function methods:GetChecked() return self.checked end
function methods:SetValue(v) self.val = v; if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end end

function CreateFrame(kind, name, parent)
  local f = new(kind, parent, name)
  f.level = parent and (parent.level or 0) + 1 or 0
  return f
end
UIParent = new("Frame")
function methods:GetWidth() return self == UIParent and SCREEN_W or self.w or 0 end
function methods:GetHeight() return self == UIParent and SCREEN_H or self.h or 0 end

-- The game's frames the addon stands in for.
UIErrorsFrame = new("Frame", UIParent)
UIErrorsFrame.added = {}
UIErrorsFrame.events.UI_INFO_MESSAGE = true
function UIErrorsFrame:AddMessage(msg) self.added[#self.added + 1] = msg end
ObjectiveTrackerFrame = new("Frame", UIParent)
ObjectiveTrackerFrame.modules = {}
function ObjectiveTrackerFrame:RemoveModule(m) self.modules[m] = nil end
ObjectiveTrackerManager = { SetModuleContainer = function(_, m, c) c.modules[m] = true; m:Show() end }
QuestObjectiveTracker = new("Frame", ObjectiveTrackerFrame)
CampaignQuestObjectiveTracker = new("Frame", ObjectiveTrackerFrame)
ObjectiveTrackerFrame.modules[QuestObjectiveTracker] = true
ObjectiveTrackerFrame.modules[CampaignQuestObjectiveTracker] = true

local NAMES = { [1] = "ERR_QUEST_ADD_KILL_SII", [2] = "ERR_ZONE_EXPLORED" }
function GetGameMessageInfo(id) return NAMES[id] end
function InCombatLockdown() return W.combat end
function IsShiftKeyDown() return W.shift end
C_AddOns = { IsAddOnLoaded = function(n) return W.loaded[n] end }
GameTooltip = new("Frame", UIParent)

MenuUtil = { CreateContextMenu = function(_, build)
  MENU = {}
  build(nil, {
    CreateTitle = function(_, t) MENU.title = t end,
    CreateButton = function(_, label, fn) MENU[#MENU + 1] = label; MENU[label] = fn end,
  })
end }
C_SuperTrack = { GetSuperTrackedQuestID = function() return W.focus or 0 end, SetSuperTrackedQuestID = function(id) W.focus = id end }
QuestUtil = { OpenQuestDetails = function(id) W.details = id end, ShareQuest = function(id) W.shared = id end }
function IsInGroup() return W.group end
function QuestMapQuestOptions_AbandonQuest(id) W.abandon = id end

W.dist, W.inside, W.onMap = {}, {}, {}
C_Map = { GetBestMapForUnit = function() return 1 end }
-- The log as the game lists it: a heading before each region's quests.
local function listing()
  local list, last = {}, nil
  for _, q in ipairs(W.log) do
    local region = q.region or "Durotar"
    if region ~= last then list[#list + 1] = { header = region }; last = region end
    list[#list + 1] = q
  end
  return list
end
local function entry(id)
  for i, q in ipairs(listing()) do if q.id == id then return q, i end end
end
-- The game's difficulty colors, for a player of W.level.
function GetQuestDifficultyColor(level)
  local d = level - (W.level or 12)
  if d >= 5 then return { r = 1, g = 0.1, b = 0.1 } end
  if d >= 3 then return { r = 1, g = 0.5, b = 0.25 } end
  if d >= -2 then return { r = 1, g = 0.82, b = 0 } end
  if d >= -6 then return { r = 0.25, g = 0.75, b = 0.25 } end
  return { r = 0.5, g = 0.5, b = 0.5 }
end
function GetRealZoneText() return W.zone or "Durotar" end
C_Minimap = { IsInsideQuestBlob = function(id) return W.inside[id] or false end }
C_QuestLog = {
  GetQuestsOnMap = function()
    local out = {}
    for id in pairs(W.onMap) do out[#out + 1] = { questID = id } end
    return out
  end,
  GetNumQuestLogEntries = function() return #listing() end,
  GetDistanceSqToQuest = function(id) if W.dist[id] then return W.dist[id] ^ 2, true end end,
  GetInfo = function(i) local q = listing()[i]; if q and q.header then return { isHeader = true, title = q.header } end; return q and { questID = q.id, title = q.title, level = q.level, isAutoComplete = q.auto } end,
  IsComplete = function(id) local q = entry(id); return q and q.complete or false end,
  IsFailed = function(id) local q = entry(id); return q and q.failed or false end,
  GetQuestObjectives = function(id)
    local q = entry(id)
    local out = {}
    for i, o in ipairs(q and q.objectives or {}) do
      out[i] = o.secret and { text = SEC, numFulfilled = SEC, numRequired = SEC, finished = SEC, type = SEC }
        or { text = o[1] .. ": " .. o[2] .. "/" .. o[3], numFulfilled = o[2], numRequired = o[3], finished = o[2] >= o[3], type = "monster" }
    end
    return out
  end,
  GetNumQuestWatches = function() return #W.watched end,
  IsPushableQuest = function() return true end,
  GetQuestIDForQuestWatchIndex = function(i) return W.watched[i] end,
  GetLogIndexForQuestID = function(id) local _, i = entry(id); return i end,
  GetTitleForQuestID = function(id) local q = entry(id); return q and q.title end,
  RemoveQuestWatch = function(id)
    for i, v in ipairs(W.watched) do if v == id then table.remove(W.watched, i) break end end
    fire("QUEST_WATCH_LIST_CHANGED")
  end,
}
function GetQuestLogSpecialItemInfo(i)
  local q = listing()[i]
  if q and q.item then return "|Hitem:" .. q.item .. "::|h[Thing]|h", "item_icon", 1, false end
end
function QuestMapFrame_OpenToQuestDetails(id) W.opened = id end
function ShowQuestComplete(id) W.completed = id end

function fire(event, ...)
  for _, f in ipairs(ALL) do
    if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
  end
end
function tick(seconds)
  for _ = 1, math.max(1, math.floor(seconds / 0.02 + 0.5)) do
    T = T + 0.02
    for _, f in ipairs(ALL) do
      if f.scripts.OnUpdate and f.shown then f.scripts.OnUpdate(f, 0.02) end
    end
  end
end

-- Where things are, in screen units from the bottom left.
local function effective(o, key)
  local v = 1
  while o and o ~= UIParent do v = v * o[key]; o = o.parent end
  return v
end
local function fx(p) return p:find("LEFT") and 0 or p:find("RIGHT") and 1 or 0.5 end
local function fy(p) return p:find("BOTTOM") and 0 or p:find("TOP") and 1 or 0.5 end
function rect(o)
  if o == UIParent or not o then return 0, 0, SCREEN_W, SCREEN_H end
  if o.all then return rect(o.all) end
  local s = effective(o, "scale")
  local xs, ys = {}, {}
  for _, p in ipairs(o.points) do
    local l, b, r, t = rect(p[2])
    xs[fx(p[1])] = l + (r - l) * fx(p[3]) + p[4] * s
    ys[fy(p[1])] = b + (t - b) * fy(p[3]) + p[5] * s
  end
  local function span(at, size)
    if at[0] and at[1] then return at[0], at[1] end
    for f, v in pairs(at) do return v - size * f, v + size * (1 - f) end
    return 0, size
  end
  local l, r = span(xs, (o.w or 0) * s)
  local b, t = span(ys, (o.h or (o.size or 0)) * s)
  return l, b, r, t
end

local function visible(o)
  while o and o ~= UIParent do
    if not o.shown then return false end
    o = o.parent
  end
  return true
end
local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4 }

local function num(v) return string.format("%.2f", v) end
local function quote(s) return '"' .. s:gsub("\\", "\\\\"):gsub('"', '\\"') .. '"' end

-- Everything visible, back to front, as JSON.
function dump()
  local list = {}
  for _, o in ipairs(ALL) do
    if (o.kind == "Texture" and o.file or o.kind == "Text" and o.text) and visible(o) then
      list[#list + 1] = { o = o, key = o.parent.level * 1e7 + LAYERS[o.layer] * 1e6 + o.order }
    end
  end
  table.sort(list, function(a, b) return a.key < b.key end)
  local out = {}
  for _, entry in ipairs(list) do
    local o = entry.o
    local l, b, r, t = rect(o)
    local s, alpha = effective(o, "scale"), effective(o, "alpha")
    local c = o.color
    if alpha * (c[4] or 1) > 0.004 then
      if o.kind == "Text" then
        local p = o.points[1]
        local align = o.justify == "RIGHT" and 1 or fx(p[1])
        local x = align == 0 and l or align == 1 and r or (l + r) / 2
        out[#out + 1] = "[\"t\"," .. table.concat({ quote(o.text), num(x), num(SCREEN_H - (b + t) / 2), num(o.size * s), num(align),
          num((o.w or 0) * s), num(c[1]), num(c[2]), num(c[3]), num(alpha) }, ",") .. "]"
      else
        local file = o.file:match("[^\\]+$")
        local g = o.gradient
        local from = g and g[1] or c
        local to = g and g[2] or c
        out[#out + 1] = "[" .. table.concat({ quote(file == "WHITE8X8" and "r" or file), num(l), num(SCREEN_H - t), num(r - l), num(t - b),
          num(from[1]), num(from[2]), num(from[3]), num((from[4] or 1) * alpha), num(to[1]), num(to[2]), num(to[3]), num((to[4] or 1) * alpha),
          o.blend == "ADD" and 1 or 0 }, ",") .. "]"
      end
    end
  end
  return "[" .. table.concat(out, ",") .. "]"
end
