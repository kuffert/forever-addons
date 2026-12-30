-- The settings window: /cr. While it is open the ring and swing arc play samples
-- and can be dragged. The swing arc's settings have a page of their own, and so
-- do the specials, where each spell's variant is picked and played.

local _, ns = ...
local WHITE = "Interface\\Buttons\\WHITE8X8"
local MEDIA = "Interface\\AddOns\\CastRing\\Media\\"
local WIDTH, COLUMN = 600, 300
local GRAPH_W, GRAPH_H, POINTS = 260, 70, 60

local SLIDERS = {
    { key = "curve",     label = "Curve strength (1 = steady)", min = 1,  max = 5,   step = 0.1, format = "%.1f" },
    { key = "holdBack",  label = "Hold back near the end",      min = 0,  max = 100, step = 5,   format = "%d%%" },
    { key = "y",         label = "Vertical position",           min = -500, max = 500, step = 1 },
    { key = "size",      label = "Size",                        min = 40, max = 240, step = 2 },
    { key = "thickness", label = "Ring thickness",              min = 6,  max = 38,  step = 4,   format = "%d%%" },
    { key = "gap",       label = "Gap inside the ring",         min = 0,  max = 20,  step = 1 },
    { key = "track",     label = "Empty ring darkness",         min = 0,  max = 100, step = 5,   format = "%d%%" },
    { key = "textSize",  label = "Spell name size",             min = 8,  max = 24,  step = 1 },
}
local CHECKS = {
    { key = "showName",       label = "Show spell name" },
    { key = "instant",        label = "Flash instant spells" },
    { key = "specials",       label = "Special spell effects" },
    { key = "finishFlash",    label = "Flash when a cast lands" },
    { key = "interruptFlash", label = "Red shake when interrupted" },
    { key = "hideDefault",    label = "Hide the standard and Ellesmere cast bars" },
}

-- The right-hand column: a switch, then the sliders that belong to it.
local EFFECTS = {
    { key = "comet", label = "Comet on the leading edge" },
    { key = "charge", label = "Charging core and glow" },
    { key = "glow", label = "Glow strength", min = 0, max = 100, step = 5, format = "%d%%" },
    { key = "burst", label = "Elemental burst when a cast lands" },
    { key = "burstSize", label = "Burst size", min = 50, max = 200, step = 10, format = "%d%%" },
    { key = "motes", label = "Orbiting motes" },
    { key = "moteCount", label = "Number of motes", min = 2, max = 12, step = 1 },
    { key = "moteSpeed", label = "Mote speed", min = 25, max = 300, step = 25, format = "%d%%" },
    { key = "moteSpread", label = "Mote starting distance", min = 0, max = 300, step = 25, format = "%d%%" },
}

-- The swing arc's page.
local SWING = {
    { key = "swing",          label = "Show the swing timer arc" },
    { key = "swingTime",      label = "Show time left on the swing" },
    { key = "swingHide",      label = "Hide the standard and Ellesmere swing timers" },
    { key = "swingSize",      label = "Size",                min = 60, max = 400, step = 10 },
    { key = "swingThickness", label = "Arc thickness",       min = 6,  max = 38,  step = 4, format = "%d%%" },
    { key = "swingX",         label = "Horizontal position", min = -800, max = 800, step = 1 },
    { key = "swingY",         label = "Vertical position",   min = -500, max = 500, step = 1 },
}

-- The specials page's own switch.
local SOUND = {
    { key = "specialSounds", label = "Special effect sounds" },
}

-- The colour choices under the one-colour switch.
local RING = { key = "ringFixed", label = "One color for the progress ring" }
local TINTS = { { id = "white", name = "White" }, { id = "gold", name = "Gold" } }
local tintButtons = {}

local window, controls, points = nil, {}, {}
local page -- the page new controls are put on
local rows = {}          -- the specials page: one for each spell with a special
local SPECIALS_PAGE = 3
local tab, watched = 1, nil -- the page showing, and the special it loops

local function text(parent, value, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetText(value)
    return fs
end

local function drawGraph()
    for i, dot in ipairs(points) do
        local t = (i - 1) / (POINTS - 1)
        dot:SetPoint("CENTER", dot.graph, "BOTTOMLEFT", t * GRAPH_W, ns.ease(t) * GRAPH_H)
    end
end

local function apply()
    ns.applySettings()
    ns.hideDefaults()
    drawGraph()
end

local function show(slider, value)
    slider.value:SetText((slider.spec.format or "%d"):format(value))
end

local function makeSlider(spec, x, y)
    local slider = CreateFrame("Slider", nil, page)
    slider:SetPoint("TOPLEFT", x + 20, y - 14)
    slider:SetSize(GRAPH_W, 16)
    slider:SetOrientation("HORIZONTAL")
    local rail = slider:CreateTexture(nil, "BACKGROUND")
    rail:SetTexture(WHITE)
    rail:SetVertexColor(0.3, 0.3, 0.3)
    rail:SetPoint("LEFT")
    rail:SetPoint("RIGHT")
    rail:SetHeight(4)
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    slider:SetMinMaxValues(spec.min, spec.max)
    slider:SetValueStep(spec.step)
    slider:SetObeyStepOnDrag(true)
    slider.spec = spec
    text(page, spec.label):SetPoint("TOPLEFT", x + 20, y)
    slider.value = text(page, "")
    slider.value:SetPoint("TOPRIGHT", page, "TOPLEFT", x + 20 + GRAPH_W, y)
    slider:SetScript("OnValueChanged", function(self, value)
        -- Snap: the slider can report in-between numbers.
        value = spec.min + math.floor((value - spec.min) / spec.step + 0.5) * spec.step
        show(self, value)
        if ns.db[spec.key] ~= value then
            ns.db[spec.key] = value
            apply()
        end
    end)
    controls[spec.key] = slider
end

-- The chosen ring colour is greyed out, and both are while the switch is off.
local function markTints()
    for _, button in ipairs(tintButtons) do
        button:SetEnabled(ns.db.ringFixed and ns.db.ringTint ~= button.id)
    end
end

local function makeCheck(spec, x, y)
    local check = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", x + 14, y)
    check:SetSize(24, 24)
    text(page, spec.label):SetPoint("LEFT", check, "RIGHT", 4, 0)
    check:SetScript("OnClick", function(self)
        ns.db[spec.key] = self:GetChecked() and true or false
        markTints()
        apply()
    end)
    controls[spec.key] = check
end

-- Loops the watched spell while the specials page is showing.
local function watch()
    local row = tab == SPECIALS_PAGE and (watched or rows[1])
    ns.focusPreview(row and row.sample or nil)
end

-- The chosen variant's button is the one greyed out, and each sound line's too.
local function markRows()
    for _, row in ipairs(rows) do
        local spec = ns.specials.chosen(row.group)
        local pick = spec and spec.id or "off"
        for _, button in ipairs(row.buttons) do button:SetEnabled(button.id ~= pick) end
        for _, line in ipairs(row.sounds) do
            local sound = ns.specials.sound(line.spec)
            local id = sound and sound.id or "off"
            for _, button in ipairs(line.buttons) do button:SetEnabled(button.id ~= id) end
        end
    end
end

local function makeButton(label, x, y, width, onClick)
    local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    button:SetPoint("TOPLEFT", x, y)
    button:SetSize(width, 22)
    button:SetText(label)
    button:SetScript("OnClick", onClick)
    return button
end

-- One variant's sounds. Clicking one plays it, along with the animation when
-- that variant is the one in use.
local function makeSounds(row, spec, y)
    local line = { spec = spec, buttons = {} }
    text(page, spec.variant .. " sound"):SetPoint("TOPLEFT", 36, y - 5)
    local x = 186
    local function option(label, id, width)
        local button = makeButton(label, x, y, width, function()
            ns.specials.pickSound(spec.id, id)
            markRows()
            if ns.specials.chosen(row.group) == spec then
                watched = row
                watch()
            end
            ns.specials.audition(spec)
        end)
        button.id = id
        line.buttons[#line.buttons + 1] = button
        x = x + width + 4
    end
    for _, sound in ipairs(spec.sounds) do option(sound.name, sound.id, 100) end
    option("Off", "off", 44)
    row.sounds[#row.sounds + 1] = line
end

-- A spell's variants, with any sounds under them. Returns where the next goes.
local function makeRow(group, y)
    local row = { group = group.name, buttons = {}, sounds = {}, sample = group.variants[1].preview }
    text(page, group.name):SetPoint("TOPLEFT", 20, y - 5)
    local x = 120
    -- Three variants need narrower buttons to leave room for Play.
    local wide, off = 112, 56
    if #group.variants > 2 then wide, off = 96, 40 end
    local function option(label, id, symbol)
        if symbol then
            local art = page:CreateTexture(nil, "ARTWORK")
            art:SetTexture(MEDIA .. symbol)
            art:SetPoint("TOPLEFT", x, y - 2)
            art:SetSize(18, 18)
            x = x + 20
        end
        local button = makeButton(label, x, y, id == "off" and off or wide, function()
            ns.specials.pick(group.name, id)
            markRows()
            watched = row
            watch()
            ns.specials.audition(ns.specials.chosen(group.name))
        end)
        button.id = id
        row.buttons[#row.buttons + 1] = button
        x = x + wide + 4
    end
    for _, spec in ipairs(group.variants) do
        option(spec.variant, spec.id, spec.look and spec.look.symbol)
    end
    option("Off", "off")
    makeButton("Play", WIDTH - 72, y, 52, function()
        watched = row
        watch()
        ns.specials.audition(ns.specials.chosen(group.name))
    end)
    rows[#rows + 1] = row
    y = y - 30
    for _, spec in ipairs(group.variants) do
        if spec.sounds then
            makeSounds(row, spec, y)
            y = y - 26
        end
    end
    return y
end

local function refresh()
    markRows()
    for _, list in ipairs({ SLIDERS, CHECKS, EFFECTS, SWING, SOUND, { RING } }) do
        for _, spec in ipairs(list) do
            local control = controls[spec.key]
            if spec.min then
                control:SetValue(ns.db[spec.key])
                show(control, ns.db[spec.key])
            else
                control:SetChecked(ns.db[spec.key])
            end
        end
    end
    markTints()
    apply()
end

local function build()
    window = CreateFrame("Frame", "CastRingOptions", UIParent, "BackdropTemplate")
    window:SetPoint("CENTER", 420, 0)
    window:SetFrameStrata("DIALOG")
    window:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    window:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
    window:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "CastRingOptions") end

    text(window, "CastRing", "GameFontNormalLarge"):SetPoint("TOP", 0, -10)
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT")
    text(window, "Drag the ring or the swing arc to move it."):SetPoint("TOP", 0, -30)

    -- Two pages, one shown at a time.
    local pages, tabs = {}, {}
    local function choose(index)
        tab = index
        for i, frame in ipairs(pages) do
            frame:SetShown(i == index)
            tabs[i]:SetEnabled(i ~= index)
        end
        watch()
    end
    for i, name in ipairs({ "Cast ring", "Swing arc", "Specials" }) do
        pages[i] = CreateFrame("Frame", nil, window)
        pages[i]:SetAllPoints(window)
        tabs[i] = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
        tabs[i]:SetPoint("TOPLEFT", 20 + (i - 1) * 104, -48)
        tabs[i]:SetSize(100, 22)
        tabs[i]:SetText(name)
        tabs[i]:SetScript("OnClick", function() choose(i) end)
    end
    page = pages[1]

    -- The curve: cast time runs left to right, ring filled runs bottom to top.
    local graph = CreateFrame("Frame", nil, page)
    graph:SetPoint("TOPLEFT", 20, -80)
    graph:SetSize(GRAPH_W, GRAPH_H)
    local back = graph:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(graph)
    back:SetTexture(WHITE)
    back:SetVertexColor(0, 0, 0, 0.6)
    for i = 1, POINTS do
        local dot = graph:CreateTexture(nil, "ARTWORK")
        dot:SetTexture(WHITE)
        dot:SetVertexColor(0.4, 0.8, 1)
        dot:SetSize(3, 3)
        dot.graph = graph
        points[i] = dot
    end

    -- Left: the curve and the ring's shape. Right: switches and effects.
    local y = -160
    for _, spec in ipairs(SLIDERS) do
        makeSlider(spec, 0, y)
        y = y - 38
    end
    makeCheck(RING, 0, y)
    for i, tint in ipairs(TINTS) do
        local button = makeButton(tint.name, 44 + (i - 1) * 84, y - 28, 80, function()
            ns.db.ringTint = tint.id
            markTints()
            apply()
        end)
        button.id = tint.id
        tintButtons[i] = button
    end
    y = y - 58
    local right = -80
    for _, list in ipairs({ CHECKS, EFFECTS }) do
        for _, spec in ipairs(list) do
            if spec.min then
                makeSlider(spec, COLUMN, right - 2)
                right = right - 38
            else
                makeCheck(spec, COLUMN, right)
                right = right - 26
            end
        end
        right = right - 12
    end
    y = math.min(y, right)

    page = pages[2]
    local row = -80
    for _, spec in ipairs(SWING) do
        if spec.min then
            makeSlider(spec, 0, row - 6)
            row = row - 38
        else
            makeCheck(spec, 0, row)
            row = row - 26
        end
    end
    page = pages[SPECIALS_PAGE]
    text(page, "Pick a look for each spell. Off gives the standard one."):SetPoint("TOPLEFT", 20, -82)
    text(page, "\"Special spell effects\" on the Cast ring page turns all of them off."):SetPoint("TOPLEFT", 20, -98)
    for _, spec in ipairs(SOUND) do makeCheck(spec, 0, -114) end
    local below = -146
    for _, group in ipairs(ns.specials.groups()) do below = makeRow(group, below) end
    y = math.min(y, below) -- the window has to hold the longest page
    choose(1)

    local reset = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    reset:SetPoint("TOP", 0, y - 6)
    reset:SetSize(160, 24)
    reset:SetText("Reset to defaults")
    reset:SetScript("OnClick", function()
        for key, value in pairs(ns.DEFAULTS) do ns.db[key] = value end
        ns.db.variants, ns.db.sounds = nil, nil
        refresh()
    end)
    window:SetSize(WIDTH, -y + 44)

    window:SetScript("OnShow", function()
        ns.setPreview(true)
        watch()
    end)
    window:SetScript("OnHide", function() ns.setPreview(false) end)
end

-- Dragging the ring moves the vertical position slider with it.
function ns.moved()
    if not window then return end
    for _, key in ipairs({ "y", "swingX", "swingY" }) do controls[key]:SetValue(ns.db[key]) end
end

function ns.openOptions()
    if not ns.db then return end
    if not window then build() end
    if window:IsShown() then
        window:Hide()
    else
        window:Show()
        refresh()
    end
end

-- A way in from the game's own Options > AddOns list, where it exists.
if Settings and Settings.RegisterCanvasLayoutCategory then
    pcall(function()
        local panel = CreateFrame("Frame")
        local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        open:SetPoint("TOPLEFT", 16, -16)
        open:SetSize(200, 26)
        open:SetText("Open CastRing settings")
        open:SetScript("OnClick", ns.openOptions)
        Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel, "CastRing"))
    end)
end

SLASH_CASTRING1 = "/castring"
SLASH_CASTRING2 = "/cr"
SlashCmdList.CASTRING = function(input)
    local try = input:match("^%s*[Tt][Rr][Yy]%s+(.-)%s*$")
    if input:lower():match("^%s*debug") then
        ns.debug()
    elseif try and ns.db then
        ns.try(try)
    else
        ns.openOptions()
    end
end
