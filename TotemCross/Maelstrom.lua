-- Maelstrom Weapon: lightning that wires your circles together. Each stack lights
-- the next link, from the shield upward, and faint dots show the links still to
-- come. Current runs along the wires, faster the more there are. At five the
-- circuit closes at the top and a bolt appears in the middle. Lightning Bolt
-- spends it.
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
local STORM, WHITE, ELEC = { 0.45, 0.85, 1 }, { 1, 1, 1 }, { 0.2, 0.55, 0.9 }
-- Where a wire stops short of the middle of a circle.
local EDGE = { weapon = 15.5, shield = 12.5, earth = 12.5, fire = 12.5, water = 12.5, air = 12.5 }
local CIRCLES = { "earth", "weapon", "air", "fire", "water", "shield" }
-- The links each stack lights. The fifth closes the circuit over the weapon.
local LINKS = { { { "shield", "fire" } }, { { "shield", "water" } }, { { "fire", "earth" } },
    { { "water", "air" } }, { { "earth", "weapon" }, { "weapon", "air" } } }
local GUIDES = { 0.2, 0.5, 0.8 } -- dots along a link still to come
local GROW = 0.2                 -- seconds for a new link to run its length
local DROP = 0.25                -- and for the wiring to fade when the stacks run out
local SPEND = 0.9                -- length of the cast effect
local FLASH = 18                 -- size of the flash the cast starts from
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
local tex = {}                -- the cast effect's textures
local pools, taken = {}, {}  -- everything else drawn at rest, reused each frame

-- had: the count the wiring is fading from.
local count, had, changedAt, arrivedAt = 0, 0, -100, -100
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

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function clamp01(v) return v < 0 and 0 or v > 1 and 1 or v end
local function fade(q, len) return (q >= 0 and q < len) and 1 - q / len or 0 end
local function noise(a)
    local v = math.sin(a * 127.1) * 43758.5453
    return v - math.floor(v)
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

local function change(n, now)
    if n > count then arrivedAt = now end
    had, count, changedAt = count, n, now
end

local function spend(now)
    spendAt, dropAt, castAt = now, nil, nil
    had = 0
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
        if not engine then count, had, dropAt, castAt = 0, 0, nil, nil end
        return
    end
    if was and n ~= count then note(("followed %d stacks, really %d"):format(count, n)) end
    if n == count then return end
    change(n, now)
    if n == 0 and had > 0 then
        if castAt and now - castAt < TOGETHER then spend(now) else dropAt = now end
    end
end

-- Following the stacks while they are hidden --------------------------------------

local function gained(now)
    endsAt = now + (db.lasts or 30)
    if count >= MAX then return end
    change(count + 1, now)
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
            change(0, now)
            spend(now)
            note("followed a cast")
        elseif now >= endsAt - 1 then
            change(0, now)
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
        change(0, now)
        spend(now)
        note("followed a cast")
    elseif count == 0 and dropAt and now - dropAt < TOGETHER then
        spend(now)
    end
end

-- Where everything goes ------------------------------------------------------------
-- One description of the wiring for each count, used both for our own drawing and
-- for the game's, so that the two are the same. A description always has the same
-- pieces in the same order; one that is not wanted just now is marked off.

local ZAP = 4                    -- pieces in one lightning bolt

-- Point i of a bolt from a to b, 0 being a and ZAP being b.
local function zapPoint(i, ax, ay, bx, by, seed, jag)
    local dx, dy = bx - ax, by - ay
    local length = math.max(0.001, math.sqrt(dx * dx + dy * dy))
    local k = i / ZAP
    local j = i > 0 and i < ZAP and (noise(seed + i * 3.7) - 0.5) * jag or 0
    return ax + dx * k - dy / length * j, ay + dy * k + dx / length * j
end

-- Where a circle is now; other effects move them.
local function spot(name)
    return ns.storm.where(name)
end

-- The run from one circle's edge to another's, so no wire crosses a face.
local function between(a, b)
    local px, py = spot(a)
    local rx, ry = spot(b)
    local d = math.max(0.001, math.sqrt((rx - px) ^ 2 + (ry - py) ^ 2))
    local ux, uy = (rx - px) / d, (ry - py) / d
    return px + ux * EDGE[a], py + uy * EDGE[a], rx - ux * EDGE[b], ry - uy * EDGE[b]
end

-- How bright the breathing parts of five are, 1 at the top.
local function breathing(time)
    return (0.41 + 0.14 * math.sin(time * 7)) / 0.55
end

local plans = {}

-- The wiring for k stacks. grow is how far the newest link has run, 0 to 1.
-- A piece's where is its layer: "haze" under everything, "wire", or "top".
local function plan(k, time, grow)
    local p = plans[k]
    if not p then
        p = { art = {}, links = {} }
        plans[k] = p
    end
    local arts, links, full = 0, 0, k == MAX
    local function art(where, file, color, x, y, size, alpha, on, sublevel)
        arts = arts + 1
        local a = p.art[arts]
        if not a then
            a = {}
            p.art[arts] = a
        end
        a.where, a.file, a.color, a.x, a.y = where, file, color, x, y
        a.size, a.alpha, a.on, a.sublevel = size, alpha, on, sublevel
    end

    art("haze", "glow.tga", ELEC, CELL_X, CELL_Y, (20 + k * 7) * 2, full and 0.55 or 0.06 + k * 0.07, true, 0)
    if full then
        for _, name in ipairs(CIRCLES) do
            local x, y = spot(name)
            art("haze", "glow.tga", STORM, x, y, 44, 0.28, true, 1)
        end
    end

    local beat = math.floor(time * 13)
    for i = 1, MAX do
        for j, ends in ipairs(LINKS[i]) do
            local ax, ay, bx, by = between(ends[1], ends[2])
            if i <= k then
                local g = i == k and grow or 1
                local x, y = ax + (bx - ax) * g, ay + (by - ay) * g
                links = links + 1
                local l = p.links[links]
                if not l then
                    l = {}
                    p.links[links] = l
                end
                l.ax, l.ay, l.bx, l.by = ax, ay, x, y
                l.seed = beat + (i - 1) * 7 + j - 1
                l.jag, l.width = full and 9 or 4, full and 1.8 or 1.2
                local plug, done = full and 20 or 14, g >= 1
                art("wire", "glow.tga", STORM, ax, ay, plug, 1, true, 1)
                art("wire", "disc.tga", WHITE, ax, ay, 3.4, 1, true, 3)
                art("wire", "glow.tga", STORM, bx, by, plug, 1, done, 1)
                art("wire", "disc.tga", WHITE, bx, by, 3.4, 1, done, 3)
                local along = (time * (0.5 + k * 0.28) + (i - 1) * 0.21) % 1
                art("wire", "glow.tga", WHITE, ax + (bx - ax) * along, ay + (by - ay) * along, 14, 0.95, done, 2)
                art("wire", "glow.tga", WHITE, x, y, 26, 1, not done, 4)
            else
                for _, at in ipairs(GUIDES) do
                    art("wire", "disc.tga", STORM, ax + (bx - ax) * at, ay + (by - ay) * at, 2.6, 0.4, true, 0)
                end
            end
        end
    end

    if full then
        art("top", "glow.tga", WHITE, CELL_X, CELL_Y, 35.2, 0.8, true, 1)
        art("top", "bolt.tga", WHITE, CELL_X, CELL_Y, 22 + 2 * math.sin(time * 8), 1, true, 2)
    end
    return p
end

-- Drawn by the game --------------------------------------------------------------

local BUFF_IDS = { 408505, BUFF_ID }
local WINDOW = 200               -- wide enough for everything one layer draws
local AWAY = 5000                -- where unwanted pieces wait, outside every window

-- The game's art may not be touched in a fight, but what it is pinned to may be
-- moved. marks[k] is what the art for k stacks is pinned to.
local marks = {}
local breath                     -- holds the glows for five, to fade them
local marksFailed = false

local function mark(holder)
    local f = CreateFrame("Frame", nil, holder)
    f:SetSize(1, 1)
    f:SetPoint("CENTER", cross, "CENTER", CELL_X, CELL_Y)
    return f
end

local function makeMarks(holder, k)
    local p = plan(k, 0, 1)
    local m = { art = {}, links = {} }
    for i = 1, #p.art do m.art[i] = mark(holder) end
    for i = 1, #p.links do
        m.links[i] = {}
        for n = 0, ZAP do m.links[i][n] = mark(holder) end
    end
    marks[k] = m
end

local function place(f, x, y, size)
    f:SetPoint("CENTER", cross, "CENTER", x, y)
    if size then f:SetSize(size, size) end
end

-- Move the art for every count to where the resting art for that count would be.
local function moveMarks(now)
    local grow = clamp01((now - arrivedAt) / GROW)
    for k, m in ipairs(marks) do
        local p = plan(k, now, grow)
        for i, f in ipairs(m.art) do
            local a = p.art[i]
            place(f, a.on and a.x or AWAY, a.on and a.y or AWAY, a.size)
        end
        for i, points in ipairs(m.links) do
            local l = p.links[i]
            for n = 0, ZAP do
                place(points[n], zapPoint(n, l.ax, l.ay, l.bx, l.by, l.seed, l.jag))
            end
        end
    end
    breath:SetAlpha(breathing(now))
end

-- A bolt is a wide soft line with the jagged one inside it.
local GLOW_WIDTH, GLOW_ALPHA = 4.5, 0.35
local STROKES = { { 2.8, STORM, 0.3 }, { 1, WHITE, 1 } }

local function strokes(parent, links, described)
    local function stroke(from, to, color, alpha, width)
        local l = parent:CreateLine(nil, "ARTWORK")
        l:SetColorTexture(color[1], color[2], color[3], alpha)
        l:SetThickness(width)
        l:SetStartPoint("CENTER", from, 0, 0)
        l:SetEndPoint("CENTER", to, 0, 0)
    end
    for i, points in ipairs(links) do
        local width = described[i].width
        stroke(points[0], points[ZAP], ELEC, GLOW_ALPHA, width * GLOW_WIDTH)
        for n = 1, ZAP do
            for _, part in ipairs(STROKES) do
                stroke(points[n - 1], points[n], part[2], part[3], width * part[1])
            end
        end
    end
end

-- What each kind of layer draws. art(file, color, mark, alpha, sublevel) fills
-- the mark.
local function fillLayer(k, kind, art, bar, fill, level)
    local p, m = plan(k, 0, 1), marks[k]
    for i, a in ipairs(p.art) do
        if a.where == kind then art(a.file, a.color, m.art[i], a.alpha, a.sublevel) end
    end
    if kind == "wire" then maelstrom.clipped(bar, fill, level, m.links, p.links, "lightning " .. k) end
end

-- Lines cannot be masked, so theirs is a window that clips instead. A failure
-- here must not cost the rest of the layer.
function maelstrom.clipped(bar, fill, level, links, described, label)
    local ok, err = pcall(function()
        local clip = CreateFrame("Frame", nil, bar)
        clip:SetClipsChildren(true)
        clip:SetSize(WINDOW, WINDOW)
        clip:SetPoint("RIGHT", fill, "RIGHT")
        clip:SetFrameLevel(math.max(0, level - 1))
        local inside = CreateFrame("Frame", nil, clip)
        inside:SetAllPoints(clip)
        inside:SetFrameLevel(math.max(0, level - 1))
        strokes(inside, links, described)
    end)
    if not ok then note(label .. " failed: " .. tostring(err)) end
end

-- A layer for k shows while you have exactly k stacks. The game feeds the count to
-- a bar with one window's width per stack. The mask is one window wide and rides
-- the end of the fill, so it lies over the art at k and nowhere else.
-- The button is pinned to our own anchor, never to the container: the game sizes
-- the container round its buttons, which would leave neither with a place.
local function layer(holder, anchor, k, include, level, label, draw)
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
                draw(function(file, color, at, alpha, sublevel)
                    local t = bar:CreateTexture(nil, "ARTWORK", nil, sublevel)
                    t:SetTexture(MEDIA .. file)
                    t:SetVertexColor(color[1], color[2], color[3])
                    t:SetAllPoints(at)
                    t:SetAlpha(alpha)
                    t:AddMaskTexture(mask)
                    return t
                end, bar, fill, level)
                -- Never put a script on the bar: the game shows it by the secret
                -- count, and refuses to if the bar has any script handler.
                button:SetApplicationBar(bar, { maxApplications = MAX })
            end)
            if not ok then
                ns.containerError = tostring(err)
                note(label .. " " .. k .. " failed: " .. tostring(err))
                if geterrorhandler then geterrorhandler()(err) end
            end
        end,
    })
    container:SetUnit("player")
    container:UpdateAllAuras()
end
maelstrom.layer = layer

local function wiring(k, kind)
    return function(art, bar, fill, level) fillLayer(k, kind, art, bar, fill, level) end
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
        -- As when resting: the wiring under the circles, the bolt over them.
        local level = cross:GetFrameLevel()
        for k = 1, MAX do
            layer(k == MAX and breath or holder, anchor, k, include, math.max(0, level - 1), "haze", wiring(k, "haze"))
            layer(holder, anchor, k, include, level, "wire", wiring(k, "wire"))
        end
        layer(holder, anchor, MAX, include, level + 15, "top", wiring(MAX, "top"))
        if ns.procs then ns.procs.rebuild(include) end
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

-- For the proc widget: five stacks, as far as the addon can tell, and whether
-- the game is hiding the count.
function maelstrom.full() return count >= MAX end
function maelstrom.hidden() return hidden end
maelstrom.MAX, maelstrom.ZAP, maelstrom.zapPoint = MAX, ZAP, zapPoint

-- Showing it -----------------------------------------------------------------------

function maelstrom.try() demo = GetTime() end
function maelstrom.busy() return demo ~= nil end

-- The count, how far its newest link has run, and seconds since a cast.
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
    return n, clamp01((t - GAINS[n]) / GROW)
end

-- The same, and how much of it is left while it fades.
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
    if count > 0 then return count, clamp01((now - arrivedAt) / GROW) end
    local left = had > 0 and fade(now - changedAt, DROP) or 0
    if left > 0 then return had, 1, nil, left end
    return 0, 0
end

-- The cast throws the circles out, and they spring home.
local function recoil(q)
    local u = q - 0.12
    if u < 0 then return 0 end
    if u < 0.12 then return 9 * u / 0.12 end
    return 9 * math.exp(-7 * (u - 0.12)) * math.cos(13 * (u - 0.12))
end

-- Call once a frame. Returns how far each circle should move, or nil for none.
function maelstrom.step(testing)
    if not db then return nil end
    local n, grow, q, left = current(testing)
    theirs = handedOver() and not testing and not demo
    if engine then engine:SetAlpha(theirs and 1 or 0) end
    view = (n > 0 or q) and { n = n, grow = grow, q = q, left = left } or nil
    if hidden and not engine and not testing and not demo then view = nil end
    if not (view and view.q) then return nil end
    local d = recoil(view.q)
    for name, home in pairs(homes) do
        local o = offsets[name]
        o[1] = (home.x - CELL_X) / home.distance * d
        o[2] = (home.y - CELL_Y) / home.distance * d
    end
    return offsets
end

-- What is being drawn: the count, "spend" during the cast effect, or 0.
function maelstrom.showing()
    if not view then return 0 end
    return view.q and "spend" or view.n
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

-- The next free texture or line of one sort on a layer.
local function pooled(parent, key, make)
    local by = pools[parent]
    if not by then
        by, taken[parent] = {}, {}
        pools[parent] = by
    end
    local pool = by[key]
    if not pool then
        pool = {}
        by[key] = pool
    end
    local i = (taken[parent][key] or 0) + 1
    taken[parent][key] = i
    if not pool[i] then pool[i] = make() end
    return pool[i]
end

local function line(parent, ax, ay, bx, by, width, color, alpha)
    local l = pooled(parent, "line", function() return parent:CreateLine(nil, "ARTWORK") end)
    l:SetColorTexture(color[1], color[2], color[3], alpha)
    l:SetThickness(width)
    l:SetStartPoint("CENTER", cross, ax, ay)
    l:SetEndPoint("CENTER", cross, bx, by)
    l:Show()
end

local function zap(parent, alpha, width, ax, ay, bx, by, seed, jag)
    if alpha <= 0.02 then return end
    local px, py = ax, ay
    for i = 1, ZAP do
        local x, y = zapPoint(i, ax, ay, bx, by, seed, jag)
        for _, part in ipairs(STROKES) do
            line(parent, px, py, x, y, width * part[1], part[2], alpha * part[3])
        end
        px, py = x, y
    end
end

local function build()
    local level = cross:GetFrameLevel()
    local function frame(at)
        local f = CreateFrame("Frame", nil, cross)
        f:SetAllPoints(cross)
        f:SetFrameLevel(at)
        return f
    end
    base, top = frame(level), frame(level + 14)
    tex.glow = newTexture(base, "glow.tga", WHITE, "BACKGROUND")
    tex.flash = newTexture(top, "disc.tga", WHITE, "OVERLAY", 3)
    tex.wave = newTexture(top, "wave.tga", STORM, "BORDER")
end

local LAYER = { haze = "BACKGROUND", wire = "OVERLAY", top = "OVERLAY" }

-- left is how much of it there still is, 1 unless it is fading away.
local function drawWiring(n, grow, time, left)
    local p = plan(n, time, grow)
    local breath = n == MAX and breathing(time) or 1
    for _, a in ipairs(p.art) do
        if a.on then
            local parent = a.where == "top" and top or base
            local t = pooled(parent, a.file .. a.where .. a.sublevel, function()
                return newTexture(parent, a.file, a.color, LAYER[a.where], a.sublevel)
            end)
            put(t, a.x, a.y, a.size, a.alpha * left * (a.where == "haze" and breath or 1), a.color)
        end
    end
    for _, l in ipairs(p.links) do
        line(base, l.ax, l.ay, l.bx, l.by, l.width * GLOW_WIDTH, ELEC, GLOW_ALPHA * left)
        zap(base, left, l.width, l.ax, l.ay, l.bx, l.by, l.seed, l.jag)
    end
end

local function drawSpend(q)
    local u = q - 0.12
    if u < 0 then
        put(tex.glow, CELL_X, CELL_Y, FLASH * 4, q / 0.12)
        put(tex.flash, CELL_X, CELL_Y, FLASH * 2 * (1 - q * 3), 1)
        return
    end
    local alpha, beat = fade(u, 0.5), math.floor(q * 24)
    put(tex.glow, CELL_X, CELL_Y, 60 + 120 * u, fade(u, 0.25))
    put(tex.wave, CELL_X, CELL_Y, (FLASH + 100 * u) * 2 / 0.935, alpha)
    zap(top, fade(u, 0.35), 4.5, CELL_X, CELL_Y, 6, 62, beat, 16)
    for i, name in ipairs({ "earth", "fire", "water", "air", "shield" }) do
        local x, y = spot(name)
        zap(top, alpha * 0.8, 1.2, CELL_X, CELL_Y, x, y, beat + (i - 1) * 13, 7)
    end
end

function maelstrom.draw()
    if not cross then return end
    for parent, by in pairs(pools) do
        for key, pool in pairs(by) do
            for i = 1, taken[parent][key] or 0 do pool[i]:Hide() end
            taken[parent][key] = 0
        end
    end
    for _, t in pairs(tex) do t:Hide() end
    local now = GetTime()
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
    elseif not theirs or view.left then
        -- The game draws the stacks in a fight, but not the wiring fading away.
        drawWiring(view.n, view.grow, now, view.left or 1)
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
