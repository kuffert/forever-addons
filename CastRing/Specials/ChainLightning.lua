-- Chain Lightning, "Three Links": three nodes light up round the ring as the
-- cast goes, wired into a triangle. When it lands a bolt leaps from the middle
-- to the first, then on to the second and the third.

local _, ns = ...

local VIOLET = { 0.66, 0.50, 1.00 }
local PALE = { 0.80, 0.82, 1.00 }
local BLUE = { 0.45, 0.62, 1.00 }
local WHITE = { 1, 1, 1 }
local LIGHTS = { 0.32, 0.63, 0.92 } -- shares of the cast
local HOPS = { 0, 0.2, 0.4 }        -- shares of the ending
local ANGLES = { 2.75, 4.71, 0.4 }  -- left, below, right
local CAST_REACH, HOP_REACH = 1.15, 1.75 -- node distance, in ring sizes
local CRACKLE = 0.07

local function node(ctx, i, reach)
    local angle = ANGLES[i] + ctx.state.tilt
    return reach * ctx.size * math.cos(angle), reach * ctx.size * math.sin(angle)
end

local function orb(ctx, x, y, size, alpha)
    ctx:draw("glow.tga", x, y, size * 2.2, VIOLET, alpha)
    ctx:draw("spark.tga", x, y, size * 1.3, WHITE, alpha)
end

local function hop(ctx, i, t)
    local since = t - HOPS[i]
    if since < 0 then return end
    local size = ctx.size
    local fx, fy = 0, 0
    if i > 1 then fx, fy = node(ctx, i - 1, HOP_REACH) end
    local x, y = node(ctx, i, HOP_REACH)

    local power = math.max(0, 1 - since / 0.45)
    if power > 0 then
        local seed = ctx.state.seed + i * 41 + math.floor(since * 14)
        local points = ctx:lightning(fx, fy, x, y, 0.45, seed, VIOLET, power)
        for k = 2, #points do
            local a, b = points[k - 1], points[k]
            ctx:lightning(a[1], a[2], b[1], b[2], 2, 0, WHITE, power)
        end
        ctx:lightning(fx, fy, x, y, 0.28, seed + 500, PALE, power * 0.6)
    end

    -- Each hop hits harder than the last.
    local blast = since / 0.4
    if blast < 1 then
        local big = 1 + 0.25 * (i - 1)
        ctx:draw("glow.tga", x, y, size * 2 * big, PALE, 1 - blast)
        ctx:draw("shock.tga", x, y, size * (0.4 + 1.5 * blast) * big, VIOLET, 1 - blast)
        for k = 1, 7 do
            local angle = k * 0.9 + i
            local out = size * (0.2 + 0.8 * blast) * big
            ctx:draw("zap.tga", x + out * math.cos(angle), y + out * math.sin(angle),
                size * 0.4, PALE, 1 - blast, angle - math.pi / 2)
        end
    end
    orb(ctx, x, y, size * 0.2, math.max(0, 1 - since))
end

ns.special({
    id = "shaman-chain-lightning",
    class = "SHAMAN",
    group = "Chain Lightning",
    variant = "Three Links",
    spells = { "Chain Lightning" },
    preview = { "Chain Lightning", 2 },
    replaces = { motes = true, burst = true },
    lasts = 0.75,
    look = { symbol = "links.tga" },

    begin = function(ctx)
        ctx.state.clock = 0
        ctx.state.seed = math.random(1000)
        ctx.state.tilt = (math.random() - 0.5) * 0.5
    end,

    update = function(ctx, progress, elapsed)
        local size, state = ctx.size, ctx.state
        state.clock = state.clock + elapsed
        local beat = state.seed + math.floor(state.clock / CRACKLE)
        local lit = 0
        for i = 1, 3 do if progress >= LIGHTS[i] then lit = i end end

        local function wire(a, b, alpha)
            local ax, ay = node(ctx, a, CAST_REACH)
            local bx, by = node(ctx, b, CAST_REACH)
            ctx:lightning(ax, ay, bx, by, 0.24, beat + a * 19, VIOLET, alpha)
        end
        if lit >= 2 then wire(1, 2, 0.8) end
        if lit >= 3 then wire(2, 3, 0.9); wire(3, 1, 0.9) end

        for i = 1, lit do
            local x, y = node(ctx, i, CAST_REACH)
            orb(ctx, x, y, size * (0.2 + 0.02 * math.sin(state.clock * 20 + i)), 1)
            local pop = (progress - LIGHTS[i]) / 0.08
            if pop < 1 then
                ctx:draw("shock.tga", x, y, size * (0.3 + 0.9 * pop), PALE, 1 - pop)
            end
        end

        -- A feeler reaching out from the ring to the next node to light.
        if lit < 3 then
            local from = lit == 0 and 0 or LIGHTS[lit]
            local grown = (progress - from) / (LIGHTS[lit + 1] - from)
            local ax, ay = node(ctx, lit + 1, 0.47)
            local bx, by = node(ctx, lit + 1, CAST_REACH)
            local x, y = ax + (bx - ax) * grown, ay + (by - ay) * grown
            ctx:lightning(ax, ay, x, y, 0.16, beat, PALE, 0.5 + 0.5 * grown)
            ctx:draw("spark.tga", x, y, size * (0.15 + 0.25 * grown), PALE, 1)
        end

        ctx:color(lit == 3 and BLUE or VIOLET)
    end,

    finish = function(ctx, kind)
        if kind ~= "done" then return end
        ctx:core(PALE)
        ctx:color(PALE)
        hop(ctx, 1, 0)
    end,

    outro = function(ctx, t)
        for i = 1, 3 do hop(ctx, i, t) end
    end,
})
