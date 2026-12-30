-- The extras around the ring: a comet on the leading edge, a core that charges
-- up, motes in orbit, and a burst in the spell's element when it lands.

local ADDON_NAME, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

local TRAIL, TRAIL_STEP = 9, 0.012 -- comet sparks and the arc between them
local MAX_MOTES, MAX_BITS, MAX_RINGS = 12, 24, 3
local BURST_TIME = 0.7
local TAU = 2 * math.pi

local anchor, ring, center = ns.anchor, ns.ring, ns.center
local db
local fx = {}
ns.fx = fx

local function newTexture(parent, file, blend, layer)
    local tex = parent:CreateTexture(nil, layer or "OVERLAY")
    tex:SetTexture(MEDIA .. file)
    tex:SetBlendMode(blend or "ADD")
    tex:Hide()
    return tex
end

local function place(tex, parent, x, y, size, alpha)
    tex:SetPoint("CENTER", parent, "CENTER", x, y)
    tex:SetSize(size, size)
    tex:SetAlpha(alpha)
    tex:Show()
end

-- Each element's look. tex: the piece; speed: how fast it flies, in ring sizes
-- a second; gravity: pull downward; spin: turns a second; aim: points away from
-- the middle; swirl: turns around the middle; ripples: extra shockwaves.
local STYLES = {
    lightning = { tex = "zap.tga",   count = 12, speed = 1.7, size = 0.55, aim = true, flicker = true },
    water     = { tex = "drop.tga",  count = 12, speed = 0.9, size = 0.22, gravity = 3.0, ripples = 2 },
    fire      = { tex = "spark.tga", count = 22, speed = 0.7, size = 0.26, gravity = -2.2, hot = true },
    frost     = { tex = "shard.tga", count = 14, speed = 1.2, size = 0.34, aim = true },
    earth     = { tex = "chunk.tga", count = 12, speed = 1.3, size = 0.22, gravity = 4.0, spin = 2, solid = true },
    air       = { tex = "swirl.tga", count = 10, speed = 0.9, size = 0.38, spin = -2.5, swirl = 2.6 },
    wolf      = { tex = "spark.tga", count = 14, speed = 0.8, size = 0.22, ripples = 2 },
    other     = { tex = "spark.tga", count = 16, speed = 1.1, size = 0.24 },
}
-- What circles the ring during a cast.
local MOTE_TEX = { water = "drop.tga", frost = "shard.tga", earth = "chunk.tga", air = "swirl.tga" }

local theme, color = "other", { 1, 1, 1 }
local angle = 0 -- how far the motes have travelled
local clock = 0

-- Glow sits behind the ring; comet and motes ride above it.
local glow = newTexture(anchor, "glow.tga", "ADD", "BACKGROUND")
local above = CreateFrame("Frame", nil, ring)
above:SetAllPoints(ring)
above:SetFrameLevel(ring:GetFrameLevel() + 10)

local comet, motes = {}, {}
for i = 1, TRAIL do comet[i] = newTexture(above, "spark.tga") end
for i = 1, MAX_MOTES do motes[i] = newTexture(above, "spark.tga") end

-- The burst has a frame of its own, so it outlives the fading ring.
local burst = CreateFrame("Frame", nil, UIParent)
burst:SetFrameStrata("HIGH")
burst:SetPoint("CENTER", anchor, "CENTER")
burst:SetSize(1, 1)
burst:Hide()

local bits, shocks = {}, {}
for i = 1, MAX_BITS do bits[i] = { tex = newTexture(burst, "spark.tga") } end
for i = 1, MAX_RINGS do shocks[i] = newTexture(burst, "shock.tga") end
local burstAge, style = 0, STYLES.other

-- The middle of the ring, from the top going counter-clockwise.
local function onRing(share, radius)
    local a = share * TAU
    return -radius * math.sin(a), radius * math.cos(a)
end

local function hideLive()
    for _, tex in ipairs(comet) do tex:Hide() end
    for _, tex in ipairs(motes) do tex:Hide() end
end

-- level runs from 0 (barely started) to 1 (charged).
local function light(level)
    local bright = db.charge and 0.4 + 0.6 * level or 1
    ns.lightCore(bright)
    center:SetScale(db.charge and 0.9 + 0.1 * level or 1)
end

function fx.apply()
    db = ns.db
    if not db.comet then
        for _, tex in ipairs(comet) do tex:Hide() end
    end
    if not db.motes then
        for _, tex in ipairs(motes) do tex:Hide() end
    end
    if not db.charge then glow:Hide() end
    if not db.burst then burst:Hide() end
end

function fx.tint(rgb)
    color = rgb
    glow:SetVertexColor(rgb[1], rgb[2], rgb[3])
    for _, tex in ipairs(comet) do
        -- A little toward white, so the tip stands out from the ring.
        tex:SetVertexColor(0.5 + rgb[1] / 2, 0.5 + rgb[2] / 2, 0.5 + rgb[3] / 2)
    end
    for _, tex in ipairs(motes) do
        tex:SetVertexColor(rgb[1], rgb[2], rgb[3])
    end
end

function fx.begin(key, rgb)
    theme = key
    hideLive()
    glow:Hide()
    fx.tint(rgb)
    for _, tex in ipairs(motes) do
        tex:SetTexture(MEDIA .. (MOTE_TEX[key] or "spark.tga"))
    end
    light(0)
end

-- arc is the share of the ring drawn; channel means it is draining; progress is
-- the share of the cast's time that has passed.
function fx.update(elapsed, arc, channel, progress)
    clock = clock + elapsed
    local size = db.size
    local band = size / 2 * db.thickness / 100
    local radius = size / 2 * 0.98 - band / 2

    light(arc)
    if db.charge and db.glow > 0 and not ns.specials.replaces("ring") then
        local pulse = 1 + 0.06 * math.sin(clock * (4 + 8 * arc))
        place(glow, anchor, 0, 0, size * (1.5 + 0.5 * arc) * pulse, db.glow / 100 * arc * arc)
    end

    if db.comet and not ns.specials.replaces("comet") then
        local behind = channel and TRAIL_STEP or -TRAIL_STEP
        for i, tex in ipairs(comet) do
            local share = arc + behind * (i - 1)
            if share >= 0 and share <= 1 and arc > 0 then
                local fade = 1 - (i - 1) / TRAIL
                local x, y = onRing(share, radius)
                local width = math.max(8, band * 3) * (0.45 + 0.55 * fade)
                place(tex, ring, x, y, i == 1 and width * 1.35 or width, i == 1 and 1 or 0.6 * fade)
            else
                tex:Hide()
            end
        end
    end

    if db.motes and not ns.specials.replaces("motes") then
        -- A cast draws them in from farther out, faster and brighter as it
        -- closes. A channel just keeps them circling.
        local rate, spread, alpha = 0.5, 0, 0.8
        if not channel then
            rate = 0.25 + 1.1 * arc * arc
            spread = size * db.moteSpread / 100 * (1 - progress)
            alpha = 0.55 + 0.45 * arc
        end
        angle = (angle + elapsed * db.moteSpeed / 100 * rate) % 1
        for i, tex in ipairs(motes) do
            if i <= db.moteCount then
                local share = angle + (i - 1) / db.moteCount
                local reach = size / 2 + math.max(5, size * 0.09) + spread
                    + size * 0.025 * math.sin(clock * 5 + i * 2)
                local x, y = onRing(share, reach)
                tex:SetRotation(share * TAU)
                place(tex, ring, x, y, math.max(6, size * 0.13), alpha)
            else
                tex:Hide()
            end
        end
    end
end

local function stepBurst(_, elapsed)
    burstAge = burstAge + elapsed
    local t = burstAge / BURST_TIME
    if t >= 1 then
        burst:Hide()
        return
    end
    local size = db.size * db.burstSize / 100
    for i, tex in ipairs(shocks) do
        local late = (t - (i - 1) * 0.16) / (1 - (i - 1) * 0.16)
        if i <= 1 + (style.ripples or 0) and late > 0 then
            local eased = 1 - (1 - late) ^ 2
            place(tex, burst, 0, 0, db.size + size * 1.4 * eased, (1 - late) ^ 1.5)
        else
            tex:Hide()
        end
    end
    for i, bit in ipairs(bits) do
        local tex = bit.tex
        if i <= style.count then
            -- Flies out quickly, then loses way.
            local travel = db.size * 0.4 + size * style.speed * bit.speed * (burstAge - 0.5 * burstAge ^ 2)
            local heading = bit.heading + (style.swirl or 0) * t
            local x, y = math.cos(heading) * travel, math.sin(heading) * travel
            y = y - (style.gravity or 0) * size * burstAge ^ 2 / 2
            local turn = bit.turn + (style.spin or 0) * TAU * burstAge
            if style.aim then turn = heading - math.pi / 2 end -- pieces are drawn pointing up
            tex:SetRotation(turn)
            local alpha = 1 - t * t
            if style.flicker then alpha = alpha * (math.random() < 0.3 and 0.2 or 1) end
            if style.hot then tex:SetVertexColor(1, 0.85 - 0.65 * t, 0.3 * (1 - t)) end
            place(tex, burst, x, y, size * style.size * bit.scale * (1 - 0.4 * t), alpha)
        else
            tex:Hide()
        end
    end
end
burst:SetScript("OnUpdate", stepBurst)

local function explode()
    style = STYLES[theme] or STYLES.other
    burstAge = 0
    for i, bit in ipairs(bits) do
        bit.heading = (i + 0.6 * math.random()) / style.count * TAU
        bit.speed = 0.7 + 0.6 * math.random()
        bit.scale = 0.7 + 0.6 * math.random()
        bit.turn = math.random() * TAU
        bit.tex:SetTexture(MEDIA .. style.tex)
        bit.tex:SetBlendMode(style.solid and "BLEND" or "ADD")
        bit.tex:SetVertexColor(color[1], color[2], color[3])
    end
    for _, tex in ipairs(shocks) do tex:SetVertexColor(color[1], color[2], color[3]) end
    burst:Show()
    stepBurst(burst, 0)
end

-- kind is "done", "interrupted" or "quiet".
function fx.finish(kind)
    hideLive()
    if kind == "done" then
        light(1)
        if db.burst and not ns.specials.replaces("burst") then explode() end
    else
        glow:Hide()
    end
end
