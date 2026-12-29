-- Maelstrom Weapon: a storm cell in the gap between the Fire and Water circles.
-- It grows with each stack and pushes the circles away. Each stack is a spark
-- orbiting it, faster the more there are. At five a bolt appears inside and the
-- cell arcs to its neighbours. Lightning Bolt spends it.
--
-- In a fight the game hides the stacks, so its own aura display shows the art
-- (see "Drawn by the game"). There is art for every count, all of it moved as the
-- resting art is, and the game lets only the true count's be seen. When a stack
-- arrives or is spent is worked out from your swings, casts and buff changes; that
-- only times the movement and never decides how many stacks are shown.
--
-- Distances here are in the display's own units, x right and y up.

local ADDON_NAME, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

local BUFF_ID, BUFF_NAME = 408498, "Maelstrom Weapon"
local MAX = 5
local CELL_X, CELL_Y = 0, -14.6  -- halfway between Fire and Water
local STORM, WHITE, DARK, DEEP = { 0.45, 0.85, 1 }, { 1, 1, 1 }, { 0.06, 0.06, 0.08 }, { 0.07, 0.2, 0.34 }
-- How much room each circle needs.
local ROOM = { weapon = 20, shield = 15.5, earth = 15.5, fire = 15.5, water = 15.5, air = 15.5 }
local SPIN, QUICKEN = 60, 35     -- degrees a second in orbit, and more for each stack
local SPEND = 0.9                -- length of the cast effect
local LOG_KEPT = 80
local TOGETHER = 0.6             -- a cast and the buff going may arrive this far apart
-- Casts that may use the stacks up. The buff has to go as well.
local SPENDERS = { ["Lightning Bolt"] = true, ["Chain Lightning"] = true,
    ["Healing Wave"] = true, ["Lesser Healing Wave"] = true, ["Chain Heal"] = true }
-- The settings window's demonstration: when each stack arrives, then the cast.
local GAINS, DEMO_CAST, DEMO_END = { 0.4, 1.1, 1.8, 2.5, 3.2 }, 5.2, 6.4

local maelstrom = {}
ns.maelstrom = maelstrom
maelstrom.DEFAULTS = { enabled = true }

local db, cross
local homes = {}             -- name -> { x, y, distance }
local base, top              -- layers under and over the circles
local tex = {}
local pips, lines, used = {}, {}, 0

local count, from, changedAt = 0, 0, -100
local turn, drawnAt = 0, 0   -- where the orbit has got to, in degrees
local hidden = false
local castAt, dropAt, spendAt
local demo                   -- when the demonstration started
local view                   -- what to draw this frame
local fighting = false
local engine                 -- holds the game's own drawing of the stacks
local ensureEngine           -- builds it; defined further down
local entered = false        -- the world has loaded
local builtOnStack = false   -- the display was made while you had a stack
local offsets = {}
local theirs = false         -- the game's drawing is showing
-- For following hidden stacks: when each thing was last seen.
local strikeAt, buffAt, goneAt, endsAt = -100, -100, -100, 0
local SAME = 0.15            -- things this close together are one event
local BRIGHTEST = 0.92       -- the glow for five at the top of its breath

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function clamp01(v) return v < 0 and 0 or v > 1 and 1 or v end
local function fade(q, len) return (q >= 0 and q < len) and 1 - q / len or 0 end
local function spring(q)
    if q < 0 then return 0 end
    if q > 0.6 then return 1 end
    return 1 - math.exp(-9 * q) * math.cos(16 * q)
end
local function noise(a)
    local v = math.sin(a * 127.1) * 43758.5453
    return v - math.floor(v)
end
local function radius(grown)
    if grown <= 0 then return 0 end
    if grown < 1 then return 8.4 * grown end
    return 6 + 2.4 * grown
end

-- Reading the stacks ------------------------------------------------------------

local function found(value)
    if isSecret(value) then return "hidden" end
    return value and "found" or "none"
end

-- What the game answers when it says the buff is secret. Only for the history:
-- none of it is shown, since "none" may just mean withheld.
local function probe(id)
    local ok, result = pcall(function()
        local byId = C_UnitAuras.GetPlayerAuraBySpellID(id)
        local byName = C_UnitAuras.GetAuraDataBySpellName
            and C_UnitAuras.GetAuraDataBySpellName("player", BUFF_NAME, "HELPFUL")
        local said = "by id " .. found(byId) .. ", by name " .. found(byName)
        for _, aura in ipairs({ byId or false, byName or false }) do
            if not isSecret(aura) and aura then
                local n = aura.applications
                return said .. ", count " .. (isSecret(n) and "hidden" or tostring(n))
            end
        end
        return said
    end)
    return ok and result or "read failed"
end

-- Stacks on you, 0 for none, nil when the game hides it. The second result says
-- what the game answered, for the history.
local function stacks()
    local id = db.buffID or BUFF_ID
    local said = "id " .. id .. " "
    if C_Secrets and C_Secrets.ShouldSpellAuraBeSecret then
        local secret = C_Secrets.ShouldSpellAuraBeSecret(id)
        if isSecret(secret) or secret then return nil, said .. "secret: " .. probe(id) end
        said = said .. "not secret, "
    end
    local aura = C_UnitAuras.GetPlayerAuraBySpellID(id)
    said = said .. "by id " .. found(aura)
    if isSecret(aura) then return nil, said end
    -- Forever numbers the buff differently: find it by name and learn the number.
    if not aura and C_UnitAuras.GetAuraDataBySpellName then
        aura = C_UnitAuras.GetAuraDataBySpellName("player", BUFF_NAME, "HELPFUL")
        said = said .. ", by name " .. found(aura)
        if isSecret(aura) then return nil, said end
        local real = aura and aura.spellId
        if not isSecret(real) and type(real) == "number" then
            db.buffID = real
            said = said .. " as " .. real
        end
    end
    if not aura then return 0, said end
    local lasts, ends = aura.duration, aura.expirationTime
    if not isSecret(lasts) and not isSecret(ends) and lasts and ends and lasts > 0 then
        db.lasts, endsAt = lasts, ends
    end
    local n = aura.applications
    if isSecret(n) then return nil, said .. ", count hidden" end
    return math.max(1, math.min(MAX, n or 1)), said .. ", count " .. tostring(n)
end

-- A line in the saved history each time the answer or combat changes, so that
-- what happened in a fight can be read afterwards.
local lastEntry
local function record(n, said)
    local entry = ("%s | stacks %s | %s"):format(
        InCombatLockdown() and "combat" or "resting", n == nil and "hidden" or tostring(n), said)
    if entry == lastEntry then return end
    lastEntry = entry
    db.log[#db.log + 1] = ("%.1f %s"):format(GetTime(), entry)
    while #db.log > LOG_KEPT do table.remove(db.log, 1) end
end

-- A line in the saved history of the game's display.
local function note(what)
    db.engine[#db.engine + 1] = ("%.1f %s"):format(GetTime(), what)
    while #db.engine > LOG_KEPT do table.remove(db.engine, 1) end
end

local function grownNow(now)
    local age = now - changedAt
    if count == 0 then return from * (1 - clamp01(age / 0.25)) end
    return from + (count - from) * spring(age)
end

local function spend(now)
    spendAt, dropAt, castAt = now, nil, nil
    from = 0
end

function maelstrom.read()
    if not db then return end
    local n, said = stacks()
    record(n, said)
    ensureEngine(n and n >= 1)
    local was = hidden
    hidden = n == nil
    local now = GetTime()
    if hidden then
        -- With no display of the game's to go with it, an old count is only a guess.
        if not engine then count, from, dropAt, castAt = 0, 0, nil, nil end
        return
    end
    if was and n ~= count then note(("followed %d stacks, really %d"):format(count, n)) end
    if n == count then return end
    from = grownNow(now)
    local had = count
    count, changedAt = n, now
    if n == 0 and had > 0 then
        if castAt and now - castAt < TOGETHER then spend(now) else dropAt = now end
    end
end

-- Following the stacks while they are hidden --------------------------------------

local function gained(now)
    endsAt = now + (db.lasts or 30)
    if count >= MAX then return end
    from = grownNow(now)
    count, changedAt = count + 1, now
    note("followed to " .. count)
end

-- You swung, or struck with Stormstrike. A stack arrives in the same instant.
function maelstrom.strike()
    if not db or not hidden or not engine then return end
    local now = GetTime()
    strikeAt = now
    if now - buffAt < SAME then
        buffAt = -100
        gained(now)
    end
end

-- A hidden list has something in it; an empty one reads as empty.
local function some(list)
    if isSecret(list) then return true end
    return type(list) == "table" and #list > 0
end

-- Your buffs changed; info is what UNIT_AURA said.
function maelstrom.buffs(info)
    if not db or not hidden or not engine then return end
    if isSecret(info) or type(info) ~= "table" then return end
    local now = GetTime()
    if some(info.removedAuraInstanceIDs) and count > 0 then
        if castAt and now - castAt < TOGETHER then
            count, changedAt = 0, now
            spend(now)
            note("followed a cast")
        elseif now >= endsAt - 1 then
            from = grownNow(now)
            count, changedAt = 0, now
            note("followed them running out")
        else
            goneAt = now
        end
    end
    -- The first stack is a new buff and the rest change it.
    local list = info.updatedAuraInstanceIDs
    if count == 0 then list = info.addedAuras end
    if not some(list) then return end
    if now - strikeAt < SAME then gained(now) else buffAt = now end
end

-- name is that of a spell you have just cast.
function maelstrom.cast(name)
    if not db then return end
    if name == "Stormstrike" then maelstrom.strike() end
    if not SPENDERS[name] then return end
    local now = GetTime()
    castAt = now
    if hidden and count > 0 and now - goneAt < SAME then
        count, changedAt = 0, now
        spend(now)
        note("followed a cast")
    elseif count == 0 and dropAt and now - dropAt < TOGETHER then
        spend(now)
    end
end

-- Where everything goes ------------------------------------------------------------
-- Used for our own drawing and for the game's, so that the two are the same.

local ZAP = 4                    -- pieces in one lightning bolt
local ARCS = { "fire", "water", "weapon", "shield" }
local SPARK = { { "glow.tga", STORM, 13, 1 }, { "disc.tga", DARK, 6.6, 0.9 }, { "disc.tga", WHITE, 4.6, 1 } }
local INNER, ARC = { width = 0.6, alpha = 0.75 }, { width = 0.9, alpha = 0.9 }

local function glowAlpha(n, time)
    return 0.25 + n * 0.11 + (n == MAX and 0.12 * math.sin(time * 7) or 0)
end

-- Point i of a bolt from a to b, 0 being a and ZAP being b.
local function zapPoint(i, ax, ay, bx, by, seed, jag)
    local dx, dy = bx - ax, by - ay
    local length = math.max(0.001, math.sqrt(dx * dx + dy * dy))
    local k = i / ZAP
    local j = i > 0 and i < ZAP and (noise(seed + i * 3.7) - 0.5) * jag or 0
    return ax + dx * k - dy / length * j, ay + dy * k + dx / length * j
end

-- The storm inside a cell of radius r: bolt i from 0. Ends, seed and jag.
local function innerZap(i, r, time)
    local flicker = math.floor(time * 12)
    local a = i * 2.4 + noise(flicker + i) * 6
    return CELL_X, CELL_Y, CELL_X + math.cos(a) * r, CELL_Y + math.sin(a) * r, flicker + i * 11, r * 0.45
end

-- At five it reaches out to what it is pushing. Nothing when arc i is resting.
local function arcZap(i, r, time)
    local beat = math.floor(time * 14)
    if noise(beat + (i - 1) * 9) < 0.45 then return nil end
    local home, o = homes[ARCS[i]], offsets[ARCS[i]]
    local dx, dy = home.x + o[1] - CELL_X, home.y + o[2] - CELL_Y
    local d = math.sqrt(dx * dx + dy * dy)
    local ux, uy = dx / d, dy / d
    return CELL_X + ux * r * 0.8, CELL_Y + uy * r * 0.8, CELL_X + ux * (d - 9), CELL_Y + uy * (d - 9), beat + i - 1, 5
end

local function sparkAt(i, n, r)
    local a = math.rad(90 - (i - 1) * 360 / n - turn)
    return CELL_X + math.cos(a) * (r + 2), CELL_Y + math.sin(a) * (r + 2)
end

-- Drawn by the game --------------------------------------------------------------

local BUFF_IDS = { 408505, BUFF_ID }
local WINDOW = 80                -- wide enough for everything one layer draws
local AWAY = 5000                -- where resting arcs wait, outside every window

-- The game's art may not be touched in a fight, but what it is pinned to may be
-- moved. marks[k] is what the art for k stacks is pinned to.
local marks = {}
local breath                     -- holds the glow for five, to fade it
local marksFailed = false

local function mark(holder)
    local f = CreateFrame("Frame", nil, holder)
    f:SetSize(1, 1)
    f:SetPoint("CENTER", cross, "CENTER", CELL_X, CELL_Y)
    return f
end

local function markBolts(holder, number)
    local bolts = {}
    for i = 1, number do
        bolts[i] = {}
        for p = 0, ZAP do bolts[i][p] = mark(holder) end
    end
    return bolts
end

local function makeMarks(holder, k)
    local m = { glow = mark(holder), cell = mark(holder), bolt = mark(holder), sparks = {} }
    for i = 1, k do m.sparks[i] = mark(holder) end
    m.inner = markBolts(holder, k + 1)
    m.arcs = markBolts(holder, k == MAX and #ARCS or 0)
    marks[k] = m
end

local function place(f, x, y, size)
    f:SetPoint("CENTER", cross, "CENTER", x, y)
    if size then f:SetSize(size, size) end
end

local function placeBolt(points, ax, ay, bx, by, seed, jag)
    for p = 0, ZAP do
        if ax then
            place(points[p], zapPoint(p, ax, ay, bx, by, seed, jag))
        else
            place(points[p], AWAY + p, AWAY)
        end
    end
end

-- Move the art for every count to where the resting art for that count would be.
local function moveMarks(now)
    -- How far a growing cell still is from its full size.
    local short = count > 0 and grownNow(now) - count or 0
    for k, m in ipairs(marks) do
        local r = math.max(0.1, radius(k + short))
        place(m.glow, CELL_X, CELL_Y, r * 3.8)
        place(m.cell, CELL_X, CELL_Y, r * 2)
        place(m.bolt, CELL_X, CELL_Y, r * 1.5)
        for i, f in ipairs(m.sparks) do place(f, sparkAt(i, k, r)) end
        for i, points in ipairs(m.inner) do placeBolt(points, innerZap(i - 1, r, now)) end
        for i, points in ipairs(m.arcs) do placeBolt(points, arcZap(i, r, now)) end
    end
    breath:SetAlpha(glowAlpha(MAX, now) / BRIGHTEST)
end

local function strokes(parent, bolts, look)
    for _, points in ipairs(bolts) do
        for p = 1, ZAP do
            for _, part in ipairs({ { 2.6, STORM, 0.3 }, { 1, WHITE, 1 } }) do
                local l = parent:CreateLine(nil, "ARTWORK")
                l:SetColorTexture(part[2][1], part[2][2], part[2][3], look.alpha * part[3])
                l:SetThickness(look.width * part[1])
                l:SetStartPoint("CENTER", points[p - 1], 0, 0)
                l:SetEndPoint("CENTER", points[p], 0, 0)
            end
        end
    end
end

-- What each kind of layer draws. art(file, color, mark, alpha, sublevel, size)
-- fills the mark unless given a size.
local PARTS = {
    glow = function(k, m, art)
        art("glow.tga", STORM, m.glow, k == MAX and BRIGHTEST or glowAlpha(k, 0), 1)
    end,
    cell = function(k, m, art)
        art("disc.tga", DEEP, m.cell, 0.95, 2)
        art("glow.tga", k == MAX and WHITE or STORM, m.cell, 0.9, 3)
    end,
    storm = function(k, m, art, bar, fill, level)
        for _, spark in ipairs(m.sparks) do
            for i, part in ipairs(SPARK) do art(part[1], part[2], spark, part[4], i, part[3]) end
        end
        if k == MAX then art("bolt.tga", WHITE, m.bolt, 1, 4) end
        -- Lines cannot be masked, so theirs is a window that clips instead. A
        -- failure here must not cost the rest of the layer.
        local ok, err = pcall(function()
            local clip = CreateFrame("Frame", nil, bar)
            clip:SetClipsChildren(true)
            clip:SetSize(WINDOW, WINDOW)
            clip:SetPoint("RIGHT", fill, "RIGHT")
            clip:SetFrameLevel(level - 1)
            local inside = CreateFrame("Frame", nil, clip)
            inside:SetAllPoints(clip)
            inside:SetFrameLevel(level - 1)
            strokes(inside, m.inner, INNER)
            strokes(inside, m.arcs, ARC)
        end)
        if not ok then note("lightning " .. k .. " failed: " .. tostring(err)) end
    end,
}

-- A layer for k shows while you have exactly k stacks. The game feeds the count to
-- a bar with one window's width per stack. The mask is one window wide and rides
-- the end of the fill, so it lies over the art at k and nowhere else.
-- The button is pinned to our own anchor, never to the container: the game sizes
-- the container round its buttons, which would leave neither with a place.
local function layer(holder, anchor, k, include, level, kind)
    local container = CreateFrame("AuraContainer", nil, holder, "CustomAuraContainerTemplate")
    container:SetPoint("CENTER", anchor, "CENTER")
    container:SetSize(1, 1)
    container:AddAuraSlot("maelstrom", "HELPFUL", {
        candidateFilters = { includeSpellIDs = include },
        initializeFrame = function(button)
            -- An error in here would break the game's whole aura batch.
            local ok, err = pcall(function()
                button:SetAllPoints(anchor)
                if button.SetMouseMotionEnabled then button:SetMouseMotionEnabled(false) end
                local bar = CreateFrame("StatusBar", nil, button)
                bar:SetSize(WINDOW * MAX, WINDOW)
                bar:SetPoint("LEFT", button, "CENTER", -WINDOW / 2 - (k - 1) * WINDOW, 0)
                bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
                bar:SetStatusBarColor(0, 0, 0, 0)
                bar:SetFrameLevel(level)
                local fill = bar:GetStatusBarTexture()
                local mask = bar:CreateMaskTexture()
                mask:SetTexture("Interface\\Buttons\\WHITE8X8",
                    "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "NEAREST")
                mask:SetSize(WINDOW, WINDOW)
                mask:SetPoint("RIGHT", fill, "RIGHT")
                PARTS[kind](k, marks[k], function(file, color, at, alpha, sublevel, size)
                    local t = bar:CreateTexture(nil, "ARTWORK", nil, sublevel)
                    t:SetTexture(MEDIA .. file)
                    t:SetVertexColor(color[1], color[2], color[3])
                    if size then
                        t:SetPoint("CENTER", at, "CENTER")
                        t:SetSize(size, size)
                    else
                        t:SetAllPoints(at)
                    end
                    t:SetAlpha(alpha)
                    t:AddMaskTexture(mask)
                end, bar, fill, level)
                -- Never put a script on the bar: the game shows it by the secret
                -- count, and refuses to if the bar has any script handler.
                button:SetApplicationBar(bar, { maxApplications = MAX })
            end)
            if not ok then
                ns.containerError = tostring(err)
                note(kind .. " " .. k .. " failed: " .. tostring(err))
                if geterrorhandler then geterrorhandler()(err) end
            end
        end,
    })
    container:SetUnit("player")
    container:UpdateAllAuras()
end

-- Built ahead of time, out of combat, and only once you are known to have the buff.
-- A display made as the addon loaded was never shown in game; one made later,
-- with a stack up, was. So it waits for the world, and is made again the first
-- time there is a stack, in case the stack is what mattered.
function ensureEngine(onStack)
    if not entered or not db.buffID or InCombatLockdown() then return end
    if onStack and not builtOnStack then
        builtOnStack = true
        if engine then engine:Hide() end
        engine = nil
    end
    if engine ~= nil then return end
    local ok, result = pcall(function()
        if C_AddOns and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
            C_AddOns.LoadAddOn("Blizzard_AuraContainer")
        end
        local holder = CreateFrame("Frame", nil, cross)
        holder:SetAllPoints(cross)
        holder:SetAlpha(0)
        local include = { [db.buffID] = true }
        for _, id in ipairs(BUFF_IDS) do include[id] = true end
        local anchor = CreateFrame("Frame", nil, holder)
        anchor:SetSize(1, 1)
        anchor:SetPoint("CENTER", cross, "CENTER", CELL_X, CELL_Y)
        breath = CreateFrame("Frame", nil, holder)
        breath:SetAllPoints(holder)
        for k = 1, MAX do makeMarks(holder, k) end
        moveMarks(GetTime())
        -- As when resting: the cell under the circles, the rest over them.
        local level = cross:GetFrameLevel()
        for k = 1, MAX do
            layer(k == MAX and breath or holder, anchor, k, include, math.max(0, level - 1), "glow")
            layer(holder, anchor, k, include, level, "cell")
            layer(holder, anchor, k, include, level + 15, "storm")
        end
        return holder
    end)
    engine = ok and result or false
    if not ok then ns.containerError = tostring(result) end
    note(ok and "display set up" or "display failed: " .. tostring(result))
end

-- Whether the game is doing the drawing.
local function handedOver()
    return engine and db.enabled and (fighting or hidden) or false
end

function maelstrom.entered() entered = true end

-- Called as a fight starts and ends.
function maelstrom.combat(on)
    fighting = on
end

-- Showing it -----------------------------------------------------------------------

function maelstrom.try() demo = GetTime() end
function maelstrom.busy() return demo ~= nil end

-- n stacks, the size, and seconds since a cast.
local function scripted(t)
    if t >= DEMO_CAST then
        local q = t - DEMO_CAST
        return 0, 0, q < SPEND and q or nil
    end
    local n = 0
    for _, at in ipairs(GAINS) do
        if t >= at then n = n + 1 end
    end
    if n == 0 then return 0, 0 end
    return n, n - 1 + spring(t - GAINS[n])
end

local function current(testing)
    local now = GetTime()
    if demo then
        if now - demo < DEMO_END then return scripted(now - demo) end
        demo = nil
    end
    if testing then return scripted(now % DEMO_END) end
    if not db.enabled then return 0, 0 end
    if spendAt then
        if now - spendAt < SPEND then return 0, 0, now - spendAt end
        spendAt = nil
    end
    return count, grownNow(now)
end

local function push(name, grown, q)
    local home, room = homes[name], ROOM[name]
    if q then
        -- The cast throws everything out, then it springs home.
        local held = math.max(0, radius(MAX) + room + 1.5 - home.distance) + 3.5
        local u = q - 0.12
        if u < 0 then return held end
        if u < 0.12 then return held + 9 * u / 0.12 end
        return (held + 9) * math.exp(-7 * (u - 0.12)) * math.cos(13 * (u - 0.12))
    end
    local r = radius(grown)
    if r <= 0 then return 0 end
    return math.max(0, r + room + 1.5 - home.distance) + grown * 0.7
end

-- Call once a frame. Returns how far each circle should move, or nil for none.
function maelstrom.step(testing)
    if not db then return nil end
    local n, grown, q = current(testing)
    theirs = handedOver() and not testing and not demo
    if engine then engine:SetAlpha(theirs and 1 or 0) end
    view = (grown > 0 or q) and { n = n, grown = grown, q = q } or nil
    if hidden and not engine and not testing and not demo then view = nil end
    if theirs and ns.storm.locked and not db.fixed then
        db.fixed = true
        note("circles cannot move in a fight: " .. tostring(ns.storm.locked))
    end
    -- If the circles cannot move in a fight, they make room for five as it starts.
    local stay = theirs and db.fixed
    if not view and not stay then return nil end
    for name, home in pairs(homes) do
        local d = stay and push(name, MAX) or push(name, grown, q)
        local o = offsets[name]
        o[1] = (home.x - CELL_X) / home.distance * d
        o[2] = (home.y - CELL_Y) / home.distance * d
    end
    return offsets
end

-- Drawing -------------------------------------------------------------------

local function newTexture(parent, file, color, layer, sublevel)
    local t = parent:CreateTexture(nil, layer, nil, sublevel)
    t:SetTexture(MEDIA .. file)
    t:SetVertexColor(color[1], color[2], color[3])
    t:Hide()
    return t
end

local function put(t, x, y, size, alpha, color)
    if alpha <= 0.004 or size <= 0 then
        t:Hide()
        return
    end
    if color then t:SetVertexColor(color[1], color[2], color[3]) end
    t:ClearAllPoints()
    t:SetPoint("CENTER", cross, "CENTER", x, y)
    t:SetSize(size, size)
    t:SetAlpha(math.min(1, alpha))
    t:Show()
end

local function line(ax, ay, bx, by, width, color, alpha)
    used = used + 1
    local l = lines[used]
    if not l then
        l = top:CreateLine(nil, "ARTWORK")
        lines[used] = l
    end
    l:SetColorTexture(color[1], color[2], color[3], alpha)
    l:SetThickness(width)
    l:SetStartPoint("CENTER", cross, ax, ay)
    l:SetEndPoint("CENTER", cross, bx, by)
    l:Show()
end

local function zap(alpha, width, ax, ay, bx, by, seed, jag)
    if alpha <= 0.02 or not ax then return end
    local px, py = ax, ay
    for i = 1, ZAP do
        local x, y = zapPoint(i, ax, ay, bx, by, seed, jag)
        line(px, py, x, y, width * 2.6, STORM, alpha * 0.3)
        line(px, py, x, y, width, WHITE, alpha)
        px, py = x, y
    end
end

local function build()
    local level = cross:GetFrameLevel()
    base = CreateFrame("Frame", nil, cross)
    base:SetAllPoints(cross)
    base:SetFrameLevel(level)
    top = CreateFrame("Frame", nil, cross)
    top:SetAllPoints(cross)
    top:SetFrameLevel(level + 14)
    tex.glow = newTexture(base, "glow.tga", STORM, "BACKGROUND")
    tex.cell = newTexture(base, "disc.tga", DEEP, "BORDER")
    tex.core = newTexture(base, "glow.tga", STORM, "ARTWORK")
    tex.flash = newTexture(top, "disc.tga", WHITE, "OVERLAY", 3)
    tex.wave = newTexture(top, "wave.tga", STORM, "BORDER")
    tex.bolt = newTexture(top, "bolt.tga", WHITE, "OVERLAY", 3)
    for i = 1, MAX do
        pips[i] = { newTexture(top, "glow.tga", STORM, "OVERLAY", 0),
            newTexture(top, "disc.tga", DARK, "OVERLAY", 1),
            newTexture(top, "disc.tga", WHITE, "OVERLAY", 2) }
    end
end

local function drawCell(n, grown, time)
    local r, full = radius(grown), n == MAX
    put(tex.glow, CELL_X, CELL_Y, r * 3.8, glowAlpha(n, time))
    put(tex.cell, CELL_X, CELL_Y, r * 2, 0.95)
    put(tex.core, CELL_X, CELL_Y, r * 2, 0.9, full and WHITE or STORM)
    for i = 0, n do zap(INNER.alpha, INNER.width, innerZap(i, r, time)) end
    if n == 0 then return end
    if full then
        for i = 1, #ARCS do zap(ARC.alpha, ARC.width, arcZap(i, r, time)) end
        put(tex.bolt, CELL_X, CELL_Y, r * 1.5, 1)
    end
    for i = 1, n do
        local x, y = sparkAt(i, n, r)
        for j, part in ipairs(SPARK) do put(pips[i][j], x, y, part[3], part[4]) end
    end
end

local function drawSpend(q)
    local top5, u = radius(MAX), q - 0.12
    if u < 0 then
        put(tex.glow, CELL_X, CELL_Y, top5 * 4, q / 0.12, WHITE)
        put(tex.flash, CELL_X, CELL_Y, top5 * 2 * (1 - q * 3), 1)
        return
    end
    local alpha, beat = fade(u, 0.5), math.floor(q * 24)
    put(tex.glow, CELL_X, CELL_Y, 60 + 120 * u, fade(u, 0.25), WHITE)
    put(tex.wave, CELL_X, CELL_Y, (top5 + 100 * u) * 2 / 0.935, alpha)
    zap(fade(u, 0.35), 4.5, CELL_X, CELL_Y, 6, 62, beat, 16)
    local i = 0
    for _, name in ipairs({ "earth", "fire", "water", "air", "shield" }) do
        local home, o = homes[name], offsets[name]
        zap(alpha * 0.8, 1.2, CELL_X, CELL_Y, home.x + o[1], home.y + o[2], beat + i * 13, 7)
        i = i + 1
    end
end

function maelstrom.draw()
    if not cross then return end
    for i = 1, used do lines[i]:Hide() end
    used = 0
    for _, t in pairs(tex) do t:Hide() end
    for _, pip in ipairs(pips) do
        for _, t in ipairs(pip) do t:Hide() end
    end
    tex.glow:SetVertexColor(STORM[1], STORM[2], STORM[3])
    local now = GetTime()
    local passed = math.min(0.1, math.max(0, now - drawnAt))
    drawnAt = now
    turn = (turn + passed * (SPIN + (view and view.n or 1) * QUICKEN)) % 360
    if theirs and not marksFailed then
        local ok, err = pcall(moveMarks, now)
        if not ok then
            marksFailed = true
            note("art could not move: " .. tostring(err))
            ns.containerError = tostring(err)
        end
    end
    if not view then return end
    if view.q then
        drawSpend(view.q)
    elseif not theirs or view.n == 0 then
        -- The game draws the stacks in a fight, but not the cell shrinking away.
        drawCell(view.n, view.grown, now)
    end
end

function maelstrom.init(saved, frame, list)
    saved.engine = {} -- this session's only
    db = saved
    db.log = {} -- this session's only
    for key, value in pairs(maelstrom.DEFAULTS) do
        if db[key] == nil then db[key] = value end
    end
    if cross then return end
    cross = frame
    for _, w in ipairs(list) do
        local dx, dy = w.x - CELL_X, w.y - CELL_Y
        homes[w.name] = { x = w.x, y = w.y, distance = math.sqrt(dx * dx + dy * dy) }
        offsets[w.name] = { 0, 0 }
    end
    build()
end

function maelstrom.describe()
    local n = stacks()
    return ("Maelstrom Weapon: stacks=%s | addon shows %s | game's display %s"):format(
        n == nil and "hidden" or tostring(n), hidden and (engine and "the game's, following " .. count or "nothing (hidden)") or tostring(count),
        engine and (handedOver() and "drawing" or "ready") or "not built")
end
