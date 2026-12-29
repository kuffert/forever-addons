-- Totemic Call, "Reel In": four taut lines whip out, one per element, hook a
-- totem far off and yank. The totems skid in along them and stop hard in a low
-- arc round the ring, each with a jolt and a puff of dust, as its line snaps.
--
-- The spell is instant, so all of it happens while the ring fades.

local _, ns = ...

local AMBER = { 0.95, 0.72, 0.36 }
local DARK = { 0.42, 0.30, 0.16 }
local DUST = { 0.72, 0.60, 0.42 }
local WHITE = { 1, 1, 1 }
local LASTS = 1.0     -- seconds, start to finish
local HOOKED = 0.16   -- the share of that at which the lines reach the totems
local YANK = 0.22     -- and at which they are pulled
local ARRIVALS = { 0.37, 0.43, 0.49, 0.55 }
local PIECE = 0.6     -- length of each part of a line, in ring sizes
local TRAIL = 6

-- Where each totem comes to rest and where it starts, in ring sizes.
local SPOTS = {
    { element = "earth", x = -1.40, y = -0.12, fx = -2.75, fy = 0.95 },
    { element = "fire",  x = -0.72, y = -1.05, fx = -1.85, fy = -2.40 },
    { element = "water", x = 0.72,  y = -1.05, fx = 1.85,  fy = -2.40 },
    { element = "air",   x = 1.40,  y = -0.12, fx = 2.75,  fy = 0.95 },
}

local atan2 = math.atan2 or math.atan

local function streak(ctx, x1, y1, x2, y2, color, alpha)
    local dx, dy = x2 - x1, y2 - y1
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 1 then return end
    ctx:draw("streak.tga", (x1 + x2) / 2, (y1 + y2) / 2, length / 0.8, color, alpha,
        atan2(dy, dx) - math.pi / 2)
end

-- A line from the ring's edge to x, y, in short parts so it stays thin however
-- long it gets. bow bends its middle aside.
local function rope(ctx, x, y, color, alpha, bow)
    local far = math.sqrt(x * x + y * y)
    local from = ctx.size * 0.5
    if far <= from then return end
    local ux, uy = x / far, y / far
    local count = math.max(1, math.ceil((far - from) / (PIECE * ctx.size)))
    local lastX, lastY = ux * from, uy * from
    for i = 1, count do
        local share = i / count
        local along = from + (far - from) * share
        local off = bow * math.sin(math.pi * share)
        local nextX, nextY = ux * along - uy * off, uy * along + ux * off
        -- Pulled in a little at each end, or the joints add up into beads.
        local trimX, trimY = (nextX - lastX) * 0.035, (nextY - lastY) * 0.035
        streak(ctx, lastX + trimX, lastY + trimY, nextX - trimX, nextY - trimY, color, alpha)
        lastX, lastY = nextX, nextY
    end
end

local function totemAt(ctx, x, y, element, alpha, size)
    local theme = ctx.themes[element]
    ctx:draw("glow.tga", x, y, size * 1.7, theme.color, 0.6 * alpha)
    ctx:draw("totem.tga", x, y, size, theme.color, alpha, 0, "BLEND")
    ctx:draw(theme.symbol, x, y + size * 0.62, size * 0.42, theme.color, alpha)
end

-- One totem and its line. Returns how hard the ring is being jolted by it.
local function haul(ctx, t, spot, bit)
    local size = ctx.size
    local color = ctx.themes[spot.element].color
    local farX, farY = spot.fx * size, spot.fy * size
    local restX, restY = spot.x * size, spot.y * size

    if t < HOOKED then -- the line whips out
        local p = 1 - (1 - t / HOOKED) ^ 3
        rope(ctx, farX * p, farY * p, color, 1, size * 0.35 * (1 - p))
        ctx:draw("spark.tga", farX * p, farY * p, size * 0.4, WHITE, 1)
        return 0
    end

    if t < bit.arrive then
        local p = math.max(0, (t - YANK) / (bit.arrive - YANK))
        local q = p ^ 2.2 -- slow off the mark, then slamming
        local x, y = farX + (restX - farX) * q, farY + (restY - farY) * q
        -- Hooked and not yet pulled: the line twangs.
        local bow = t < YANK and size * 0.2 * math.sin((t - HOOKED) * 130) or 0
        rope(ctx, x, y, color, 1, bow)
        for k = TRAIL, 1, -1 do
            local back = math.max(0, p - k * 0.07) ^ 2.2
            if p > k * 0.07 then
                ctx:draw("spark.tga", farX + (restX - farX) * back, farY + (restY - farY) * back - size * 0.22,
                    size * (0.4 - 0.04 * k), DUST, 0.9 - 0.12 * k)
            end
        end
        local shown = math.min(1, (t - HOOKED) / (YANK - HOOKED))
        totemAt(ctx, x, y, spot.element, shown, size * 0.56)
        if t < YANK then
            ctx:draw("shock.tga", x, y, size * (0.4 + 8 * (t - HOOKED)), color, shown)
        end
        return 0
    end

    local since = t - bit.arrive
    -- It overshoots toward the ring and settles.
    local kick = 1 - 0.2 * math.sin(since * 45) * math.exp(-since * 18)
    local x, y = restX * kick, restY * kick
    local fade = t < 0.8 and 1 or math.max(0, 1 - (t - 0.8) / 0.2)
    totemAt(ctx, x, y, spot.element, fade, size * 0.56)

    if since < 0.16 then -- the line snaps into sparks
        local p = since / 0.16
        for i, snap in ipairs(bit.snaps) do
            local share = i / (#bit.snaps + 1)
            ctx:draw("spark.tga", farX * share + snap.x * size * 0.6 * p, farY * share + snap.y * size * 0.6 * p,
                size * 0.24 * (1 - p), color, 1 - p)
        end
        ctx:draw("glow.tga", x, y, size * 1.5, WHITE, 0.8 * (1 - p))
    end
    if since < 0.3 then -- dust thrown out along the ground
        local p = since / 0.3
        local ground = y - size * 0.24
        ctx:draw("shock.tga", x, ground, size * (0.3 + 1.2 * p), color, 1 - p)
        for _, puff in ipairs(bit.puffs) do
            ctx:draw("glow.tga", x + puff.side * size * 0.8 * p, ground + puff.up * size * 0.25 * p,
                size * (0.25 + 0.35 * p), DUST, 0.5 * (1 - p))
            ctx:draw("chunk.tga", x + puff.side * size * 0.9 * p,
                ground + size * (puff.up * 1.8 * p - 1.8 * p * p),
                size * 0.14, DUST, 1 - p, puff.side * 6 * p, "BLEND")
        end
    end
    return since < 0.12 and 1 - since / 0.12 or 0
end

local function play(ctx, t)
    local size, state = ctx.size, ctx.state
    local jolt = 0
    for i, spot in ipairs(SPOTS) do
        jolt = math.max(jolt, haul(ctx, t, spot, state.totems[i]))
    end
    ctx:offset(size * 0.07 * jolt * math.sin(t * 190), size * 0.07 * jolt * math.cos(t * 160))

    local last = t - ARRIVALS[#ARRIVALS]
    if last >= 0 and last < 0.4 then
        ctx:draw("shock.tga", 0, 0, size * (1 + 3 * (1 - (1 - last / 0.4) ^ 3)), AMBER, (1 - last / 0.4) ^ 1.4)
    end
    ctx:core(last >= 0 and last < 0.15 and WHITE or DARK)
end

ns.special({
    id = "shaman-reel-in",
    class = "SHAMAN",
    group = "Totemic Call",
    variant = "Reel In",
    spells = { "Totemic Call" },
    preview = { "Totemic Call", instant = true },
    replaces = { motes = true, comet = true, burst = true },
    lasts = LASTS,
    look = { color = AMBER, core = DARK, symbol = "reel.tga" },

    begin = function(ctx)
        local arrivals = { ARRIVALS[1], ARRIVALS[2], ARRIVALS[3], ARRIVALS[4] }
        for i = 4, 2, -1 do
            local j = math.random(i)
            arrivals[i], arrivals[j] = arrivals[j], arrivals[i]
        end
        local totems = {}
        for i = 1, 4 do
            local snaps, puffs = {}, {}
            for k = 1, 5 do
                snaps[k] = { x = math.random() * 2 - 1, y = math.random() * 2 - 1 }
            end
            for k = 1, 4 do
                puffs[k] = { side = (k % 2 == 0 and 1 or -1) * (0.3 + 0.7 * math.random()), up = math.random() }
            end
            totems[i] = { arrive = arrivals[i], snaps = snaps, puffs = puffs }
        end
        ctx.state.totems = totems
    end,

    finish = function(ctx, kind)
        if kind == "done" then play(ctx, 0) end
    end,

    outro = function(ctx, t)
        play(ctx, t)
    end,
})
