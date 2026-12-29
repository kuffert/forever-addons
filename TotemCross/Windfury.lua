-- Windfury procs: a cyclone round the weapon circle and a gale punch that knocks
-- the totem circles back. Each has its own checkbox; with both on they play
-- together.
--
-- There is no combat log, and a proc reports no spell. What shows it is a
-- physical hit on your target that no swing or cast of yours accounts for: the
-- extra attacks land without a PLAYER_SWING. The same goes for the weapon imbue
-- and the totem. Hits do not say who dealt them, so this is only trusted while
-- you fight alone; the combat text's "extra attacks" counts anywhere.
-- /tc debug lists what was seen, and the timing of recent swings.
--
-- Distances here are in the display's own units, x right and y up.

local ADDON_NAME, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

local WIND, GUST, WHITE, DARK = { 0.86, 0.9, 1 }, { 0.55, 1, 0.85 }, { 1, 1, 1 }, { 0.06, 0.06, 0.08 }
local LENGTH = 0.7           -- both effects
local ONCE = 0.5             -- the two extra attacks of one proc arrive within this
local TEST_EVERY = 2.5       -- /tc test procs this often
local SWINGS = 8             -- how many swings /tc debug remembers
local SWING_LANDS = 1.5      -- a swing's hit follows its event by up to this
local CAST_LANDS = 0.15      -- a melee ability's hit comes with its success
local SAME_PROC = 0.7        -- extra hits closer together than this are one proc
local OTHER_SIGN = 1.5       -- hits this soon after a surer sign belong to it
local PHYSICAL = 1
local LANDED = { WOUND = true, DODGE = true, PARRY = true, BLOCK = true }
local LOG_KEPT = 400         -- lines of what arrived, saved for working out procs
local CASTS = { ["Windfury Weapon"] = true, ["Windfury Totem"] = true }

local windfury = {}
ns.windfury = windfury
windfury.DEFAULTS = { cyclone = true, gale = true }

local db, cross, weapon
local homes = {}             -- name -> { x, y }
local cover, over            -- layers: over the weapon's fill, and over everything
local textures, taken = {}, {}
local lines, used = {}, 0

local firedAt = -100
local demo                   -- when the settings window asked for one
local view                   -- seconds into the effect while one is showing
local moves = {}             -- name -> { x, y, size }, on top of anything else moving
local combined = {}
local seen, last = 0, "none"
local swings, lastSwing = {}, nil
local texts = 0              -- combat text notices received
local owedSwings = {}        -- when each swing still to land was made
local owedCast, castAt = -100, -100
local extraAt, surerAt = -100, -100

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function clamp01(v) return v < 0 and 0 or v > 1 and 1 or v end
local function bump(q, len) return (q > 0 and q < len) and math.sin(math.pi * q / len) or 0 end
local function fade(q, len) return (q >= 0 and q < len) and 1 - q / len or 0 end
-- A blow and its wobble.
local function hit(q) return q < 0 and 0 or math.exp(-9 * q) * math.sin(22 * q) end

-- Noticing ----------------------------------------------------------------------

-- What arrived, kept in the saved variables so a real proc can be picked out
-- after a /reload. Hidden values are written as such, never read.
local function show(value)
    if isSecret(value) then return "hidden" end
    return tostring(value)
end

local function note(...)
    if not db then return end
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = show((select(i, ...))) end
    db.log[#db.log + 1] = ("%.2f %s"):format(GetTime(), table.concat(parts, " "))
    while #db.log > LOG_KEPT do table.remove(db.log, 1) end
end

local function proc(what)
    local now = GetTime()
    last = what
    if now - firedAt >= ONCE then
        firedAt, seen = now, seen + 1
        note("proc", what)
    end
end

-- A sign that names the proc, so its extra hits need not be worked out.
local function surer(what)
    surerAt = GetTime()
    proc(what)
end

-- The game sends combat text only once it is told whose. Its own module does
-- that, but only loads when floating combat text is switched on.
function windfury.listen()
    if C_CombatText and C_CombatText.SetActiveUnit then
        local vehicle = UnitHasVehicleUI and UnitHasVehicleUI("player")
        if isSecret(vehicle) then vehicle = false end
        pcall(C_CombatText.SetActiveUnit, vehicle and "vehicle" or "player")
    end
end

-- A physical attack arrived on your target. Set it against what you did; one
-- too many is an extra attack.
local function landed(action)
    local now = GetTime()
    while owedSwings[1] and now - owedSwings[1] > SWING_LANDS do table.remove(owedSwings, 1) end
    -- Spells that miss are reported as physical too, some after a flight.
    if not LANDED[action] and now - castAt < SWING_LANDS then return end
    if now - owedCast <= CAST_LANDS then
        owedCast = -100
        return
    end
    if owedSwings[1] then
        table.remove(owedSwings, 1)
        return
    end
    if not LANDED[action] or not ns.windfuryPossible() then return end
    local again = now - extraAt < SAME_PROC
    extraAt = now
    if again or now - surerAt < OTHER_SIGN then return end
    proc("an extra hit")
end

-- One of your spells succeeded. True when it was a Windfury proc.
function windfury.succeeded(spellID, name)
    note("success", spellID, name)
    if CASTS[name] or not name:find("^Windfury") then
        owedCast, castAt = GetTime(), GetTime()
        return false
    end
    surer(("%s (%d)"):format(name, spellID))
    return true
end

-- The game's floating combat text has its own notice for extra attacks, if this
-- client sends it.
function windfury.combatText(kind)
    local read = C_CombatText and C_CombatText.GetCurrentEventInfo or GetCurrentCombatTextEventInfo
    local first, second
    if read then
        local ok, a, b = pcall(read)
        if ok then first, second = a, b end
    end
    texts = texts + 1
    note("text", kind, first, second)
    if not isSecret(kind) and kind == "EXTRA_ATTACKS" then surer("extra attacks") end
end

-- A hit on you or your target.
function windfury.hit(unit, action, school)
    note("hit", unit, action, "school", school)
    if isSecret(unit) or isSecret(action) or isSecret(school) then return end
    if unit == "target" and school == PHYSICAL and action ~= "HEAL" then landed(action) end
end

-- One of your swings: its hit is still to come. Also remembered for /tc debug.
function windfury.swing(duration, kind)
    note("swing", kind, duration)
    owedSwings[#owedSwings + 1] = GetTime()
    if isSecret(duration) or isSecret(kind) then
        duration, kind = nil, nil
    end
    local now = GetTime()
    table.insert(swings, 1, ("%s after %s of %s"):format(
        kind == nil and "hidden" or "hand " .. tostring(kind),
        lastSwing and ("%.2f"):format(now - lastSwing) or "?",
        type(duration) == "number" and ("%.2f"):format(duration) or "?"))
    swings[SWINGS + 1] = nil
    lastSwing = now
end

-- Showing it -----------------------------------------------------------------------

function windfury.try() demo = GetTime() end
function windfury.busy() return demo ~= nil end

local function current(testing)
    local now = GetTime()
    if demo then
        if now - demo < LENGTH then return now - demo end
        demo = nil
    end
    if testing then
        local q = now % TEST_EVERY
        return q < LENGTH and q or nil
    end
    if now - firedAt < LENGTH then return now - firedAt end
end

-- Call once a frame with what else is moving the circles (or nil). Returns how
-- far each should move altogether, and in [3] how much it should grow.
function windfury.step(testing, shove)
    if not cross then return shove end
    view = current(testing)
    local q = view
    if not q or not (db.cyclone or db.gale) then
        view = nil
        return shove
    end

    for _, m in pairs(moves) do m[1], m[2], m[3] = 0, 0, 1 end
    if db.gale then
        local push = 11 * (hit(q - 0.03) + hit(q - 0.2))
        moves.earth[1], moves.air[1] = -push, push
        moves.fire[1], moves.fire[2] = -push * 0.5, -push * 0.6
        moves.water[1], moves.water[2] = push * 0.5, -push * 0.6
        moves.weapon[3] = 1 - 0.2 * (bump(q, 0.06) + bump(q - 0.17, 0.06))
            + 0.4 * (bump(q - 0.05, 0.14) + bump(q - 0.22, 0.14))
    else
        moves.weapon[3] = 1 + 0.2 * bump(q, 0.3)
    end
    for name, m in pairs(moves) do
        local a, c = shove and shove[name], combined[name]
        c[1], c[2], c[3] = m[1] + (a and a[1] or 0), m[2] + (a and a[2] or 0), m[3]
    end
    return combined
end

-- Drawing -------------------------------------------------------------------

-- A texture from a pool, centred on the weapon circle wherever it now is.
local function put(parent, file, color, sublevel, size, alpha, turn)
    if alpha <= 0.004 or size <= 0 then return end
    local key = (parent == cover and "cover " or "over ") .. file
    local pool = textures[key]
    if not pool then
        pool = {}
        textures[key] = pool
    end
    local i = (taken[key] or 0) + 1
    taken[key] = i
    local t = pool[i]
    if not t then
        t = parent:CreateTexture(nil, "ARTWORK", nil, sublevel)
        t:SetTexture(MEDIA .. file)
        pool[i] = t
    end
    t:SetVertexColor(color[1], color[2], color[3])
    t:ClearAllPoints()
    t:SetPoint("CENTER", weapon, "CENTER")
    t:SetSize(size, size)
    t:SetAlpha(math.min(1, alpha))
    t:SetRotation(turn or 0)
    t:Show()
end

-- A line between two points measured from the middle of the weapon circle.
local function line(ax, ay, bx, by, width, color, alpha)
    if alpha <= 0.02 then return end
    used = used + 1
    local l = lines[used]
    if not l then
        l = over:CreateLine(nil, "OVERLAY")
        lines[used] = l
    end
    l:SetColorTexture(color[1], color[2], color[3], math.min(1, alpha))
    l:SetThickness(width)
    l:SetStartPoint("CENTER", weapon, ax, ay)
    l:SetEndPoint("CENTER", weapon, bx, by)
    l:Show()
end

-- Three curved gusts winding round the weapon and flinging outward.
local function cyclone(q)
    local alpha = clamp01(q / 0.06) * fade(math.max(0, q - 0.3), 0.4)
    local radius = 19 + 26 * clamp01(q / LENGTH)
    put(over, "glow.tga", GUST, 0, 72, 0.45 * fade(q, 0.5))
    for i = 0, 2 do
        local head = i / 3 + 2.6 * q -- turns, clockwise from the top
        for j = 0, 8 do
            local from = (head - (j + 1) * 0.028) * 2 * math.pi
            local to = from + 0.032 * 2 * math.pi
            local r = radius - j * 0.9
            line(math.sin(from) * r, math.cos(from) * r, math.sin(to) * r, math.cos(to) * r,
                4.2 - j * 0.4, j < 3 and WHITE or GUST, alpha * (1 - j / 9))
        end
    end
end

-- Two shockwaves, each with gusts blowing out to both sides.
local GUST_Y = { -17, -6, 6, 17 }
local function gale(q)
    for _, delay in ipairs({ 0.04, 0.21 }) do
        local k = (q - delay) / 0.35
        if k >= 0 and k <= 1 then
            put(over, "wave.tga", WIND, 0, (30 + 90 * k) / 0.935, 1 - k)
            for i, y in ipairs(GUST_Y) do
                for side = -1, 1, 2 do
                    local x = 20 + 46 * k + ((i - 1) % 2) * 8
                    local far = x + 22 * (1 - k) + 6
                    line(side * x, y, side * far, y, 3.4, GUST, 0.5 * (1 - k))
                    line(side * x, y, side * far, y, 1.4, WHITE, 1 - k)
                end
            end
        end
    end
end

function windfury.draw()
    if not cross then return end
    for i = 1, used do lines[i]:Hide() end
    used = 0
    for key, pool in pairs(textures) do
        for _, t in ipairs(pool) do t:Hide() end
        taken[key] = 0
    end
    local q = view
    if not q then return end

    -- The weapon circle turns to wind for the proc, whatever it showed before.
    local size = 28 * moves.weapon[3]
    local held = 1 - clamp01((q - (LENGTH - 0.15)) / 0.15)
    local spin = db.cyclone and -12 * math.pi * (1 - (1 - clamp01(q / LENGTH)) ^ 3) or 0
    local flash = 0
    if db.cyclone then flash = 0.5 * fade(q, 0.15) end
    if db.gale then flash = math.max(flash, 0.8 * (fade(q - 0.04, 0.1) + fade(q - 0.21, 0.1))) end
    put(cover, "disc.tga", WIND, 0, size, held)
    put(cover, "wind.tga", DARK, 1, size, held, spin)
    put(cover, "disc.tga", WHITE, 2, size * 30 / 28, flash)

    if db.cyclone then cyclone(q) end
    if db.gale then gale(q) end
end

function windfury.init(saved, frame, list)
    db = saved
    db.log = {} -- this session's only
    for key, value in pairs(windfury.DEFAULTS) do
        if db[key] == nil then db[key] = value end
    end
    if cross then return end
    cross = frame
    for _, w in ipairs(list) do
        homes[w.name] = w
        moves[w.name], combined[w.name] = { 0, 0, 1 }, { 0, 0, 1 }
    end
    weapon = homes.weapon.frame
    local level = cross:GetFrameLevel()
    cover = CreateFrame("Frame", nil, cross)
    cover:SetAllPoints(cross)
    cover:SetFrameLevel(level + 6) -- above the imbue's fill, under Stormstrike's ring
    over = CreateFrame("Frame", nil, cross)
    over:SetAllPoints(cross)
    over:SetFrameLevel(level + 17)
end

function windfury.describe()
    return ("Windfury: cyclone=%s gale=%s, seen %d procs, last %s, possible=%s, combat texts %d | recent swings: %s"):format(
        tostring(db.cyclone), tostring(db.gale), seen, last,
        tostring(ns.windfuryPossible()), texts,
        swings[1] and table.concat(swings, "; ") or "none")
end
