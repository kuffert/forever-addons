-- Lesser Healing Wave, "Surge": a small swell spins up, is pulled in tight while
-- the middle brightens, and is let go as one quick burst of crests.

local _, ns = ...

local GREEN = { 0.24, 0.86, 0.38 }
local LIME = { 0.62, 1.00, 0.50 }
local FOAM = { 0.90, 1.00, 0.84 }
local DRAW = 0.72    -- the share of the cast after which it is pulled in
local LASTS = 0.75   -- seconds the landing takes

local function clamp(v) return math.max(0, math.min(1, v)) end
local function out(t) return 1 - (1 - t) ^ 3 end
local function smooth(t) return t * t * (3 - 2 * t) end

local function swell(ctx, size, height, angle, color, alpha)
    if alpha <= 0 then return end
    ctx:draw("swell" .. height .. ".tga", 0, 0, size, color, alpha, angle)
    ctx:draw("swell" .. height .. "edge.tga", 0, 0, size, FOAM, alpha * 0.9, angle)
end

local function gather(ctx, p)
    local s = ctx.size
    local draw = smooth(clamp((p - DRAW) / (1 - DRAW)))
    local size = s * (1.66 + 0.3 * smooth(p) - 0.24 * draw)
    ctx.state.turn = -(ctx.state.clock * 1.6 + p * 2)
    ctx:core(p > DRAW and LIME or GREEN)
    ctx:draw("front.tga", 0, 0, size, LIME, 0.5 * p)
    swell(ctx, size, p < 0.5 and 1 or 2, ctx.state.turn, GREEN, clamp(p * 3))
end

local function release(ctx, t)
    local s, g = ctx.size, out(t)
    ctx:core(t < 0.2 and FOAM or GREEN)

    ctx:draw("glow.tga", 0, 0, s * (0.9 + 0.5 * g), LIME, 0.45 * (1 - t))
    swell(ctx, s * (1.65 + 0.8 * g), 2, ctx.state.turn - g, GREEN, 1 - t)
    ctx:draw("front.tga", 0, 0, s * (1.1 + 1.3 * g), FOAM, (1 - t) ^ 1.5)

    for i = 0, 7 do
        local angle = i * 2.4
        local far = s * (0.55 + 0.55 * g * (0.7 + 0.075 * ((i * 7) % 5)))
        ctx:draw("glow.tga", far * math.cos(angle), far * math.sin(angle),
            s * (0.1 + 0.03 * (i % 3)) * (1 - t * 0.5), i % 2 == 1 and LIME or FOAM, 1 - t)
    end
end

ns.special({
    id = "shaman-surge",
    class = "SHAMAN",
    group = "Lesser Healing Wave",
    variant = "Surge",
    spells = { "Lesser Healing Wave" },
    preview = { "Lesser Healing Wave", 1.5 },
    replaces = { motes = true, comet = true, burst = true },
    lasts = LASTS,
    look = { color = GREEN, core = GREEN, symbol = "ripple.tga" },

    begin = function(ctx)
        ctx.state.clock = 0
        ctx.state.turn = -4 -- an instant has no cast to set it
    end,

    update = function(ctx, progress, elapsed)
        ctx.state.clock = ctx.state.clock + elapsed
        gather(ctx, progress)
    end,

    finish = function(ctx, kind)
        if kind == "done" then release(ctx, 0) end
    end,

    outro = function(ctx, t)
        release(ctx, t)
    end,
})
