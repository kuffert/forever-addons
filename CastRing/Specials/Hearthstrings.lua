-- Hearthstone, "Hearthstrings": the ring becomes three harp strings round a
-- campfire. The fire is struck alight and grows through the cast; ten notes
-- rise from it, and each one plucks the strings as it lands, which makes the
-- fire leap. Near the end the strings strum wildly. Landing blows the strings
-- out as rings and sends the fire up in a column; an interrupt snaps the
-- strings and douses the fire.
--
-- Times below are in "story seconds": the cast's progress on a ten second
-- clock, so pushback moves the picture with the cast. The sound is made for ten
-- seconds (tools/make_cast_sounds.js).

local _, ns = ...

local CYAN, GOLD, VIOLET = { 0.45, 0.95, 1 }, { 1, 0.80, 0.38 }, { 0.82, 0.60, 1 }
local STRINGS = { { r = 0.80, color = CYAN }, { r = 0.92, color = GOLD }, { r = 1.04, color = VIOLET } }
local NOTE_COLORS = { GOLD, { 1, 0.58, 0.30 }, CYAN, VIOLET, { 0.60, 1, 0.60 } }
local RED, ORANGE, YELLOW = { 0.82, 0.16, 0.03 }, { 1, 0.46, 0.05 }, { 1, 0.78, 0.22 }
local HOT, WHITE = { 1, 0.95, 0.75 }, { 1, 1, 1 }
local WOOD, STONE, SMOKE = { 0.30, 0.17, 0.09 }, { 0.36, 0.34, 0.36 }, { 0.50, 0.48, 0.50 }

local LASTS, BREAKS = 1.1, 1.2
local SEGMENTS = 56      -- pieces in each string
local TAU = 2 * math.pi
local atan2 = math.atan2 or math.atan

local function clamp(v) return math.max(0, math.min(1, v)) end
local function ramp(v, from, to) return clamp((v - from) / (to - from)) end
local function out(p) return 1 - (1 - p) ^ 3 end
-- A repeatable number from 0 to 1.
local function chance(n)
    local v = math.sin(n * 12.9898) * 43758.5453
    return v - math.floor(v)
end

local function born(i) return 0.35 + (i - 1) * 0.92 end -- when a note leaves the fire
local function struck(i) return born(i) + 0.6 end      -- and when it reaches the string
local function noteAngle(i) return math.pi / 2 - (i - 1) * TAU / 10 end

-- How hard the fire is leaping from the latest plucks.
local function leap(u)
    local kick = 0
    for i = 1, 10 do
        local age = u - struck(i)
        if age >= 0 and age < 1 then kick = kick + math.exp(-age * 6) end
    end
    return math.min(1, kick)
end

-- How far a string is pushed off its circle at an angle.
local function wave(u, clock, unit, angle, k)
    local push = 0
    for i = 1, 10 do
        local age = u - struck(i)
        if age >= 0 and age < 2.2 then
            local d = angle - noteAngle(i)
            d = atan2(math.sin(d), math.cos(d))
            local near = math.abs(d) - age * 2.6
            push = push + 0.14 * math.exp(-near * near * 7 - age * 1.3) * math.sin(age * 34 + k)
        end
    end
    local strum = ramp(u, 8.6, 10)
    if strum > 0 then
        push = push + strum * 0.11 * math.sin(angle * 10 + clock * 26 + k * 2) * math.sin(clock * 19 + k)
    end
    return push * unit
end

local function piece(ctx, x1, y1, x2, y2, color, alpha)
    local dx, dy = x2 - x1, y2 - y1
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.5 then return end
    ctx:draw("cord.tga", (x1 + x2) / 2, (y1 + y2) / 2, length / 0.8, color, alpha,
        atan2(dy, dx) - math.pi / 2)
end

local function strings(ctx, u, clock, unit)
    for k, string in ipairs(STRINGS) do
        local shown = math.floor(SEGMENTS * ramp(u, (k - 1) * 0.2, 2 + (k - 1) * 0.3) + 0.5)
        local lastX, lastY
        for i = 0, shown do
            local angle = math.pi / 2 - i / SEGMENTS * TAU
            local r = string.r * unit + wave(u, clock, unit, angle, k)
            local x, y = math.cos(angle) * r, math.sin(angle) * r
            if lastX then piece(ctx, lastX, lastY, x, y, string.color, 0.95) end
            lastX, lastY = x, y
        end
    end
end

-- A flame tongue, standing with its foot at x, y.
local function tongue(ctx, x, y, size, color, alpha, lean, blend)
    ctx:draw("tongue.tga", x - math.sin(lean) * size * 0.4, y + math.cos(lean) * size * 0.4,
        size, color, alpha, lean, blend)
end

-- Tongues that are born at the foot, climb, lean and burn out.
local FLAMES = {
    { count = 7, color = RED,    wide = 0.30, size = 0.66, rise = 0.34, rate = 0.9, blend = "BLEND", alpha = 0.85, seed = 11 },
    { count = 7, color = ORANGE, wide = 0.21, size = 0.54, rise = 0.27, rate = 1.15, blend = "BLEND", alpha = 0.9, seed = 37 },
    { count = 6, color = YELLOW, wide = 0.11, size = 0.40, rise = 0.17, rate = 1.45, blend = "ADD", alpha = 0.75, seed = 71 },
}

-- height runs 0 (out) to about 1.5 (roaring); spread widens it.
local function flames(ctx, clock, unit, base, height, spread, alpha)
    if height <= 0 or alpha <= 0 then return end
    local sway = math.sin(clock * 2.3) * 0.08 + math.sin(clock * 5.1) * 0.04
    -- The body that stays: broad, flickering, never quite the same height.
    for i = -1, 1 do
        local tall = height * (1 - 0.22 * math.abs(i)) * (1 + 0.1 * math.sin(clock * 13 + i * 2.1))
        tongue(ctx, i * unit * 0.13 * spread, base, unit * 0.78 * tall,
            RED, 0.9 * alpha, sway - i * 0.2, "BLEND")
        tongue(ctx, i * unit * 0.09 * spread, base, unit * 0.56 * tall * (1 + 0.08 * math.sin(clock * 17 + i)),
            ORANGE, 0.95 * alpha, sway * 0.8 - i * 0.14, "BLEND")
    end
    for _, layer in ipairs(FLAMES) do
        for i = 1, layer.count do
            local seed = layer.seed + i * 3.7
            local age = clock * layer.rate + i / layer.count
            local life, turn = age % 1, math.floor(age)
            local side = chance(seed + turn * 1.3) * 2 - 1
            local x = side * unit * layer.wide * spread * (1 - 0.6 * life)
                + math.sin(clock * 7 + seed) * unit * 0.035 * life + sway * unit * 0.4 * life
            local y = base + life * unit * layer.rise * height
            local size = unit * layer.size * height * (0.45 + 0.55 * math.sin(math.pi * math.min(1, life + 0.2)))
                * (0.8 + 0.4 * chance(seed + turn * 2.9))
            tongue(ctx, x, y, size, layer.color, layer.alpha * alpha * (1 - life * life),
                -side * 0.25 * (1 - life) + sway, layer.blend)
        end
    end
    -- The white-hot heart.
    for i = -1, 1, 2 do
        tongue(ctx, i * unit * 0.05, base, unit * (0.27 + 0.05 * math.sin(clock * 21 + i)) * height,
            HOT, 0.9 * alpha, sway + i * 0.12 * math.sin(clock * 9 + i), "ADD")
    end
end

local function stones(ctx, clock, unit, base, front, lit)
    local from, to = front and 1 or 6, front and 5 or 9
    for i = from, to do
        -- Five across the front, four behind.
        local angle = front and (math.pi + 0.25 + (i - 1) * (math.pi - 0.5) / 4)
            or (0.55 + (i - 6) * (math.pi - 1.1) / 3)
        local x, y = math.cos(angle) * unit * 0.45, base + math.sin(angle) * unit * 0.13
        local size = unit * (front and 0.19 or 0.14) * (0.85 + 0.3 * chance(i * 5.3))
        ctx:draw("chunk.tga", x, y, size, STONE, 1, chance(i * 9.1) * TAU, "BLEND")
        ctx:draw("glow.tga", x * 0.9, y + size * 0.18, size * 0.9, ORANGE,
            lit * (0.45 + 0.15 * math.sin(clock * 11 + i * 1.9)))
    end
end

local LOGS = { { x = 0.02, y = 0.07, turn = 0.05 }, { x = -0.09, y = 0.0, turn = 0.42 }, { x = 0.09, y = 0.0, turn = -0.42 } }

local function logs(ctx, clock, unit, base, lit)
    for i, log in ipairs(LOGS) do
        local x, y = log.x * unit, base + log.y * unit
        ctx:draw("log.tga", x, y, unit * 0.74, WOOD, 1, log.turn, "BLEND")
        ctx:draw("logember.tga", x, y, unit * 0.74, ORANGE,
            lit * (0.7 + 0.3 * math.sin(clock * 3.1 + i * 2.4)), log.turn)
    end
    for i = 1, 7 do -- the bed of coals
        local x = (chance(i * 2.7) - 0.5) * unit * 0.5
        ctx:draw("glow.tga", x, base - unit * 0.02 + chance(i * 4.1) * unit * 0.06, unit * 0.13,
            i % 3 == 0 and YELLOW or ORANGE, lit * (0.5 + 0.4 * math.sin(clock * (4 + i) + i * 3)))
    end
end

local function embers(ctx, clock, unit, base, strength)
    if strength <= 0 then return end
    for i = 1, 18 do
        local age = clock * (0.35 + 0.35 * chance(i)) + chance(i + 40)
        local life, turn = age % 1, math.floor(age)
        local x = (chance(i + turn * 7.3) - 0.5) * unit * 0.5 + math.sin(clock * 3 + i) * unit * 0.12 * life
        local y = base + unit * 0.12 + life * unit * (0.5 + 0.7 * chance(i + turn))
        ctx:draw("spark.tga", x, y, unit * (0.03 + 0.05 * chance(i + 9)) * (1 - 0.5 * life),
            life < 0.4 and HOT or ORANGE, strength * math.sin(math.pi * life))
    end
end

local function smoke(ctx, clock, unit, base, alpha, count, tall, color)
    if alpha <= 0 then return end
    for i = 1, count do
        local life = (clock * 0.45 + i / count) % 1
        ctx:draw("glow.tga", math.sin(life * 5 + i * 2) * unit * 0.1 * (1 + life),
            base + unit * (0.25 + tall * life), unit * (0.18 + 0.4 * life), color,
            alpha * math.sin(math.pi * life), 0, "BLEND")
    end
end

-- Sparks spat out of the fire by each pluck.
local function spit(ctx, u, unit, base)
    for i = 1, 10 do
        local age = u - struck(i)
        if age >= 0 and age < 0.6 then
            for k = 1, 4 do
                local vx = (chance(i * 13 + k) - 0.5) * 1.6
                local vy = 0.9 + chance(i * 7 + k * 3) * 1.1
                ctx:draw("spark.tga", vx * age * unit, base + unit * (0.2 + vy * age - 1.9 * age * age),
                    unit * 0.075 * (1 - age), HOT, 1 - age / 0.6)
            end
        end
    end
end

local function fire(ctx, clock, unit, base, height, spread, lit, u)
    ctx:draw("glow.tga", 0, base + unit * 0.2, unit * (0.9 + 0.7 * height), ORANGE,
        lit * (0.42 + 0.08 * math.sin(clock * 9) + 0.05 * math.sin(clock * 23)))
    smoke(ctx, clock, unit, base, 0.16 * math.min(1, height * 2), 4, 0.95, SMOKE)
    stones(ctx, clock, unit, base, false, lit)
    logs(ctx, clock, unit, base, lit)
    flames(ctx, clock, unit, base + unit * 0.03, height, spread, 1)
    stones(ctx, clock, unit, base, true, lit)
    embers(ctx, clock, unit, base, math.min(1, height * 1.5))
    if u then spit(ctx, u, unit, base) end
end

local function note(ctx, i, x, y, size, alpha, turn)
    local color = NOTE_COLORS[(i - 1) % #NOTE_COLORS + 1]
    ctx:draw("glow.tga", x, y, size * 1.5, color, 0.5 * alpha)
    ctx:draw(i % 3 == 2 and "note2.tga" or "note1.tga", x, y, size, color, alpha, turn or 0, "BLEND")
end

local function notes(ctx, u, clock, unit)
    for i = 1, 10 do
        local p = ramp(u, born(i), struck(i))
        if p > 0 then
            local angle = noteAngle(i)
            local r = (0.2 + 0.72 * out(p)) * unit + wave(u, clock, unit, angle, 2)
            local hop = math.sin(p * math.pi) * unit * 0.2
            local x, y = math.cos(angle) * r, math.sin(angle) * r + hop
            local ping = p >= 1 and 1 - ramp(u, struck(i), struck(i) + 0.45) or 0
            note(ctx, i, x, y, unit * (0.27 + 0.1 * ping), 1)
            if ping > 0 then
                local color = NOTE_COLORS[(i - 1) % #NOTE_COLORS + 1]
                ctx:draw("shock.tga", x, y, unit * (0.2 + 0.6 * (1 - ping)), color, ping)
            end
        end
    end
end

local function baseOf(unit) return -0.28 * unit end

local function cast(ctx, u)
    local state, unit = ctx.state, ctx.size * 1.35
    local clock, base = state.clock, baseOf(unit)
    -- Struck alight, catching, burning higher, roaring at the end.
    local height = 0.25 * ramp(u, 0.25, 0.9) + 0.6 * ramp(u, 0.9, 7.5) + 0.3 * ramp(u, 8.6, 10)
    local kick = leap(u)
    fire(ctx, clock, unit, base, height * (1 + 0.3 * kick), 0.6 + 0.4 * ramp(u, 0.5, 6),
        clamp(0.15 + ramp(u, 0.25, 4) + 0.2 * kick), u)
    if u < 0.5 then -- the striking of the flint
        local p = u / 0.5
        for k = 1, 9 do
            local angle = chance(k * 3.1) * math.pi
            ctx:draw("spark.tga", math.cos(angle) * unit * 0.4 * out(p),
                base + math.sin(angle) * unit * 0.35 * out(p), unit * 0.09 * (1 - p), HOT, 1 - p)
        end
    end
    strings(ctx, u, clock, unit)
    notes(ctx, u, clock, unit)
    local shake = ramp(u, 9, 10) * unit * 0.012
    ctx:offset(shake * math.sin(clock * 71), shake * math.cos(clock * 57))
end

local function land(ctx, t)
    local state, unit = ctx.state, ctx.size * 1.35
    local clock, base = state.clock, baseOf(unit)
    local age = t * LASTS
    local fade = 1 - ramp(age, 0.45, LASTS)
    ctx:offset(0, 0)
    -- The fire goes up in a column.
    local column = out(ramp(age, 0, 0.25))
    fire(ctx, clock, unit, base, (1.15 + 0.7 * column) * (1 - 0.5 * ramp(age, 0.4, LASTS)), 1, fade)
    for i = 1, 3 do
        local tall = unit * (1.5 + 0.6 * i) * column
        tongue(ctx, 0, base, tall, i == 1 and HOT or i == 2 and YELLOW or ORANGE, 0.55 * fade,
            0.04 * math.sin(clock * 20 + i), "ADD")
    end
    ctx:draw("glow.tga", 0, 0, unit * (1.2 + 2.2 * column), GOLD, 0.6 * (1 - ramp(age, 0, 0.5)))
    -- The strings let go, one after another.
    for k, string in ipairs(STRINGS) do
        local p = ramp(age, (k - 1) * 0.09, 0.75 + (k - 1) * 0.12)
        local r = string.r * unit * (1 + 1.6 * out(p))
        ctx:draw("shock.tga", 0, 0, 2 * r / 0.84, string.color, 0.55 * (1 - p) ^ 1.2)
    end
    for i = 1, 10 do
        local angle, far = noteAngle(i), unit * (0.92 + 1.1 * out(clamp(age / LASTS)))
        note(ctx, i, math.cos(angle) * far, math.sin(angle) * far + unit * 0.3 * age,
            unit * 0.27, 1 - ramp(age, 0.2, 0.9), age * 3 * (i % 2 == 0 and 1 or -1))
    end
end

local function snap(ctx, t)
    local state, unit = ctx.state, ctx.size * 1.35
    local clock, base = state.clock, baseOf(unit)
    local u, age = state.u, t * BREAKS
    local out_ = 1 - ramp(age, 0, 0.3) -- the fire dies
    ctx:draw("glow.tga", 0, base + unit * 0.2, unit * 1.2, ORANGE, 0.5 * out_)
    stones(ctx, clock, unit, base, false, out_)
    logs(ctx, clock, unit, base, 0.25 + 0.75 * out_)
    flames(ctx, clock, unit, base, 0.8 * out_ * clamp(u / 4), 1, out_)
    stones(ctx, clock, unit, base, true, out_)
    smoke(ctx, clock * 2.2, unit, base - unit * 0.15, 0.6 * (1 - ramp(age, 0.6, BREAKS)), 7, 1.1, SMOKE)
    -- Each string breaks into lengths that drop and turn.
    for k, string in ipairs(STRINGS) do
        local whole = math.floor(SEGMENTS * ramp(u, (k - 1) * 0.2, 2 + (k - 1) * 0.3) + 0.5)
        for part = 1, 8 do
            local seed = k * 17 + part
            local mid = math.pi / 2 - (part - 0.5) / 8 * TAU
            local mx, my = math.cos(mid) * string.r * unit, math.sin(mid) * string.r * unit
            local turn = (chance(seed) - 0.5) * 3 * age
            local dx = math.cos(mid) * unit * 0.3 * age
            local dy = math.sin(mid) * unit * 0.3 * age - unit * (1.4 + chance(seed + 1)) * age * age
            local c, s = math.cos(turn), math.sin(turn)
            local lastX, lastY
            for i = (part - 1) * 7, part * 7 - 1 do -- the gap between parts is the break
                if i <= whole then
                    local angle = math.pi / 2 - i / SEGMENTS * TAU
                    local px, py = math.cos(angle) * string.r * unit - mx, math.sin(angle) * string.r * unit - my
                    local x, y = mx + px * c - py * s + dx, my + px * s + py * c + dy
                    if lastX then piece(ctx, lastX, lastY, x, y, string.color, 0.9) end
                    lastX, lastY = x, y
                end
            end
        end
    end
    for i = 1, 10 do
        if u >= born(i) then
            local angle = noteAngle(i)
            local r = (0.2 + 0.72 * out(ramp(u, born(i), struck(i)))) * unit
            note(ctx, i, math.cos(angle) * r, math.sin(angle) * r - unit * (1.2 + 1.2 * chance(i)) * age * age,
                unit * 0.27, 1, (chance(i + 3) - 0.5) * 9 * age)
        end
    end
end

ns.special({
    id = "hearthstrings",
    group = "Hearthstone",
    variant = "Hearthstrings",
    spells = { "Hearthstone" },
    preview = { "Hearthstone", 10 },
    replaces = { ring = true, motes = true, comet = true, burst = true },
    lasts = LASTS,
    breaks = BREAKS,
    sounds = {
        { id = "harp", name = "Harp", cast = "hearthsong_cast.mp3", file = "hearthsong_home.mp3" },
    },
    look = { color = GOLD, symbol = "harp.tga" },

    begin = function(ctx)
        ctx.state.clock, ctx.state.u = 0, 0
    end,

    update = function(ctx, progress, elapsed)
        ctx.state.clock = ctx.state.clock + elapsed
        ctx.state.u = progress * 10
        cast(ctx, ctx.state.u)
    end,

    finish = function(ctx, kind)
        if kind == "done" then
            land(ctx, 0)
        elseif kind == "interrupted" then
            snap(ctx, 0)
        else
            ctx:offset(0, 0)
        end
    end,

    outro = function(ctx, t, elapsed)
        ctx.state.clock = ctx.state.clock + elapsed
        land(ctx, t)
    end,

    broke = function(ctx, t, elapsed)
        ctx.state.clock = ctx.state.clock + elapsed
        snap(ctx, t)
    end,
})
