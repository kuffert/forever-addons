-- Shocks. In combat, while they are off cooldown, the totem circles step out from
-- the weapon circle one after another and pulse. Casting one sends the circle of
-- its element into the middle, where it bursts in that color, while the others
-- go home. Earth Shock is Earth's circle, Flame Shock Fire's, Frost Shock
-- Water's.
--
-- Distances are in the display's own units, x right and y up.

local ADDON_NAME, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

local SPELLS = { ["Earth Shock"] = "earth", ["Flame Shock"] = "fire", ["Frost Shock"] = "water" }
local ELEMENTS = {
    earth = { color = { 0.55, 0.85, 0.25 }, circle = { 0.55, 0.80, 0.25 }, symbol = "rock.tga" },
    fire = { color = { 1.00, 0.45, 0.10 }, circle = { 1.00, 0.32, 0.12 }, symbol = "flame.tga" },
    water = { color = { 0.45, 0.75, 1.00 }, circle = { 0.20, 0.55, 1.00 }, symbol = "drop.tga" },
}
local ORDER = { "earth", "fire", "water", "air" } -- the order they step out in
local WHITE, DARK, BLACK = { 1, 1, 1 }, { 0.06, 0.06, 0.08 }, { 0, 0, 0 }
local DOT = 22
local PUSH = 10              -- how far out a ready circle stands
local STEP = 0.11            -- between one circle leaving and the next
local HOME = 0.25            -- going home with no cast
local HIT = 0.17             -- from the cast to the strike on the middle
local LEAVE = 0.42           -- when the striking circle starts home
local BACK = 0.72            -- and when it is there
local LENGTH = 0.9           -- of the whole cast effect
local DEMO_CAST, DEMO_END = 1.8, 3.2
local TEST_CYCLE, TEST_CAST = 4, 2.6

local shocks = {}
ns.shocks = shocks
shocks.DEFAULTS = { enabled = true }

local db, cross, weapon
local cooldown = ns.newCooldown({ "Earth Shock", "Flame Shock", "Frost Shock" })
local homes, circles = {}, {} -- name -> { x, y }, and the circles' frames
local moves, combined = {}, {}
local under, over
local outAt                  -- when the circles began to step out, or nil
local homeAt                 -- when they began to go home with no cast
local reach = {}             -- name -> how far out each circle is now
local left = {}              -- and how far it was when it turned back
local cast                   -- { element, at }
local view                   -- seconds into the cast effect, for draw
local hidden                 -- the circle standing aside for its striking copy
local demo, demoCasts, demoCast = nil, 0, false
local testCast

local function clamp01(v) return v < 0 and 0 or v > 1 and 1 or v end
local function ease(q) return 1 - (1 - clamp01(q)) ^ 3 end
local function bump(q, len) return (q > 0 and q < len) and math.sin(math.pi * q / len) or 0 end
local function fade(q, len) return (q >= 0 and q < len) and 1 - q / len or 0 end
local function spring(q) return q <= 0 and 0 or 1 - math.exp(-6 * q) * math.cos(15 * q) end

-- Drawing -------------------------------------------------------------------

local pools, taken = {}, {}
local lines, used = {}, 0

-- A texture from a pool, centred on a point of the display.
local function put(parent, file, color, sublevel, x, y, size, alpha, turn)
    if alpha <= 0.004 or size <= 0 then return end
    local key = (parent == under and "under " or "over ") .. file .. sublevel
    local pool = pools[key]
    if not pool then
        pool = {}
        pools[key] = pool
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
    t:SetPoint("CENTER", cross, "CENTER", x, y)
    t:SetSize(size, size)
    t:SetAlpha(math.min(1, alpha))
    t:SetRotation(turn or 0)
    t:Show()
end

local function line(ax, ay, bx, by, width, color, alpha)
    if alpha <= 0.02 or width <= 0 then return end
    used = used + 1
    local l = lines[used]
    if not l then
        l = over:CreateLine(nil, "OVERLAY")
        lines[used] = l
    end
    l:SetColorTexture(color[1], color[2], color[3], math.min(1, alpha))
    l:SetThickness(width)
    l:SetStartPoint("CENTER", cross, ax, ay)
    l:SetEndPoint("CENTER", cross, bx, by)
    l:Show()
end

-- State ----------------------------------------------------------------------

function shocks.init(saved, frame, list, frames)
    db = saved
    for key, value in pairs(shocks.DEFAULTS) do
        if db[key] == nil then db[key] = value end
    end
    if cross then return end
    cross, circles = frame, frames
    for _, w in ipairs(list) do
        homes[w.name] = w
        moves[w.name], combined[w.name] = { 0, 0, 1 }, { 0, 0, 1 }
    end
    weapon = homes.weapon
    local level = cross:GetFrameLevel()
    under = CreateFrame("Frame", nil, cross)
    under:SetAllPoints(cross)
    under:SetFrameLevel(level)
    over = CreateFrame("Frame", nil, cross)
    over:SetAllPoints(cross)
    over:SetFrameLevel(level + 19)
end

function shocks.read(inEvent)
    if db then cooldown.read(inEvent) end
end

local function strike(element)
    for _, name in ipairs(ORDER) do left[name] = reach[name] or 0 end
    cast = { element = element, at = GetTime() }
    outAt, homeAt = nil, nil
end

-- True if the cast was a shock.
function shocks.cast(id, name)
    local element = SPELLS[name]
    if not db or not element then return false end
    cooldown.cast(id)
    if db.enabled then strike(element) end
    return true
end

-- Steps out, then casts the next shock in turn.
function shocks.try()
    demo, demoCast = GetTime(), false
    demoCasts = demoCasts % 3 + 1
    outAt, cast = nil, nil
end

function shocks.busy()
    return demo ~= nil
end

-- "out", "cast" or "home".
function shocks.state()
    return cast and "cast" or outAt and "out" or "home"
end

local function direction(name)
    local dx, dy = homes[name].x - weapon.x, homes[name].y - weapon.y
    local d = math.sqrt(dx * dx + dy * dy)
    return dx / d, dy / d
end

-- Whether the circles should be standing out.
local function wanted(testing, now)
    if demo then
        local t = now - demo
        if t >= DEMO_END then
            demo = nil
        else
            if t >= DEMO_CAST and not demoCast then
                demoCast = true
                strike(ORDER[demoCasts])
            end
            return t < DEMO_CAST
        end
    end
    if testing then
        local t = now % TEST_CYCLE
        local round = math.floor(now / TEST_CYCLE)
        if t >= TEST_CAST and testCast ~= round then
            testCast = round
            strike(ORDER[round % 3 + 1])
        end
        return t >= 0.5 and t < TEST_CAST
    end
    return db.enabled and InCombatLockdown() and cooldown.ready() or false
end

local function setHidden(name)
    if name == hidden then return end
    if hidden then circles[hidden]:SetAlpha(1) end
    if name then circles[name]:SetAlpha(0) end
    hidden = name
end

-- shove moves circles already: name -> { x, y, size }, or nil. Returns it with
-- where the shocks want them added.
function shocks.step(testing, shove)
    if not cross then return shove end
    local now = GetTime()
    local out = wanted(testing, now)
    local s = cast and now - cast.at
    if s and s >= LENGTH then cast, s = nil, nil end
    view = s

    if cast then
        outAt, homeAt = nil, nil
    elseif out and not outAt then
        outAt, homeAt = now, nil
    elseif not out and outAt then
        outAt, homeAt = nil, now
        for _, name in ipairs(ORDER) do left[name] = reach[name] or 0 end
    end
    if homeAt and now - homeAt >= HOME then homeAt = nil end

    local jolt = 0
    if s and (ns.stormSettings() or {}).jolt then jolt = 4.5 * fade(s - HIT, 0.35) end
    local shakeX, shakeY = math.sin(now * 95) * jolt, math.cos(now * 83) * jolt

    setHidden(s and s < BACK and cast.element or nil)

    local moving = false
    for i, name in ipairs(ORDER) do
        local d, size = 0, 1
        if s then
            if name ~= cast.element then
                d = left[name] * (1 - ease((s - 0.03 * (i - 1)) / (HIT + 0.05)))
                    + 8 * bump(s - HIT, 0.3) -- thrown by the strike
                size = 1 + 0.15 * bump(s - HIT, 0.25)
            end
        elseif outAt then
            local t = now - outAt - (i - 1) * STEP
            d = PUSH * spring(t)
            -- Once it has arrived it breathes.
            size = 1 + 0.09 * clamp01((t - 0.35) / 0.2) * math.sin(now * 5.5)
        elseif homeAt then
            d = left[name] * (1 - ease((now - homeAt) / HOME))
        end
        reach[name] = d
        if d ~= 0 or size ~= 1 then moving = true end
    end

    local punch = s and (1 - 0.25 * bump(s - HIT, 0.08) + 0.45 * bump(s - HIT - 0.05, 0.25)) or 1
    if not moving and not s then return shove end
    for name, m in pairs(moves) do
        local a, c = shove and shove[name], combined[name]
        m[1], m[2], m[3] = shakeX, shakeY, 1
        if reach[name] then
            local dx, dy = direction(name)
            m[1], m[2] = m[1] + dx * reach[name], m[2] + dy * reach[name]
        end
        for i, each in ipairs(ORDER) do
            if each == name then
                if s then
                    m[3] = name ~= cast.element and 1 + 0.15 * bump(s - HIT, 0.25) or 1
                elseif outAt then
                    m[3] = 1 + 0.09 * clamp01((now - outAt - (i - 1) * STEP - 0.35) / 0.2) * math.sin(now * 5.5)
                end
            end
        end
        if name == "weapon" then m[3] = punch end
        c[1], c[2] = m[1] + (a and a[1] or 0), m[2] + (a and a[2] or 0)
        c[3] = m[3] * (a and a[3] or 1)
    end
    return combined
end

-- The cast effect -------------------------------------------------------------

-- Where the striking circle is s seconds after the cast, and how big.
local function flight(name, s)
    local h = homes[name]
    local dx, dy = direction(name)
    local d = left[name]
    local cx, cy = weapon.x, weapon.y
    if s < 0.07 then -- draws back
        local k = d + 7 * ease(s / 0.07)
        return h.x + dx * k, h.y + dy * k, 1
    elseif s < HIT then
        local k = ((s - 0.07) / (HIT - 0.07)) ^ 2
        local x, y = h.x + dx * (d + 7), h.y + dy * (d + 7)
        return x + (cx - x) * k, y + (cy - y) * k, 1 + 0.4 * k
    elseif s < LEAVE then
        return cx, cy, 1.4 + 0.3 * bump(s - HIT, 0.14)
    end
    local k = ease((s - LEAVE) / (BACK - LEAVE))
    return cx + (h.x - cx) * k, cy + (h.y - cy) * k, 1.4 - 0.4 * k
end

local function burst(element, s)
    local color = ELEMENTS[element].color
    local x, y = weapon.x, weapon.y
    local q = s - HIT
    if q < 0 then return end

    put(under, "glow.tga", color, 0, x, y, 150, fade(q, 0.45))
    local k = q / 0.5
    if k < 1 then
        put(under, "wave.tga", color, 1, x, y, (20 + 75 * ease(k)) * 2, 1 - k)
        put(under, "wave.tga", WHITE, 2, x, y, (14 + 58 * ease(k)) * 2, (1 - k) * 0.8)
    end
    -- Rays, and pieces of the element's symbol flung out.
    k = q / 0.4
    if k < 1 then
        for i = 0, 11 do
            local a = i * math.pi / 6 + 0.26
            local from = 20 + 48 * ease(k)
            local to = from + 18 * (1 - k)
            local ax, ay = math.cos(a), math.sin(a)
            line(x + ax * from, y + ay * from, x + ax * to, y + ay * to, 3.2 * (1 - k), color, 1 - k * k)
            line(x + ax * from, y + ay * from, x + ax * to, y + ay * to, 1.2 * (1 - k), WHITE, 1 - k)
        end
    end
    k = q / 0.6
    if k < 1 then
        for i = 0, 5 do
            local a = i * math.pi / 3 + 0.9
            local r = 18 + 55 * ease(k)
            put(over, ELEMENTS[element].symbol, color, 1, x + math.cos(a) * r, y + math.sin(a) * r - 14 * k * k,
                12 * (1 - 0.6 * k), 1 - k * k, k * 5 * (i % 2 == 0 and 1 or -1))
        end
        -- Four arcs sweeping round as they widen.
        local radius, width = 27 + 24 * ease(k), 5 * (1 - k) + 0.8
        for i = 0, 3 do
            local head = i / 4 + q * 1.8 -- turns, clockwise from the top
            for j = 0, 5 do
                local a, b = (head + j * 0.024) * 2 * math.pi, (head + (j + 1.02) * 0.024) * 2 * math.pi
                line(math.sin(a) * radius + x, math.cos(a) * radius + y,
                    math.sin(b) * radius + x, math.cos(b) * radius + y, width, color, 1 - k)
            end
        end
    end
end

function shocks.draw()
    if not cross then return end
    for i = 1, used do lines[i]:Hide() end
    used = 0
    for key, pool in pairs(pools) do
        for _, t in ipairs(pool) do t:Hide() end
        taken[key] = 0
    end
    local s = view
    if not s or not cast then return end
    local element = cast.element
    local e = ELEMENTS[element]
    burst(element, s)
    if s < BACK then
        -- A trail behind it on the way in.
        if s < HIT then
            for i = 3, 1, -1 do
                local t = s - i * 0.018
                if t > 0 then
                    local x, y, size = flight(element, t)
                    put(over, "disc.tga", e.color, 2, x, y, DOT * size * (1 - i * 0.14), 0.45 - i * 0.11)
                end
            end
        end
        local x, y, size = flight(element, s)
        put(over, "disc.tga", BLACK, 3, x, y, (DOT + 2.5) * size, 0.5)
        put(over, "disc.tga", e.circle, 4, x, y, DOT * size, 1)
        put(over, e.symbol, DARK, 5, x, y, DOT * size, 1)
        put(over, "disc.tga", WHITE, 6, x, y, DOT * size, 0.9 * fade(s - HIT, 0.14))
    end
end

function shocks.describe()
    return ("Shocks: %s, circles %s"):format(cooldown.describe(), shocks.state())
end
