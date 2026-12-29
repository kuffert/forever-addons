-- Ghost Wolf. Going in, every circle sends a wisp of its color to the middle,
-- where they become the wolf's head, which then turns to drifting mist for as
-- long as you stay in the form. Coming out, the head bursts and the wisps fly
-- back, lighting each circle as they land. With "spirit" off it is a plain head
-- that grows and shrinks.
--
-- Positions here are in the display's own units, x right and y DOWN from the
-- middle of the pyramid; only put() turns them the game's way up.

local ADDON_NAME, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

local DARK, WHITE = { 0.06, 0.06, 0.08 }, { 1, 1, 1 }
local PALE, SPIRIT = { 0.72, 0.88, 1 }, { 0.45, 0.78, 1 }
local DIM = 0.2              -- the circles' opacity once the wisps have left
local BRIGHT = 0.8           -- and at least this as they leave
local GATHER = 0.5           -- the wisps' flight in
local ENTER = 1.15           -- until only the mist wolf is left
local LEAVE = 0.85           -- until the last circle has stopped glowing
local BACK = 0.45            -- the wisps' flight out
local PLAIN = 0.25           -- the plain head's growing and shrinking
local DEMO = 3               -- how long the settings window holds the form
-- Draw order, back to front.
local GLOW, RING, DISC, MARK, ECHO, GHOST, SPARK = -5, -4, -3, -2, -1, 0, 1

local wolf = {}
ns.wolf = wolf
wolf.DEFAULTS = { spirit = true }

local db, cross, layer
local circles = {}           -- { name, frame, x, y }
local headY = 0              -- where the head sits
local pools, used = {}, {}   -- sublevel -> textures, and how many are showing
local form, on = false, false
local changed = -100         -- when on last flipped
local demo

local function clamp(v) return math.max(0, math.min(1, v)) end
local function lerp(a, b, k) return a + (b - a) * k end
local function ease(k) k = clamp(k) return 1 - (1 - k) * (1 - k) end
local function mix(a, b, k)
    return { lerp(a[1], b[1], k), lerp(a[2], b[2], k), lerp(a[3], b[3], k) }
end
local function noise(i)
    local v = math.sin(i * 127.1 + 311.7) * 43758.5453
    return v - math.floor(v)
end

local function demoing()
    return demo ~= nil and GetTime() - demo < DEMO
end

local function sync()
    local now = form or demoing()
    if now ~= on then on, changed = now, GetTime() end
end

-- Drawing -------------------------------------------------------------------------

local function put(sub, file, x, y, size, color, alpha)
    if alpha <= 0.01 or size <= 0 then return end
    local pool = pools[sub]
    if not pool then pool = {}; pools[sub] = pool end
    local i = (used[sub] or 0) + 1
    used[sub] = i
    local t = pool[i]
    if not t then
        t = layer:CreateTexture(nil, "ARTWORK", nil, sub)
        pool[i] = t
    end
    t:SetTexture(MEDIA .. file)
    t:SetVertexColor(color[1], color[2], color[3])
    t:ClearAllPoints()
    t:SetPoint("CENTER", cross, "CENTER", x, -y)
    t:SetSize(size, size)
    t:SetAlpha(math.min(1, alpha))
    t:Show()
end

local function glow(sub, x, y, radius, color, alpha)
    put(sub, "glow.tga", x, y, 2 * radius, color, alpha)
end

-- wave.tga's line runs at 0.935 of its half width.
local function ring(x, y, radius, color, alpha)
    put(RING, "wave.tga", x, y, 2 * radius / 0.935, color, alpha)
end

local function head(size, alpha)
    put(DISC, "disc.tga", 0, headY, size, PALE, alpha)
    put(MARK, "wolf.tga", 0, headY, size, DARK, alpha)
end

-- The see-through wolf you wear while in the form.
local function mist(t, size, alpha)
    if alpha <= 0 then return end
    for n = 0, 6 do
        local p = (t * 0.45 + noise(n)) % 1
        glow(GLOW, (noise(n + 9) - 0.5) * 40 + math.sin(t * 2 + n) * 4, headY + 24 - 46 * p,
            8 + 7 * p, SPIRIT, alpha * 0.55 * math.sin(p * math.pi))
    end
    glow(GLOW, 0, headY, size * 0.75, SPIRIT, 0.5 * alpha)
    for j = 3, 1, -1 do
        put(ECHO, "wolf.tga", math.sin(t * 2.2 - j * 0.8) * j * 1.6, headY - j * 2.2,
            size * (1 + j * 0.07), SPIRIT, alpha * 0.22)
    end
    put(GHOST, "wolf.tga", 0, headY, size, mix(PALE, WHITE, 0.5 + 0.5 * math.sin(t * 2.2)), 0.92 * alpha)
end

-- Where a circle is now: other effects push them about.
local function circleAt(circle)
    local _, _, _, x, y = circle.frame:GetPoint(1)
    local scale = circle.frame:GetScale() or 1
    if type(x) == "number" then return x * scale, -y * scale end
    return circle.x, -circle.y
end

-- A wisp and its tail, k of the way along a curve between a circle and the head.
local function wisp(circle, i, k, back)
    local cx, cy = circleAt(circle)
    local color = ns.wolfColor(circle.name)
    local x0, y0, x1, y1 = cx, cy, 0, headY
    if back then x0, y0, x1, y1 = 0, headY, cx, cy end
    local dx, dy = x1 - x0, y1 - y0
    local length = math.sqrt(dx * dx + dy * dy)
    if length == 0 then length = 1 end
    for j = 7, 0, -1 do
        local q = clamp(k - j * 0.035)
        local e = back and ease(q) or q * q
        local bend = math.sin(e * math.pi) * 16 * (i % 2 == 1 and 1 or -1)
        local x = lerp(x0, x1, e) - dy / length * bend
        local y = lerp(y0, y1, e) + dx / length * bend
        glow(SPARK, x, y, 9 - j * 0.8, mix(color, PALE, back and 1 - q or q), 1 - j / 9)
        if j == 0 then glow(SPARK, x, y, 4, WHITE, 0.9) end
    end
end

local function enter(a, t)
    if a < GATHER then
        for i, circle in ipairs(circles) do wisp(circle, i, a / GATHER, false) end
        return
    end
    local b = a - GATHER
    local turn = clamp((b - 0.15) / 0.5) -- from the solid head to the mist
    local size = 46 + 6 * turn
    glow(GLOW, 0, headY, 55, SPIRIT, 1 - b / 0.5)
    ring(0, headY, 22 + 60 * ease(b / 0.45), PALE, 1 - b / 0.45)
    head(size * (1 + 0.45 * (1 - ease(b / 0.25))), 1 - turn)
    mist(t, size, turn)
end

local function leave(a, t)
    if a < 0.2 then
        mist(t, 52, 1 - a / 0.2)
        head(46 * (1 + a * 2), 1 - a / 0.2)
    end
    ring(0, headY, 20 + 30 * ease(a / 0.3), PALE, 1 - a / 0.3)
    if a < BACK then
        for i, circle in ipairs(circles) do wisp(circle, i, a / BACK, true) end
    end
    local flare = a > 0.42 and clamp(1 - (a - 0.42) / 0.4) or 0
    if flare <= 0 then return end
    for _, circle in ipairs(circles) do
        local x, y = circleAt(circle)
        local color = ns.wolfColor(circle.name)
        glow(SPARK, x, y, 24, mix(color, WHITE, 0.3), flare)
        ring(x, y, 16 + 8 * (1 - flare), color, flare)
    end
end

local function plain(a)
    local level = clamp(a / PLAIN)
    if not on then level = 1 - level end
    local size = on and level + 0.6 * level * (1 - level) or level
    head(40 * size, level)
end

-- Called every frame.
function wolf.draw()
    if not cross then return end
    sync()
    for sub in pairs(used) do used[sub] = 0 end
    local t = GetTime()
    local a = t - changed
    if not db.spirit then
        if on or a < PLAIN then plain(a) end
    elseif on then
        if a < ENTER then enter(a, t) else mist(t, 52, 1) end
    elseif a < LEAVE then
        leave(a, t)
    end
    for sub, pool in pairs(pools) do
        for i = (used[sub] or 0) + 1, #pool do pool[i]:Hide() end
    end
end

-- What the display needs ------------------------------------------------------------

-- Whether you are in the form, as far as the addon can tell.
function wolf.set(value)
    form = value and true or false
    sync()
end

function wolf.on()
    sync()
    return on
end

function wolf.demoing()
    return demoing()
end

-- While the wisps fly in the circles are lit, and fade as theirs leaves. Returns
-- the display's opacity then, and nil at any other time. from is what it was.
function wolf.gathering(from)
    sync()
    local a = GetTime() - changed
    if not (on and db and db.spirit and a < GATHER) then return nil end
    return lerp(math.max(from, BRIGHT), DIM, clamp(a / GATHER))
end

function wolf.try()
    demo = GetTime()
    -- Start again from outside the form.
    if on then on, changed = false, -100 end
    sync()
end

-- y is how far the head sits above the middle of the pyramid.
function wolf.init(settings, parent, widgets, y)
    db, cross = settings, parent
    for key, value in pairs(wolf.DEFAULTS) do
        if db[key] == nil then db[key] = value end
    end
    circles, headY = widgets, -y
    layer = CreateFrame("Frame", nil, cross)
    layer:SetAllPoints(cross)
    layer:SetFrameLevel(cross:GetFrameLevel() + 20)
    layer:SetIgnoreParentAlpha(true)
end
