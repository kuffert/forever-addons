-- Frost Shock, "Flash Freeze": a great snowflake grows out of the ring, holds a
-- moment and shatters. The blow itself cracks the middle of the ring like ice.
--
-- The spell is instant, so all of it happens while the ring fades.

local _, ns = ...

local FROST = { 0.55, 0.85, 1.00 }
local ICE = { 0.85, 0.95, 1.00 }
local DEEP = { 0.08, 0.26, 0.48 } -- the shadow that shows a crack on the bright middle
local LASTS = 1.1 -- seconds
local TAU = 2 * math.pi
local atan2 = math.atan2 or math.atan

local function clamp(v) return math.max(0, math.min(1, v)) end
local function out3(v) return 1 - (1 - clamp(v)) ^ 3 end

local function piece(ctx, x1, y1, x2, y2, color, alpha, weight, blend)
    local dx, dy = x2 - x1, y2 - y1
    local length = math.sqrt(dx * dx + dy * dy)
    if length <= 0 then return end
    ctx:draw("streak.tga", (x1 + x2) / 2, (y1 + y2) / 2, length / 0.8 * weight, color, alpha,
        atan2(dy, dx) - math.pi / 2, blend)
end

local function rnd(n)
    local v = math.sin(n * 12.9898) * 43758.5453
    return v - math.floor(v)
end

-- Cracks from the point of impact, at full length from the first frame. They run
-- between the arms of the snowflake, each with a kink or two and some a fork.
local function cracks(ctx, color, alpha, weight, blend)
    local size, seed = ctx.size, ctx.state.seed or 0
    for i = 0, 5 do
        local angle = i / 6 * TAU + math.pi / 2 + TAU / 12 + (rnd(seed + i) - 0.5) * 0.5
        local reach = size * (0.62 + 0.32 * rnd(seed + i + 20))
        local x, y = 0, 0
        for j = 1, 3 do
            local turn = angle + (rnd(seed + i * 5 + j) - 0.5) * 0.9
            local r = reach * j / 3
            local nx, ny = math.cos(turn) * r, math.sin(turn) * r
            piece(ctx, x, y, nx, ny, color, alpha, weight * (1.25 - j * 0.15), blend)
            if j == 2 and i % 2 == 0 then
                local fork = turn + (i % 4 == 0 and 0.9 or -0.9)
                piece(ctx, nx, ny, nx + math.cos(fork) * reach * 0.35, ny + math.sin(fork) * reach * 0.35,
                    color, alpha, weight * 0.8, blend)
            end
            x, y = nx, ny
        end
    end
end

-- Where a branch leaves its arm (share of the arm's length) and how long it is.
local BRANCHES = { { 0.45, 0.38 }, { 0.75, 0.26 } }

local function play(ctx, t)
    local size = ctx.size
    local time = t * LASTS
    local p = clamp(time / 0.95)
    local grow = out3(time / 0.16)
    local broken = clamp((time - 0.48) / 0.45)

    ctx:draw("glow.tga", 0, 0, size * 1.8, FROST, 0.45 * (1 - p))
    for i = 0, 5 do
        local angle = i / 6 * TAU + math.pi / 2
        local ux, uy = math.cos(angle), math.sin(angle)
        local away = size * 1.5 * broken
        local length = size * 1.25 * grow
        local root, tip = size * 0.3 + away, size * 0.3 + length * (1 - broken * 0.7) + away
        -- in two halves: the streak thickens with its length, and one would be fat
        local mid = (root + tip) / 2
        piece(ctx, ux * root, uy * root, ux * mid, uy * mid, FROST, 0.9 * (1 - broken), 1.15)
        piece(ctx, ux * mid, uy * mid, ux * tip, uy * tip, ICE, 0.9 * (1 - broken), 1.15)
        for _, branch in ipairs(BRANCHES) do
            for side = -1, 1, 2 do
                local from = size * 0.3 + length * branch[1] + away
                local bx, by = ux * from, uy * from
                local turn = angle + side * 0.9
                local reach = size * branch[2] * out3((time - 0.1) / 0.16) * (1 - broken * 0.5)
                piece(ctx, bx, by, bx + math.cos(turn) * reach, by + math.sin(turn) * reach, FROST, 1 - broken, 1)
            end
        end
        local point = size * (0.3 + 1.25 * grow) + away * 1.3
        ctx:draw("shard.tga", ux * point, uy * point, size * 0.4, ICE, grow * (1 - broken),
            angle - math.pi / 2 + broken * 5)
    end
    -- over everything else: a dark split with a white edge inside it
    local whole = 1 - clamp((time - 0.45) / 0.25)
    if whole > 0 then
        cracks(ctx, DEEP, 0.7 * whole, 1.5, "BLEND")
        cracks(ctx, ICE, whole, 1.25)
    end
    if time > 0.48 then
        ctx:draw("shock.tga", 0, 0, size * (1 + 2.4 * out3(broken)), ICE, (1 - broken) ^ 1.5)
    end
end

ns.special({
    id = "shaman-flash-freeze",
    class = "SHAMAN",
    group = "Frost Shock",
    variant = "Flash Freeze",
    spells = { "Frost Shock" },
    preview = { "Frost Shock", instant = true },
    replaces = { motes = true, comet = true, burst = true },
    lasts = LASTS,
    look = { color = FROST, core = FROST, symbol = "crystal.tga" },

    begin = function(ctx)
        ctx.state.seed = math.random(1000)
    end,

    finish = function(ctx, kind)
        if kind == "done" then play(ctx, 0) end
    end,

    outro = function(ctx, t)
        play(ctx, t)
    end,
})
