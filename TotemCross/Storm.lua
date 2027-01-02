-- Stormstrike on the weapon circle: a ring sweeps round it while the spell cools
-- down and stays lit while it is ready. Becoming ready and casting it move the
-- whole display, in one of a few styles picked in the settings.
--
-- Distances here are in the display's own units, x right and y up.

local ADDON_NAME, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"
local WHITE_TEXTURE = "Interface\\Buttons\\WHITE8X8"

local SPELL = "Stormstrike"
local STORM, WHITE, DARK, BLACK = { 0.45, 0.85, 1 }, { 1, 1, 1 }, { 0.06, 0.06, 0.08 }, { 0, 0, 0 }
local RING = 36              -- size of the ring round the weapon
local CAST_LOCK = 0.6        -- after a cast, the game may still call it ready
local REAL_COOLDOWN = 2      -- shorter than this was only the global cooldown
local CAST_LENGTH = 1.2      -- the longest cast effect
local CARRY = 0.14           -- a cast takes over from the ready pose this fast
local DEMO_COOLDOWN, DEMO_READY = 3.5, 3

local storm = {}
ns.storm = storm

-- Style names, in the order the settings window lists them.
storm.READY = { { "conduit", "Conduit" }, { "thunderclap", "Thunderclap" },
    { "drums", "War drums" }, { "off", "Ring only" } }
storm.CAST = { { "conduit", "Conduit" }, { "thunderclap", "Thunderclap" },
    { "drums", "War drums" }, { "off", "None" } }
storm.DEFAULTS = { enabled = true, ready = "conduit", cast = "conduit", jolt = true }

local db
local cross, widgets         -- given by the core: { name, frame, x, y } each
local under, over            -- effect layers behind and in front of the circles
local mode                   -- "ready" or "cooling"; nil before the first reading
local modeAt, readyAt, castAt = 0, 0, nil
local lockedUntil = 0
local fed = false            -- whether the sweep has the current cooldown
local faked = false          -- whether it is showing a made-up one instead
local demo                   -- { kind, at }: playing from the settings window
local moved = false          -- whether any circle is away from its place

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

-- Small maths ----------------------------------------------------------------

local function clamp01(v) return v < 0 and 0 or v > 1 and 1 or v end
local function bump(q, len) return (q > 0 and q < len) and math.sin(math.pi * q / len) or 0 end
local function fade(q, len) return (q >= 0 and q < len) and 1 - q / len or 0 end
local function spring(q) return q < 0 and 0 or math.exp(-6 * q) * math.sin(17 * q) end
local function noise(a)
    local v = math.sin(a * 127.1) * 43758.5453
    return v - math.floor(v)
end

-- Drawing -------------------------------------------------------------------

local function newLayer(level)
    local frame = CreateFrame("Frame", nil, cross)
    frame:SetAllPoints(cross)
    frame:SetFrameLevel(level)
    return frame
end

local function newTexture(parent, file, color, layer, sublevel)
    local tex = parent:CreateTexture(nil, layer or "ARTWORK", nil, sublevel)
    tex:SetTexture(MEDIA .. file)
    tex:SetVertexColor(color[1], color[2], color[3])
    tex:Hide()
    return tex
end

-- A texture centred on a point of the display, or of one of its circles.
local function put(tex, anchor, x, y, size, alpha)
    if alpha <= 0.004 or size <= 0 then
        tex:Hide()
        return
    end
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", anchor, "CENTER", x, y)
    tex:SetSize(size, size)
    tex:SetAlpha(math.min(1, alpha))
    tex:Show()
end

-- Lightning is drawn with lines from a pool that is reused every frame.
local lines, used = {}, 0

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

-- A jagged bolt: a wide blue stroke with a thin white one inside.
local function zap(a, b, alpha, seed, width)
    if alpha <= 0.02 then return end
    width = width or 1.6
    local dx, dy = b[1] - a[1], b[2] - a[2]
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 1 then return end
    local px, py = a[1], a[2]
    for i = 1, 5 do
        local k = i / 5
        local jag = i < 5 and (noise(seed + i * 3.7) - 0.5) * 11 or 0
        local x, y = a[1] + dx * k - dy / length * jag, a[2] + dy * k + dx / length * jag
        line(px, py, x, y, width * 2.6, STORM, alpha * 0.35)
        line(px, py, x, y, width, WHITE, alpha)
        px, py = x, y
    end
end

local waves, glows, hammers = {}, {}, {}
local waveCount, glowCount = 0, 0

-- Centred on the weapon; radius is where the ring of light falls.
local function wave(at, radius, color, alpha)
    waveCount = waveCount + 1
    waves[waveCount] = waves[waveCount] or newTexture(under, "wave.tga", WHITE)
    waves[waveCount]:SetVertexColor(color[1], color[2], color[3])
    put(waves[waveCount], cross, at[1], at[2], radius * 2 / 0.935, alpha)
end

local function glow(at, radius, color, alpha)
    glowCount = glowCount + 1
    glows[glowCount] = glows[glowCount] or newTexture(under, "glow.tga", WHITE, "BACKGROUND")
    glows[glowCount]:SetVertexColor(color[1], color[2], color[3])
    put(glows[glowCount], cross, at[1], at[2], radius * 2, alpha)
end

-- side is -1 for the left hammer and 1 for the right.
local function hammer(side, x, y, angle, alpha)
    local parts = hammers[side]
    if not parts then
        parts = {
            newTexture(over, "hammeredge.tga", DARK, "ARTWORK", 0),
            newTexture(over, "hammerhaft.tga", STORM, "ARTWORK", 1),
            newTexture(over, "hammerhead.tga", WHITE, "ARTWORK", 2),
        }
        hammers[side] = parts
    end
    for _, tex in ipairs(parts) do
        put(tex, cross, x, y, 72, alpha)
        tex:SetRotation(angle)
    end
end

local function home(name)
    for _, w in ipairs(widgets) do
        if w.name == name then return w end
    end
end

local function at(name)
    local w = home(name)
    return { w.cx, w.cy }
end

-- Styles ----------------------------------------------------------------------

-- Each style says, for one circle at t seconds: push (away from the weapon),
-- size (1 is normal), lift (up), flash and rim (0 to 1). jolt is how hard the
-- display shakes, and draw adds what goes around the circles.

local CHAIN = { "weapon", "earth", "fire", "shield", "water", "air", "weapon" }
local ORDER = { earth = 0, fire = 1, shield = 2, water = 3, air = 4 }

local READY, CAST = {}, {}

READY.thunderclap = {
    jolt = function(t) return 1.6 * fade(t, 0.25) end,
    mod = function(w, t)
        if w.name == "weapon" then return { size = 1 + 0.45 * bump(t, 0.3), flash = fade(t, 0.3) } end
        local q = t - w.distance / 150
        return { push = 10 * bump(q, 0.38), size = 1 + 0.35 * bump(q, 0.38),
            flash = fade(q, 0.35), rim = q > 0 and 0.35 or 0 }
    end,
    draw = function(t)
        local k = t / 0.6
        if k < 1 then
            local c = at("weapon")
            glow(c, 75, STORM, (1 - k) * 0.8)
            wave(c, 20 + 85 * k, WHITE, (1 - k) * 0.9)
            wave(c, 14 + 70 * k, STORM, 1 - k)
        end
    end,
}

CAST.thunderclap = {
    jolt = function(t) return 3 * fade(t, 0.35) end,
    mod = function(w, t)
        if w.name == "weapon" then
            return { size = 1 - 0.3 * bump(t, 0.1) + 0.4 * bump(t - 0.1, 0.25), flash = fade(t - 0.08, 0.3) }
        end
        -- Sucked in, then thrown back to ring like a struck bell.
        local push = t < 0.1 and -12 * t / 0.1 or 14 * spring(t - 0.1) - 12 * fade(t - 0.1, 0.07)
        return { push = push, flash = 0.8 * fade(t - 0.1, 0.25) }
    end,
    draw = function(t)
        local k = (t - 0.1) / 0.45
        if k > 0 and k < 1 then
            local c = at("weapon")
            glow(c, 60, WHITE, (1 - k) * 0.7)
            wave(c, 18 + 75 * k, STORM, 1 - k)
        end
    end,
}

READY.conduit = {
    jolt = function(t) return 0.8 * fade(t, 0.5) end,
    mod = function(w, t)
        if w.name == "weapon" then return { size = 1 + 0.3 * bump(t, 0.3), flash = fade(t, 0.25) } end
        local order = ORDER[w.name]
        local q = t - 0.08 - order * 0.09
        return { size = 1 + 0.3 * bump(q, 0.25), flash = fade(q, 0.3),
            rim = q > 0 and 0.65 + 0.3 * math.sin(t * 7 + order) or 0 }
    end,
    draw = function(t)
        for i = 1, 6 do
            local q = t - (i - 1) * 0.09
            if q > 0 and q < 0.3 then
                zap(at(CHAIN[i]), at(CHAIN[i + 1]), 1 - q / 0.3, i * 11 + math.floor(q * 25))
            end
        end
        -- While it waits, a stray arc now and then.
        local beat = math.floor(t / 0.45)
        if t > 0.8 and t - beat * 0.45 < 0.14 then
            local i = math.floor(noise(beat + 2) * 6) + 1
            zap(at(CHAIN[i]), at(CHAIN[i + 1]), 0.75, beat * 7, 1)
        end
    end,
}

CAST.conduit = {
    jolt = function(t) return 2.6 * fade(t - 0.14, 0.3) end,
    mod = function(w, t)
        if w.name == "weapon" then
            return { size = 1 + 0.55 * bump(t - 0.12, 0.3), flash = fade(t - 0.12, 0.35) }
        end
        return { size = 1 - 0.3 * bump(t, 0.35), rim = fade(t, 0.14) }
    end,
    draw = function(t)
        local c = at("weapon")
        -- Every charge rushes back into the weapon.
        if t < 0.2 then
            local k = clamp01(t / 0.14) * 0.7
            for name, order in pairs(ORDER) do
                local p = at(name)
                zap({ p[1] + (c[1] - p[1]) * k, p[2] + (c[2] - p[2]) * k }, c,
                    1 - clamp01((t - 0.14) / 0.06), order * 5 + math.floor(t * 30), 2.2)
            end
        end
        local k = (t - 0.14) / 0.4
        if k > 0 and k < 1 then
            glow(c, 55, WHITE, (1 - k) * 0.8)
            wave(c, 20 + 55 * k, STORM, 1 - k)
        end
    end,
}

READY.drums = {
    jolt = function(t) return 2 * fade(t - 0.16, 0.25) end,
    mod = function(w, t)
        if w.name == "weapon" then
            return { size = 1 - 0.2 * bump(t, 0.16) + 0.35 * bump(t - 0.16, 0.3), flash = fade(t - 0.16, 0.3) }
        end
        -- Pulls tight, then springs open and stays that way.
        local push = t < 0.16 and -7 * math.sin(math.pi * t / 0.32)
            or 5 + 11 * spring(t - 0.16) - 12 * fade(t - 0.16, 0.08)
        return { push = push, rim = t > 0.16 and 0.5 + 0.25 * math.sin(t * 4) or 0,
            flash = 0.9 * fade(t - 0.16, 0.25) }
    end,
    draw = function(t)
        local k = (t - 0.16) / 0.5
        if k > 0 and k < 1 then
            local c = at("weapon")
            wave(c, 20 + 60 * k, STORM, 1 - k)
            for i = 0, 9 do
                local a = i * math.pi / 5 + 0.3
                local x, y = math.cos(a), math.sin(a)
                zap({ c[1] + x * 24, c[2] + y * 24 }, { c[1] + x * (30 + 38 * k), c[2] + y * (30 + 38 * k) },
                    (1 - k) * 0.9, i * 9, 1.2)
            end
        end
    end,
}

CAST.drums = {
    jolt = function(t) return 4.5 * fade(t - 0.14, 0.4) end,
    mod = function(w, t)
        local q = t - 0.14
        if w.name == "weapon" then return { size = 1 - 0.25 * bump(q, 0.2), flash = fade(q, 0.3) } end
        return { push = 20 * spring(q * 0.9), lift = -5 * bump(q, 0.3),
            size = 1 - 0.15 * bump(q, 0.2), flash = 0.7 * fade(q, 0.2) }
    end,
    draw = function(t)
        local c = at("weapon")
        local k = clamp01(t / 0.14)
        local alpha = 1 - clamp01((t - 0.3) / 0.2)
        if alpha > 0 then
            for side = -1, 1, 2 do
                local swing = side * (1.9 - 1.25 * k * k) * 0.6
                hammer(side, c[1] + side * (6 + 30 * (1 - k)), c[2] + 4 + 26 * (1 - k), -swing, alpha)
            end
        end
        local q = (t - 0.14) / 0.45
        if q > 0 and q < 1 then
            glow(c, 70, WHITE, (1 - q) * 0.85)
            wave(c, 12 + 80 * q, WHITE, (1 - q) * 0.8)
            for i = 0, 4 do
                zap(c, { c[1] + (i - 2) * 30, c[2] - (35 + 25 * q + noise(i) * 20) },
                    1 - q, i * 13 + math.floor(q * 14), 2)
            end
        end
    end,
}

-- Setting up ------------------------------------------------------------------

-- Rims sit the same small gap outside what they surround: a totem, the shield's
-- arcs, or the dot of an empty slot, whose flash is small to match.
local RIM, SHIELD_RIM, BARE_RIM = 29, 37, 13
local FLASH, SHIELD_FLASH, BARE_FLASH = 24, 22, 9

local ring = {}              -- the pieces round the weapon
local sweep                  -- the game's cooldown swipe, drawn as our ring

local function overlay(w)
    local frame = CreateFrame("Frame", nil, w.frame)
    frame:SetAllPoints(w.frame)
    frame:SetFrameLevel(cross:GetFrameLevel() + 12)
    w.flashSize = w.name == "weapon" and 30 or w.name == "shield" and SHIELD_FLASH or FLASH
    w.rimSize = w.name == "shield" and SHIELD_RIM or RIM
    w.glowTex = newTexture(frame, "glow.tga", STORM, "ARTWORK", 1)
    w.flashTex = newTexture(frame, "disc.tga", WHITE, "ARTWORK", 2)
    w.rimTex = newTexture(frame, "rim.tga", STORM, "ARTWORK", 3)
end

local function build()
    local level = cross:GetFrameLevel()
    under, over = newLayer(level), newLayer(level + 15)

    local weapon = home("weapon")
    local base = CreateFrame("Frame", nil, weapon.frame)
    base:SetAllPoints(weapon.frame)
    base:SetFrameLevel(level + 8)
    ring.track = newTexture(base, "sweep.tga", BLACK, "BACKGROUND")
    ring.bloom = newTexture(base, "bloom.tga", STORM, "BORDER")

    sweep = CreateFrame("Cooldown", nil, base, "CooldownFrameTemplate")
    sweep:ClearAllPoints()
    sweep:SetPoint("CENTER", weapon.frame, "CENTER")
    sweep:SetSize(RING, RING)
    sweep:SetSwipeTexture(MEDIA .. "sweep.tga")
    sweep:SetSwipeColor(STORM[1], STORM[2], STORM[3], 0.6)
    sweep:SetReverse(true) -- the ring grows as the cooldown runs
    sweep:SetDrawEdge(false)
    sweep:SetDrawBling(false)
    sweep:SetHideCountdownNumbers(true)
    sweep.noCooldownCount = true -- for countdown text addons
    sweep:Hide()

    local top = CreateFrame("Frame", nil, weapon.frame)
    top:SetAllPoints(weapon.frame)
    top:SetFrameLevel(level + 10)
    ring.lit = newTexture(top, "sweep.tga", STORM, "ARTWORK", 0)
    ring.glints = { newTexture(top, "glint.tga", WHITE, "ARTWORK", 1),
        newTexture(top, "glint.tga", WHITE, "ARTWORK", 1) }

    for _, w in ipairs(widgets) do
        local dx, dy = w.x - weapon.x, w.y - weapon.y
        w.distance = math.sqrt(dx * dx + dy * dy)
        w.dirX = w.distance > 0 and dx / w.distance or 0
        w.dirY = w.distance > 0 and dy / w.distance or 0
        w.cx, w.cy = w.x, w.y
        overlay(w)
    end
end

function storm.init(saved, frame, list)
    db = saved
    for key, value in pairs(storm.DEFAULTS) do
        if db[key] == nil then db[key] = value end
    end
    if not cross then
        cross, widgets = frame, list
        build()
    end
end

-- Reading the cooldown ----------------------------------------------------------

local function spellId()
    local info = C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(SPELL)
    if info and info.spellID and not isSecret(info.spellID) then return info.spellID end
    local id = db and db.id
    if id and (not IsPlayerSpell or IsPlayerSpell(id)) then return id end
end

local function setMode(new)
    if new == mode then return end
    local now = GetTime()
    if new == "ready" then
        -- Only a real cooldown ending is announced.
        local announce = mode == "cooling" and now - modeAt >= REAL_COOLDOWN
        readyAt = announce and now or now - 100
    else
        fed = false
    end
    mode, modeAt = new, now
end

-- The game draws the sweep from a handle we cannot read, so it works in combat.
local function feed(id)
    if not C_Spell.GetSpellCooldownDuration then return end
    local ok = pcall(function()
        sweep:SetCooldownFromDurationObject(C_Spell.GetSpellCooldownDuration(id, true), true)
    end)
    fed = ok
end

-- isOnGCD can only be trusted during the cooldown event; outside it, all that is
-- taken from the game is that a cooldown has ended.
function storm.read(inEvent)
    if not db or GetTime() < lockedUntil then return end
    local id = spellId()
    if not id then
        mode, fed = nil, false
        return
    end
    local info = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(id)
    if not info or isSecret(info) then return end
    local active, gcd = info.isActive, info.isOnGCD
    if isSecret(active) then return end
    if not active then
        setMode("ready")
    elseif inEvent then
        if isSecret(gcd) then return end
        setMode(gcd and "ready" or "cooling")
        if mode == "cooling" and not demo then feed(id) end
    elseif mode == nil then
        setMode("cooling")
    end
    if mode == "cooling" and not fed and not demo then feed(id) end
end

function storm.cast(id)
    if not db then return end
    db.id = id
    local now = GetTime()
    -- One strike can report more than once.
    if castAt and now - castAt < 1 then return end
    castAt = now
    mode, modeAt, fed = "cooling", now, false
    lockedUntil = now + CAST_LOCK
end

-- Known and off its cooldown, whether or not the ring is shown.
function storm.isReady()
    return db ~= nil and mode == "ready" and spellId() ~= nil
end

-- Showing it -----------------------------------------------------------------------

-- kind is "ready", "cast" or "both" (ready, then cast).
function storm.try(kind)
    demo = { kind = kind, at = GetTime() }
    faked = false
end

function storm.busy()
    return demo ~= nil
end

-- What to draw now: nil for nothing, else ready and the seconds since each event.
local function view(testing)
    local now = GetTime()
    if demo then
        local t, kind = now - demo.at, demo.kind
        if kind == "ready" and t < DEMO_READY then return true, t end
        if kind == "cast" and t < CAST_LENGTH then return false, nil, t end
        if kind == "both" then
            if t < 2 then return true, t end
            if t < 2 + CAST_LENGTH then return false, nil, t - 2 end
        end
        demo = nil
    end
    if testing then
        local t = now % (DEMO_COOLDOWN + DEMO_READY)
        if t >= DEMO_COOLDOWN then return true, t - DEMO_COOLDOWN end
        return false, nil, t, true
    end
    if not db.enabled or not spellId() or mode == nil then return nil end
    local since = castAt and now - castAt
    if since and since >= CAST_LENGTH then since = nil end
    return mode == "ready", mode == "ready" and now - readyAt or nil, since
end

local function drawRing(ready, readyFor, demoSweep)
    local weapon = home("weapon").frame
    put(ring.track, weapon, 0, 0, RING, ready == false and 0.45 or 0)
    if demo or demoSweep then
        if ready == false and not faked then
            sweep:SetCooldown(GetTime(), DEMO_COOLDOWN)
            faked = true
        elseif ready ~= false then
            faked = false
        end
        fed = false -- so the real cooldown is put back afterwards
    else
        faked = false
    end
    if ready == false then sweep:Show() else sweep:Hide() end
    local breathe = ready and 0.5 + 0.5 * math.sin(readyFor * 4) or 0
    put(ring.bloom, weapon, 0, 0, RING * 1.08, ready and 0.45 + 0.4 * breathe or 0)
    put(ring.lit, weapon, 0, 0, RING, ready and 1 or 0)
    for i, glint in ipairs(ring.glints) do
        put(glint, weapon, 0, 0, RING, ready and 0.9 or 0)
        if ready then glint:SetRotation(-2 * math.pi * ((readyFor * 0.8 + (i - 1) * 0.5) % 1)) end
    end
end

-- A circle holding the game's aura display can be locked in combat; leave it be.
local function movable(frame)
    if not InCombatLockdown() or not frame.IsProtected then return true end
    return not frame:IsProtected()
end

local function place(w, dx, dy, size)
    if not movable(w.frame) then
        storm.locked = w.name
        return
    end
    w.frame:SetScale(size)
    w.frame:ClearAllPoints()
    -- Offsets are measured in the circle's own scale.
    w.frame:SetPoint("CENTER", cross, "CENTER", (w.x + dx) / size, (w.y + dy) / size)
    w.cx, w.cy = w.x + dx, w.y + dy
end

-- Where a circle's middle is now, from the middle of the display.
function storm.where(name)
    for _, w in ipairs(widgets) do
        if w.name == name then return w.cx or w.x, w.cy or w.y end
    end
    return 0, 0
end

local NOTHING = {}

-- shove moves circles on top of the styles: name -> { x, y, size }, or nil.
-- size is optional.
function storm.update(testing, shove)
    if not cross then return end
    local ready, readyFor, castFor, demoSweep = view(testing)
    storm.state = ready == nil and "absent" or ready and "ready" or "cooling"
    -- Nothing of Stormstrike shows out of combat, except while being set up.
    if not (InCombatLockdown() or demo or testing or ns.preview) then
        ready, readyFor, castFor = nil, nil, nil
    end
    for i = 1, used do lines[i]:Hide() end
    used = 0
    for i = 1, waveCount do waves[i]:Hide() end
    for i = 1, glowCount do glows[i]:Hide() end
    waveCount, glowCount = 0, 0
    for _, parts in pairs(hammers) do
        for _, tex in ipairs(parts) do tex:Hide() end
    end
    drawRing(ready, readyFor, demoSweep)

    local readyStyle = ready and READY[db.ready]
    local castStyle = castFor and CAST[db.cast]
    -- The pose the ready style would have settled into, handed over to the cast.
    local carry = castStyle and castFor < CARRY and READY[db.ready]
    local jolt = 0
    if db.jolt then
        if readyStyle then jolt = readyStyle.jolt(readyFor) end
        if castStyle then jolt = castStyle.jolt(castFor) end
    end
    local shakeX, shakeY = math.sin(GetTime() * 95) * jolt, math.cos(GetTime() * 83) * jolt

    local active = readyStyle or castStyle
    if active or moved or shove then
        for _, w in ipairs(widgets) do
            local m = readyStyle and readyStyle.mod(w, readyFor)
                or castStyle and castStyle.mod(w, castFor) or NOTHING
            local push, rim = m.push or 0, m.rim or 0
            if carry then
                local left, held = 1 - castFor / CARRY, carry.mod(w, 10)
                push = push + (held.push or 0) * left
                rim = math.max(rim, (held.rim or 0) * left)
            end
            local size, flash = m.size or 1, m.flash or 0
            local extra = shove and shove[w.name]
            size = size * (extra and extra[3] or 1)
            place(w, w.dirX * push + shakeX + (extra and extra[1] or 0),
                w.dirY * push + (m.lift or 0) + shakeY + (extra and extra[2] or 0), size)
            local empty = w.frame.state == "bare"
            local flashSize = empty and BARE_FLASH or w.flashSize
            put(w.glowTex, w.frame, 0, 0, flashSize * 2.1, flash * 0.8)
            put(w.flashTex, w.frame, 0, 0, flashSize, flash * 0.85)
            put(w.rimTex, w.frame, 0, 0, empty and BARE_RIM or w.rimSize, w.name == "weapon" and 0 or rim)
        end
        moved = (active or shove) and true or false
    end
    if readyStyle then readyStyle.draw(readyFor) end
    if castStyle then castStyle.draw(castFor) end
end

function storm.describe()
    local id = spellId()
    local info = id and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(id)
    local function show(value)
        if isSecret(value) then return "hidden" end
        return tostring(value)
    end
    return ("Stormstrike: id=%s, active=%s gcd=%s | addon shows %s (ready %s, cast %s)%s"):format(
        show(id), show(info and info.isActive), show(info and info.isOnGCD), tostring(storm.state),
        db.ready, db.cast, storm.locked and (", could not move " .. storm.locked .. " in combat") or "")
end
