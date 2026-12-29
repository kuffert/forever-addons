-- Totemic Call, "Spirit Step": four ghostly totems flicker far out and dissolve
-- into wisps of their own colour. The wisps sweep round in one shared spiral,
-- close at the middle with a soft flash, and four totems ripple outward into
-- place round the ring.
--
-- The spell is instant, so all of it happens while the ring fades.

local _, ns = ...

local SPIRIT = { 0.55, 0.95, 0.86 }
local DEEP = { 0.16, 0.40, 0.42 }
local WHITE = { 1, 1, 1 }
local LASTS = 1.1     -- seconds, start to finish
local LEAVE = 0.13    -- the share of that at which the ghosts dissolve
local CLOSE = 0.5     -- and at which the wisps meet
local FAR = 2.7       -- where the ghosts stand, in ring sizes
local HOME = 1.18     -- where the totems end up
local SWEEP = 4.4     -- radians each wisp turns on its way in
local TRAIL = 9
local ELEMENTS = { "fire", "water", "earth", "air" }

local function ghosts(ctx, t)
    local size = ctx.size
    local p = t / (LEAVE + 0.06)
    if p >= 1 then return end
    for i, element in ipairs(ELEMENTS) do
        local theme = ctx.themes[element]
        local angle = ctx.state.turn + i * math.pi / 2
        local x, y = FAR * size * math.cos(angle), FAR * size * math.sin(angle)
        local flicker = 0.65 + 0.35 * math.sin(t * 240 + i * 2)
        local alpha = (t < LEAVE and 1 or 1 - (t - LEAVE) / 0.06) * flicker
        ctx:draw("glow.tga", x, y, size * 1.2, theme.color, 0.5 * alpha)
        ctx:draw("totem.tga", x, y + size * 0.3 * p * p, size * 0.6, theme.color, alpha)
    end
end

local function wisps(ctx, t)
    local size = ctx.size
    if t < LEAVE or t >= CLOSE then return end
    local p = (t - LEAVE) / (CLOSE - LEAVE)
    for i, element in ipairs(ELEMENTS) do
        local color = ctx.themes[element].color
        local start = ctx.state.turn + i * math.pi / 2
        for k = TRAIL, 0, -1 do
            local q = p - k * 0.035
            if q >= 0 then
                local radius = FAR * size * (1 - q ^ 1.7)
                local angle = start + SWEEP * q ^ 1.3
                local x, y = radius * math.cos(angle), radius * math.sin(angle)
                local fade = 1 - k / (TRAIL + 1)
                ctx:draw("spark.tga", x, y, size * (0.1 + 0.34 * fade), color, fade)
                if k == 0 then
                    ctx:draw("glow.tga", x, y, size * 0.7, color, 0.75)
                    ctx:draw("swirl.tga", x, y, size * 0.46, color, 0.9, angle)
                end
            end
        end
    end
    -- The drain they are going down.
    ctx:draw("shock.tga", 0, 0, size * (3.2 - 2.2 * p), SPIRIT, 0.45 * p)
    ctx:draw("glow.tga", 0, 0, size * (0.8 + 1.4 * p), SPIRIT, 0.55 * p)
end

local function arrive(ctx, t)
    local size = ctx.size
    if t < CLOSE then return end
    local since = t - CLOSE

    if since < 0.2 then
        local flash = 1 - since / 0.2
        ctx:draw("glow.tga", 0, 0, size * (2 + 4 * since), SPIRIT, flash)
        ctx:draw("glow.tga", 0, 0, size * 1.3, WHITE, flash)
    end
    for _, ripple in ipairs({ 0, 0.09 }) do
        local p = (since - ripple) / 0.4
        if p >= 0 and p < 1 then
            ctx:draw("shock.tga", 0, 0, size * (0.6 + 3 * (1 - (1 - p) ^ 3)), SPIRIT, (1 - p) ^ 1.5)
        end
    end

    local out = 1 - (1 - math.min(1, since / 0.18)) ^ 3
    local fade = t < 0.8 and 1 or math.max(0, 1 - (t - 0.8) / 0.2)
    for i, element in ipairs(ELEMENTS) do
        local theme = ctx.themes[element]
        local angle = i * math.pi / 2
        local x, y = HOME * size * out * math.cos(angle), HOME * size * out * math.sin(angle)
        ctx:draw("glow.tga", x, y, size * 0.95, theme.color, 0.65 * fade)
        ctx:draw("totem.tga", x, y, size * 0.54 * (0.5 + 0.5 * out), theme.color, fade, 0, "BLEND")
        ctx:draw("totem.tga", x, y, size * 0.54 * (0.5 + 0.5 * out), theme.color, 0.45 * fade)
        local p = (since - 0.18) / 0.25
        if p >= 0 and p < 1 then
            ctx:draw("shock.tga", x, y, size * (0.4 + 0.9 * p), theme.color, 1 - p)
        end
    end

    -- Motes left drifting up.
    for _, mote in ipairs(ctx.state.motes) do
        ctx:draw("spark.tga", mote.x * size, (mote.y + mote.rise * since * LASTS) * size,
            size * mote.size, SPIRIT, fade * math.min(1, since / 0.1))
    end
end

local function play(ctx, t)
    ctx:core(t >= CLOSE and t < CLOSE + 0.14 and WHITE or DEEP)
    ghosts(ctx, t)
    wisps(ctx, t)
    arrive(ctx, t)
end

ns.special({
    id = "shaman-spirit-step",
    class = "SHAMAN",
    group = "Totemic Call",
    variant = "Spirit Step",
    spells = { "Totemic Call" },
    preview = { "Totemic Call", instant = true },
    replaces = { motes = true, comet = true, burst = true },
    lasts = LASTS,
    look = { color = SPIRIT, core = DEEP, symbol = "spirit.tga" },

    begin = function(ctx)
        -- The ghosts stand near the diagonals, a little differently each time.
        ctx.state.turn = math.pi / 4 + (math.random() - 0.5) * 0.4
        local motes = {}
        for i = 1, 16 do
            motes[i] = {
                x = (math.random() - 0.5) * 2.8,
                y = (math.random() - 0.5) * 2.2,
                rise = 0.3 + 0.9 * math.random(),
                size = 0.08 + 0.12 * math.random(),
            }
        end
        ctx.state.motes = motes
    end,

    finish = function(ctx, kind)
        if kind == "done" then play(ctx, 0) end
    end,

    outro = function(ctx, t)
        play(ctx, t)
    end,
})
