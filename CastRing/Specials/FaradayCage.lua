-- Lightning Shield, "Faraday Cage": twelve nodes slam in one after another and
-- wire themselves into a spinning cage of lightning, which crushes down onto the
-- ring and overloads. The shield is instant, so all of it plays as it lands.

local _, ns = ...

local BLUE = { 0.36, 0.62, 1.00 }
local PALE = { 0.74, 0.90, 1.00 }
local DEEP = { 0.16, 0.26, 0.70 }
local CHARGE = { 0.30, 0.46, 0.90 } -- the middle: light enough for the icon to show
local WHITE = { 1, 1, 1 }
local LASTS = 1.35

local function clamp(v) return math.max(0, math.min(1, v)) end
local function ramp(from, to, v) return clamp((v - from) / (to - from)) end
local function ease(v) return 1 - (1 - v) ^ 3 end

-- The corners of an icosahedron, each a unit from the middle, and the thirty
-- pairs of them that are neighbours.
local NODES, EDGES = {}, {}
do
    local golden = (1 + math.sqrt(5)) / 2
    local norm = math.sqrt(1 + golden * golden)
    for _, a in ipairs({ -1, 1 }) do
        for _, b in ipairs({ -golden, golden }) do
            for _, node in ipairs({ { 0, a, b }, { a, b, 0 }, { b, 0, a } }) do
                NODES[#NODES + 1] = { node[1] / norm, node[2] / norm, node[3] / norm }
            end
        end
    end
    local side = 2 / norm
    for i, p in ipairs(NODES) do
        for j = i + 1, #NODES do
            local q = NODES[j]
            local d = math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2)
            if math.abs(d - side) < 0.01 then EDGES[#EDGES + 1] = { i, j } end
        end
    end
end

local function born(i) return (i - 1) * 0.024 end

-- Where the nodes are now: turned, tipped toward the viewer, and flown in from
-- outside. z is how near each one is, -1 to 1.
local function place(size, age)
    local snap = ramp(0.76, 0.88, age)
    local radius = size * (1.3 - 0.5 * snap * snap + 0.45 * ease(ramp(0.9, 1.2, age)))
    local yaw, pitch = age * 3.4 + age * age * 2, 0.45
    local cy, sy, cp, sp = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch)
    local points = {}
    for i, node in ipairs(NODES) do
        local x = node[1] * cy + node[3] * sy
        local z = -node[1] * sy + node[3] * cy
        local y = node[2] * cp - z * sp
        local fly = ramp(born(i), born(i) + 0.14, age)
        local far = radius * (1 + 1.3 * (1 - ease(fly)))
        points[i] = { x = x * far, y = y * far, z = node[2] * sp + z * cp, fly = fly }
    end
    return points
end

local function play(ctx, t)
    local size, seed = ctx.size, ctx.state.seed
    local age = t * LASTS
    local beat = math.floor(age / 0.06)
    local snap = ramp(0.76, 0.88, age)
    local fade = 1 - ramp(1.0, LASTS, age)
    local points = place(size, age)

    local jolt = math.max(0, 1 - math.abs(age - 0.9) / 0.12)
    ctx:offset(size * 0.08 * jolt * math.sin(age * 140), size * 0.08 * jolt * math.cos(age * 115))

    ctx:draw("glow.tga", 0, 0, size * 2.7, DEEP, ramp(0.2, 0.5, age) * fade * 0.8)

    -- Each pair wires up once both its nodes have arrived.
    for n, edge in ipairs(EDGES) do
        local a, b = points[edge[1]], points[edge[2]]
        local joined = born(math.max(edge[1], edge[2])) + 0.14
        if age >= joined then
            local near = 0.3 + 0.7 * clamp((a.z + b.z) / 2 + 0.6)
            local hot = age - joined < 0.08 or snap > 0.5
            ctx:lightning(a.x, a.y, b.x, b.y, 0.3, seed + beat * 17 + n, hot and WHITE or BLUE, near * fade)
        end
    end

    for _, p in ipairs(points) do
        if p.fly > 0 then
            local near = 1 + p.z * 0.35
            ctx:draw("glow.tga", p.x, p.y, size * 0.4 * near, BLUE, fade)
            ctx:draw("spark.tga", p.x, p.y, size * 0.26 * near, WHITE, fade * (0.5 + 0.5 * clamp(p.z + 0.6)))
        end
    end

    -- The overload.
    local k = (age - 0.88) / 0.28
    if k >= 0 and k < 1 then
        ctx:draw("glow.tga", 0, 0, size * 2.1, BLUE, 1 - k)
        ctx:draw("glow.tga", 0, 0, size * 0.9, WHITE, 1 - k)
        ctx:draw("shock.tga", 0, 0, size * 0.7 * (0.8 + 2.4 * ease(k)), PALE, 1 - k)
    end

    local since = (age - 0.88) / 0.47
    if since >= 0 and since < 1 then
        for i, far in ipairs(ctx.state.sparks) do
            local angle = i * 2 * math.pi / #ctx.state.sparks
            local r = size * (0.5 + far * ease(since))
            ctx:draw("spark.tga", r * math.cos(angle), r * math.sin(angle) - size * 0.5 * since * since,
                size * 0.2 * (1 - since * 0.6), PALE, 1 - since)
        end
    end

    ctx:core((age > 0.86 and age < 1.02) and WHITE or CHARGE)
end

ns.special({
    id = "shaman-faraday-cage",
    class = "SHAMAN",
    group = "Lightning Shield",
    variant = "Faraday Cage",
    spells = { "Lightning Shield" },
    preview = { "Lightning Shield", instant = true },
    replaces = { motes = true, comet = true, burst = true },
    lasts = LASTS,
    look = { color = BLUE, core = CHARGE, symbol = "stormshield.tga" },

    begin = function(ctx)
        ctx.state.seed = math.random(1000)
        local sparks = {}
        for i = 1, 16 do sparks[i] = 0.75 + 0.5 * math.random() end
        ctx.state.sparks = sparks
    end,

    finish = function(ctx, kind)
        if kind == "done" then play(ctx, 0) end
    end,

    outro = function(ctx, t)
        play(ctx, t)
    end,
})
