-- SpiritSight: mutes the world around you while you are in Ghost Wolf.
-- Addons cannot post-process the game image, so this layers see-through
-- textures over it and leaves a soft clear oval where the wolf stands.

local ADDON_NAME = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

local GHOST_WOLF_SPELL = 2645
local GHOST_WOLF_FORM_ID = 16
local FADE_IN, FADE_OUT = 0.6, 0.4
local POLL_INTERVAL = 0.2
local CENTRE_Y = 0.56 -- matches tools/make_textures.js

local DEFAULTS = { enabled = true, strength = 60, clear = 50 }

local db = DEFAULTS
local isShaman = false
local inWolf = false
local testing = false
local progress = 0 -- 0 = hidden, 1 = fully faded in

-- Overlay ------------------------------------------------------------------

-- BACKGROUND strata keeps the game UI above the effect. The frame never
-- enables the mouse, so clicks pass through to the world.
local overlay = CreateFrame("Frame", "SpiritSightOverlay", UIParent)
overlay:SetFrameStrata("BACKGROUND")
overlay:SetFrameLevel(0)
overlay:SetAllPoints(UIParent)
overlay:Hide()

local function newLayer(file, subLevel, r, g, b, blend)
    local tex = overlay:CreateTexture(nil, "BACKGROUND", nil, subLevel)
    tex:SetAllPoints(overlay)
    tex:SetTexture(MEDIA .. file)
    tex:SetVertexColor(r, g, b)
    tex:SetBlendMode(blend)
    return tex
end

local veil = newLayer("veil.tga", 1, 0.45, 0.46, 0.48, "BLEND") -- grey: drains color
local tint = newLayer("veil.tga", 2, 0.08, 0.16, 0.30, "BLEND") -- cool spirit shade
local edge = newLayer("edge.tga", 3, 0.30, 0.65, 1.00, "ADD")   -- glowing border

-- Sampling a wider or narrower part of the texture resizes the clear oval
-- while keeping its centre in place.
local function applyClear()
    if db.clear <= 0 then
        veil:SetTexCoord(0, 0.01, 0, 0.01) -- an opaque corner: no oval
        tint:SetTexCoord(0, 0.01, 0, 0.01)
        return
    end
    local k = 50 / db.clear
    local left, right = 0.5 - 0.5 * k, 0.5 + 0.5 * k
    local top, bottom = CENTRE_Y - CENTRE_Y * k, CENTRE_Y + (1 - CENTRE_Y) * k
    veil:SetTexCoord(left, right, top, bottom)
    tint:SetTexCoord(left, right, top, bottom)
end

local function render()
    local eased = progress * progress * (3 - 2 * progress)
    local strength = db.strength / 100
    veil:SetAlpha(eased * strength * 0.60)
    tint:SetAlpha(eased * strength * 0.30)
    edge:SetAlpha(eased * strength * 0.40)
    overlay:SetShown(progress > 0)
end

-- Ghost Wolf detection -----------------------------------------------------

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

-- true or false when the game lets us read the form, nil when it is hidden.
local function readForm()
    local form = GetShapeshiftForm()
    if isSecret(form) then return nil end
    if form and form > 0 then return true end
    if GetShapeshiftFormID then
        local id = GetShapeshiftFormID()
        if not isSecret(id) and id == GHOST_WOLF_FORM_ID then return true end
    end
    return false
end

local function refresh()
    if not isShaman then return end
    if UnitIsDeadOrGhost("player") then
        inWolf = false
        return
    end
    local state = readForm()
    if state ~= nil then inWolf = state end
end

-- Fade driver ----------------------------------------------------------------

-- A separate, always shown frame: hidden frames get no OnUpdate.
local driver = CreateFrame("Frame")
local sincePoll = 0

driver:SetScript("OnUpdate", function(_, elapsed)
    sincePoll = sincePoll + elapsed
    if sincePoll >= POLL_INTERVAL then
        sincePoll = 0
        refresh()
    end

    local target = (testing or (db.enabled and inWolf)) and 1 or 0
    if progress == target then return end
    if target == 1 then
        progress = math.min(1, progress + elapsed / FADE_IN)
    else
        progress = math.max(0, progress - elapsed / FADE_OUT)
    end
    render()
end)

driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
driver:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")

driver:SetScript("OnEvent", function(_, event, arg1, _, spellID)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON_NAME then return end
        SpiritSightDB = SpiritSightDB or {}
        for key, value in pairs(DEFAULTS) do
            if SpiritSightDB[key] == nil then SpiritSightDB[key] = value end
        end
        db = SpiritSightDB
        applyClear()
    elseif event == "PLAYER_ENTERING_WORLD" then
        isShaman = select(2, UnitClass("player")) == "SHAMAN"
        refresh()
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        refresh()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- Fallback for when the form is hidden from addons.
        if isShaman and not isSecret(spellID) and spellID == GHOST_WOLF_SPELL
            and readForm() == nil then
            inWolf = true
        end
    end
end)

-- Slash commands -------------------------------------------------------------

local function say(message)
    print("|cff66ccffSpiritSight:|r " .. message)
end

-- Describes a value without ever comparing or formatting a hidden one.
local function describe(value)
    if isSecret(value) then return "hidden" end
    return tostring(value)
end

local function debugReport()
    local version, build, _, interface = GetBuildInfo()
    say(("client %s (%s), interface %s"):format(version, build, tostring(interface)))
    say("shaman: " .. tostring(isShaman) .. ", in combat: " .. tostring(InCombatLockdown()))
    say("GetShapeshiftForm: " .. describe(GetShapeshiftForm()))
    if GetShapeshiftFormID then
        say("GetShapeshiftFormID: " .. describe(GetShapeshiftFormID()))
    end
    say(("in wolf: %s, fade: %.2f, enabled: %s"):format(tostring(inWolf), progress, tostring(db.enabled)))
end

local function setPercent(key, text)
    local value = tonumber(text)
    if not value or value < 0 or value > 100 then
        say(("%s is %d. Give a number from 0 to 100."):format(key, db[key]))
        return
    end
    db[key] = value
    applyClear()
    render()
    say(("%s set to %d."):format(key, value))
end

SLASH_SPIRITSIGHT1 = "/sight"
SlashCmdList.SPIRITSIGHT = function(input)
    local command, rest = input:lower():match("^%s*(%S*)%s*(.-)%s*$")
    if command == "test" then
        testing = not testing
        say("test " .. (testing and "on. /sight test again to stop." or "off."))
    elseif command == "on" or command == "off" then
        db.enabled = command == "on"
        if command == "off" then testing = false end
        say("effect " .. command .. ".")
    elseif command == "strength" or command == "clear" then
        setPercent(command, rest)
    elseif command == "debug" then
        debugReport()
    else
        say("/sight test | on | off | strength 0-100 | clear 0-100 | debug")
    end
end
