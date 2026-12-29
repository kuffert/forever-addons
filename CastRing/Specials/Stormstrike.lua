-- Stormstrike, "Hammer and Anvil": two charged orbs rush in from far left and
-- right, trailing lightning, and collide in the middle. Arcs blast out flat to
-- both sides, and a shockwave follows.
--
-- The spell is instant, so all of it happens while the ring fades.

local _, ns = ...

local STORM = { 0.45, 0.62, 1.00 }
local PALE = { 0.80, 0.86, 1.00 }
local DARK = { 0.24, 0.34, 0.66 }
local WHITE = { 1, 1, 1 }
local LASTS = 0.65  -- seconds, start to finish
local HIT = 0.2     -- the share of that at which the orbs meet
local FAR = 3.4     -- where they start, in ring sizes to each side
local ACROSS = math.pi / 2

local function orb(ctx, way, t)
    local size, seed = ctx.size, ctx.state.seed
    local p = t / HIT
    local x = way * size * FAR * (1 - p * p) -- slow off the mark, then slamming
    local tail = x + way * size * (0.5 + 1.8 * p)
    local beat = seed + math.floor(t * 60) + way * 13
    ctx:lightning(x, 0, tail, 0, 0.34, beat, STORM, 1)
    ctx:lightning(x, 0, tail, size * 0.25, 0.2, beat + 7, PALE, 0.8)
    ctx:lightning(x, 0, tail, -size * 0.25, 0.2, beat + 11, PALE, 0.8)
    ctx:draw("glow.tga", x, 0, size * 1.2, STORM, 1)
    ctx:draw("spark.tga", x, 0, size * 0.75, WHITE, 1)
end

local function clash(ctx, t)
    local size, state = ctx.size, ctx.state
    local since = (t - HIT) / (1 - HIT) -- 0 at the blow, 1 at the end
    local out = 1 - (1 - since) ^ 3

    if since < 0.4 then
        local flash = 1 - since / 0.4
        ctx:draw("glow.tga", 0, 0, size * (2.8 + 3 * since), PALE, flash)
        ctx:draw("glow.tga", 0, 0, size * 1.4, WHITE, flash)
    end

    -- The anvil: one hard flat line of light through the point of impact.
    if since < 0.6 then
        ctx:draw("streak.tga", 0, 0, size * (3 + 4 * out), WHITE, 1 - since / 0.6, ACROSS)
    end

    -- Arcs thrown out to both sides, keeping close to that line.
    local power = math.max(0, 1 - since / 0.75)
    if power > 0 then
        local reach = size * (0.8 + 2.4 * out)
        local beat = state.seed + math.floor(since * 16)
        for _, way in ipairs({ -1, 1 }) do
            ctx:lightning(0, 0, way * reach, 0, 0.55, beat + way, STORM, power)
            ctx:lightning(0, 0, way * reach, 0, 0.3, beat + way * 5, WHITE, power)
            ctx:lightning(0, 0, way * reach * 0.8, size * 0.55, 0.3, beat + way * 9, PALE, power * 0.8)
            ctx:lightning(0, 0, way * reach * 0.8, -size * 0.55, 0.3, beat + way * 17, PALE, power * 0.8)
        end
    end

    -- The shockwave, with a second on its heels.
    ctx:draw("shock.tga", 0, 0, size * (0.8 + 3.2 * out), STORM, (1 - since) ^ 1.4)
    if since > 0.15 then
        local late = (since - 0.15) / 0.85
        ctx:draw("shock.tga", 0, 0, size * (0.8 + 2 * (1 - (1 - late) ^ 3)), PALE, (1 - late) ^ 1.6)
    end

    local age = since * (1 - HIT) * LASTS
    for _, spark in ipairs(state.sparks) do
        local x = spark.vx * size * age * (1 - 0.5 * age)
        local y = (spark.vy * age - 2 * age * age) * size
        ctx:draw("spark.tga", x, y, size * spark.size * (1 - 0.6 * since), PALE, 1 - since * since)
    end
end

local function play(ctx, t)
    if t < HIT then
        ctx:core(DARK)
        orb(ctx, -1, t)
        orb(ctx, 1, t)
    else
        ctx:core(t < HIT + 0.2 and WHITE or STORM)
        clash(ctx, t)
    end
end

ns.special({
    id = "shaman-stormstrike",
    class = "SHAMAN",
    group = "Stormstrike",
    variant = "Hammer and Anvil",
    spells = { "Stormstrike" },
    preview = { "Stormstrike", instant = true },
    replaces = { motes = true, comet = true, burst = true },
    lasts = LASTS,
    sounds = {
        { id = "anvil", name = "Anvil Strike", file = "stormstrike_anvil.mp3" },
        { id = "thunder", name = "Thunderclap", file = "stormstrike_thunder.mp3" },
        { id = "hammers", name = "Twin Hammers", file = "stormstrike_hammers.mp3" },
    },
    look = { color = STORM, core = DARK, symbol = "hammers.tga" },

    begin = function(ctx)
        ctx.state.seed = math.random(1000)
        local sparks = {}
        for i = 1, 20 do
            sparks[i] = {
                vx = (i % 2 == 0 and 1 or -1) * (2 + 6 * math.random()),
                vy = (math.random() - 0.4) * 3,
                size = 0.14 + 0.18 * math.random(),
            }
        end
        ctx.state.sparks = sparks
    end,

    finish = function(ctx, kind)
        if kind == "done" then play(ctx, 0) end
    end,

    outro = function(ctx, t)
        play(ctx, t)
    end,
})
