-- Sonar rings on the Earth totem's circle while your Stormstrike debuff is on your
-- target. An addon cannot read that in a fight, so the game's own aura display
-- shows the rings. Each ring is a display of its own inside a frame of ours: we
-- fade the frame, and the art is pinned to a mark of ours that we resize.
--
-- The same marks carry our own copy of the rings for the settings window and test.

local ADDON_NAME, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

local DEBUFF_IDS = { [17364] = true } -- Stormstrike, as in Classic
local PERIOD = 1.1
local RING_FROM, RING_GROW = 23, 24
local RIM_SIZE = 28
local DEMO_END = 3
local COLOR = { 0.45, 0.85, 1 }
local PIECES = { "wave.tga", "wave.tga", "rim.tga" }

local debuff = {}
ns.debuff = debuff
debuff.DEFAULTS = { enabled = true }

local db, cross, dot
local marks, own = {}, {}
local holders, containers = {}, {}
local built, failed = false, nil
local demo

-- dot is the Earth totem's circle, so the rings move with it.
function debuff.init(saved, frame, circle)
    db = saved
    for key, value in pairs(debuff.DEFAULTS) do
        if db[key] == nil then db[key] = value end
    end
    if cross then return end
    cross, dot = frame, circle
    local layer = CreateFrame("Frame", nil, dot)
    layer:SetAllPoints(dot)
    layer:SetFrameLevel(cross:GetFrameLevel() + 13)
    for i, file in ipairs(PIECES) do
        local mark = CreateFrame("Frame", nil, layer)
        mark:SetPoint("CENTER", dot, "CENTER")
        mark:SetSize(RIM_SIZE, RIM_SIZE)
        marks[i] = mark
        local tex = layer:CreateTexture(nil, "ARTWORK")
        tex:SetTexture(MEDIA .. file)
        tex:SetVertexColor(COLOR[1], COLOR[2], COLOR[3])
        tex:SetAllPoints(mark)
        tex:Hide()
        own[i] = tex
    end
end

local function makeDisplay(i)
    local holder = CreateFrame("Frame", nil, dot)
    holder:SetAllPoints(dot)
    holder:SetFrameLevel(cross:GetFrameLevel() + 14)
    local container = CreateFrame("AuraContainer", nil, holder, "CustomAuraContainerTemplate")
    container:SetPoint("CENTER", dot, "CENTER")
    container:SetSize(1, 1)
    container:AddAuraSlot("strike", "HARMFUL|PLAYER", {
        candidateFilters = { includeSpellIDs = DEBUFF_IDS },
        initializeFrame = function(button)
            -- An error in here would break the game's whole aura batch.
            local ok, err = pcall(function()
                button:SetAllPoints(dot)
                if button.SetMouseMotionEnabled then button:SetMouseMotionEnabled(false) end
                local tex = button:CreateTexture(nil, "ARTWORK")
                tex:SetTexture(MEDIA .. PIECES[i])
                tex:SetVertexColor(COLOR[1], COLOR[2], COLOR[3])
                tex:SetAllPoints(marks[i])
            end)
            if not ok then
                failed = tostring(err)
                if geterrorhandler then geterrorhandler()(err) end
            end
        end,
    })
    container:SetUnit("target")
    container:UpdateAllAuras()
    holders[i], containers[i] = holder, container
end

-- Built out of combat.
local function ensure()
    if built or InCombatLockdown() or select(2, UnitClass("player")) ~= "SHAMAN" then return end
    built = true
    local ok, err = pcall(function()
        if C_AddOns and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
            C_AddOns.LoadAddOn("Blizzard_AuraContainer")
        end
        for i = 1, #PIECES do makeDisplay(i) end
    end)
    if not ok then failed = tostring(err) end
end

function debuff.retarget()
    for _, container in ipairs(containers) do
        local ok, err = pcall(container.UpdateAllAuras, container)
        if not ok then failed = tostring(err) end
    end
end

function debuff.try()
    demo = GetTime()
end

function debuff.busy()
    return demo ~= nil
end

function debuff.update(testing)
    if not cross then return end
    ensure()
    local now = GetTime()
    if demo and now - demo >= DEMO_END then demo = nil end
    local mine = demo ~= nil or testing
    local rim = 0.5 + 0.4 * math.sin(now * 2 * math.pi / 0.55)
    for i = 1, #PIECES do
        local size, alpha = RIM_SIZE, rim
        if PIECES[i] == "wave.tga" then
            local k = (now / PERIOD + i / 2) % 1
            size, alpha = RING_FROM + RING_GROW * k, (1 - k) * 0.95
        end
        marks[i]:SetSize(size, size)
        own[i]:SetShown(mine)
        own[i]:SetAlpha(alpha)
        if holders[i] then holders[i]:SetAlpha(db.enabled and alpha or 0) end
    end
end

function debuff.describe()
    return ("Stormstrike debuff: game display %s%s"):format(
        #containers == #PIECES and "built" or "not built", failed and (", failed: " .. failed) or "")
end
