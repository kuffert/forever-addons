-- Call of the Elements, Ancestors and Spirits, "Four Pillars": four wisps, one
-- per element, are drawn in from far off. Each slams into its own corner round
-- the ring, plants a totem marker there and links it to the middle, which takes
-- on its colour. When the last lands the ring turns white, and when the spell
-- goes off all four erupt into columns.

local _, ns = ...

local ELEMENTS = { "fire", "water", "air", "earth" }
local LANDINGS = { 0.34, 0.53, 0.72, 0.91 } -- shares of the cast
local WAITING = { 0.45, 0.45, 0.52 }
local WHITE = { 1, 1, 1 }
local TRAIL, TRAIL_STEP = 10, 0.022
local POST = 1.35  -- how far out the markers stand, in ring sizes
local HEIGHT = 2.4 -- how tall the columns grow, in ring sizes
local LASTS = 0.9  -- seconds the eruption takes
local PIECES = 10  -- debris thrown up by each column

-- The colours so far, averaged and then brightened so mixes do not turn muddy.
local function blend(colors)
    local mix = { 0, 0, 0 }
    for _, color in ipairs(colors) do
        for i = 1, 3 do mix[i] = mix[i] + color[i] end
    end
    local top = math.max(mix[1], mix[2], mix[3])
    return { mix[1] / top, mix[2] / top, mix[3] / top }
end

-- Where a wisp is when it has made share p of its journey.
local function along(ctx, wisp, p)
    local edge = POST * ctx.size
    local left = 1 - p ^ 1.8 -- pulled: slow to start, rushing at the end
    local radius = edge + (wisp.far * ctx.size - edge) * left
    local angle = wisp.angle + wisp.curl * left + 0.2 * math.sin(p * 11 + wisp.phase) * (1 - p)
    return radius * math.cos(angle), radius * math.sin(angle)
end

local function post(ctx, wisp)
    return POST * ctx.size * math.cos(wisp.angle), POST * ctx.size * math.sin(wisp.angle)
end

-- A straight streak of light between two points.
local function beam(ctx, x1, y1, x2, y2, color, alpha)
    local dx, dy = x2 - x1, y2 - y1
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 1 then return end
    local atan2 = math.atan2 or math.atan
    ctx:draw("streak.tga", (x1 + x2) / 2, (y1 + y2) / 2, length / 0.8, color, alpha,
        atan2(dy, dx) - math.pi / 2)
end

-- A planted totem: its element's symbol, lit, and wired to the middle.
local function marker(ctx, wisp, strength)
    local size = ctx.size
    local x, y = post(ctx, wisp)
    local reach = ctx.inner * 0.5 / (POST * size)
    beam(ctx, x * reach, y * reach, x * 0.86, y * 0.86, wisp.color, 0.8 * strength)
    ctx:draw("glow.tga", x, y, size * 0.9, wisp.color, 0.75 * strength)
    ctx:draw(wisp.symbol, x, y, size * 0.46, wisp.color, strength)
    ctx:draw("spark.tga", x, y - size * 0.26, size * 0.3, WHITE, 0.6 * strength)
end

-- What each column throws up. t is the share of the eruption gone, bit holds
-- this piece's own numbers from -1 to 1 (side) and 0 to 1 (the rest).
local DEBRIS = {
    fire = function(ctx, x, y, bit, t, color)
        local size = ctx.size
        local rise = size * (0.3 + 2.6 * bit.speed) * t
        local sway = size * 0.25 * math.sin(t * 14 + bit.turn * 6)
        ctx:draw("spark.tga", x + bit.side * size * 0.45 + sway, y + rise,
            size * (0.12 + 0.2 * bit.size) * (1 - 0.5 * t), color, 1 - t * t)
    end,
    water = function(ctx, x, y, bit, t, color)
        local size = ctx.size
        local up = (3 + 4 * bit.speed) * t - 6 * t * t
        ctx:draw("drop.tga", x + bit.side * size * 1.1 * t, y + size * up,
            size * (0.13 + 0.12 * bit.size), color, 1 - t * t)
    end,
    earth = function(ctx, x, y, bit, t, color)
        local size = ctx.size
        local up = (2.5 + 3.5 * bit.speed) * t - 7 * t * t
        ctx:draw("chunk.tga", x + bit.side * size * 0.9 * t, y + size * up,
            size * (0.14 + 0.18 * bit.size), color, 1 - t ^ 3, bit.turn * 6 + t * 9 * bit.side, "BLEND")
    end,
    air = function(ctx, x, y, bit, t, color)
        local size = ctx.size
        local angle = bit.turn * 6.28 + t * 11
        local wide = size * (0.2 + 0.55 * t)
        ctx:draw("swirl.tga", x + wide * math.cos(angle), y + size * 2.6 * bit.speed * t + 0.25 * wide * math.sin(angle),
            size * (0.2 + 0.22 * bit.size), color, 1 - t, -angle)
    end,
}

local function erupt(ctx, t)
    local size, wisps = ctx.size, ctx.state.wisps
    local grown = 1 - (1 - math.min(1, t / 0.22)) ^ 3
    local fade = t < 0.45 and 1 or math.max(0, 1 - (t - 0.45) / 0.55)

    -- The shockwave that ties them together, and the square between them.
    local spread = 1 - (1 - t) ^ 3
    ctx:draw("shock.tga", 0, 0, size * (1.2 + 3.6 * spread), WHITE, (1 - t) ^ 1.6)
    if t < 0.3 then ctx:draw("glow.tga", 0, 0, size * 2.8, WHITE, 1 - t / 0.3) end

    for i, wisp in ipairs(wisps) do
        local x, y = post(ctx, wisp)
        local nx, ny = post(ctx, wisps[ctx.state.after[i]])
        if t < 0.35 then beam(ctx, x, y, nx, ny, wisp.color, 1 - t / 0.35) end

        -- Fanned outward, the lower pair widest, so no column hides another.
        local lean = y < 0 and 1.3 or 0.45
        local tx, top = x * (1 + lean * grown), y + HEIGHT * size * grown
        local flutter = 1 + 0.08 * math.sin(t * 60 + i * 2)
        -- The column: a soft body, a streak up its middle and a hot foot.
        for k = 0, 6 do
            ctx:draw("glow.tga", x + (tx - x) * k / 6, y + (top - y) * k / 6, size * (0.95 - 0.07 * k) * flutter,
                wisp.color, 0.42 * fade)
        end
        beam(ctx, x, y, tx, top, wisp.color, fade)
        beam(ctx, x, y, x + (tx - x) * 0.55, y + (top - y) * 0.55, wisp.color, fade)
        beam(ctx, x, y, x + (tx - x) * 0.25, y + (top - y) * 0.25, WHITE, 0.8 * fade)
        ctx:draw("shock.tga", x, y, size * (0.5 + 1.3 * spread), wisp.color, 1 - t)
        ctx:draw(wisp.symbol, x, y, size * 0.5, WHITE, fade)

        for _, bit in ipairs(wisp.bits) do
            DEBRIS[wisp.element](ctx, x, y, bit, t, wisp.color)
        end
    end
end

ns.special({
    id = "shaman-call",
    class = "SHAMAN",
    group = "Call of the ...",
    variant = "Four Pillars",
    pattern = "^Call of the ",
    preview = { "Call of the Elements", 3 },
    replaces = { motes = true, burst = true },
    lasts = LASTS,
    look = { color = WAITING, core = WAITING, symbol = "totem.tga" },

    begin = function(ctx)
        local order = { 1, 2, 3, 4 }
        for i = 4, 2, -1 do
            local j = math.random(i)
            order[i], order[j] = order[j], order[i]
        end
        local turn = math.random(4)
        local wisps = {}
        for i = 1, 4 do
            local element = ELEMENTS[order[i]]
            local bits = {}
            for k = 1, PIECES do
                bits[k] = { side = math.random() * 2 - 1, speed = math.random(),
                    size = math.random(), turn = math.random() }
            end
            wisps[i] = {
                element = element,
                bits = bits,
                symbol = ctx.themes[element].symbol,
                color = ctx.themes[element].color,
                lands = LANDINGS[i] + (i < 4 and (math.random() - 0.5) * 0.08 or 0),
                angle = math.pi / 4 + ((order[i] + turn) % 4) * math.pi / 2,
                far = 2.4 + 0.8 * math.random(),
                curl = 0.6 + 0.5 * math.random(),
                phase = math.random() * 6,
            }
        end
        ctx.state.wisps = wisps
        -- Which marker stands next round from each, to draw the square.
        local after = {}
        for i, wisp in ipairs(wisps) do
            for j, other in ipairs(wisps) do
                if math.abs((wisp.angle + math.pi / 2 - other.angle) % (2 * math.pi) - math.pi) > 3 then
                    after[i] = j
                end
            end
        end
        ctx.state.after = after
        ctx.state.core = { WAITING[1], WAITING[2], WAITING[3] }
    end,

    update = function(ctx, progress, elapsed)
        local landed = {}
        for _, wisp in ipairs(ctx.state.wisps) do
            local since = progress - wisp.lands
            if since < 0 then
                local p = progress / wisp.lands
                for k = TRAIL, 0, -1 do
                    local q = p - k * TRAIL_STEP / wisp.lands
                    if q >= 0 then
                        local x, y = along(ctx, wisp, q)
                        local fade = 1 - k / (TRAIL + 1)
                        ctx:draw("spark.tga", x, y, ctx.size * (0.08 + 0.2 * fade), wisp.color, fade)
                    end
                end
                local x, y = along(ctx, wisp, p)
                ctx:draw("glow.tga", x, y, ctx.size * 0.55, wisp.color, 0.6)
            else
                landed[#landed + 1] = wisp.color
                marker(ctx, wisp, 1)
                if since < 0.09 then -- the slam as it lands
                    local t = since / 0.09
                    local x, y = post(ctx, wisp)
                    ctx:draw("shock.tga", x, y, ctx.size * (0.4 + 1.4 * t), wisp.color, 1 - t)
                    ctx:draw("glow.tga", x, y, ctx.size * 1.6, wisp.color, 1 - t)
                    beam(ctx, x, y, x, y + ctx.size * 1.1, wisp.color, 1 - t)
                end
            end
        end

        local want = #landed > 0 and blend(landed) or WAITING
        local core, step = ctx.state.core, math.min(1, elapsed * 14)
        for i = 1, 3 do core[i] = core[i] + (want[i] - core[i]) * step end
        ctx:core(core)
        ctx:color(#landed == 4 and WHITE or core)
    end,

    finish = function(ctx, kind)
        if kind ~= "done" then return end
        ctx:core(blend({ ctx.themes.fire.color, ctx.themes.water.color,
            ctx.themes.air.color, ctx.themes.earth.color }))
        ctx:color(WHITE)
        erupt(ctx, 0)
    end,

    outro = function(ctx, t)
        erupt(ctx, t)
    end,
})
