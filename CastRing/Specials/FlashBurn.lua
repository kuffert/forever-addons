-- Flame Shock, "Flash Burn": a white-hot blast as it lands, then sparks sizzle
-- round the ring under a little smoke and die away.
--
-- The spell is instant, so all of it happens while the ring fades.

local _, ns = ...

local FIRE = { 1.00, 0.32, 0.12 }
local GOLD = { 1.00, 0.75, 0.25 }
local WHITE = { 1, 1, 1 }
local SMOKE = { 0.62, 0.56, 0.52 }
-- Longer than the effect itself, so that the ring's own fade does not swallow
-- the sizzle.
local LASTS = 1.3 -- seconds
local TAU = 2 * math.pi
local atan2 = math.atan2 or math.atan

local function clamp(v) return math.max(0, math.min(1, v)) end
local function out3(v) return 1 - (1 - clamp(v)) ^ 3 end
local function rnd(n)
    local v = math.sin(n * 12.9898) * 43758.5453
    return v - math.floor(v)
end

local function blast(ctx, time)
    local size = ctx.size
    if time < 0.3 then
        local q = clamp(time / 0.22)
        for i = 0, 11 do
            local angle = i / 12 * TAU
            local d = size * (0.4 + 1.1 * out3(q))
            ctx:draw("flame.tga", math.cos(angle) * d, math.sin(angle) * d, size * 0.75 * (1 - 0.4 * q),
                i % 2 == 1 and GOLD or FIRE, 1 - clamp((time - 0.12) / 0.18), angle - math.pi / 2)
        end
        ctx:draw("shock.tga", 0, 0, size * (0.7 + 2.8 * out3(time / 0.3)), GOLD, 1 - time / 0.3)
    end
    if time < 0.18 then
        local q = time / 0.18
        ctx:draw("glow.tga", 0, 0, size * (2.2 + 1.4 * out3(q)), GOLD, 1 - q * q)
        ctx:draw("glow.tga", 0, 0, size * 1.5, WHITE, 1 - q)
    end
end

-- Sparks that pop on and off in place, a new set eighteen times a second.
local function sizzle(ctx, time, left)
    local size = ctx.size
    local beat = ctx.state.seed + math.floor(time * 18) * 31
    for i = 0, 21 do
        local k = beat + i * 7
        if rnd(k) <= left then
            local angle = rnd(k + 5) * TAU
            local d = size * 0.43 * (0.9 + 0.9 * rnd(k + 6))
            local x, y = math.cos(angle) * d, math.sin(angle) * d
            ctx:draw("spark.tga", x, y, size * (0.14 + 0.22 * rnd(k + 1)), rnd(k + 2) > 0.6 and WHITE or GOLD, left)
            if rnd(k + 3) > 0.5 then -- a fleck spat off it
                local way, reach = rnd(k + 4) * TAU, size * 0.22
                local dx, dy = math.cos(way) * reach, math.sin(way) * reach
                ctx:draw("streak.tga", x + dx / 2, y + dy / 2, reach / 0.8 * 0.7, GOLD, left,
                    atan2(dy, dx) - math.pi / 2)
            end
        end
    end
end

local function smoke(ctx, time)
    local size = ctx.size
    for i = 0, 5 do
        local u = time - 0.25 - i * 0.07
        if u >= 0 then
            ctx:draw("glow.tga", (rnd(i + 11) - 0.5) * size * 0.9 + math.sin(u * 7 + i) * size * 0.1,
                size * (0.25 + u * 1.3), size * (0.4 + u * 0.9), SMOKE, 0.45 * (1 - clamp(u / 0.6)), 0, "BLEND")
        end
    end
end

local function play(ctx, t)
    local time = t * LASTS
    local left = 1 - clamp((time - 0.25) / 0.75)
    ctx:core(time < 0.1 and WHITE or FIRE)
    ctx:draw("glow.tga", 0, 0, ctx.size * 1.6, FIRE, 0.7 * left)
    blast(ctx, time)
    if time > 0.1 and time < 1.05 then sizzle(ctx, time, left) end
    smoke(ctx, time)
end

ns.special({
    id = "shaman-flash-burn",
    class = "SHAMAN",
    group = "Flame Shock",
    variant = "Flash Burn",
    spells = { "Flame Shock" },
    preview = { "Flame Shock", instant = true },
    replaces = { motes = true, comet = true, burst = true },
    lasts = LASTS,
    look = { color = FIRE, core = FIRE, symbol = "blaze.tga" },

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
