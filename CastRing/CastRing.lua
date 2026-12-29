-- CastRing: your cast bar as a ring that fills counter-clockwise from the top,
-- quickly at first and slowing as it closes. Channels drain the same way.

local ADDON_NAME, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

ns.DEFAULTS = {
    size = 90, thickness = 14, gap = 4, curve = 2.2, holdBack = 35, track = 35, textSize = 13,
    showName = true, finishFlash = true, interruptFlash = true, hideDefault = true,
    x = 0, y = -90,
    comet = true, charge = true, glow = 60, burst = true, burstSize = 100,
    motes = true, moteCount = 6, moteSpeed = 100,
}

local FINISH_TIME, INTERRUPT_TIME, FADE_TIME = 0.35, 0.45, 0.15

local db
local cast       -- the cast on screen: { start, stop, channel, name, spellID }
local outro      -- how it is leaving: { kind, age, length }
local lastNote = "no cast seen yet"

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

function ns.say(message)
    print("|cff66ccffCastRing:|r " .. message)
end

-- The share of the ring drawn when a given share of the cast has passed.
function ns.ease(t)
    local curved = 1 - (1 - t) ^ (db and db.curve or ns.DEFAULTS.curve)
    -- A strong curve looks finished long before it is. Mixing some steady
    -- progress back in keeps a visible sliver open until the cast really ends.
    local hold = (db and db.holdBack or ns.DEFAULTS.holdBack) / 100
    return curved + (t - curved) * hold
end

-- Frames ---------------------------------------------------------------------

local anchor = CreateFrame("Frame", "CastRingFrame", UIParent)
anchor:SetFrameStrata("HIGH")
anchor:SetClampedToScreen(true)
anchor:SetMovable(true)
anchor:RegisterForDrag("LeftButton")
anchor:EnableMouse(false)
anchor:Hide()
ns.anchor = anchor

-- Everything visible hangs off this, so it can swell and shake in place.
local ring = CreateFrame("Frame", nil, anchor)
ring:SetPoint("CENTER", anchor, "CENTER")

-- One half of the circle. Textures inside are cut off at the middle line, so
-- turning a half ring inside it shows an arc of any length.
local function newSide(point)
    local side = CreateFrame("Frame", nil, ring)
    side:SetClipsChildren(true)
    side:SetPoint("TOP" .. point, ring, "TOP" .. point)
    side:SetPoint("BOTTOM" .. point, ring, "BOTTOM" .. point)
    local function half()
        local tex = side:CreateTexture(nil, "ARTWORK")
        tex:SetPoint("CENTER", ring, "CENTER")
        return tex
    end
    side.track, side.fill = half(), half()
    side.fill:SetDrawLayer("ARTWORK", 1)
    return side
end

local left, right = newSide("LEFT"), newSide("RIGHT")

local center = CreateFrame("Frame", nil, ring)
center:SetPoint("CENTER", ring, "CENTER")

local disc = center:CreateTexture(nil, "BACKGROUND")
disc:SetAllPoints(center)
disc:SetTexture(MEDIA .. "disc.tga")

local glyph = center:CreateTexture(nil, "ARTWORK")
glyph:SetAllPoints(center)

local icon = center:CreateTexture(nil, "ARTWORK")
icon:SetAllPoints(center)
icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
local mask = center:CreateMaskTexture()
mask:SetTexture(MEDIA .. "disc.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
mask:SetAllPoints(center)
icon:AddMaskTexture(mask)

local label = ring:CreateFontString(nil, "OVERLAY")
label:SetPoint("TOP", ring, "BOTTOM", 0, -4)

local color = ns.OTHER_COLOR
local themed = true        -- a symbol in the middle, not a spell icon
ns.ring, ns.center = ring, center

-- Sets how brightly the middle shines, 0 to 1.
function ns.lightCore(bright)
    if themed then
        disc:SetVertexColor(color[1] * bright, color[2] * bright, color[3] * bright)
    else
        icon:SetVertexColor(bright, bright, bright)
    end
end

local function paintRing(r, g, b)
    left.fill:SetVertexColor(r, g, b)
    right.fill:SetVertexColor(r, g, b)
end

-- fraction is the share of the circle drawn, counter-clockwise from the top.
local function setArc(fraction)
    local angle = math.max(0, math.min(1, fraction)) * 2 * math.pi
    -- The half ring starts on the right, hidden; turning it brings it into the
    -- left side. Past the bottom, its mirror image carries on up the right.
    left.fill:SetShown(angle > 0)
    left.fill:SetRotation(math.min(angle, math.pi))
    right.fill:SetShown(angle > math.pi)
    right.fill:SetRotation(angle)
    ns.arc = fraction
end

function ns.applySettings()
    local size = db.size
    local band = size / 2 * db.thickness / 100 -- ring width in pixels
    local inner = math.max(8, size - 2 * band - 2 * db.gap)
    anchor:ClearAllPoints()
    anchor:SetPoint("CENTER", UIParent, "CENTER", db.x, db.y)
    anchor:SetSize(size, size)
    ring:SetSize(size, size)
    center:SetSize(inner, inner)
    for _, side in ipairs({ left, right }) do
        side:SetWidth(size / 2)
        for _, tex in ipairs({ side.track, side.fill }) do
            tex:SetSize(size, size)
            tex:SetTexture(MEDIA .. "ring" .. db.thickness .. ".tga")
        end
        side.track:SetVertexColor(0, 0, 0)
        side.track:SetAlpha(db.track / 100)
    end
    -- The left side shows the half ring's mirror image, the right side the
    -- half ring as drawn: together, a whole ring.
    left.track:SetRotation(math.pi)
    right.track:SetRotation(0)
    label:SetFont(STANDARD_TEXT_FONT, db.textSize, "OUTLINE")
    label:SetShown(db.showName)
    ns.fx.apply()
end

-- What the middle shows ------------------------------------------------------

local function dress(name, spellID, texture)
    local key = ns.BY_NAME[name or ""] or "other"
    local theme = ns.THEMES[key]
    themed = theme ~= nil
    if theme then
        color = theme.color
        disc:SetVertexColor(color[1], color[2], color[3])
        glyph:SetTexture(MEDIA .. theme.symbol)
        glyph:SetVertexColor(0.06, 0.06, 0.08)
        glyph:Show()
        icon:Hide()
    else
        color = ns.OTHER_COLOR
        if not texture and spellID and C_Spell.GetSpellTexture then
            texture = C_Spell.GetSpellTexture(spellID)
        end
        disc:SetVertexColor(0.1, 0.1, 0.1)
        icon:SetTexture(texture)
        icon:Show()
        glyph:Hide()
    end
    paintRing(color[1], color[2], color[3])
    label:SetText(name or "")
    ns.fx.begin(key, color)
end

-- Casting --------------------------------------------------------------------

function ns.begin(name, spellID, texture, start, stop, channel)
    cast = { name = name, spellID = spellID, start = start, stop = stop, channel = channel }
    outro = nil
    dress(name, spellID, texture)
    ring:SetScale(1)
    ring:SetPoint("CENTER", anchor, "CENTER", 0, 0)
    anchor:SetAlpha(1)
    anchor:Show()
    local t = math.max(0, math.min(1, (GetTime() - start) / (stop - start)))
    setArc(channel and 1 - ns.ease(t) or ns.ease(t))
    ns.fx.update(0, ns.arc, channel)
end

-- kind is "done", "interrupted" or "quiet".
function ns.finish(kind)
    if not cast then return end
    ns.fx.finish(kind)
    local length = FADE_TIME
    if kind == "done" and db.finishFlash then
        length = FINISH_TIME
        if not cast.channel then setArc(1) end
    elseif kind == "interrupted" and db.interruptFlash then
        length = INTERRUPT_TIME
        paintRing(1, 0.15, 0.1)
        label:SetText("Interrupted")
    else
        kind = "quiet"
    end
    outro = { kind = kind, age = 0, length = length, channel = cast.channel }
    cast = nil
end

local function playOutro(elapsed)
    outro.age = outro.age + elapsed
    local t = outro.age / outro.length
    if t >= 1 then
        outro = nil
        anchor:Hide()
        return
    end
    anchor:SetAlpha(1 - t * t)
    if outro.kind == "done" then
        -- A brightening swell.
        ring:SetScale(1 + 0.18 * t)
        local white = math.max(0, 1 - 2.5 * t)
        paintRing(color[1] + (1 - color[1]) * white,
            color[2] + (1 - color[2]) * white,
            color[3] + (1 - color[3]) * white)
    elseif outro.kind == "interrupted" then
        ring:SetPoint("CENTER", anchor, "CENTER", 6 * (1 - t) * math.sin(t * 38), 0)
    end
end

local function read(channel)
    local name, texture, startMS, stopMS, spellID, _
    if channel then
        name, _, texture, startMS, stopMS, _, _, spellID = UnitChannelInfo("player")
    else
        name, _, texture, startMS, stopMS, _, _, _, spellID = UnitCastingInfo("player")
    end
    if isSecret(name) or isSecret(startMS) or isSecret(stopMS) then
        lastNote = "the game hid the cast's details"
        return nil
    end
    if not name or not startMS or not stopMS or stopMS <= startMS then return nil end
    if isSecret(spellID) then spellID = nil end
    if isSecret(texture) then texture = nil end
    return name, spellID, texture, startMS / 1000, stopMS / 1000
end

local function start(channel)
    local name, spellID, texture, from, to = read(channel)
    if not name then return end
    lastNote = (channel and "channel: " or "cast: ") .. name
    ns.hideDefaults()
    ns.begin(name, spellID, texture, from, to, channel)
end

-- Pushback and channel ticks move the end of the cast.
local function retime()
    if not cast or cast.preview then return end
    local name, _, _, from, to = read(cast.channel)
    if name then cast.start, cast.stop = from, to end
end

local function stillCasting()
    return UnitCastingInfo("player") ~= nil or UnitChannelInfo("player") ~= nil
end

-- Default cast bars ------------------------------------------------------------

local hider = CreateFrame("Frame")
hider:Hide()
local hooked, moved = false, nil

function ns.hideDefaults()
    if not db then return end
    local blizzard = PlayerCastingBarFrame or CastingBarFrame
    if blizzard and not hooked then
        hooked = true
        blizzard:HookScript("OnShow", function(self)
            if db.hideDefault then self:Hide() end
        end)
    end
    if blizzard and db.hideDefault then blizzard:Hide() end

    local ellesmere = ERB_CastBarFrame
    if not ellesmere then return end
    if db.hideDefault then
        if ellesmere:GetParent() ~= hider then
            moved = ellesmere:GetParent()
            ellesmere:SetParent(hider)
        end
    elseif moved then
        ellesmere:SetParent(moved)
        moved = nil
    end
end

-- Preview, while the settings window is open ---------------------------------

local PREVIEW = {
    { "Lightning Bolt", 2.5 }, { "Healing Wave", 3 }, { "Ghost Wolf", 2 },
    { "Flametongue Weapon", 2 }, { "Frostbrand Weapon", 2 }, { "Rockbiter Weapon", 2 },
    { "Astral Recall", 3 }, { "Hearthstone", 3, texture = "Interface\\Icons\\INV_Misc_Rune_01" },
    { "Fishing", 3, texture = "Interface\\Icons\\Trade_Fishing", channel = true },
}
local previewing, previewIndex, previewWait = false, 0, 0

function ns.setPreview(value)
    previewing = value
    previewWait = 0
    anchor:EnableMouse(value)
    if not value and cast and cast.preview then ns.finish("quiet") end
end

function ns.isPreviewing()
    return previewing
end

local function nextPreview(elapsed)
    previewWait = previewWait - elapsed
    if previewWait > 0 then return end
    previewIndex = previewIndex % #PREVIEW + 1
    local spell = PREVIEW[previewIndex]
    local now = GetTime()
    ns.begin(spell[1], nil, spell.texture, now, now + spell[2], spell.channel)
    cast.preview = true
    cast.cut = previewIndex % 4 == 0 and 0.6 or nil -- some get interrupted
    previewWait = 0.6
end

-- Update and events -----------------------------------------------------------

local driver = CreateFrame("Frame")

driver:SetScript("OnUpdate", function(_, elapsed)
    if cast then
        local t = (GetTime() - cast.start) / (cast.stop - cast.start)
        if cast.cut and t >= cast.cut then
            ns.finish("interrupted")
        elseif cast.preview and t >= 1 then
            ns.finish("done")
        elseif cast.ending then
            -- Stopped without saying why: judge by how far it got.
            ns.finish((cast.channel or t >= 0.9) and "done" or "interrupted")
        elseif t > 1.5 then
            ns.finish("quiet") -- the stop event never came
        else
            t = math.max(0, math.min(1, t))
            setArc(cast.channel and 1 - ns.ease(t) or ns.ease(t))
            ns.fx.update(elapsed, ns.arc, cast.channel)
        end
    elseif outro then
        playOutro(elapsed)
    elseif previewing then
        nextPreview(elapsed)
    end
end)

driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
for _, event in ipairs({ "START", "STOP", "SUCCEEDED", "INTERRUPTED", "FAILED", "DELAYED",
    "CHANNEL_START", "CHANNEL_UPDATE", "CHANNEL_STOP" }) do
    driver:RegisterUnitEvent("UNIT_SPELLCAST_" .. event, "player")
end

driver:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON_NAME then return end
        CastRingDB = CastRingDB or {}
        db = CastRingDB
        for key, value in pairs(ns.DEFAULTS) do
            if db[key] == nil then db[key] = value end
        end
        ns.db = db
        ns.applySettings()
    elseif not db then
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        ns.hideDefaults()
        if C_Timer then C_Timer.After(2, ns.hideDefaults) end
    elseif event == "UNIT_SPELLCAST_START" then
        start(false)
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        start(true)
    elseif event == "UNIT_SPELLCAST_DELAYED" or event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        retime()
    elseif not cast or cast.preview or stillCasting() then
        -- Another spell failing or landing while this one carries on.
        return
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
        ns.finish("interrupted")
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not cast.channel then ns.finish("done") end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        ns.finish(cast.stop - GetTime() > 0.3 and "interrupted" or "done")
    else -- STOP or FAILED: the reason may follow, so decide next frame
        cast.ending = true
    end
end)

anchor:SetScript("OnDragStart", function(self) self:StartMoving() end)
anchor:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local x, y = self:GetCenter()
    local cx, cy = UIParent:GetCenter()
    db.x, db.y = math.floor(x - cx + 0.5), math.floor(y - cy + 0.5)
    ns.applySettings()
    if ns.moved then ns.moved() end
end)

function ns.debug()
    ns.say("last: " .. lastNote)
    ns.say("default bars: Blizzard " .. ((PlayerCastingBarFrame or CastingBarFrame) and "found" or "not found")
        .. ", Ellesmere " .. (ERB_CastBarFrame and "found" or "not found"))
end
