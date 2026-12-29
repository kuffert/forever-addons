-- The settings window: /cr. While it is open the ring plays sample casts and
-- can be dragged.

local _, ns = ...
local WHITE = "Interface\\Buttons\\WHITE8X8"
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
}

local window, controls, points = nil, {}, {}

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
    local slider = CreateFrame("Slider", nil, window)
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
    text(window, spec.label):SetPoint("TOPLEFT", x + 20, y)
    slider.value = text(window, "")
    slider.value:SetPoint("TOPRIGHT", window, "TOPLEFT", x + 20 + GRAPH_W, y)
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

local function makeCheck(spec, x, y)
    local check = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", x + 14, y)
    check:SetSize(24, 24)
    text(window, spec.label):SetPoint("LEFT", check, "RIGHT", 4, 0)
    check:SetScript("OnClick", function(self)
        ns.db[spec.key] = self:GetChecked() and true or false
        apply()
    end)
    controls[spec.key] = check
end

local function refresh()
    for _, list in ipairs({ SLIDERS, CHECKS, EFFECTS }) do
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
    text(window, "Drag the ring to move it."):SetPoint("TOP", 0, -30)

    -- The curve: cast time runs left to right, ring filled runs bottom to top.
    local graph = CreateFrame("Frame", nil, window)
    graph:SetPoint("TOPLEFT", 20, -52)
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
    local y = -132
    for _, spec in ipairs(SLIDERS) do
        makeSlider(spec, 0, y)
        y = y - 38
    end
    local right = -52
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

    local reset = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    reset:SetPoint("TOP", 0, y - 6)
    reset:SetSize(160, 24)
    reset:SetText("Reset to defaults")
    reset:SetScript("OnClick", function()
        for key, value in pairs(ns.DEFAULTS) do ns.db[key] = value end
        refresh()
    end)
    window:SetSize(WIDTH, -y + 44)

    window:SetScript("OnShow", function() ns.setPreview(true) end)
    window:SetScript("OnHide", function() ns.setPreview(false) end)
end

-- Dragging the ring moves the vertical position slider with it.
function ns.moved()
    if window then controls.y:SetValue(ns.db.y) end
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
    if input:lower():match("^%s*debug") then
        ns.debug()
    else
        ns.openOptions()
    end
end
