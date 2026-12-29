-- Earth Shock, "Fault Line": the ring jolts, cracks split out across the ground
-- and chunks of rock are thrown up and fall.
--
-- The spell is instant, so all of it happens while the ring fades.

local _, ns = ...

local EARTH = { 0.55, 0.80, 0.25 }
local AMBER = { 0.95, 0.70, 0.30 }
local STONE = { 0.66, 0.56, 0.40 }
local LASTS = 0.95 -- seconds
local TAU = 2 * math.pi
local atan2 = math.atan2 or math.atan

local function clamp(v) return math.max(0, math.min(1, v)) end
local function out3(v) return 1 - (1 - clamp(v)) ^ 3 end
local function rnd(n)
    local v = math.sin(n * 12.9898) * 43758.5453
    return v - math.floor(v)
end

-- One piece of a crack. A higher weight draws it thicker and a little past its
-- ends, which closes the joints.
local function piece(ctx, x1, y1, x2, y2, color, alpha, weight)
    local dx, dy = x2 - x1, y2 - y1
    local length = math.sqrt(dx * dx + dy * dy)
    if length <= 0 then return end
    ctx:draw("streak.tga", (x1 + x2) / 2, (y1 + y2) / 2, length / 0.8 * weight, color, alpha,
        atan2(dy, dx) - math.pi / 2)
end

local function play(ctx, t)
    local size, seed = ctx.size, ctx.state.seed
    local time = t * LASTS
    local p = clamp(time / 0.8)

    local jolt = math.max(0, 1 - time / 0.25) * size * 0.09
    ctx:offset(jolt * math.sin(time * 140), jolt * 0.6 * math.cos(time * 170))

    for i = 0, 5 do
        local angle = i / 6 * TAU + 0.4
        local reach = size * (0.7 + 0.8 * rnd(seed + i)) * out3(time / 0.18)
        local x, y = 0, 0
        for j = 1, 4 do
            local off = (rnd(seed + i * 7 + j) - 0.5) * size * 0.3
            local r = reach * j / 4
            local nx = math.cos(angle) * r - math.sin(angle) * off
            local ny = (math.sin(angle) * r + math.cos(angle) * off) * 0.55 -- flat, like ground
            piece(ctx, x, y, nx, ny, j < 3 and AMBER or EARTH, 1 - p * p, 2.6 - j * 0.4)
            x, y = nx, ny
        end
    end

    for i = 0, 9 do
        local vx, vy = (rnd(seed + i + 3) - 0.5) * 3, 1.6 + 2 * rnd(seed + i + 9)
        ctx:draw("chunk.tga", vx * size * time, (vy * time - 4.5 * time * time) * size,
            size * (0.16 + 0.16 * rnd(seed + i)), STONE, 1 - clamp((p - 0.6) / 0.4),
            time * 8 * (rnd(seed + i) - 0.5), "BLEND")
    end

    ctx:draw("shock.tga", 0, 0, size * (0.8 + 2.6 * out3(p)), AMBER, (1 - p) ^ 1.5)
end

ns.special({
    id = "shaman-fault-line",
    class = "SHAMAN",
    group = "Earth Shock",
    variant = "Fault Line",
    spells = { "Earth Shock" },
    preview = { "Earth Shock", instant = true },
    replaces = { motes = true, comet = true, burst = true },
    lasts = LASTS,
    look = { color = EARTH, core = EARTH, symbol = "fault.tga" },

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
