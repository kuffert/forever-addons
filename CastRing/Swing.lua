-- The swing timer: the bottom half of a ring, filling from the bottom centre out
-- to both tips as your main-hand swing comes round. Placed on its own.

local ADDON_NAME, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

local HOLD, FADE = 0.6, 0.4          -- out of combat: stay full, then fade
local PREVIEW_LENGTH, PREVIEW_REST = 2.6, 0.5
local COLOR = { 0.95, 0.86, 0.62 }
local GAME_FRAMES = { "SwingTimerMainHandFrame", "SwingTimerOffHandFrame", "SwingTimerRangedFrame" }

local module = {}
ns.swing = module

local db
local swing              -- { start, length, rest, preview }
local previewing = false
local lastNote = "no swing seen yet"

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

-- Frames ---------------------------------------------------------------------

-- The frame covers the drawn half only; the circle's centre is its top edge.
local anchor = CreateFrame("Frame", "CastRingSwingFrame", UIParent)
anchor:SetFrameStrata("HIGH")
anchor:SetClampedToScreen(true)
anchor:SetMovable(true)
anchor:RegisterForDrag("LeftButton")
anchor:EnableMouse(false)
anchor:Hide()
module.anchor = anchor

-- A quarter of the circle. Turning a half ring inside it shows an arc growing
-- from the bottom.
local function newSide(point)
    local side = CreateFrame("Frame", nil, anchor)
    side:SetClipsChildren(true)
    side:SetPoint("TOP" .. point, anchor, "TOP" .. point)
    local function half()
        local tex = side:CreateTexture(nil, "ARTWORK")
        tex:SetPoint("CENTER", anchor, "TOP")
        return tex
    end
    side.track, side.fill = half(), half()
    side.fill:SetDrawLayer("ARTWORK", 1)
    return side
end

local left, right = newSide("LEFT"), newSide("RIGHT")

local label = anchor:CreateFontString(nil, "OVERLAY")
label:SetPoint("CENTER", anchor, "CENTER", 0, 0)

-- fraction runs from 0 (nothing) to 1 (both tips reached).
local function setFill(fraction)
    local angle = math.max(0, math.min(1, fraction)) * math.pi / 2
    left.fill:SetShown(angle > 0)
    right.fill:SetShown(angle > 0)
    left.fill:SetRotation(-angle)
    right.fill:SetRotation(angle - math.pi)
    module.fill = fraction
end

local function clear()
    swing = nil
    anchor:Hide()
end

local function begin(length, preview)
    swing = { start = GetTime(), length = length, rest = 0, preview = preview }
    setFill(0)
    label:SetText("")
    anchor:SetAlpha(1)
    anchor:Show()
end

-- The game's and Ellesmere's own timers ----------------------------------------

local hider = CreateFrame("Frame")
hider:Hide()
local hooked, faded, moved = {}, {}, nil

local function wantHidden()
    return db ~= nil and db.swing and db.swingHide
end

function module.hideDefaults()
    if not db then return end
    -- The game's frames are only made see-through: hiding or moving them from
    -- an addon can make its own code error on hidden values.
    for _, name in ipairs(GAME_FRAMES) do
        local frame = _G[name]
        if frame then
            if not hooked[name] then
                hooked[name] = true
                frame:HookScript("OnShow", function(self)
                    if wantHidden() then
                        faded[name] = true
                        self:SetAlpha(0)
                    end
                end)
            end
            if wantHidden() then
                faded[name] = true
                frame:SetAlpha(0)
            elseif faded[name] then
                faded[name] = nil
                frame:SetAlpha(1)
            end
        end
    end

    local ellesmere = ERB_SwingTimerFrame
    if not ellesmere then return end
    if wantHidden() then
        if ellesmere:GetParent() ~= hider then
            moved = ellesmere:GetParent()
            ellesmere:SetParent(hider)
        end
    elseif moved then
        ellesmere:SetParent(moved)
        moved = nil
    end
end

-- Settings ---------------------------------------------------------------------

function module.apply()
    db = ns.db
    local size = db.swingSize
    anchor:ClearAllPoints()
    anchor:SetPoint("CENTER", UIParent, "CENTER", db.swingX, db.swingY)
    anchor:SetSize(size, size / 2)
    for _, side in ipairs({ left, right }) do
        side:SetSize(size / 2, size / 2)
        for _, tex in ipairs({ side.track, side.fill }) do
            tex:SetSize(size, size)
            tex:SetTexture(MEDIA .. "ring" .. db.swingThickness .. ".tga")
        end
        side.track:SetVertexColor(0, 0, 0)
        side.track:SetAlpha(db.track / 100)
        -- A quarter turn back from upright is the bottom half.
        side.track:SetRotation(-math.pi / 2)
        side.fill:SetVertexColor(COLOR[1], COLOR[2], COLOR[3])
    end
    label:SetFont(STANDARD_TEXT_FONT, db.textSize, "OUTLINE")
    label:SetShown(db.swingTime)
    if not db.swing then clear() end
end

function module.setPreview(value)
    previewing = value
    anchor:EnableMouse(value)
    if not value and swing and swing.preview then clear() end
end

-- Update and events -----------------------------------------------------------

local driver = CreateFrame("Frame")

driver:SetScript("OnUpdate", function(_, elapsed)
    if not db or not db.swing then return end
    if previewing and (not swing
        or (swing.preview and GetTime() - swing.start >= swing.length + PREVIEW_REST)) then
        begin(PREVIEW_LENGTH, true)
    end
    if not swing then return end

    local remaining = swing.start + swing.length - GetTime()
    if remaining > 0 then
        setFill(1 - remaining / swing.length)
        label:SetText(("%.1f"):format(remaining))
        anchor:SetAlpha(1)
        return
    end
    -- Ready: stays full for as long as the fight lasts.
    setFill(1)
    label:SetText("")
    if swing.preview or UnitAffectingCombat("player") then
        swing.rest = 0
        anchor:SetAlpha(1)
        return
    end
    swing.rest = swing.rest + elapsed
    if swing.rest >= HOLD + FADE then
        clear()
    else
        anchor:SetAlpha(1 - math.max(0, swing.rest - HOLD) / FADE)
    end
end)

if C_SwingTimer and Enum and Enum.PlayerSwingType then
    driver:RegisterEvent("PLAYER_SWING")
    driver:RegisterEvent("PLAYER_DEAD")
    driver:RegisterEvent("PLAYER_ENTERING_WORLD")
end

driver:SetScript("OnEvent", function(_, event, duration, swingType)
    if not db then return end
    if event == "PLAYER_DEAD" then
        clear()
    elseif event == "PLAYER_ENTERING_WORLD" then
        module.hideDefaults()
        if C_Timer then C_Timer.After(2, module.hideDefaults) end
    elseif db.swing then
        if isSecret(duration) or isSecret(swingType) then
            lastNote = "the game hid the swing's details"
            return
        end
        if swingType ~= Enum.PlayerSwingType.MainHand then return end
        if type(duration) ~= "number" or not (duration > 0 and duration < 60) then return end
        lastNote = ("%.2f seconds"):format(duration)
        begin(duration)
    end
end)

anchor:SetScript("OnDragStart", function(self) self:StartMoving() end)
anchor:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local x, y = self:GetCenter()
    local cx, cy = UIParent:GetCenter()
    db.swingX, db.swingY = math.floor(x - cx + 0.5), math.floor(y - cy + 0.5)
    module.apply()
    if ns.moved then ns.moved() end
end)

function module.debug()
    local found = {}
    for _, name in ipairs(GAME_FRAMES) do
        if _G[name] then found[#found + 1] = name end
    end
    ns.say("swing: " .. ((C_SwingTimer and lastNote) or "this client has no swing timer"))
    ns.say("swing timers: game " .. (#found > 0 and "found" or "not found")
        .. ", Ellesmere " .. (ERB_SwingTimerFrame and "found" or "not found"))
end
