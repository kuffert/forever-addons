-- TotemCross: an upside-down pyramid of circles. Four are totems, one per
-- element: a small dot means no totem, filled means it is up and reaching you, a
-- pulsing hollow ring means it is up and you are out of its reach, and a colored
-- symbol alone means the game will not let an addon tell. The other two are your
-- weapon imbue and your Lightning Shield with its charges; either turns red when
-- it is missing. Stormstrike lives on the imbue circle; see
-- Storm.lua. Maelstrom Weapon wires the circles together; see Maelstrom.lua.

local ADDON_NAME, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

local DOT, RADIUS = 22, 40   -- totem fill size and radius of the half ring
local BIG = 28               -- imbue fill size
local SHIELD = 20            -- Lightning Shield's disc
local ARC = 29               -- outer size of the shield's charge arcs
local MAX_CHARGES = 9
-- The bottom point of the pyramid, one row under Fire and Water.
local SHIELD_Y = RADIUS / 2 - 2 * RADIUS * math.sin(math.rad(60))
local DARK = { 0.06, 0.06, 0.08 }
local GREY = { 0.6, 0.6, 0.6 }
local ALARM = { 1.00, 0.25, 0.20 } -- a missing imbue or shield
local TICK = 0.1
local FILL_TIME = 0.25       -- seconds for a circle to fill or empty
local IDLE_ALPHA = 0.33      -- opacity of the whole display out of combat
local WOLF_ALPHA = 0.20      -- and while in Ghost Wolf
local GHOST_WOLF_SPELL, GHOST_WOLF_FORM_ID = 2645, 16
local CAST_GRACE = 0.6       -- a new totem may take this long to register
local PULSE_GRACE = 1.5      -- and this long to put its buff on you

-- Indexed by totem slot. angle places the circle on the lower half of a ring:
-- left to right Earth, Fire, Water, Air.
local SLOTS = {
    { name = "Fire",  angle = 240, symbol = "flame.tga", color = { 1.00, 0.32, 0.12 } },
    { name = "Earth", angle = 180, symbol = "rock.tga", color = { 0.55, 0.80, 0.25 } },
    { name = "Water", angle = 300, symbol = "drop.tga", color = { 0.20, 0.55, 1.00 } },
    { name = "Air",   angle = 360, symbol = "wind.tga", color = { 0.86, 0.90, 1.00 } },
}

local DEFAULTS = { scale = 100, point = "CENTER", x = 0, y = -180 }

local db
local isShaman, testing, unlocked = false, false, false
local inWolf = false
local active = {}            -- slot -> the totem standing there
local pendingCall            -- { name, at }: a Call spell waiting to be read back

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function say(message)
    print("|cff66ccffTotemCross:|r " .. message)
end

-- Frames ---------------------------------------------------------------------

local cross = CreateFrame("Frame", "TotemCrossFrame", UIParent)
cross:SetSize(2 * RADIUS + DOT, ARC - 2 * SHIELD_Y) -- reaches the bottom circle
cross:SetClampedToScreen(true)
cross:SetMovable(true)
cross:RegisterForDrag("LeftButton")
cross:Hide()

local function newTexture(parent, file, color, layer, sublevel)
    local tex = parent:CreateTexture(nil, layer, nil, sublevel)
    tex:SetAllPoints(parent)
    tex:SetTexture(MEDIA .. file)
    tex:SetVertexColor(color[1], color[2], color[3])
    return tex
end

-- A texture of its own size in the middle of a circle.
local function centred(parent, file, color, layer, size, alpha)
    local tex = newTexture(parent, file, color, layer)
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", parent, "CENTER")
    tex:SetSize(size, size)
    tex:SetAlpha(alpha or 1)
    return tex
end

local pulsing = {}           -- the hollow rings, which breathe
local warners = {}           -- circles that stay bright while something is missing

-- Out of combat the display is dimmed; a missing imbue or shield is not.
local function setLoud(frame, loud)
    if frame.loud == loud then return end
    frame.loud = loud
    frame:SetIgnoreParentAlpha(loud)
end

-- A texture that grows from the middle of its circle when it appears and
-- shrinks away when it goes. level runs from 0 (gone) to 1 (full size).
local fills = {}

local function newFill(dot, file, color, sublevel, size)
    size = size or DOT
    local tex = newTexture(dot, file, color, "ARTWORK", sublevel)
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", dot, "CENTER")
    tex:SetSize(size, size)
    tex:Hide()
    local fill = { tex = tex, level = 0, on = false, size = size }
    fills[#fills + 1] = fill
    return fill
end

local function drawFill(fill)
    local level = fill.level
    -- Appearing overshoots a little before settling.
    local size = level
    if fill.on then size = level + 0.6 * level * (1 - level) end
    fill.tex:SetShown(level > 0)
    fill.tex:SetAlpha(level)
    size = math.max(1, fill.size * size)
    fill.tex:SetSize(size, size)
end

local shownAlpha = IDLE_ALPHA
cross:SetAlpha(shownAlpha)

local function animate(elapsed)
    -- Full strength in combat, and while testing or moving it.
    local editing = testing or unlocked or ns.preview or (ns.storm and ns.storm.busy())
        or (ns.maelstrom and ns.maelstrom.busy() or ns.discharge.busy())
        or (ns.windfury and ns.windfury.busy()) or ns.nova.busy()
        or ns.shocks.busy() or ns.debuff.busy()
    local goal = (InCombatLockdown() or editing) and 1 or IDLE_ALPHA
    -- The settings window's Play shows the form as it really looks.
    local asWolf = ns.wolf.on() and (not editing or ns.wolf.demoing())
    if asWolf then goal = WOLF_ALPHA end
    local gathering = asWolf and ns.wolf.gathering(shownAlpha)
    if gathering then
        shownAlpha = gathering
        cross:SetAlpha(shownAlpha)
    elseif shownAlpha ~= goal then
        local step = elapsed / FILL_TIME
        if goal > shownAlpha then
            shownAlpha = math.min(goal, shownAlpha + step)
        else
            shownAlpha = math.max(goal, shownAlpha - step)
        end
        cross:SetAlpha(shownAlpha)
    end
    local pulse = 0.7 + 0.3 * math.sin(GetTime() * 6)
    for _, tex in ipairs(pulsing) do tex:SetAlpha(pulse) end
    local resting = not (InCombatLockdown() or editing or asWolf)
    for _, frame in ipairs(warners) do setLoud(frame, resting and frame.missing) end
    for _, fill in ipairs(fills) do
        local target = fill.on and 1 or 0
        if fill.level ~= target then
            local step = elapsed / FILL_TIME
            if fill.on then
                fill.level = math.min(1, fill.level + step)
            else
                fill.level = math.max(0, fill.level - step)
            end
            drawFill(fill)
        end
    end
end

local dots = {}
for slot, info in ipairs(SLOTS) do
    local dot = CreateFrame("Frame", nil, cross)
    dot:SetSize(DOT, DOT)
    local angle = math.rad(info.angle)
    dot:SetPoint("CENTER", cross, "CENTER",
        RADIUS * math.cos(angle), RADIUS * math.sin(angle) + RADIUS / 2)
    dot.back = centred(dot, "disc.tga", { 0, 0, 0 }, "BACKGROUND", DOT + 2.5, 0.5)
    -- An empty slot: a dot in the element's color.
    dot.pips = { centred(dot, "disc.tga", { 0, 0, 0 }, "BACKGROUND", DOT * 0.34, 0.5),
        centred(dot, "disc.tga", info.color, "BORDER", DOT * 0.24, 0.55) }
    dot.out = centred(dot, "ring.tga", info.color, "BORDER", DOT) -- out of range
    pulsing[#pulsing + 1] = dot.out
    dot.full = newFill(dot, "disc.tga", info.color, 0)
    dot.mark = newFill(dot, info.symbol, DARK, 1)
    dot.half = newFill(dot, info.symbol, info.color, 0) -- range unknown
    dots[slot] = dot
end

-- state is "full", "empty" (out of range), "half" or "bare" (no totem).
local function paint(slot, state)
    dots[slot].full.on = state == "full"
    dots[slot].mark.on = state == "full"
    dots[slot].half.on = state == "half"
    dots[slot].state = state
    dots[slot].back:SetShown(state ~= "bare")
    dots[slot].out:SetShown(state == "empty")
    for _, pip in ipairs(dots[slot].pips) do pip:SetShown(state == "bare") end
end

-- Weapon imbue --------------------------------------------------------------

-- Each imbue wears its element's color and symbol, not the spell icon.
local IMBUES = {
    flametongue = { spell = "Flametongue Weapon", slot = 1 },
    rockbiter   = { spell = "Rockbiter Weapon",   slot = 2 },
    frostbrand  = { spell = "Frostbrand Weapon",  slot = 3, symbol = "frost.tga" },
    windfury    = { spell = "Windfury Weapon",    slot = 4 },
}

-- Enchant IDs as in Classic. Anything Forever numbers differently is learned
-- from your own casts.
local IMBUE_IDS = {}
for key, ids in pairs({
    rockbiter = { 29, 6, 1, 503, 1663, 683, 1664 },
    flametongue = { 5, 4, 3, 523, 1665, 1666 },
    frostbrand = { 2, 12, 524, 1667, 1668 },
    windfury = { 283, 284, 525, 1669 },
}) do
    for _, id in ipairs(ids) do IMBUE_IDS[id] = key end
end

-- The centre of the full ring the totem circles sit on.
local weapon = CreateFrame("Frame", nil, cross)
weapon:SetSize(BIG, BIG)
weapon:SetPoint("CENTER", cross, "CENTER", 0, RADIUS / 2)
centred(weapon, "disc.tga", { 0, 0, 0 }, "BACKGROUND", BIG + 2.5, 0.5)
weapon.out = centred(weapon, "ring.tga", ALARM, "BORDER", BIG)
weapon.missing, weapon.loud = false, false
pulsing[#pulsing + 1] = weapon.out
warners[#warners + 1] = weapon

for _, imbue in pairs(IMBUES) do
    local element = SLOTS[imbue.slot]
    imbue.fill = newFill(weapon, "disc.tga", element.color, 0, BIG)
    imbue.mark = newFill(weapon, imbue.symbol or element.symbol, DARK, 1, BIG)
end
local unknownFill = newFill(weapon, "disc.tga", GREY, 0, BIG)

local imbueKey               -- an IMBUES key, "unknown", or nil for none
local imbueCast              -- { key, at }: the latest imbue cast

-- The enchant ID of the imbue on your main hand: 0 for none, nil when hidden.
local function imbueEnchant()
    local types, slots = Enum and Enum.ItemEnchantType, Enum and Enum.WeaponSlot
    if C_Item and C_Item.GetWeaponEnchantInfo and types and slots then
        local list = C_Item.GetWeaponEnchantInfo(slots.MainHand)
        if isSecret(list) then return nil end
        for _, entry in ipairs(list or {}) do
            local has, kind, id = entry.hasEnchant, entry.enchantType, entry.enchantID
            if isSecret(has) or isSecret(kind) or isSecret(id) then return nil end
            if has and kind == types.Imbue then return id end
        end
        return 0
    end
    local has, _, _, id = GetWeaponEnchantInfo()
    if isSecret(has) or isSecret(id) then return nil end
    return has and id or 0
end

local function updateImbue()
    local id = imbueEnchant()
    if id == nil then return end -- hidden: keep what was last known
    if id == 0 then
        -- Right after a cast the weapon may not show it yet.
        if not (imbueCast and GetTime() - imbueCast.at < CAST_GRACE) then imbueKey = nil end
        return
    end
    if imbueCast and not imbueCast.learned then
        if GetTime() - imbueCast.at < CAST_GRACE then
            imbueKey = imbueCast.key
            return
        end
        db.imbues[id] = imbueCast.key
        imbueCast.learned = true
    end
    imbueKey = db.imbues[id] or IMBUE_IDS[id] or "unknown"
end

local function paintImbue(key)
    for name, imbue in pairs(IMBUES) do
        imbue.fill.on = name == key
        imbue.mark.on = name == key
    end
    unknownFill.on = key == "unknown"
    weapon.state = key or "none"
    weapon.missing = key == nil
    weapon.out:SetShown(key == nil)
end

-- Lightning Shield -----------------------------------------------------------

local SHIELD_COLOR = { 0.66, 0.50, 1.00 }
local shieldIds = { 324, 325, 905, 945, 8134, 10431, 10432 } -- Classic ranks

local shield = CreateFrame("Frame", nil, cross)
shield:SetSize(SHIELD, SHIELD)
shield:SetPoint("CENTER", cross, "CENTER", 0, SHIELD_Y)
newTexture(shield, "disc.tga", DARK, "BACKGROUND")
shield.out = newTexture(shield, "ring.tga", ALARM, "BORDER") -- shows while it is down
shield.icon = centred(shield, "stormshield.tga", SHIELD_COLOR, "ARTWORK", SHIELD * 0.85)
shield.missing, shield.loud = false, false
pulsing[#pulsing + 1] = shield.out
warners[#warners + 1] = shield

local arcs = {}
for i = 1, MAX_CHARGES do
    arcs[i] = newFill(shield, "arc3.tga", SHIELD_COLOR, 0, ARC)
end

-- Arc i of count, clockwise from the top.
local function shapeArc(tex, i, count)
    tex:SetTexture(MEDIA .. "arc" .. count .. ".tga")
    tex:SetRotation(-2 * math.pi * (i - 1) / count)
end

local arcCount
local function layoutArcs(count)
    if count == arcCount then return end
    arcCount = count
    for i = 1, count do shapeArc(arcs[i].tex, i, count) end
end

-- Charges on you, 0 for none, nil when the game hides it.
local function shieldCharges()
    for _, id in ipairs(shieldIds) do
        if C_Secrets and C_Secrets.ShouldSpellAuraBeSecret then
            local hidden = C_Secrets.ShouldSpellAuraBeSecret(id)
            if isSecret(hidden) or hidden then return nil end
        end
        local aura = C_UnitAuras.GetPlayerAuraBySpellID(id)
        if isSecret(aura) then return nil end
        if aura then
            local count = aura.applications
            if isSecret(count) then return nil end
            return math.max(1, count or 1)
        end
    end
    return 0
end

-- While hidden, the game's aura display draws the shield for us. It can only
-- feed a stack count into a straight bar, so there is one display per charge:
-- its bar is so wide that the fill slides over that charge's arc only once you
-- have that many, and the arc is masked to the fill.
local function makeChargeDisplay(holder, i, count, include)
    local container = CreateFrame("AuraContainer", nil, holder, "CustomAuraContainerTemplate")
    container:SetPoint("CENTER", shield, "CENTER")
    container:SetSize(1, 1)
    container:AddAuraSlot("shield", "HELPFUL", {
        candidateFilters = { includeSpellIDs = include },
        initializeFrame = function(button)
            local ok, err = pcall(function()
                button:SetAllPoints(shield)
                if button.SetMouseMotionEnabled then button:SetMouseMotionEnabled(false) end
                if i == 1 then
                    -- Opaque, to cover the red of a missing shield beneath.
                    newTexture(button, "disc.tga", DARK, "ARTWORK", 0)
                    centred(button, "stormshield.tga", SHIELD_COLOR, "OVERLAY", SHIELD * 0.85)
                end
                local bar = CreateFrame("StatusBar", nil, button)
                bar:SetSize(ARC * count, ARC)
                bar:SetPoint("LEFT", button, "CENTER", -ARC / 2 - (i - 1) * ARC, 0)
                bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
                bar:SetStatusBarColor(0, 0, 0, 0)
                local mask = bar:CreateMaskTexture()
                mask:SetTexture("Interface\\Buttons\\WHITE8X8",
                    "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "NEAREST")
                mask:SetAllPoints(bar:GetStatusBarTexture())
                local arc = bar:CreateTexture(nil, "ARTWORK")
                arc:SetPoint("CENTER", button, "CENTER")
                arc:SetSize(ARC, ARC)
                shapeArc(arc, i, count)
                arc:SetVertexColor(SHIELD_COLOR[1], SHIELD_COLOR[2], SHIELD_COLOR[3])
                arc:AddMaskTexture(mask)
                button:SetApplicationBar(bar, { maxApplications = count })
            end)
            if not ok then
                ns.containerError = tostring(err)
                if geterrorhandler then geterrorhandler()(err) end
            end
        end,
    })
    container:SetUnit("player")
    container:UpdateAllAuras()
end

local shieldDisplay, displayKey

-- Built ahead of time, out of combat, and left invisible until needed.
local function ensureShieldDisplay()
    local key = db.shieldMax .. ":" .. #shieldIds
    if key == displayKey or InCombatLockdown() then return end
    displayKey = key
    if shieldDisplay then shieldDisplay:Hide() end
    local ok, result = pcall(function()
        if C_AddOns and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
            C_AddOns.LoadAddOn("Blizzard_AuraContainer")
        end
        local holder = CreateFrame("Frame", nil, shield)
        holder:SetAllPoints(shield)
        holder:SetAlpha(0)
        local include = {}
        for _, id in ipairs(shieldIds) do include[id] = true end
        for i = 1, db.shieldMax do makeChargeDisplay(holder, i, db.shieldMax, include) end
        return holder
    end)
    shieldDisplay = ok and result or nil
    if not ok then ns.containerError = tostring(result) end
end

local function learnShieldId(id)
    for _, known in ipairs(shieldIds) do
        if known == id then return end
    end
    shieldIds[#shieldIds + 1] = id
end

-- charges is nil when hidden.
local function paintShield(charges)
    if isShaman then ensureShieldDisplay() end
    if shieldDisplay then shieldDisplay:SetAlpha(charges == nil and 1 or 0) end
    shield.state = charges or "hidden"
    shield.missing = charges == 0
    -- Hidden charges are drawn as missing, for the game's display to cover.
    local bare = charges == 0 or (charges == nil and shieldDisplay ~= nil)
    local tint = bare and ALARM or SHIELD_COLOR
    shield.out:SetShown(bare)
    shield.icon:SetVertexColor(tint[1], tint[2], tint[3])
    charges = charges or 0
    if charges > db.shieldMax then db.shieldMax = math.min(charges, MAX_CHARGES) end
    layoutArcs(db.shieldMax)
    for i, arc in ipairs(arcs) do arc.on = i <= charges end
end

-- In combat the game hides buffs from addon code, but its own aura display can
-- still show something only while a given buff is on you. One such display per
-- buff totem puts a filled circle over the empty one. Nothing here reads it.
local containers = {}        -- buff set -> slot -> frame, or false if it failed

local function makeContainer(slot, totem)
    if C_AddOns and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
        C_AddOns.LoadAddOn("Blizzard_AuraContainer")
    end
    local dot, color, symbol = dots[slot], SLOTS[slot].color, SLOTS[slot].symbol
    local container = CreateFrame("AuraContainer", nil, dot, "CustomAuraContainerTemplate")
    container:SetPoint("CENTER", dot, "CENTER")
    container:SetSize(1, 1)
    local include = {}
    for _, id in ipairs(totem.buffs) do include[id] = true end
    container:AddAuraSlot("totem", "HELPFUL", {
        candidateFilters = { includeSpellIDs = include },
        initializeFrame = function(button)
            -- An error in here would break the game's whole aura batch.
            local ok, err = pcall(function()
                button:SetAllPoints(dot)
                if button.SetMouseMotionEnabled then button:SetMouseMotionEnabled(false) end
                newTexture(button, "disc.tga", color, "ARTWORK", 0)
                newTexture(button, symbol, DARK, "ARTWORK", 1)
            end)
            if not ok and geterrorhandler then geterrorhandler()(err) end
        end,
    })
    container:SetUnit("player")
    container:UpdateAllAuras()
    return container
end

local function containerFor(slot, totem)
    containers[totem] = containers[totem] or {}
    local container = containers[totem][slot]
    if container == nil then
        local ok, result = pcall(makeContainer, slot, totem)
        container = ok and result or false
        if not ok then ns.containerError = tostring(result) end
        containers[totem][slot] = container
    end
    return container or nil
end

-- What is standing -----------------------------------------------------------

local function position()
    if not UnitPosition then return nil end
    local y, x, _, map = UnitPosition("player")
    if isSecret(y) or isSecret(x) or isSecret(map) or not y or not x then return nil end
    return { x = x, y = y, map = map }
end

local function spellName(id)
    local name = C_Spell.GetSpellName(id)
    if name and not isSecret(name) then return name end
end

local function totemFor(spellID)
    return ns.BY_ID[spellID] or ns.TOTEMS[spellName(spellID) or ""]
end

-- "within 30 yards" in the spell's own text, when the client has it.
local function describedRadius(spellID)
    local text = C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spellID)
    if not text or isSecret(text) then return nil end
    return tonumber(text:match("within (%d+) yards") or text:match("(%d+) yards"))
end

local function place(slot, spellID, duration, expires)
    local totem = totemFor(spellID)
    local now = GetTime()
    duration = duration or (db and db.durations[spellID]) or (totem and totem.duration) or 120
    active[slot] = {
        spellID = spellID,
        totem = totem,
        placed = now,
        expires = expires or now + duration,
        radius = describedRadius(spellID) or (totem and totem.radius) or 30,
    }
end

-- Reads one slot if the game allows it. Returns false when it is hidden.
local function readSlot(slot)
    local have, _, start, duration, _, _, spellID = GetTotemInfo(slot)
    if isSecret(have) or isSecret(spellID) or isSecret(start) or isSecret(duration) then
        return false
    end
    if not have or not duration or duration <= 0 then
        local current = active[slot]
        if current and GetTime() - current.placed > CAST_GRACE then active[slot] = nil end
    elseif spellID and spellID > 0 then
        local current = active[slot]
        if current and current.spellID == spellID then
            current.expires = start + duration
        else
            place(slot, spellID, duration, start + duration)
            active[slot].placed = start
        end
        db.durations[spellID] = duration
    end
    return true
end

-- With the slot hidden, the game may still say whether its timer is running.
local function slotEmptied(slot)
    if not GetTotemDuration then return false end
    local ok, zero = pcall(function()
        local timer = GetTotemDuration(slot)
        return timer == nil or timer:IsZero()
    end)
    return ok and not isSecret(zero) and zero == true
end

local function refreshSlot(slot)
    if readSlot(slot) then return end
    local current = active[slot]
    if current and GetTime() - current.placed > CAST_GRACE and slotEmptied(slot) then
        active[slot] = nil
    end
end

-- Range ------------------------------------------------------------------------

-- true or false when your buffs can be read, nil when they cannot.
local function hasBuff(totem)
    for _, id in ipairs(totem.buffs) do
        if C_Secrets and C_Secrets.ShouldSpellAuraBeSecret then
            local hidden = C_Secrets.ShouldSpellAuraBeSecret(id)
            if isSecret(hidden) or hidden then return nil end
        end
        local aura = C_UnitAuras.GetPlayerAuraBySpellID(id)
        if isSecret(aura) then return nil end
        if aura then return true end
    end
    return false
end

local function byDistance(current)
    local here, there = position(), current.at
    if not here or not there or here.map ~= there.map then return "half" end
    local dx, dy = here.x - there.x, here.y - there.y
    return dx * dx + dy * dy <= current.radius * current.radius and "full" or "empty"
end

-- Returns what to paint, plus the aura display to show over it, if any.
local function stateOf(slot, current)
    local totem = current.totem
    local watch = totem
    if totem and totem.rival then
        local other = active[totem.rival.slot]
        if other and other.totem == totem.rival then
            -- Position is the better judge here. Without it, either buff
            -- shows that you are standing by the pair.
            local state = byDistance(current)
            if state ~= "half" then return state end
            watch = totem.either
            if hasBuff(watch) then return "full" end
        end
    end
    if watch and watch.buffs then
        local up = hasBuff(watch)
        if up then
            current.sawBuff = true
            return "full"
        elseif up == false then
            if current.sawBuff and GetTime() - current.placed > PULSE_GRACE then
                return "empty"
            end
        else
            -- Buffs hidden. Distance can be animated; the game's aura display
            -- cannot, so it is only for places with no position.
            local state = byDistance(current)
            if state ~= "half" then return state end
            local container = containerFor(slot, watch)
            if container then return "empty", container end
        end
    end
    return byDistance(current)
end

local TEST_STATES = { "bare", "empty", "full", "half", "full" }
local TEST_IMBUES = { "flametongue", "rockbiter", "frostbrand", "windfury", false }
local TEST_CHARGES = { 3, 2, 1, 0 }

-- Keeps the last answer when the game hides the form.
local function updateWolf()
    if UnitIsDeadOrGhost("player") then
        inWolf = false
        return
    end
    local form = GetShapeshiftForm()
    if isSecret(form) then return end
    local id = GetShapeshiftFormID and GetShapeshiftFormID()
    inWolf = (form and form > 0) or (not isSecret(id) and id == GHOST_WOLF_FORM_ID) or false
end

local function render()
    local now = GetTime()
    local shown = {}
    for slot = 1, 4 do
        local current = active[slot]
        if current and now >= current.expires then
            active[slot], current = nil, nil
        end
        local state, container = current and "empty" or "bare", nil
        if testing then
            -- Steps round the circles so the animation can be seen.
            state = TEST_STATES[(slot + math.floor(now / 1.5)) % #TEST_STATES + 1]
        elseif current then
            state, container = stateOf(slot, current)
        end
        paint(slot, state)
        if container then shown[container] = true end
    end
    if testing then
        paintImbue(TEST_IMBUES[math.floor(now / 1.5) % #TEST_IMBUES + 1] or nil)
        paintShield(TEST_CHARGES[math.floor(now / 1.5) % #TEST_CHARGES + 1])
    else
        updateImbue()
        paintImbue(imbueKey)
        local charges = shieldCharges()
        paintShield(charges)
        ns.discharge.charges(charges)
    end
    for _, bySlot in pairs(containers) do
        for _, container in pairs(bySlot) do
            if container then
                local want = shown[container] == true
                if want ~= container:IsShown() then
                    container:SetShown(want)
                    if want then container:UpdateAllAuras() end
                end
            end
        end
    end
    updateWolf()
    local wolfShown = inWolf
    if testing then wolfShown = math.floor(now / 1.5) % 4 >= 2 end
    ns.wolf.set(wolfShown)
    if not testing then ns.storm.read() end
    ns.nova.read()
    ns.shocks.read()
    ns.maelstrom.read()
    cross:SetShown(isShaman or testing or unlocked or ns.preview or false)
end

-- Casts ------------------------------------------------------------------------

local function onCast(spellID)
    if isSecret(spellID) then ns.discharge.hiddenCast() end
    if type(spellID) ~= "number" or isSecret(spellID) then return end
    local totem = totemFor(spellID)
    local name = spellName(spellID) or ""
    -- Fallback for when the form is hidden from addons.
    if spellID == GHOST_WOLF_SPELL and isSecret(GetShapeshiftForm()) then
        inWolf = true
        return
    end
    -- A proc, not a cast: it spends and teaches nothing.
    if ns.windfury.succeeded(spellID, name) then return end
    ns.maelstrom.cast(name)
    ns.procs.cast(name)
    if ns.nova.cast(spellID, name) then return end
    if ns.shocks.cast(spellID, name) then return end
    if name == "Stormstrike" then
        ns.storm.cast(spellID)
        return
    end
    -- Also true of a discharge, which is not a spell to learn.
    if ns.discharge.succeeded(spellID, name) then return end
    if name == "Lightning Shield" then
        learnShieldId(spellID)
        db.shieldIds[spellID] = true
        return
    end
    for key, imbue in pairs(IMBUES) do
        if name == imbue.spell then
            imbueCast = { key = key, at = GetTime() }
            imbueKey = key
            return
        end
    end
    if totem then
        place(totem.slot, spellID)
        active[totem.slot].at = position()
    elseif name:find("^Call of the ") then
        -- One cast, several totems. Use what this Call dropped last time, then
        -- read the slots back shortly to correct it and remember it.
        local here = position()
        for slot, id in pairs(db.calls[name] or {}) do
            place(slot, id)
            active[slot].at = here
        end
        pendingCall = { name = name, at = GetTime(), where = here }
    elseif name == "Totemic Recall" then
        wipe(active)
    elseif name == "Totemic Call" or name == "Totemic Projection" then
        local here = position()
        for _, current in pairs(active) do current.at = here end
    end
end

local function learnCall()
    if not pendingCall or GetTime() - pendingCall.at < CAST_GRACE then return end
    local set, readable = {}, true
    for slot = 1, 4 do
        if readSlot(slot) then
            local current = active[slot]
            if current then
                set[slot] = current.spellID
                current.at = current.at or pendingCall.where
            end
        else
            readable = false
        end
    end
    if readable and next(set) then db.calls[pendingCall.name] = set end
    pendingCall = nil
end

-- Events -------------------------------------------------------------------------

local driver = CreateFrame("Frame")
local since = 0

-- Put every circle where the effects now want it.
local function moveCircles()
    ns.storm.update(testing,
        ns.shocks.step(testing,
            ns.windfury.step(testing, ns.discharge.step(testing, ns.maelstrom.step(testing)))))
end

driver:SetScript("OnUpdate", function(_, elapsed)
    animate(elapsed)
    if db then
        moveCircles()
        ns.maelstrom.draw()
        ns.discharge.draw()
        ns.windfury.draw()
        ns.shocks.draw()
        ns.debuff.update(testing)
        ns.procs.update(testing, unlocked)
        ns.nova.update(testing, dots[1].state ~= "bare")
        ns.wolf.draw()
    end
    since = since + elapsed
    if since < TICK or not db then return end
    since = 0
    learnCall()
    render()
end)

-- The circles Stormstrike's effects move, with where each belongs.
local function widgets()
    local list = {
        { name = "weapon", frame = weapon, x = 0, y = RADIUS / 2 },
        { name = "shield", frame = shield, x = 0, y = SHIELD_Y },
    }
    for slot, info in ipairs(SLOTS) do
        local angle = math.rad(info.angle)
        list[#list + 1] = { name = info.name:lower(), frame = dots[slot],
            x = RADIUS * math.cos(angle), y = RADIUS * math.sin(angle) + RADIUS / 2 }
    end
    return list
end

-- The color each circle's wisp flies in.
function ns.wolfColor(name)
    if name == "shield" then return SHIELD_COLOR end
    if name == "weapon" then
        local imbue = IMBUES[imbueKey]
        return imbue and SLOTS[imbue.slot].color or GREY
    end
    for _, info in ipairs(SLOTS) do
        if info.name:lower() == name then return info.color end
    end
    return GREY
end

function ns.wolfSettings()
    return db and db.wolf
end

function ns.maelstromSettings()
    return db and db.maelstrom
end

function ns.dischargeSettings()
    return db and db.discharge
end

-- Whether an extra hit on your target could be a Windfury proc: the imbue or the
-- totem is up, and nobody else's hits could be taken for yours.
function ns.windfuryPossible()
    local grouped, pet = IsInGroup(), UnitExists("pet")
    if isSecret(grouped) or isSecret(pet) or grouped or pet then return false end
    if imbueKey == "windfury" or imbueKey == "unknown" then return true end
    local air = active[4]
    return air ~= nil and spellName(air.spellID) == "Windfury Totem"
end

function ns.windfurySettings()
    return db and db.windfury
end

function ns.shockSettings()
    return db and db.shocks
end

function ns.debuffSettings()
    return db and db.debuff
end

function ns.novaSettings()
    return db and db.nova
end

function ns.stormSettings()
    return db and db.storm
end

local function applyPlacement()
    cross:ClearAllPoints()
    cross:SetScale(db.scale / 100)
    cross:SetPoint(db.point, UIParent, db.point, db.x, db.y)
end

cross:SetScript("OnDragStart", function(self) self:StartMoving() end)
cross:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, _, x, y = self:GetPoint()
    db.point, db.x, db.y = point, x, y
end)
cross:EnableMouse(false)

driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:RegisterEvent("PLAYER_TOTEM_UPDATE")
driver:RegisterEvent("PLAYER_REGEN_ENABLED")
driver:RegisterEvent("PLAYER_REGEN_DISABLED")
driver:RegisterEvent("PLAYER_DEAD")
driver:RegisterEvent("PLAYER_TARGET_CHANGED")
driver:RegisterEvent("SPELL_UPDATE_COOLDOWN")
pcall(driver.RegisterEvent, driver, "PLAYER_SWING")
pcall(driver.RegisterEvent, driver, "COMBAT_TEXT_UPDATE")
driver:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
driver:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
driver:RegisterUnitEvent("UNIT_AURA", "player")
driver:RegisterUnitEvent("UNIT_COMBAT", "player", "target")

driver:SetScript("OnEvent", function(_, event, arg1, arg2, spellID, sentID, school)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON_NAME then return end
        TotemCrossDB = TotemCrossDB or {}
        db = TotemCrossDB
        for key, value in pairs(DEFAULTS) do
            if db[key] == nil then db[key] = value end
        end
        db.calls = db.calls or {}         -- Call spell -> totems it dropped
        db.durations = db.durations or {} -- totem spell -> seconds, as observed
        db.imbues = db.imbues or {}       -- enchant ID -> imbue, as observed
        db.shieldIds = db.shieldIds or {} -- Lightning Shield spells you have cast
        db.shieldMax = db.shieldMax or 3  -- most charges seen
        for id in pairs(db.shieldIds) do learnShieldId(id) end
        db.procs = db.procs or {}
        ns.procs.init(db.procs, cross)
        db.storm = db.storm or {}
        ns.storm.init(db.storm, cross, widgets())
        db.maelstrom = db.maelstrom or {}
        ns.maelstrom.init(db.maelstrom, cross, widgets())
        db.discharge = db.discharge or {}
        ns.discharge.init(db.discharge, cross, widgets())
        db.windfury = db.windfury or {}
        ns.windfury.init(db.windfury, cross, widgets())
        db.nova = db.nova or {}
        ns.nova.init(db.nova, cross, dots[1])
        db.shocks = db.shocks or {}
        ns.shocks.init(db.shocks, cross, widgets(),
            { fire = dots[1], earth = dots[2], water = dots[3], air = dots[4] })
        db.debuff = db.debuff or {}
        ns.debuff.init(db.debuff, cross, dots[2])
        db.wolf = db.wolf or {}
        ns.wolf.init(db.wolf, cross, widgets(), (RADIUS + SHIELD_Y) / 3)
        applyPlacement()
    elseif not db then
        return
    elseif event == "PLAYER_TARGET_CHANGED" then
        ns.debuff.retarget()
    elseif event == "UNIT_COMBAT" then
        -- unit, action, flags, amount, school
        ns.discharge.hit(arg1, arg2, school)
        ns.windfury.hit(arg1, arg2, school)
    elseif event == "COMBAT_TEXT_UPDATE" then
        ns.windfury.combatText(arg1)
    elseif event == "UNIT_AURA" then
        ns.maelstrom.read()
        ns.discharge.charges(shieldCharges())
        ns.maelstrom.buffs(arg2)
        ns.discharge.buffs(arg2)
    elseif event == "UNIT_SPELLCAST_SENT" then
        -- This one carries the target first, so the spell is one along.
        if type(sentID) == "number" and not isSecret(sentID) then ns.discharge.sent(sentID, spellName(sentID)) end
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- The last moment the circles holding the game's displays can be moved.
        ns.maelstrom.combat(true)
        for _, frame in ipairs(warners) do setLoud(frame, false) end
        moveCircles()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        onCast(spellID)
    elseif event == "PLAYER_TOTEM_UPDATE" then
        if not isSecret(arg1) and SLOTS[arg1] then refreshSlot(arg1) end
    elseif event == "PLAYER_SWING" then
        ns.maelstrom.strike()
        ns.windfury.swing(arg1, arg2)
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        ns.storm.read(true)
        ns.nova.read(true)
        ns.shocks.read(true)
    elseif event == "PLAYER_DEAD" then
        wipe(active)
    else
        if event == "PLAYER_ENTERING_WORLD" then
            isShaman = select(2, UnitClass("player")) == "SHAMAN"
            ns.maelstrom.entered()
            ns.windfury.listen()
        end
        if event == "PLAYER_REGEN_ENABLED" then
            ns.maelstrom.combat(false)
            ns.maelstrom.read()
        end
        for slot = 1, 4 do refreshSlot(slot) end
    end
end)

-- Slash commands ---------------------------------------------------------------

local function describe(value)
    if isSecret(value) then return "hidden" end
    return tostring(value)
end

-- A window holding text that can be selected and copied; chat cannot be.
local window

local function showCopyWindow(text)
    if not window then
        window = CreateFrame("Frame", "TotemCrossReport", UIParent, "BackdropTemplate")
        window:SetSize(560, 220)
        window:SetPoint("CENTER")
        window:SetFrameStrata("DIALOG")
        window:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
        window:SetBackdropColor(0, 0, 0, 0.9)

        local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT")

        local hint = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        hint:SetPoint("TOPLEFT", 10, -10)
        hint:SetText("Press Ctrl+C to copy, Esc to close")

        local box = CreateFrame("EditBox", nil, window)
        box:SetPoint("TOPLEFT", 10, -34)
        box:SetPoint("BOTTOMRIGHT", -10, 10)
        box:SetMultiLine(true)
        box:SetFontObject("ChatFontNormal")
        box:SetScript("OnEscapePressed", function() window:Hide() end)
        window.box = box
    end
    window:Show()
    window.box:SetText(text)
    window.box:HighlightText()
    window.box:SetFocus()
end

local function debugReport()
    local lines = {}
    local function say(line) lines[#lines + 1] = line end
    say("in combat: " .. tostring(InCombatLockdown())
        .. ", position: " .. (position() and "readable" or "unavailable"))
    for slot, info in ipairs(SLOTS) do
        local have, name, _, duration, _, _, spellID = GetTotemInfo(slot)
        local current = active[slot]
        say(("%s: game says have=%s name=%s time=%s id=%s | addon: %s, radius %s, shows %s"):format(
            info.name, describe(have), describe(name), describe(duration), describe(spellID),
            current and (spellName(current.spellID) or current.spellID) or "nothing",
            current and current.radius or "-", tostring(dots[slot].state)))
    end
    say(("Weapon: enchant id=%s | addon shows %s"):format(describe(imbueEnchant()), tostring(weapon.state)))
    say(("Lightning Shield: charges=%s of %s | addon shows %s"):format(
        describe(shieldCharges()), tostring(db.shieldMax), tostring(shield.state)))
    say(("Ghost Wolf: form=%s | addon shows %s"):format(describe(GetShapeshiftForm()), tostring(inWolf)))
    say(ns.storm.describe())
    say(ns.maelstrom.describe())
    say(ns.discharge.describe())
    say(ns.windfury.describe())
    say(ns.nova.describe())
    say(ns.shocks.describe())
    say(ns.debuff.describe())
    if ns.containerError then say("aura display failed: " .. ns.containerError) end
    db.report = lines -- also saved to disk at the next /reload or logout
    showCopyWindow(table.concat(lines, "\n"))
end

local function setUnlocked(value)
    unlocked = value
    cross:EnableMouse(value)
    say(value and "unlocked. Drag the cross or the proc widgets, then /tc lock." or "locked.")
end

SLASH_TOTEMCROSS1 = "/totemcross"
SLASH_TOTEMCROSS2 = "/tc"
SlashCmdList.TOTEMCROSS = function(input)
    local command, rest = input:lower():match("^%s*(%S*)%s*(.-)%s*$")
    if command == "test" then
        testing = not testing
        say("test " .. (testing and "on. /tc test again to stop." or "off."))
    elseif command == "unlock" or command == "lock" then
        setUnlocked(command == "unlock")
    elseif command == "scale" then
        local value = tonumber(rest)
        if value and value >= 50 and value <= 300 then
            db.scale = value
            applyPlacement()
        else
            say(("scale is %d. Give a number from 50 to 300."):format(db.scale))
        end
    elseif command == "reset" then
        db.point, db.x, db.y, db.scale = DEFAULTS.point, DEFAULTS.x, DEFAULTS.y, DEFAULTS.scale
        applyPlacement()
        say("position and size reset.")
    elseif command == "widgets" then
        ns.openProcOptions()
    elseif command == "debug" then
        debugReport()
    elseif command == "" or command == "options" then
        ns.openOptions()
    else
        say("/tc (settings) | widgets | test | unlock | lock | scale 50-300 | reset | debug")
    end
end
