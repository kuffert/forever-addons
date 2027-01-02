-- Sonar rings round the fire totem's circle while Fire Nova can be cast: in
-- combat, with a fire totem standing and the spell off its cooldown.

local ADDON_NAME, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

local SPELL = "Fire Nova"
local DEMO_END = 3
local PERIOD = 1.1           -- seconds a ring takes to spread and fade
local RING_FROM, RING_GROW = 23, 24 -- a ring's size, and how much it gains
local RIM_SIZE = 28

local nova = {}
ns.nova = nova
nova.DEFAULTS = { enabled = true }

local db
local cooldown = ns.newCooldown({ SPELL })
local rings, rim = {}, nil
local demo                   -- when Play was pressed
local showing = false

-- dot is the fire totem's circle, so the rings move with it.
function nova.init(saved, cross, dot)
    db = saved
    for key, value in pairs(nova.DEFAULTS) do
        if db[key] == nil then db[key] = value end
    end
    if rim then return end
    local frame = CreateFrame("Frame", nil, dot)
    frame:SetAllPoints(dot)
    frame:SetFrameLevel(cross:GetFrameLevel() + 13)
    local function piece(file)
        local tex = frame:CreateTexture(nil, "ARTWORK")
        tex:SetTexture(MEDIA .. file)
        tex:SetPoint("CENTER", dot, "CENTER")
        tex:Hide()
        return tex
    end
    rings = { piece("wave.tga"), piece("wave.tga") }
    rim = piece("rim.tga")
    rim:SetSize(RIM_SIZE, RIM_SIZE)
    rim:SetVertexColor(1, 0.7, 0.25)
end

function nova.read(inEvent)
    if db then cooldown.read(inEvent) end
end

-- True if the cast was Fire Nova.
function nova.cast(id, name)
    if not db or name ~= SPELL then return false end
    cooldown.cast(id)
    return true
end

function nova.try()
    demo = GetTime()
end

function nova.busy()
    return demo ~= nil
end

function nova.showing()
    return showing
end

-- standing is whether the fire circle has a totem.
function nova.update(testing, standing)
    if not rim then return end
    local now = GetTime()
    if demo and now - demo >= DEMO_END then demo = nil end
    showing = demo ~= nil or (testing and standing)
        or (db.enabled and standing and cooldown.ready() and InCombatLockdown())
        or false
    rim:SetShown(showing)
    for _, ring in ipairs(rings) do ring:SetShown(showing) end
    if not showing then return end
    rim:SetAlpha(0.5 + 0.4 * math.sin(now * 2 * math.pi / 0.55))
    for i, ring in ipairs(rings) do
        local k = (now / PERIOD + i / #rings) % 1
        local size = RING_FROM + RING_GROW * k
        ring:SetSize(size, size)
        ring:SetVertexColor(1, 0.55 - 0.25 * k, 0.12)
        ring:SetAlpha((1 - k) * 0.95)
    end
end

function nova.describe()
    return ("Fire Nova: %s, rings %s"):format(cooldown.describe(), showing and "on" or "off")
end
