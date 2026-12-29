-- Healing Wave, "Great Swell": water churns round the ring and stands up higher
-- as the cast goes on, is drawn in tight at the end, and then bursts outward as
-- curling crests behind a bright front.

local _, ns = ...

local GREEN = { 0.24, 0.86, 0.38 }
local LIME = { 0.62, 1.00, 0.50 }
local FOAM = { 0.90, 1.00, 0.84 }
local DEEP = { 0.04, 0.38, 0.20 }
local DRAW = 0.8     -- the share of the cast after which the swell draws back
local LASTS = 0.9    -- seconds the landing takes

local function clamp(v) return math.max(0, math.min(1, v)) end
local function out(t) return 1 - (1 - t) ^ 3 end
local function smooth(t) return t * t * (3 - 2 * t) end

-- One ring of water with its foam. height is 1 (low) to 3 (tall).
local function swell(ctx, size, height, angle, color, alpha)
    if alpha <= 0 then return end
    ctx:draw("swell" .. height .. ".tga", 0, 0, size, color, alpha, angle)
    ctx:draw("swell" .. height .. "edge.tga", 0, 0, size, FOAM, alpha * 0.9, angle)
end

local function gather(ctx, p)
    local s, clock = ctx.size, ctx.state.clock
    local draw = smooth(clamp((p - DRAW) / (1 - DRAW)))
    local size = s * (1.75 + 0.4 * p - 0.35 * draw)
    local height = p < 0.34 and 1 or p < 0.67 and 2 or 3
    local turn = -(clock * 0.8 + p * p * 4)
    local mix = clamp((p * 3) % 1 * 4) -- one height fading into the next
    ctx.state.turn = turn

    ctx:draw("front.tga", 0, 0, size, GREEN, 0.4 * p)
    if height > 1 then swell(ctx, size, height - 1, turn, GREEN, (1 - mix) * 0.8) end
    swell(ctx, size * 1.07, height, turn * 0.6 + 1.3, DEEP, 0.8 * p * (height > 1 and mix or 1))
    swell(ctx, size, height, turn, GREEN, (0.35 + 0.6 * p) * (height > 1 and mix or clamp(p * 6)))
end

local function burst(ctx, t)
    local s, g = ctx.size, out(t)
    local turn = ctx.state.turn - g * 1.6
    ctx:core(t < 0.2 and FOAM or GREEN)

    ctx:draw("glow.tga", 0, 0, s * (1 + g), LIME, 0.5 * (1 - t))
    swell(ctx, s * (1.8 + 1.4 * g), 3, turn, GREEN, 1 - t)
    swell(ctx, s * (1.6 + 1.1 * out(clamp(t * 1.2 - 0.2))), 2, turn * 0.7 + 2, LIME, clamp(t * 6) * (1 - t))
    ctx:draw("front.tga", 0, 0, s * (1.2 + 2.2 * g), FOAM, (1 - t) ^ 1.5)

    -- Spray thrown ahead of it.
    for i = 0, 15 do
        local angle = i * 2.4
        local far = s * (0.55 + 0.95 * g * (0.7 + 0.075 * ((i * 7) % 5)))
        ctx:draw("glow.tga", far * math.cos(angle), far * math.sin(angle),
            s * (0.1 + 0.03 * (i % 3)) * (1 - t * 0.5), i % 2 == 1 and LIME or FOAM, 1 - t)
    end
end

ns.special({
    id = "shaman-great-swell",
    class = "SHAMAN",
    group = "Healing Wave",
    variant = "Great Swell",
    spells = { "Healing Wave" },
    preview = { "Healing Wave", 3 },
    replaces = { motes = true, comet = true, burst = true },
    lasts = LASTS,
    look = { color = GREEN, core = GREEN, symbol = "curl.tga" },

    begin = function(ctx)
        ctx.state.clock = 0
        ctx.state.turn = -4 -- an instant has no cast to set it
    end,

    update = function(ctx, progress, elapsed)
        ctx.state.clock = ctx.state.clock + elapsed
        gather(ctx, progress)
    end,

    finish = function(ctx, kind)
        if kind == "done" then burst(ctx, 0) end
    end,

    outro = function(ctx, t)
        burst(ctx, t)
    end,
})
