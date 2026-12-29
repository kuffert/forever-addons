-- Chain Lightning, "Forked Storm": branches crack outward from the ring like
-- glass, splitting as they go. When it lands they all flash white at once, then
-- burn out from the middle to the tips.

local _, ns = ...

local VIOLET = { 0.66, 0.50, 1.00 }
local PALE = { 0.80, 0.82, 1.00 }
local WHITE = { 1, 1, 1 }
local TRUNKS = 5
local RIM = 0.52                 -- where the cracks start, in ring sizes
local FULL = 0.95                -- share of the cast by which they are grown
local LENGTHS = { 0.5, 0.42, 0.36 }
local PIECES = { 0.5, 0.21, 0.17 } -- longer pieces draw thicker: trunks first
local EDGE = RIM + 0.5 + 0.42 + 0.36

-- Adds a branch and the two that split from its end. from and to say when it
-- grows, as shares of the cast.
local function sprout(list, x, y, angle, depth, seed)
    local length = LENGTHS[depth] * (0.85 + 0.3 * math.random())
    local ex, ey = x + length * math.cos(angle), y + length * math.sin(angle)
    list[#list + 1] = {
        x = x, y = y, ex = ex, ey = ey, depth = depth, seed = seed + #list * 13,
        from = (depth - 1) / 3 * FULL, to = depth / 3 * FULL,
        near = math.sqrt(x * x + y * y), far = math.sqrt(ex * ex + ey * ey),
    }
    if depth == 3 then return end
    for _, way in ipairs({ -1, 1 }) do
        sprout(list, ex, ey, angle + way * (0.3 + 0.35 * math.random()), depth + 1, seed)
    end
end

local function stroke(ctx, b, from, to, color, alpha)
    local size = ctx.size
    local dx, dy = (b.ex - b.x) * size, (b.ey - b.y) * size
    local x, y = b.x * size, b.y * size
    ctx:lightning(x + dx * from, y + dy * from, x + dx * to, y + dy * to,
        PIECES[b.depth], b.seed, color, alpha)
    return x + dx * to, y + dy * to, x + dx * from, y + dy * from
end

local function burn(ctx, t)
    local size = ctx.size
    local flash = math.max(0, 1 - t / 0.3)
    -- The burnt-out front, moving from the rim to past the tips.
    local front = RIM + (EDGE - RIM) * math.max(0, t - 0.22) / 0.72

    if flash > 0 then
        ctx:draw("glow.tga", 0, 0, size * 4.5, PALE, flash)
    end
    for _, b in ipairs(ctx.state.branches) do
        if front < b.far then
            local cut = math.max(0, (front - b.near) / math.max(0.01, b.far - b.near))
            local _, _, cx, cy = stroke(ctx, b, cut, 1, VIOLET, 1)
            if flash > 0 then stroke(ctx, b, cut, 1, WHITE, flash) end
            if cut > 0 then ctx:draw("spark.tga", cx, cy, size * 0.28, WHITE, 1) end
        elseif b.depth == 3 and front < b.far + 0.3 then
            -- A pop as each tip goes.
            local gone = (front - b.far) / 0.3
            ctx:draw("glow.tga", b.ex * size, b.ey * size, size * (0.3 + 0.5 * gone), PALE, 1 - gone)
        end
    end
end

ns.special({
    id = "shaman-forked-storm",
    class = "SHAMAN",
    group = "Chain Lightning",
    variant = "Forked Storm",
    spells = { "Chain Lightning" },
    preview = { "Chain Lightning", 2 },
    replaces = { motes = true, burst = true },
    lasts = 0.8,
    look = { symbol = "forks.tga" },

    begin = function(ctx)
        local branches, turn = {}, math.random() * 6.28
        local seed = math.random(1000)
        for i = 1, TRUNKS do
            local angle = turn + i * 2 * math.pi / TRUNKS + (math.random() - 0.5) * 0.4
            sprout(branches, RIM * math.cos(angle), RIM * math.sin(angle), angle, 1, seed + i * 101)
        end
        ctx.state.branches = branches
        ctx.state.clock = 0
    end,

    update = function(ctx, progress, elapsed)
        ctx.state.clock = ctx.state.clock + elapsed
        for i, b in ipairs(ctx.state.branches) do
            local grown = math.min(1, (progress - b.from) / (b.to - b.from))
            if grown > 0 then
                local tx, ty = stroke(ctx, b, 0, grown, VIOLET, 0.75 + 0.25 * progress)
                if grown < 1 then
                    ctx:draw("spark.tga", tx, ty, ctx.size * 0.22, WHITE, 1)
                elseif b.depth == 3 and math.sin(ctx.state.clock * 23 + i * 5) > 0.6 then
                    ctx:draw("spark.tga", tx, ty, ctx.size * 0.2, PALE, 1)
                end
            end
        end
        ctx:color(VIOLET)
    end,

    finish = function(ctx, kind)
        if kind ~= "done" then return end
        ctx:core(WHITE)
        ctx:color(PALE)
        burn(ctx, 0)
    end,

    outro = function(ctx, t)
        -- An instant cast never grew them; they arrive whole.
        burn(ctx, t)
    end,
})
