-- Chain Lightning, "Overload": the ring swells with charge, shaking harder, and
-- crushes inward just before it fires. Three hops fire one after another, then
-- every link strikes at once and all three points blow.

local _, ns = ...

local VIOLET = { 0.66, 0.50, 1.00 }
local PALE = { 0.80, 0.82, 1.00 }
local BLUE = { 0.45, 0.62, 1.00 }
local WHITE = { 1, 1, 1 }
local TAU = 2 * math.pi
local CRACKLE = 0.05 -- seconds each shape holds while casting
local LASTS = 1.2    -- seconds the landing takes
local HOPS = { 0, 0.14, 0.28 } -- seconds into the landing
local FINALE = 0.52
-- Where the hops land, in ring sizes from the middle.
local POINTS = { { -2.39, 0.83 }, { 2.44, 1.06 }, { 0.44, -1.5 } }

local function noise(n)
    local v = math.sin(n * 12.9898) * 43758.5453
    return (v - math.floor(v)) * 2 - 1
end

local function clamp(v) return math.max(0, math.min(1, v)) end

local function point(ctx, i)
    return POINTS[i][1] * ctx.size, POINTS[i][2] * ctx.size
end

-- A thick bolt: a doubled violet body, a white-hot middle and a thin stray.
local function heavy(ctx, x1, y1, x2, y2, piece, seed, power)
    local points = ctx:lightning(x1, y1, x2, y2, piece, seed, VIOLET, power)
    ctx:lightning(x1, y1, x2, y2, piece, seed, VIOLET, power)
    for i = 2, #points do
        local a, b = points[i - 1], points[i]
        ctx:lightning(a[1], a[2], b[1], b[2], 3, 0, WHITE, power)
    end
    ctx:lightning(x1, y1, x2, y2, piece * 0.6, seed + 500, PALE, power * 0.6)
end

-- A detonation, since seconds after it went off.
local function blast(ctx, x, y, since, big, seed)
    local t = since / 0.55
    if since < 0 or t >= 1 then return end
    local size = ctx.size
    local out = 1 - (1 - t) ^ 3

    local flash, core = clamp(1 - since / 0.3), clamp(1 - since / 0.22)
    if flash > 0 then ctx:draw("glow.tga", x, y, size * (2.6 + 2 * t) * big, PALE, flash) end
    if core > 0 then ctx:draw("glow.tga", x, y, size * 1.3 * big, WHITE, core) end
    ctx:draw("shock.tga", x, y, size * (0.5 + 3 * out) * big, VIOLET, (1 - t) ^ 1.3)
    ctx:draw("shock.tga", x, y, size * (0.3 + 1.8 * out) * big, WHITE, (1 - t) ^ 3)

    for k = 1, 9 do
        local angle = k * TAU / 9 + seed
        local far = size * (0.3 + 1.3 * out) * big * (0.75 + 0.25 * noise(seed + k))
        ctx:draw("zap.tga", x + far * math.cos(angle), y + far * math.sin(angle),
            size * 0.5 * big, PALE, 1 - t, angle - math.pi / 2)
    end
    -- Debris thrown up, falling back.
    for k = 1, 8 do
        local vx = noise(seed + k * 3) * 2.6
        local vy = 1.4 + 1.6 * math.abs(noise(seed + k * 5))
        ctx:draw("chunk.tga", x + vx * size * since * big,
            y + (vy * since - 4.5 * since * since) * size * big,
            size * 0.2 * big, PALE, 1 - t * t, k + since * 9)
    end
end

local function shake(ctx, since)
    local x, y = 0, 0
    for i = 1, 4 do
        local age = since - (HOPS[i] or FINALE)
        if age >= 0 and age < 0.22 then
            local hard = ctx.size * (i == 4 and 1.8 or 1) * (1 - age / 0.22)
            x = x + math.sin(age * 120) * 0.09 * hard
            y = y + math.cos(age * 97) * 0.07 * hard
        end
    end
    ctx:offset(x, y)
end

local function land(ctx, since)
    local seed = ctx.state.seed
    shake(ctx, since)

    if since < FINALE then
        -- One hop after another, out from the middle.
        local fx, fy = 0, 0
        for i = 1, 3 do
            local age = since - HOPS[i]
            if age < 0 then break end
            local x, y = point(ctx, i)
            local power = clamp(1 - (age - 0.12) / 0.28)
            if power > 0 then
                heavy(ctx, fx, fy, x, y, 0.6, seed + 29 * i + math.floor(since * 16), power)
            end
            blast(ctx, x, y, age, 0.8, 21 + i)
            fx, fy = x, y
        end
        return
    end

    -- Every link at once, then all three go up.
    local age = since - FINALE
    local power, flash = clamp(1 - age / 0.45), clamp(1 - age / 0.3)
    if flash > 0 then ctx:draw("glow.tga", 0, 0, ctx.size * 7, PALE, flash) end
    for i = 1, 3 do
        local x, y = point(ctx, i)
        if power > 0 then
            local nx, ny = point(ctx, i % 3 + 1)
            heavy(ctx, x, y, nx, ny, 0.65, seed + 41 * i + math.floor(since * 14), power)
        end
        blast(ctx, x, y, age, 1.1, 31 + i)
    end
end

ns.special({
    id = "shaman-overload",
    class = "SHAMAN",
    group = "Chain Lightning",
    variant = "Overload",
    spells = { "Chain Lightning" },
    preview = { "Chain Lightning", 2 },
    replaces = { motes = true, burst = true },
    lasts = LASTS,
    look = { symbol = "overload.tga" },

    begin = function(ctx)
        ctx.state.clock = 0
        ctx.state.seed = math.random(1000)
    end,

    update = function(ctx, progress, elapsed)
        local size, state = ctx.size, ctx.state
        state.clock = state.clock + elapsed
        local beat = state.seed + math.floor(state.clock / CRACKLE)
        -- It crushes down just before firing.
        local squeeze = progress > 0.9 and 1 - (progress - 0.9) / 0.1 * 0.55 or 1
        local reach = size * (0.55 + 1.15 * progress) * squeeze

        local jolt = progress * progress * 0.056 * size
        ctx:offset(math.sin(state.clock * 83) * jolt, math.cos(state.clock * 71) * jolt)
        ctx:color(progress > 0.9 and WHITE or progress > 0.66 and BLUE or VIOLET)
        ctx:draw("glow.tga", 0, 0, reach * 3, VIOLET, 0.25 + 0.55 * progress)

        for k = 0, 2 + math.floor(progress * 6) do
            local from = noise(beat * 1.7 + k * 13) * math.pi
            local to = from + 0.7 + noise(beat + k) * 0.5
            local x, y = reach * math.cos(to), reach * math.sin(to)
            ctx:lightning(size * 0.46 * math.cos(from), size * 0.46 * math.sin(from), x, y,
                0.24, beat + k * 31, k % 2 == 1 and PALE or VIOLET, 1)
            ctx:draw("spark.tga", x, y, size * 0.25, WHITE, 1)
        end

        -- Rings drawn inward, faster as it fills.
        for k = 0, 2 do
            local q = (progress * progress * 5 + k / 3) % 1
            ctx:draw("shock.tga", 0, 0, size * (3.2 - 2.2 * q), PALE, q * progress)
        end
    end,

    finish = function(ctx, kind)
        ctx:offset(0, 0)
        if kind ~= "done" then return end
        ctx:color(PALE)
        land(ctx, 0)
    end,

    outro = function(ctx, t)
        local since = t * LASTS
        if since >= 0.5 then ctx:color(VIOLET) end
        land(ctx, since)
    end,
})
