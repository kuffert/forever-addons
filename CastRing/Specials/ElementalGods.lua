-- Call of the Elements, Ancestors and Spirits, "Elemental Gods": the elements
-- arrive one at a time, each in its own way. Fire roars up from below, water
-- crashes in from the left, air spirals across from the right and earth drops
-- from above hard enough to shake the ring. When the spell goes off they fuse
-- into a great ring of light that carries all four symbols outward.

local _, ns = ...

local WHITE = { 1, 1, 1 }
local WAITING = { 0.45, 0.45, 0.52 }
local ARRIVAL = 0.2   -- share of the cast each entrance takes
local SEAT = 1.25     -- how far from the middle each settles, in ring sizes
local LASTS = 1.0

-- Where each settles and when it gets there.
local GODS = {
    { element = "fire",  angle = -math.pi / 2, lands = 0.26 },
    { element = "water", angle = math.pi,      lands = 0.48 },
    { element = "air",   angle = 0,            lands = 0.70 },
    { element = "earth", angle = math.pi / 2,  lands = 0.92 },
}

local function seat(ctx, god)
    return SEAT * ctx.size * math.cos(god.angle), SEAT * ctx.size * math.sin(god.angle)
end

-- The ways in. p runs from 0 to 1 and x, y is the seat.
local ENTRANCES = {
    fire = function(ctx, p, x, y, color)
        local size = ctx.size
        local head = y - size * 2.4 * (1 - p * p)
        for i = 0, 17 do
            local back = i / 17
            local sway = size * 0.35 * back * math.sin(p * 30 + i * 2.1)
            ctx:draw("flame.tga", x + sway, head - size * 1.5 * back,
                size * (0.75 - 0.5 * back), color, 1 - 0.7 * back)
        end
        ctx:draw("glow.tga", x, head, size * 1.5, color, 1)
    end,
    water = function(ctx, p, x, y, color)
        local size = ctx.size
        local head = x - size * 2.6 * (1 - p * p)
        for i = 0, 23 do
            local back = (i % 8) / 8
            local row = math.floor(i / 8) - 1
            local swell = size * 0.32 * math.sin(p * 14 - back * 6 + row)
            ctx:draw("drop.tga", head - size * 1.6 * back, y + row * size * 0.3 + swell,
                size * (0.36 - 0.2 * back), color, 1 - 0.6 * back, -math.pi / 2)
        end
        ctx:draw("glow.tga", head, y, size * 1.4, color, 1)
    end,
    air = function(ctx, p, x, y, color)
        local size = ctx.size
        local left, wide = size * 2.6 * (1 - p), size * 1.1 * (1 - p)
        ctx:draw("glow.tga", x + left + wide * math.cos(p * 9), y + wide * math.sin(p * 9),
            size * 1.5, color, 0.9)
        for i = 0, 15 do
            local q = math.max(0, p - i * 0.025)
            local turn = q * 9 + i * 0.2
            local wide = size * 1.1 * (1 - q)
            ctx:draw("swirl.tga", x + size * 2.6 * (1 - q) + wide * math.cos(turn),
                y + wide * math.sin(turn), size * (0.6 - 0.025 * i), color, 1 - i / 17, -turn * 1.5)
        end
    end,
    earth = function(ctx, p, x, y, color)
        local size = ctx.size
        local head = y + size * 2.8 * (1 - p ^ 3)
        for i = 1, 8 do
            ctx:draw("chunk.tga", x + size * 0.5 * math.sin(i * 2.4),
                head + size * (0.18 * i + 0.3 * math.cos(i * 3.1)), size * 0.22, color, 1,
                i + p * 5, "BLEND")
        end
        ctx:draw("chunk.tga", x, head, size * 0.9, color, 1, p * 2, "BLEND")
        ctx:draw("glow.tga", x, head, size * 1.3, color, 0.7)
    end,
}

local function emblem(ctx, god, color, pulse)
    local x, y = seat(ctx, god)
    local size = ctx.size
    ctx:draw("glow.tga", x, y, size * 1.25 * pulse, color, 0.7)
    ctx:draw(ctx.themes[god.element].symbol, x, y, size * 0.72 * pulse, color, 1)
end

local function colour(ctx, god) return ctx.themes[god.element].color end

local function ascend(ctx, t)
    local size = ctx.size
    local gather = math.min(1, t / 0.18)
    local spread = 1 - (1 - math.max(0, t - 0.18) / 0.82) ^ 3
    local fade = t < 0.55 and 1 or math.max(0, 1 - (t - 0.55) / 0.45)
    ctx:offset(0, 0)

    if t < 0.18 then
        -- The four rush together.
        for _, god in ipairs(GODS) do
            local x, y = seat(ctx, god)
            local near = 1 - gather * gather
            ctx:draw("glow.tga", x * near, y * near, size * 1.2, colour(ctx, god), 1)
            ctx:draw(ctx.themes[god.element].symbol, x * near, y * near, size * 0.7, WHITE, 1)
        end
        ctx:draw("glow.tga", 0, 0, size * (1 + 2 * gather), WHITE, gather)
        return
    end

    local radius = size * (0.4 + 2.1 * spread)
    ctx:draw("glow.tga", 0, 0, size * (3 + 2 * spread), WHITE, math.max(0, 1 - (t - 0.18) / 0.35))
    ctx:draw("shock.tga", 0, 0, radius * 2 / 0.84, WHITE, fade)
    ctx:draw("shock.tga", 0, 0, radius * 2.3 / 0.84, WHITE, 0.4 * fade)
    for i, god in ipairs(GODS) do
        local color = colour(ctx, god)
        local angle = god.angle + 1.4 * spread
        local x, y = radius * math.cos(angle), radius * math.sin(angle)
        for k = 1, 8 do
            local behind = angle - k * 0.11
            ctx:draw("spark.tga", radius * math.cos(behind), radius * math.sin(behind),
                size * (0.45 - 0.04 * k), color, fade * (1 - k / 9))
        end
        ctx:draw("glow.tga", x, y, size * 1.3, color, fade)
        ctx:draw(ctx.themes[god.element].symbol, x, y, size * 0.7, WHITE, fade)
    end
end

ns.special({
    id = "shaman-elemental-gods",
    class = "SHAMAN",
    group = "Call of the ...",
    variant = "Elemental Gods",
    pattern = "^Call of the ",
    preview = { "Call of the Elements", 3 },
    replaces = { motes = true, burst = true },
    lasts = LASTS,
    look = { color = WAITING, core = WAITING, symbol = "sigil.tga" },

    begin = function(ctx)
        ctx.state.core = { WAITING[1], WAITING[2], WAITING[3] }
    end,

    update = function(ctx, progress, elapsed)
        local mix, count, shake = { 0, 0, 0 }, 0, 0
        for _, god in ipairs(GODS) do
            local color = colour(ctx, god)
            local x, y = seat(ctx, god)
            local since = progress - god.lands
            if since >= 0 then
                count = count + 1
                for i = 1, 3 do mix[i] = mix[i] + color[i] end
                emblem(ctx, god, color, 1 + 0.06 * math.sin(progress * 40 + god.angle))
                if since < 0.1 then -- it arrives
                    local t = since / 0.1
                    ctx:draw("shock.tga", x, y, ctx.size * (0.6 + 2 * t), color, 1 - t)
                    ctx:draw("glow.tga", x, y, ctx.size * 2.4, color, 1 - t)
                    if god.element == "earth" then shake = 1 - t end
                end
            elseif since > -ARRIVAL then
                ENTRANCES[god.element](ctx, 1 + since / ARRIVAL, x, y, color)
            end
        end

        ctx:offset(0, -shake * ctx.size * 0.14 * math.cos(progress * 190))
        local want = WAITING
        if count > 0 then
            local top = math.max(mix[1], mix[2], mix[3])
            want = { mix[1] / top, mix[2] / top, mix[3] / top }
        end
        local core, step = ctx.state.core, math.min(1, elapsed * 14)
        for i = 1, 3 do core[i] = core[i] + (want[i] - core[i]) * step end
        ctx:core(core)
        ctx:color(count == 4 and WHITE or core)
    end,

    finish = function(ctx, kind)
        ctx:offset(0, 0)
        if kind ~= "done" then return end
        ctx:core(WHITE)
        ctx:color(WHITE)
        ascend(ctx, 0)
    end,

    outro = function(ctx, t)
        ascend(ctx, t)
    end,
})
