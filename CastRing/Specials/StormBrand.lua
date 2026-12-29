-- Stormstrike, "Storm Brand": one hard strike from the upper right stamps a
-- crackling storm mark onto the ring and splits cracks of lightning outward.
-- The mark spins, sputters and burns out, a nod to what the spell leaves on its
-- target. It runs on its own clock and reads nothing from the target.

local _, ns = ...

local STORM = { 0.45, 0.62, 1.00 }
local PALE = { 0.80, 0.86, 1.00 }
local DARK = { 0.24, 0.34, 0.66 }
local WHITE = { 1, 1, 1 }
local LASTS = 1.1
local THIRD = 2 * math.pi / 3

-- The mark: a broken circle with three hooked spokes.
local function mark(ctx, turn, alpha, seed)
    local size = ctx.size
    local out, rim = size * 0.82, size * 0.56
    local function at(radius, angle) return radius * math.cos(angle), radius * math.sin(angle) end
    for i = 0, 2 do
        local angle = turn + i * THIRD
        local ax, ay = at(rim, angle)
        local bx, by = at(out, angle)
        ctx:lightning(ax, ay, bx, by, 0.3, i, WHITE, alpha)
        local hx, hy = at(out * 1.12, angle + 0.55)
        ctx:lightning(bx, by, hx, hy, 0.3, i + 5, STORM, alpha)
        for k = 0, 2 do
            local x1, y1 = at(out, angle + k * 0.5)
            local x2, y2 = at(out, angle + (k + 1) * 0.5)
            ctx:lightning(x1, y1, x2, y2, 0.22, seed + i * 7 + k, STORM, alpha)
        end
        ctx:draw("spark.tga", bx, by, size * 0.34, PALE, alpha)
    end
end

local function play(ctx, t)
    local size, state = ctx.size, ctx.state
    local age = t * LASTS

    -- The blow knocks the ring about.
    local jolt = math.max(0, 1 - age / 0.18)
    ctx:offset(-size * 0.12 * jolt * math.cos(age * 90), -size * 0.12 * jolt * math.cos(age * 75))

    -- The strike itself.
    if age < 0.16 then
        local power = 1 - age / 0.16
        ctx:lightning(size * 2.6, size * 3, 0, 0, 0.62, state.seed, STORM, power)
        ctx:lightning(size * 2.6, size * 3, 0, 0, 0.62, state.seed, WHITE, power)
    end
    if age < 0.25 then
        local flash = 1 - age / 0.25
        ctx:draw("glow.tga", 0, 0, size * 3.4, PALE, flash)
        ctx:draw("glow.tga", 0, 0, size * 1.5, WHITE, flash)
        ctx:draw("shock.tga", 0, 0, size * (0.8 + 2.6 * (age / 0.25)), STORM, flash)
    end

    -- Cracks splitting outward, racing to full length and then dimming.
    if age < 0.55 then
        local reach = 1 - (1 - math.min(1, age / 0.12)) ^ 2
        local alpha = math.min(1, (0.55 - age) / 0.3)
        for i, crack in ipairs(state.cracks) do
            local c, s = math.cos(crack.angle), math.sin(crack.angle)
            local far = size * (0.5 + crack.length * reach)
            local points = ctx:lightning(size * 0.5 * c, size * 0.5 * s, far * c, far * s,
                0.34, state.seed + i * 29, PALE, alpha)
            local fork = points[math.ceil(#points / 2)]
            local side = crack.angle + crack.side
            ctx:lightning(fork[1], fork[2], fork[1] + size * 0.5 * reach * math.cos(side),
                fork[2] + size * 0.5 * reach * math.sin(side), 0.2, state.seed + i, STORM, alpha)
        end
    end

    -- The mark, stamped large, settling, then sputtering out.
    local beat = math.floor(age / 0.06)
    local alpha = 1
    if age > 0.4 and (beat * 7) % 5 == 0 then alpha = 0.3 end
    if t > 0.75 then alpha = alpha * (1 - t) / 0.25 end
    mark(ctx, age * 4.5 - age * age * 1.3, alpha, state.seed + beat)
    ctx:draw("glow.tga", 0, 0, size * 2.1, STORM, 0.5 * alpha)

    -- Embers dropping off the mark.
    for i, ember in ipairs(state.embers) do
        local since = age - ember.born
        if since > 0 and since < 0.35 then
            local x = size * 0.82 * math.cos(ember.angle)
            local y = size * (0.82 * math.sin(ember.angle) - 3 * since * since - 0.3 * since)
            ctx:draw("spark.tga", x, y, size * 0.2, PALE, 1 - since / 0.35)
        end
    end

    ctx:core(age < 0.2 and WHITE or (alpha > 0.5 and STORM or DARK))
end

ns.special({
    id = "shaman-storm-brand",
    class = "SHAMAN",
    group = "Stormstrike",
    variant = "Storm Brand",
    spells = { "Stormstrike" },
    preview = { "Stormstrike", instant = true },
    replaces = { motes = true, comet = true, burst = true },
    lasts = LASTS,
    sounds = {
        { id = "sear", name = "Searing Brand", file = "stormbrand_sear.mp3" },
        { id = "sigil", name = "Charged Sigil", file = "stormbrand_sigil.mp3" },
        { id = "chime", name = "Rune Chime", file = "stormbrand_chime.mp3" },
    },
    look = { color = STORM, core = DARK, symbol = "brand.tga" },

    begin = function(ctx)
        ctx.state.seed = math.random(1000)
        local cracks, embers = {}, {}
        for i = 1, 6 do
            cracks[i] = {
                angle = i * math.pi / 3 + (math.random() - 0.5) * 0.5,
                length = 0.9 + 0.9 * math.random(),
                side = (i % 2 == 0 and 1 or -1) * 0.8,
            }
        end
        for i = 1, 14 do
            embers[i] = { born = 0.2 + 0.7 * math.random(), angle = math.random() * 6.28 }
        end
        ctx.state.cracks, ctx.state.embers = cracks, embers
    end,

    finish = function(ctx, kind)
        if kind == "done" then play(ctx, 0) end
    end,

    outro = function(ctx, t)
        play(ctx, t)
    end,
})
