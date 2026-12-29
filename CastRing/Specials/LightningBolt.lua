-- Lightning Bolt, "Skyfall": static is drawn in from all round and licks the
-- ring, everything goes quiet for a moment, and then a bolt slams down from far
-- above into the middle.

local _, ns = ...

local VIOLET = { 0.66, 0.50, 1.00 }
local STORM = { 0.36, 0.22, 0.72 }
local PALE = { 0.80, 0.82, 1.00 }
local WHITE = { 1, 1, 1 }
local HUSH = 0.85    -- the share of the cast after which it goes quiet
local CRACKLE = 0.07 -- seconds each shape holds
local SKY = 4.2      -- where the bolt starts, in ring sizes above the middle
local LASTS = 0.65       -- seconds the landing takes
local TAU = 2 * math.pi

local function mix(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- Forks falling in toward the ring, and short arcs crawling on its rim.
local function static(ctx, progress)
    local size, state = ctx.size, ctx.state
    local beat = math.floor(state.clock / CRACKLE)
    local build = progress / HUSH

    for i = 1, 4 + math.floor(build * 6) do
        local fall = (state.clock * (1.1 + build) + i * 0.37) % 1
        local angle = i * 2.4 + math.floor(state.clock * (1.1 + build) + i * 0.37) * 1.9
        local far = size * (0.55 + 1.25 * (1 - fall))
        local near = math.max(size * 0.5, far - size * 0.45)
        local cos, sin = math.cos(angle), math.sin(angle)
        ctx:lightning(far * cos, far * sin, near * cos, near * sin, 0.26,
            beat + i * 31, VIOLET, 0.55 + 0.45 * fall)
        ctx:draw("glow.tga", near * cos, near * sin, size * 0.3, VIOLET, 0.6 * fall)
    end

    for i = 1, 1 + math.floor(build * 3.5) do
        local angle = (beat * 2.13 + i * TAU / 4) % TAU
        local rim = size * 0.47
        ctx:lightning(rim * math.cos(angle), rim * math.sin(angle),
            rim * math.cos(angle + 1.1), rim * math.sin(angle + 1.1), 0.22,
            beat + i * 53, PALE, 1)
    end
end

local function strike(ctx, t)
    local size, state = ctx.size, ctx.state
    local top = SKY * size

    -- The flash, then the ring of force.
    if t < 0.4 then
        ctx:draw("glow.tga", 0, 0, size * (3.5 + 3 * t), PALE, 1 - t / 0.4)
        ctx:draw("glow.tga", 0, 0, size * 1.7, WHITE, 1 - t / 0.4)
    end
    local spread = 1 - (1 - t) ^ 3
    ctx:draw("shock.tga", 0, 0, size * (0.8 + 3 * spread), VIOLET, (1 - t) ^ 1.5)

    -- The bolt: on, a blink, on again in a new shape, then dying away.
    local power, shape = 1, state.seed
    if t > 0.2 and t < 0.28 then
        power = 0.15
    elseif t >= 0.28 then
        power, shape = math.max(0, 1 - (t - 0.28) / 0.5), state.seed + 100
    end
    if power > 0 then
        local lean = size * 0.35 * state.side
        local points = ctx:lightning(lean, top, 0, 0, 0.62, shape, VIOLET, power)
        ctx:lightning(lean, top, 0, 0, 0.62, shape, VIOLET, power)
        -- The same corners again, thinner and white, for a hot middle.
        for i = 2, #points do
            local a, b = points[i - 1], points[i]
            ctx:lightning(a[1], a[2], b[1], b[2], 2, 0, WHITE, power)
        end
        -- Branches off two of the corners.
        for n, i in ipairs({ 3, 5 }) do
            local from = points[i]
            if from then
                local way = n == 1 and -state.side or state.side
                ctx:lightning(from[1], from[2], from[1] + way * size * 1.1, from[2] - size * 0.9,
                    0.3, shape + i, PALE, power * 0.8)
            end
        end
    end

    -- Current running out along the ground.
    if t < 0.55 then
        local reach = size * (0.6 + 1.7 * spread)
        for n, way in ipairs({ -1, 1 }) do
            ctx:lightning(0, 0, way * reach, -size * 0.12, 0.3,
                math.floor(t * 18) + n * 17, PALE, 1 - t / 0.55)
        end
    end

    -- Sparks thrown up, falling back.
    local age = t * LASTS
    for _, spark in ipairs(state.sparks) do
        local x = spark.vx * size * age
        local y = (spark.vy * age - 4.5 * age * age) * size
        ctx:draw("spark.tga", x, y, size * spark.size * (1 - 0.5 * t), PALE, 1 - t * t)
    end
end

ns.special({
    id = "shaman-lightning-bolt",
    class = "SHAMAN",
    group = "Lightning Bolt",
    variant = "Skyfall",
    spells = { "Lightning Bolt" },
    preview = { "Lightning Bolt", 2.5 },
    replaces = { motes = true, burst = true },
    lasts = LASTS,
    look = { symbol = "cloud.tga" },

    begin = function(ctx)
        ctx.state.clock = 0
        ctx.state.seed = math.random(1000)
        ctx.state.side = math.random() < 0.5 and -1 or 1
        local sparks = {}
        for i = 1, 16 do
            sparks[i] = {
                vx = (math.random() - 0.5) * 6,
                vy = 1.5 + 3 * math.random(),
                size = 0.14 + 0.16 * math.random(),
            }
        end
        ctx.state.sparks = sparks
    end,

    update = function(ctx, progress, elapsed)
        ctx.state.clock = ctx.state.clock + elapsed
        if progress < HUSH then
            static(ctx, progress)
            ctx:core(mix(VIOLET, STORM, progress / HUSH))
            ctx:color(VIOLET)
        else
            -- The hush: nothing but a faint leader feeling its way down.
            local t = (progress - HUSH) / (1 - HUSH)
            local top = SKY * ctx.size
            local lean = ctx.size * 0.35 * ctx.state.side
            ctx:lightning(lean, top, lean * (1 - t), top * (1 - t), 0.22,
                ctx.state.seed, VIOLET, 0.3 + 0.3 * t)
            ctx:core(STORM)
            ctx:color(mix(VIOLET, STORM, math.min(1, t * 2)))
        end
    end,

    finish = function(ctx, kind)
        if kind ~= "done" then return end
        ctx:core(WHITE)
        ctx:color(PALE)
        strike(ctx, 0)
    end,

    outro = function(ctx, t)
        strike(ctx, t)
    end,
})
