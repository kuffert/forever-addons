-- Lightning Shield firing: noticing it, and one of three effects on the shield
-- circle (lash, ball lightning, thunder ring), picked in the settings.
--
-- There is no combat log, so a discharge is either a Lightning Shield spell of
-- yours that you did not send, or the charge count dropping by one while the
-- game lets it be read.
--
-- Distances here are in the display's own units, x right and y up.

local ADDON_NAME, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

local VIOLET, PALE, WHITE = { 0.66, 0.5, 1 }, { 0.86, 0.78, 1 }, { 1, 1, 1 }
local LENGTH = 0.9           -- the longest effect
local TWICE = 0.5            -- both signs of one discharge arrive within this
local SENT_FOR = 12          -- a cast you send succeeds within this
local LAP = 0.45             -- ball lightning's trip round the shield
local TEST_EVERY = 1.5       -- /tc test drops a charge this often

local discharge = {}
ns.discharge = discharge
-- Style names, in the order the settings window lists them.
discharge.STYLES = { { "lash", "Lash" }, { "orb", "Ball lightning" },
    { "ring", "Thunder ring" }, { "off", "None" } }
discharge.DEFAULTS = { style = "lash" }

local db, cross
local under, over            -- effect layers behind and in front of the circles
local homes = {}             -- name -> { x, y }
local shield                 -- the shield's home
local textures, taken = {}, {}
local lines, used = {}, 0

local firedAt, firedBy, number = -100, nil, 0
local lastCharges
local demo                   -- when the settings window asked for one
local view                   -- { q, number } while an effect is showing
local moves = {}             -- name -> { x, y }, on top of anything else moving
local sent = {}              -- spell ID -> when you sent it
local unsent = {}            -- recent successes you did not send, for /tc debug
local seen = { cast = 0, count = 0, hit = 0 }
local NATURE, TOGETHER, OWN_FLIGHT = 8, 0.25, 1.5
local NATURE_SPELLS = { ["Lightning Bolt"] = true, ["Chain Lightning"] = true, ["Earth Shock"] = true }
local hitAt, buffAt, natureAt = -100, -100, -100
local shieldSentAt = -100
local LOG_KEPT = 120

local function fade(q, len) return (q >= 0 and q < len) and 1 - q / len or 0 end
local function noise(a)
    local v = math.sin(a * 127.1) * 43758.5453
    return v - math.floor(v)
end

-- Noticing ----------------------------------------------------------------------

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

-- A line in the saved history, for working out afterwards what a fight reported.
local function record(what)
    if not db then return end
    db.log[#db.log + 1] = ("%.1f %s %s"):format(GetTime(), InCombatLockdown() and "combat" or "resting", what)
    while #db.log > LOG_KEPT do table.remove(db.log, 1) end
end

local function fire(source)
    local now = GetTime()
    -- The other sign of the same discharge.
    if firedBy and firedBy ~= source and now - firedAt < TWICE then return end
    record("discharge, seen by " .. source)
    firedAt, firedBy = now, source
    number = number + 1
    seen[source] = seen[source] + 1
end

-- You sent a spell. spellID must not be secret.
function discharge.sent(spellID, name)
    sent[spellID] = GetTime()
    if name == "Lightning Shield" then
        shieldSentAt = GetTime()
        record("you cast the shield (" .. spellID .. ")")
    end
end

-- One of your spells succeeded. True when it was the shield firing.
function discharge.succeeded(spellID, name)
    if NATURE_SPELLS[name] then natureAt = GetTime() end
    local at = sent[spellID]
    sent[spellID] = nil
    if at and GetTime() - at < SENT_FOR then return false end
    record(("success you did not send: %s (%d)"):format(name ~= "" and name or "?", spellID))
    table.insert(unsent, 1, ("%s (%d)"):format(name ~= "" and name or "?", spellID))
    unsent[6] = nil
    if name ~= "Lightning Shield" then return false end
    fire("cast")
    return true
end

-- A spell succeeded whose ID the game hid.
function discharge.hiddenCast()
    record("success with a hidden ID")
end

-- In a fight the count is hidden. What can be seen is a discharge's two marks,
-- arriving together: nature damage on your target, and one of your buffs
-- changing or going. Your own nature spells are ruled out.
local function together()
    local now = GetTime()
    if math.abs(hitAt - buffAt) > TOGETHER or now - firedAt < 1 then return end
    if now - natureAt < OWN_FLIGHT or now - shieldSentAt < 1 then return end
    hitAt, buffAt = -100, -100
    fire("hit")
end

local function word(v)
    if isSecret(v) then return "?" end
    return tostring(v)
end

function discharge.hit(unit, action, school)
    if not db or not InCombatLockdown() then return end
    record(("hit on %s: %s, school %s"):format(unit, word(action), word(school)))
    if lastCharges ~= nil or isSecret(unit) or unit ~= "target" then return end
    if isSecret(school) or school ~= NATURE then return end
    hitAt = GetTime()
    together()
end

local function size(list)
    if isSecret(list) then return "?" end
    return type(list) == "table" and #list or 0
end

function discharge.buffs(info)
    if not db or lastCharges ~= nil then return end -- readable counts are handled below
    if isSecret(info) or type(info) ~= "table" then return end
    local updated, removed = size(info.updatedAuraInstanceIDs), size(info.removedAuraInstanceIDs)
    record(("buffs: updated %s, removed %s"):format(updated, removed))
    -- A hidden list has something in it; an empty one reads as 0.
    if updated == 0 and removed == 0 then return end
    buffAt = GetTime()
    together()
end

-- Charges now on you, or nil when the game hides them.
function discharge.charges(n)
    if lastCharges and n and n == lastCharges - 1 then fire("count") end
    lastCharges = n
end

-- Showing it -----------------------------------------------------------------------

function discharge.try() demo = GetTime() end
function discharge.busy() return demo ~= nil end

local function current(testing)
    local now = GetTime()
    if demo then
        if now - demo < LENGTH then return now - demo, 1 end
        demo = nil
    end
    if testing then
        local q = now % TEST_EVERY
        if q < LENGTH then return q, math.floor(now / TEST_EVERY) end
        return nil
    end
    if now - firedAt < LENGTH then return now - firedAt, number end
    return nil
end

local function at(name, shove)
    local home = homes[name]
    local a, b = shove and shove[name], moves[name]
    return home.x + (a and a[1] or 0) + b[1], home.y + (a and a[2] or 0) + b[2]
end

local combined = {}

-- Call once a frame with what else is moving the circles (or nil). Returns how
-- far each should move altogether.
function discharge.step(testing, shove)
    if not cross then return shove end
    view = nil
    for _, m in pairs(moves) do m[1], m[2] = 0, 0 end
    local q, n = current(testing)
    local style = db.style
    if not q or style == "off" then return shove end
    view = { q = q, number = n }

    local moving = false
    local recoil = style == "lash" and 3 or style == "ring" and 5
    if recoil and q < 0.4 then
        moves.shield[2] = -recoil * math.exp(-9 * q) * math.cos(22 * q)
        moving = true
    end
    if style == "ring" then
        local sx, sy = at("shield", shove)
        for name, home in pairs(homes) do
            if name ~= "shield" then
                local a = shove and shove[name]
                local dx, dy = home.x + (a and a[1] or 0) - sx, home.y + (a and a[2] or 0) - sy
                local d = math.sqrt(dx * dx + dy * dy)
                local u = q - d / 260 -- the ring takes this long to reach it
                if d > 0 and u > 0 and u < 0.6 then
                    local k = 7 * math.exp(-7 * u) * math.sin(20 * u)
                    moves[name][1], moves[name][2] = dx / d * k, dy / d * k
                    moving = true
                end
            end
        end
    end
    view.shove = shove
    if not moving then return shove end
    for name, m in pairs(moves) do
        local a, c = shove and shove[name], combined[name]
        c[1], c[2] = m[1] + (a and a[1] or 0), m[2] + (a and a[2] or 0)
    end
    return combined
end

-- Drawing -------------------------------------------------------------------

-- A texture from a pool, centred on a point of the display.
local function put(parent, file, color, x, y, size, alpha)
    if alpha <= 0.004 or size <= 0 then return end
    local key = (parent == under and "under " or "over ") .. file
    local pool = textures[key]
    if not pool then
        pool = {}
        textures[key] = pool
    end
    local i = (taken[key] or 0) + 1
    taken[key] = i
    local t = pool[i]
    if not t then
        t = parent:CreateTexture(nil, "ARTWORK")
        t:SetTexture(MEDIA .. file)
        pool[i] = t
    end
    t:SetVertexColor(color[1], color[2], color[3])
    t:ClearAllPoints()
    t:SetPoint("CENTER", cross, "CENTER", x, y)
    t:SetSize(size, size)
    t:SetAlpha(math.min(1, alpha))
    t:Show()
end

local function glow(x, y, r, color, alpha) put(under, "glow.tga", color, x, y, r * 2, alpha) end
local function spark(x, y, r, color, alpha) put(over, "glow.tga", color, x, y, r * 2, alpha) end
local function disc(x, y, size, alpha) put(over, "disc.tga", WHITE, x, y, size, alpha) end
-- A ring of light whose bright edge is at this radius.
local function wave(x, y, radius, color, alpha)
    put(over, "wave.tga", color, x, y, radius * 2 / 0.935, alpha)
end

local function line(ax, ay, bx, by, width, color, alpha)
    used = used + 1
    local l = lines[used]
    if not l then
        l = over:CreateLine(nil, "OVERLAY")
        lines[used] = l
    end
    l:SetColorTexture(color[1], color[2], color[3], alpha)
    l:SetThickness(width)
    l:SetStartPoint("CENTER", cross, ax, ay)
    l:SetEndPoint("CENTER", cross, bx, by)
    l:Show()
end

local function zap(ax, ay, bx, by, alpha, seed, width, jag)
    if alpha <= 0.02 then return end
    local dx, dy = bx - ax, by - ay
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 1 then return end
    local px, py = ax, ay
    for i = 1, 4 do
        local k = i / 4
        local j = i < 4 and (noise(seed + i * 3.7) - 0.5) * jag or 0
        local x, y = ax + dx * k - dy / length * j, ay + dy * k + dx / length * j
        line(px, py, x, y, width * 2.8, VIOLET, alpha * 0.4)
        line(px, py, x, y, width, WHITE, alpha)
        px, py = x, y
    end
end

local function around(x, y, angle, r)
    return x + math.cos(angle) * r, y + math.sin(angle) * r
end

local DRAW = {}

-- Forks whip out down and to the sides, away from the totems.
local LASH_TO = { 200, 340, 270 }
function DRAW.lash(hx, hy, q, n, beat)
    local alpha = fade(q - 0.03, 0.38)
    if alpha <= 0 then return end
    local base = LASH_TO[n % 3 + 1]
    local reach = 16 + 24 * math.min(1, q / 0.1)
    for fork = 0, 1 do
        local a = math.rad(base + (fork == 0 and -18 or 22) + (noise(n + fork) - 0.5) * 20)
        local ax, ay = around(hx, hy, a, 13)
        local tx, ty = around(hx, hy, a, 14 + reach)
        local mx, my = around(hx, hy, a, 14 + reach * 0.55)
        zap(ax, ay, tx, ty, alpha, beat + fork * 31, 1.8, 11)
        local bx, by = around(mx, my, a + math.rad(fork == 0 and 55 or -55), reach * 0.5)
        zap(mx, my, bx, by, alpha * 0.8, beat + fork * 17, 1, 6)
        spark(tx, ty, 9, PALE, alpha)
    end
end

-- An orb tears off, laps the shield once and bursts underneath.
function DRAW.orb(hx, hy, q, n, beat)
    local function orbit(u)
        return around(hx, hy, math.rad(90 - 540 * u / LAP), 20 + 5 * u / LAP)
    end
    if q < LAP then
        for i = 10, 1, -1 do
            local u = q - i * 0.016
            if u > 0 then
                local x, y = orbit(u)
                glow(x, y, 7 - i * 0.5, VIOLET, 0.8 - i * 0.07)
            end
        end
        local x, y = orbit(q)
        spark(x, y, 11, PALE, 1)
        disc(x, y, 7, 1)
        local ax, ay = around(hx, hy, math.rad(90 - 540 * q / LAP), 14)
        zap(ax, ay, x, y, 0.9, beat, 0.9, 5)
    elseif q < LAP + 0.4 then
        local u = q - LAP
        local x, y = orbit(LAP)
        local alpha = fade(u, 0.4)
        spark(x, y, 14 + 30 * u, WHITE, alpha)
        wave(x, y, 4 + 45 * u, PALE, alpha)
        for i = 0, 5 do
            local a = math.rad(i * 60 + 20 * noise(n + i))
            local ax, ay = around(x, y, a, 3)
            local bx, by = around(x, y, a, 9 + 40 * u)
            zap(ax, ay, bx, by, alpha, beat + i * 9, 0.9, 5)
        end
    end
end

-- A shockwave and static, with arcs to Fire and Water.
function DRAW.ring(hx, hy, q, n, beat, shove)
    local alpha = fade(q, 0.55)
    if alpha <= 0 then return end
    wave(hx, hy, 15 + 130 * q, PALE, alpha)
    wave(hx, hy, 12 + 85 * q, VIOLET, alpha * 0.7)
    for i = 0, 6 do
        local a = math.rad(i * 360 / 7 + 30 * noise(n + i))
        local ax, ay = around(hx, hy, a, 15)
        local bx, by = around(hx, hy, a, 24 + 14 * noise(beat + i))
        zap(ax, ay, bx, by, fade(q, 0.3), beat + i * 13, 1.2, 8)
    end
    for i, name in ipairs({ "fire", "water" }) do
        local x, y = at(name, shove)
        zap(hx, hy, x, y, fade(q - 0.05, 0.22), beat + i * 5, 1.4, 9)
    end
end

function discharge.draw()
    if not cross then return end
    for i = 1, used do lines[i]:Hide() end
    used = 0
    for key, pool in pairs(textures) do
        for _, t in ipairs(pool) do t:Hide() end
        taken[key] = 0
    end
    if not view then return end
    local q, hx, hy = view.q, at("shield", view.shove)
    glow(hx, hy, 30 * (1 + 0.15 * fade(q, 0.25)), VIOLET, fade(q, 0.5))
    disc(hx, hy, 22, fade(q, 0.12))
    DRAW[db.style](hx, hy, q, view.number, math.floor(GetTime() * 24), view.shove)
end

function discharge.init(saved, frame, list)
    db = saved
    db.log = {} -- this session's only
    for key, value in pairs(discharge.DEFAULTS) do
        if db[key] == nil then db[key] = value end
    end
    if cross then return end
    cross = frame
    for _, w in ipairs(list) do
        homes[w.name] = { x = w.x, y = w.y }
        moves[w.name], combined[w.name] = { 0, 0 }, { 0, 0 }
    end
    shield = homes.shield
    local level = cross:GetFrameLevel()
    under = CreateFrame("Frame", nil, cross)
    under:SetAllPoints(cross)
    under:SetFrameLevel(level)
    over = CreateFrame("Frame", nil, cross)
    over:SetAllPoints(cross)
    over:SetFrameLevel(level + 16)
end

function discharge.describe()
    return ("Shield discharge: style=%s, seen %d by cast, %d by count and %d by nature hit | casts you did not send: %s"):format(
        db.style, seen.cast, seen.count, seen.hit, unsent[1] and table.concat(unsent, ", ") or "none")
end
