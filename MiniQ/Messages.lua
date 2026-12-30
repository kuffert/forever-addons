-- The top-centre messages: a count with a thin bar for progress, and a larger
-- line for accepting, finishing and turning in a quest. White, blue when done.

local _, ns = ...
local MEDIA, WHITE, BLUE = ns.MEDIA, ns.WHITE, ns.BLUE

local BAR_W, BAR_H, SPARKS, MOST = 230, 6, 24, 4
local TITLES = { accept = "Quest accepted", ready = "Ready to turn in", turnin = "Quest complete" }
local LIFE = { accept = 2.4, ready = 3, turnin = 2.6 }

local messages = {}
ns.messages = messages

local live, spare = {}, {}

local holder = CreateFrame("Frame", "MiniQMessages", UIParent)
holder:SetSize(300, 60)
holder:SetFrameStrata("HIGH")
holder:SetClampedToScreen(true)
messages.holder = holder

local function clamp(v) return v < 0 and 0 or v > 1 and 1 or v end
local function out(v) return 1 - (1 - clamp(v)) ^ 3 end

local function texture(parent, layer, file, blend)
    local t = parent:CreateTexture(nil, layer)
    t:SetTexture(file or WHITE)
    if blend then t:SetBlendMode(blend) end
    return t
end

local function fontString(parent)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, 16, "OUTLINE")
    return fs
end

local function build()
    local m = CreateFrame("Frame", nil, holder)
    m:SetSize(300, 60)
    m.shade = texture(m, "BACKGROUND", MEDIA .. "glow")
    m.shade:SetVertexColor(0, 0, 0, 0.65)
    m.shade:SetPoint("CENTER")
    m.flash = texture(m, "BORDER", MEDIA .. "glow", "ADD")
    m.flash:SetPoint("CENTER")
    -- The title has a frame of its own so that it can grow and settle.
    m.pop = CreateFrame("Frame", nil, m)
    m.pop:SetSize(2, 2)
    m.title = fontString(m.pop)
    m.title:SetPoint("CENTER")
    m.sub = fontString(m)
    m.back = texture(m, "ARTWORK")
    m.back:SetVertexColor(0, 0, 0, 0.7)
    m.back:SetSize(BAR_W + 4, BAR_H + 4)
    m.back:SetPoint("CENTER", 0, -10)
    m.fill = texture(m, "OVERLAY")
    m.fill:SetPoint("LEFT", m.back, "LEFT", 2, 0)
    m.tip = texture(m, "OVERLAY", MEDIA .. "glow", "ADD")
    m.shine = texture(m, "OVERLAY", MEDIA .. "glow", "ADD")
    m.shine:SetSize(60, 20)
    m.line = texture(m, "ARTWORK", MEDIA .. "glow", "ADD")
    m.line:SetPoint("CENTER", 0, -2)
    m.sparks = {}
    for i = 1, SPARKS do
        local s = texture(m, "OVERLAY", MEDIA .. "glow", "ADD")
        -- A fixed scatter, different for each spark.
        s.angle = i * 2.39996
        s.reach = 0.4 + 0.6 * ((i * 0.618) % 1)
        s:Hide()
        m.sparks[i] = s
    end
    return m
end

local function sparks(m, p, color, reach, y)
    for _, s in ipairs(m.sparks) do
        if p > 0 and p < 1 then
            local d = reach * out(p) * s.reach
            local size = 5 + 9 * (1 - p)
            s:SetSize(size, size)
            s:SetPoint("CENTER", m, "CENTER", math.cos(s.angle) * d,
                       y + math.sin(s.angle) * d * 0.45 - p * p * 14)
            s:SetVertexColor(color[1], color[2], color[3], 1 - p)
            s:Show()
        else
            s:Hide()
        end
    end
end

local WHITE_RGB = { 0.94, 0.96, 0.98 }

-- The bar runs from a dim shade at its start to the full colour at its end.
local GREY_END = { CreateColor(0.55, 0.59, 0.65, 1), CreateColor(1, 1, 1, 1) }
local BLUE_END = { CreateColor(0.11, 0.31, 0.62, 1), CreateColor(BLUE[1], BLUE[2], BLUE[3], 1) }

local function pop(m, scale, y)
    m.pop:SetScale(scale)
    m.pop:SetPoint("CENTER", m, "CENTER", 0, y / scale)
end

local function animate(m, now)
    local since = now - m.hit
    local progress = m.kind == "progress"

    local alpha = out((now - m.born) / 0.15) * clamp((m.life - since) / 0.45)
    m:SetAlpha(alpha)

    if progress then
        local value = m.was + (m.have - m.was) * out(since / 0.35)
        local frac = value / m.need
        local done = m.finished and since > 0.3
        local fin = m.finished and clamp((since - 0.3) / 0.9) or 0
        local color = done and BLUE or WHITE_RGB
        local width = math.max(0.5, BAR_W * frac)
        m.fill:SetSize(width, BAR_H)
        local ends = done and BLUE_END or GREY_END
        m.fill:SetGradient("HORIZONTAL", ends[1], ends[2])
        m.title:SetTextColor(done and BLUE[1] or 1, done and BLUE[2] or 1, 1)
        pop(m, 1 + 0.09 * math.sin(clamp(since / 0.25) * math.pi), 8)
        m.tip:SetPoint("CENTER", m.back, "LEFT", 2 + width, 0)
        m.tip:SetAlpha(clamp(1 - since / 0.7))
        -- A shine runs along the bar as it finishes.
        local sweep = m.finished and (since - 0.3) / 0.55 or 0
        m.shine:SetShown(sweep > 0 and sweep < 1)
        m.shine:SetPoint("CENTER", m.back, "LEFT", 2 + BAR_W * clamp(sweep), 0)
        m.shine:SetAlpha(math.sin(clamp(sweep) * math.pi))
        m.flash:SetVertexColor(BLUE[1], BLUE[2], BLUE[3], (fin > 0 and fin < 1) and 0.45 * (1 - fin) or 0)
        sparks(m, fin, BLUE, 130, -10)
    else
        local big = m.kind ~= "accept"
        local grow = out(since / 0.35)
        pop(m, 0.6 + 0.4 * grow + 0.12 * math.sin(clamp(since / 0.4) * math.pi), 16)
        m.sub:SetAlpha(clamp((since - 0.15) / 0.25))
        m.line:SetSize(math.max(1, 280 * out(since / 0.5)), 5)
        m.flash:SetVertexColor(1, 1, 1, (big and 0.45 or 0.25) * math.exp(-since * 2))
        sparks(m, big and clamp(since / 1.3) or 0, WHITE_RGB, 170, 6)
    end
end

local function layout()
    local y = 0
    for _, m in ipairs(live) do
        m:ClearAllPoints()
        m:SetPoint("TOP", holder, "TOP", 0, -y)
        y = y + (m.kind == "progress" and 56 or 72)
    end
end

local function release(index)
    local m = table.remove(live, index)
    m:Hide()
    m.key = nil
    spare[#spare + 1] = m
end

local function add(kind)
    while #live >= MOST do release(1) end
    local m = table.remove(spare) or build()
    local now = GetTime()
    m.kind, m.born, m.hit, m.held = kind, now, now, nil
    local progress = kind == "progress"
    m.shade:SetSize(progress and 380 or 460, progress and 80 or 100)
    m.flash:SetSize(progress and 320 or 380, progress and 110 or 140)
    m.back:SetShown(progress)
    m.fill:SetShown(progress)
    m.tip:SetShown(progress)
    m.tip:SetSize(30, 30)
    m.line:SetShown(not progress)
    m.shine:Hide()
    m.sub:SetShown(not progress)
    live[#live + 1] = m
    m:Show()
    return m
end

-- An objective moved on. With merging, one that is still showing is updated.
function messages.progress(key, objective, was)
    if not ns.db.messages then return end
    local now, m = GetTime(), nil
    if ns.db.merge then
        for _, other in ipairs(live) do
            if other.key == key and now - other.hit < 2 then m = other end
        end
    end
    if m then
        m.was, m.hit = m.have, now
    else
        m = add("progress")
        m.key, m.was = key, was
    end
    m.have, m.need, m.finished = objective.have, objective.need, objective.finished
    m.life = m.finished and 2.5 or 2.2
    m.title:SetFont(STANDARD_TEXT_FONT, 17, "OUTLINE")
    local count = objective.percent and (objective.have .. "%") or (objective.have .. "/" .. objective.need)
    m.title:SetText(objective.label .. "  " .. count)
    animate(m, now)
    layout()
end

function messages.milestone(kind, quest)
    if not ns.db.messages then return end
    local m = add(kind)
    m.life = LIFE[kind]
    m.title:SetFont(STANDARD_TEXT_FONT, kind == "accept" and 19 or 25, "OUTLINE")
    m.title:SetTextColor(1, 1, 1)
    m.title:SetText(TITLES[kind])
    m.sub:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
    m.sub:ClearAllPoints()
    m.sub:SetPoint("CENTER", 0, -16)
    m.sub:SetText(quest)
    animate(m, m.born)
    layout()
end

function messages.test()
    if not ns.db.messages then
        ns.say("Turn the messages on to test them.")
        return
    end
    messages.milestone("accept", "Thinning the Pack")
    messages.progress("test", { label = "Timber Wolf slain", have = 8, need = 8, finished = true }, 5)
    messages.milestone("ready", "Thinning the Pack")
end

function messages.apply()
    local s = ns.db.messageSize / 100
    holder:SetScale(s)
    holder:ClearAllPoints()
    holder:SetPoint("TOP", UIParent, "TOP", ns.db.messageX / s, ns.db.messageY / s)
    if not ns.db.messages then
        while #live > 0 do release(1) end
    end
end

local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function()
    local now, removed = GetTime(), false
    for i = #live, 1, -1 do
        local m = live[i]
        if now - m.hit >= m.life then
            release(i)
            removed = true
        else
            animate(m, now)
        end
    end
    if removed then layout() end
end)
