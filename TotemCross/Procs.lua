-- Two widgets of their own, away from the cross: Maelstrom Weapon at five on the
-- left and Stormstrike ready on the right. Each is a short arc that draws itself
-- upward to an icon. They show only in combat, and burst when used: Lightning
-- Bolt for Maelstrom, Stormstrike for Stormstrike. ProcsOptions.lua sets them.
--
-- In a fight the game hides the Maelstrom stacks, so its own aura display shows
-- that widget, built as the wiring in Maelstrom.lua is. The followed count only
-- times the arrival and the burst.
--
-- Distances are in the widget's own units from its icon, x right and y up. side
-- is -1 for the left-hand widget and 1 for the right, and mirrors the shape.

local ADDON_NAME, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

local WHITE, ELEC = { 1, 1, 1 }, { 0.2, 0.55, 0.9 }
local STEPS = 8              -- pictures of the arc drawing itself
local DRAW = 0.35            -- seconds it takes
local BURST = 0.55           -- length of the effect when used
local LEAVE = 0.25           -- and of the fade when it goes unused
local LOCK = 0.6             -- after a use, the game may still call it there
local TOGETHER = 0.6         -- a cast counts if the widget was lit this recently
local RESTING = 100          -- "arrived long ago"
local AWAY = 5000            -- where unwanted pieces wait, outside every window
local ARC_X, ARC_Y, ARC_SIZE = 10, -27, 64
local CENTRE_X, CENTRE_Y, RADIUS = 70, -2, 70
local TAU = 2 * math.pi
local TEST_CYCLE, TEST_USE = 4, 3
local DEMO_USE, DEMO_END = 2, 2.8

local procs = {}
ns.procs = procs

procs.COLORS = {
    { "cyan", "Cyan", { 0.45, 0.85, 1 } }, { "blue", "Blue", { 0.45, 0.62, 1 } },
    { "gold", "Gold", { 1, 0.82, 0.35 } }, { "white", "White", { 1, 1, 1 } },
    { "green", "Green", { 0.45, 1, 0.5 } }, { "red", "Red", { 1, 0.3, 0.25 } },
    { "purple", "Purple", { 0.75, 0.5, 1 } },
}
-- x and y are from the middle of the screen. A color is a name above, or {r,g,b}.
procs.DEFAULTS = {
    maelstrom = { enabled = true, burst = true, x = -90, y = 0, scale = 100, alpha = 100,
        arc = "cyan", icon = "white" },
    strike = { enabled = true, burst = true, x = 90, y = 0, scale = 100, alpha = 100,
        arc = "gold", icon = "gold" },
}

local KINDS = {
    { key = "maelstrom", side = -1, spell = "Lightning Bolt", file = "bolt.tga", size = 24, glow = 36, spark = true },
    { key = "strike", side = 1, spell = "Stormstrike", file = "brand.tga", size = 32, glow = 42 },
}

local db, cross
local widgets = {}           -- key -> widget
local engine                 -- the game's drawing of the Maelstrom widget
local editing, dragging = false, false
local placePending = false
local configuring = false    -- the widgets' settings window is open

local function clamp01(v) return v < 0 and 0 or v > 1 and 1 or v end
local function fade(q, len) return (q >= 0 and q < len) and 1 - q / len or 0 end
local function out(q) return 1 - (1 - clamp01(q)) ^ 3 end
local function back(q)
    q = clamp01(q) - 1
    return 1 + 2.7 * q * q * q + 1.7 * q * q
end

function procs.color(value)
    if type(value) == "table" then return value end
    for _, c in ipairs(procs.COLORS) do
        if c[1] == value then return c[3] end
    end
    return WHITE
end

-- The arc ---------------------------------------------------------------------

-- The point a way along the arc, 0 its lower end and 1 under the icon.
local function onArc(side, along)
    local turn = side < 0 and 0.625 + 0.125 * along or 0.375 - 0.125 * along
    return -side * CENTRE_X + math.sin(turn * TAU) * RADIUS, CENTRE_Y + math.cos(turn * TAU) * RADIUS
end

-- What a widget is made of, arrived a seconds ago. Used both for our own drawing
-- and for the game's, so that the two are the same. The pieces are always the
-- same ones in the same order; one not wanted just now is off. alpha never
-- changes, since the game's art cannot be touched in a fight.
local function plan(w, a, time)
    local p = w.plan
    local n, side = 0, w.kind.side
    local function piece(file, role, x, y, size, alpha, on, sublevel, rot)
        n = n + 1
        local q = p[n]
        if not q then
            q = {}
            p[n] = q
        end
        q.file, q.role, q.x, q.y, q.size, q.alpha = file, role, x, y, size, alpha
        q.on, q.sublevel, q.rot = on, sublevel, rot or 0
    end
    local step = a > 0 and math.max(1, math.ceil(out(a / DRAW) * STEPS - 1e-6)) or 0
    for k = 1, STEPS do
        piece("parc" .. k .. ".tga", "arc", -side * ARC_X, ARC_Y, ARC_SIZE, 1, k == step, 1)
        piece("parcin" .. k .. ".tga", "white", -side * ARC_X, ARC_Y, ARC_SIZE, 0.7, k == step, 2)
    end
    local breathe = 1 + 0.06 * math.sin(time * 5)
    local kind = w.kind
    if kind.spark then
        local k = back((a - 0.25) / 0.25)
        piece("glow.tga", "arc", 0, 0, kind.glow * breathe, 0.8, a > 0.25, 0)
        piece(kind.file, "icon", 0, 0, math.max(1, kind.size * k), 1, a > 0.25, 3)
    else
        -- The mark is stamped: it comes in large and turning.
        local k = out((a - 0.2) / 0.16)
        local size = kind.size * (2.4 - 1.4 * k)
        piece("glow.tga", "arc", 0, 0, kind.glow * breathe, 0.8, a > 0.2, 0)
        piece(kind.file, "icon", 0, 0, size, 1, a > 0.2, 3, (1 - k) * 2.2)
        piece("wave.tga", "white", 0, 0, (12 + 30 * clamp01((a - 0.36) / 0.3)) * 2, fade(a - 0.36, 0.3),
            a > 0.36 and a < 0.66, 4)
    end
    -- Current running up the arc.
    local l = p.link
    if kind.spark then
        local u = (time * 1.3) % 1
        l.on = a > DRAW
        l.ax, l.ay = onArc(side, math.max(0, u - 0.28))
        l.bx, l.by = onArc(side, u)
        l.seed, l.jag, l.width = math.floor(time * 18), 8, 1.2
    end
    return p
end

-- Drawn by us -------------------------------------------------------------------

local function pooled(w, key, make)
    local pool = w.pools[key]
    if not pool then
        pool = { used = 0 }
        w.pools[key] = pool
    end
    pool.used = pool.used + 1
    if not pool[pool.used] then pool[pool.used] = make() end
    return pool[pool.used]
end

local function clear(w)
    for _, pool in pairs(w.pools) do
        for i = 1, pool.used do pool[i]:Hide() end
        pool.used = 0
    end
end

local function put(w, file, color, x, y, size, alpha, sublevel, rot)
    if alpha <= 0.004 or size <= 0 then return end
    local t = pooled(w, file .. sublevel, function()
        local tex = w.frame:CreateTexture(nil, "ARTWORK", nil, sublevel)
        tex:SetTexture(MEDIA .. file)
        -- The arc is drawn for the left; the right one is its mirror image.
        if w.kind.side > 0 and file:find("^parc") then tex:SetTexCoord(1, 0, 0, 1) end
        return tex
    end)
    t:SetVertexColor(color[1], color[2], color[3])
    t:ClearAllPoints()
    t:SetPoint("CENTER", w.frame, "CENTER", x, y)
    t:SetSize(size, size)
    t:SetAlpha(math.min(1, alpha))
    t:SetRotation(rot or 0)
    t:Show()
end

local function line(w, ax, ay, bx, by, width, color, alpha)
    local l = pooled(w, "line", function() return w.frame:CreateLine(nil, "OVERLAY") end)
    l:SetColorTexture(color[1], color[2], color[3], alpha)
    l:SetThickness(width)
    l:SetStartPoint("CENTER", w.frame, ax, ay)
    l:SetEndPoint("CENTER", w.frame, bx, by)
    l:Show()
end

-- A jagged bolt: a wide blue stroke with a thin white one inside.
local function zap(w, alpha, width, ax, ay, bx, by, seed, jag)
    if alpha <= 0.02 then return end
    local px, py = ax, ay
    for i = 1, ns.maelstrom.ZAP do
        local x, y = ns.maelstrom.zapPoint(i, ax, ay, bx, by, seed, jag)
        line(w, px, py, x, y, width * 2.8, ELEC, alpha * 0.35)
        line(w, px, py, x, y, width, WHITE, alpha)
        px, py = x, y
    end
end

local function colorFor(w, role)
    if role == "white" then return WHITE end
    return procs.color(w.db[role])
end

local function drawResting(w, a, time, left)
    local p = plan(w, a, time)
    for _, q in ipairs(p) do
        if q.on then
            local color = colorFor(w, q.role)
            -- The stamp lands white.
            if q.role == "icon" and not w.kind.spark and a < 0.4 then color = WHITE end
            put(w, q.file, color, q.x, q.y, q.size, q.alpha * left, q.sublevel, q.rot)
        end
    end
    local l = p.link
    if l and l.on then zap(w, left, l.width, l.ax, l.ay, l.bx, l.by, l.seed, l.jag) end
end

-- f is the seconds since it was used.
local function drawBurst(w, f)
    local kind, side = w.kind, w.kind.side
    local arc, icon = procs.color(w.db.arc), procs.color(w.db.icon)
    local push = side * 14 * out(f / 0.3)
    put(w, "parc" .. STEPS .. ".tga", arc, -side * ARC_X + push, ARC_Y, ARC_SIZE, fade(f, 0.45), 1)
    if kind.spark then
        put(w, "glow.tga", WHITE, 0, 0, 80, fade(f, 0.25), 0)
        put(w, kind.file, icon, 0, 0, kind.size * (1 + 2 * out(f / 0.25)), fade(f, 0.3), 3)
        -- Loosed toward the middle of the screen, the arc's ends following it.
        zap(w, fade(f, 0.35), 3, 0, 0, -side * 95 * out(f / 0.12), -6, math.floor(f * 28), 18)
        for i = 0, 1 do
            local x, y = onArc(side, i)
            zap(w, fade(f, 0.3), 1.6, x + push, y, -side * 55, 0, math.floor(f * 22) + i * 40, 16)
        end
    else
        put(w, "glow.tga", WHITE, 0, 0, 96, fade(f, 0.22), 0)
        put(w, kind.file, f < 0.12 and WHITE or icon, 0, 0, kind.size * (1.1 + 1.1 * out(f / 0.4)),
            fade(f, 0.45), 3, -f * 4.5)
        put(w, "wave.tga", arc, 0, 0, (10 + 52 * out(f / 0.35)) * 2, fade(f, 0.35), 4)
        for i = 0, 5 do
            local g = i * TAU / 6 + 0.3
            local far = 18 + 34 * out(f / 0.12)
            zap(w, fade(f, 0.4), 1.5, math.cos(g) * 10, math.sin(g) * 10, math.cos(g) * far,
                math.sin(g) * far, i * 17 + math.floor(f * 22), 11)
        end
    end
end

-- Drawn by the game ----------------------------------------------------------------

local function place(f, x, y, size)
    local w = widgets.maelstrom
    f:SetPoint("CENTER", w.frame, "CENTER", x, y)
    if size then f:SetSize(size, size) end
end

local function moveMarks(a, time)
    local p = plan(widgets.maelstrom, a, time)
    for i, q in ipairs(p) do
        place(engine.art[i], q.on and q.x or AWAY, q.on and q.y or AWAY, q.size)
    end
    local l = p.link
    for n = 0, ns.maelstrom.ZAP do
        local x, y = ns.maelstrom.zapPoint(n, l.ax, l.ay, l.bx, l.by, l.seed, l.jag)
        place(engine.points[n], l.on and x or AWAY, l.on and y or AWAY)
    end
end

-- Recolors the game's art, which may only be done out of combat.
local function recolor()
    if not engine or InCombatLockdown() then return end
    for _, item in ipairs(engine.textures) do
        local color = colorFor(widgets.maelstrom, item.role)
        pcall(item.tex.SetVertexColor, item.tex, color[1], color[2], color[3])
    end
end

-- Called by Maelstrom.lua whenever it makes its own display, out of combat.
function procs.rebuild(include)
    local w = widgets.maelstrom
    if not w then return end
    if engine then engine.holder:Hide() end
    engine = nil
    local ok, err = pcall(function()
        local holder = CreateFrame("Frame", nil, w.frame)
        holder:SetAllPoints(w.frame)
        holder:SetAlpha(0)
        local function mark()
            local f = CreateFrame("Frame", nil, holder)
            f:SetSize(1, 1)
            f:SetPoint("CENTER", w.frame, "CENTER")
            return f
        end
        local built = { holder = holder, art = {}, points = {}, textures = {} }
        local p = plan(w, RESTING, 0)
        for i = 1, #p do built.art[i] = mark() end
        for n = 0, ns.maelstrom.ZAP do built.points[n] = mark() end
        engine = built
        moveMarks(RESTING, GetTime())
        local anchor = mark()
        ns.maelstrom.layer(holder, anchor, ns.maelstrom.MAX, include, w.frame:GetFrameLevel() + 1, "widget",
            function(art, bar, fill, level)
                for i, q in ipairs(p) do
                    local tex = art(q.file, colorFor(w, q.role), built.art[i], q.alpha, q.sublevel)
                    built.textures[#built.textures + 1] = { tex = tex, role = q.role }
                end
                ns.maelstrom.clipped(bar, fill, level + 2, { built.points }, { p.link }, "widget lightning")
            end)
    end)
    if not ok then
        engine = nil
        ns.containerError = tostring(err)
    end
end

-- Placing them ----------------------------------------------------------------

function procs.apply()
    if not db then return end
    if InCombatLockdown() then
        placePending = true
        return
    end
    placePending = false
    for _, w in pairs(widgets) do
        local scale = w.db.scale / 100
        w.frame:SetScale(scale)
        w.frame:ClearAllPoints()
        w.frame:SetPoint("CENTER", UIParent, "CENTER", w.db.x / scale, w.db.y / scale)
        w.frame:SetAlpha(w.db.alpha / 100)
    end
    recolor()
end

function procs.reset(key)
    for name, value in pairs(procs.DEFAULTS[key]) do db[key][name] = value end
    procs.apply()
end

local function dragged(w)
    w.frame:StopMovingOrSizing()
    local x, y = w.frame:GetCenter()
    local cx, cy = UIParent:GetCenter()
    local scale = w.db.scale / 100
    w.db.x, w.db.y = math.floor(x * scale - cx + 0.5), math.floor(y * scale - cy + 0.5)
    procs.apply()
    if procs.moved then procs.moved() end
end

function procs.init(saved, frame)
    db = saved
    for key, defaults in pairs(procs.DEFAULTS) do
        db[key] = db[key] or {}
        for name, value in pairs(defaults) do
            if db[key][name] == nil then db[key][name] = value end
        end
    end
    if cross then return end
    cross = frame
    for _, kind in ipairs(KINDS) do
        local f = CreateFrame("Frame", "TotemCrossProc" .. kind.key, UIParent)
        f:SetSize(48, 48)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:EnableMouse(false)
        local w = { kind = kind, db = db[kind.key], frame = f, pools = {}, plan = {},
            lastLit = -100, lockedUntil = 0 }
        if kind.spark then w.plan.link = {} end
        f:SetScript("OnDragStart", function() if not InCombatLockdown() then f:StartMoving() end end)
        f:SetScript("OnDragStop", function() dragged(w) end)
        widgets[kind.key] = w
    end
    procs.apply()
end

-- Showing them ------------------------------------------------------------------

function procs.settings(key) return db and db[key] end
function procs.try(key) widgets[key].demo = GetTime() end
function procs.configure(on) configuring = on end

local function ready(w)
    if w.kind.spark then return ns.maelstrom.full() end
    return ns.storm.isReady()
end

function procs.cast(name)
    if not db then return end
    local now = GetTime()
    for _, w in pairs(widgets) do
        if name == w.kind.spell and w.db.enabled and now - w.lastLit < TOGETHER then
            w.usedAt = w.db.burst and now or nil
            w.since, w.leftAt, w.lastLit = nil, nil, -100
            w.lockedUntil = now + LOCK
        end
    end
end

local function update(w, now, testing)
    clear(w)
    local fighting = InCombatLockdown()
    -- A made-up cycle, for /tc test and the settings window's Play.
    local a, f, fake
    if w.demo then
        local t = now - w.demo
        if t < DEMO_END then
            fake = true
            if t < DEMO_USE then a = t elseif t - DEMO_USE < BURST then f = t - DEMO_USE end
        else
            w.demo = nil
        end
    end
    if not fake and testing then
        local t = now % TEST_CYCLE
        fake = true
        if t < TEST_USE then a = t elseif t - TEST_USE < BURST then f = t - TEST_USE end
    end
    -- Being set up: there to be seen and dragged.
    if not fake and editing and not fighting then
        fake = true
        w.editSince = w.editSince or now
        a = now - w.editSince
    elseif not editing then
        w.editSince = nil
    end

    local theirs = w.kind.spark and engine and not fake and (fighting or ns.maelstrom.hidden())
    if not fake then
        local lit = fighting and w.db.enabled and now >= w.lockedUntil and ready(w)
        if lit then
            w.since, w.lastLit, w.leftAt = w.since or now, now, nil
            a = now - w.since
        elseif w.since then
            w.since, w.leftAt = nil, fighting and now or nil
        end
        if w.usedAt then
            if now - w.usedAt < BURST then f = now - w.usedAt else w.usedAt = nil end
        end
    end

    if w.kind.spark and engine then
        engine.holder:SetAlpha(theirs and fighting and w.db.enabled and (a and clamp01(a / 0.1) or 1) or 0)
        -- Moved even while unlit: the game may know of five before we do.
        if theirs then moveMarks(a or RESTING, now) end
    end
    if f then
        drawBurst(w, f)
    elseif a then
        if not theirs then drawResting(w, a, now, 1) end
        w.lastA = a
    elseif w.leftAt then
        if now - w.leftAt < LEAVE and not theirs then
            drawResting(w, w.lastA or RESTING, now, fade(now - w.leftAt, LEAVE))
        else
            w.leftAt = nil
        end
    end
end

-- Call once a frame.
function procs.update(testing, unlocked)
    if not db then return end
    local now = GetTime()
    editing = unlocked or configuring
    if not InCombatLockdown() then
        if placePending then procs.apply() end
        for _, w in pairs(widgets) do
            -- cross is hidden for anyone who is not a shaman.
            w.frame:SetShown(cross:IsShown() or editing)
        end
        if dragging ~= editing then
            dragging = editing
            for _, w in pairs(widgets) do w.frame:EnableMouse(editing) end
        end
    end
    for _, w in pairs(widgets) do update(w, now, testing) end
end

-- "used", "lit" or nil, for the tests and /tc debug.
function procs.state(key)
    local w = widgets[key]
    if w.usedAt then return "used" end
    return w.since and "lit" or nil
end
