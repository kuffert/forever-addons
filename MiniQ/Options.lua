-- The settings window: /mq. While it is open the messages and the list can be
-- dragged to where they belong.

local _, ns = ...
local WHITE = ns.WHITE
local WIDTH, COLUMN, SLIDE = 560, 270, 220

local CHECKS = {
    { key = "messages", label = "Show quest messages",          x = 1, y = -44 },
    { key = "merge",    label = "Merge quick updates",          x = 1, y = -70 },
    { key = "collapse", label = "Fold quests that are far away", x = 1, y = -96 },
    { key = "zones",    label = "Grey out other zones' quests", x = 1, y = -122 },
    { key = "tracker",  label = "Show the quest list",          x = 2, y = -44 },
    { key = "fade",     label = "Fade the list in combat",      x = 2, y = -70 },
    { key = "hideGame", label = "Hide the game's quest list",   x = 2, y = -96 },
}
local SLIDERS = {
    { key = "range",        label = "Quest range (yards)", min = 50, max = 1000, step = 25, format = "%d", x = 1, y = -206 },
    { key = "awayAlpha",    label = "Other zones' opacity", min = 20, max = 100, step = 5, format = "%d%%", x = 1, y = -248 },
    { key = "messageSize",  label = "Message size", min = 60,  max = 220, step = 5,  format = "%d%%", x = 1, y = -164 },
    { key = "trackerSize",  label = "List size",    min = 60,  max = 180, step = 5,  format = "%d%%", x = 2, y = -164 },
    { key = "trackerWidth", label = "List width",   min = 180, max = 360, step = 10, format = "%d",   x = 2, y = -206 },
}

local options = {}
ns.options = options

local window, controls = nil, {}

local function text(parent, value, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetText(value)
    return fs
end

local function column(x) return 20 + (x - 1) * COLUMN end

local function makeCheck(spec)
    local check = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", column(spec.x) - 4, spec.y)
    check:SetSize(24, 24)
    text(window, spec.label):SetPoint("LEFT", check, "RIGHT", 4, 0)
    check:SetScript("OnClick", function(self)
        ns.db[spec.key] = self:GetChecked() and true or false
        ns.apply()
    end)
    controls[spec.key] = check
end

local function makeSlider(spec)
    local slider = CreateFrame("Slider", nil, window)
    slider:SetPoint("TOPLEFT", column(spec.x), spec.y - 14)
    slider:SetSize(SLIDE, 16)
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
    text(window, spec.label):SetPoint("TOPLEFT", column(spec.x), spec.y)
    slider.value = text(window, "")
    slider.value:SetPoint("TOPRIGHT", window, "TOPLEFT", column(spec.x) + SLIDE, spec.y)
    slider.spec = spec
    slider:SetScript("OnValueChanged", function(self, value)
        value = spec.min + math.floor((value - spec.min) / spec.step + 0.5) * spec.step
        self.value:SetText(spec.format:format(value))
        if ns.db[spec.key] ~= value then
            ns.db[spec.key] = value
            ns.apply()
        end
    end)
    controls[spec.key] = slider
end

local function makeButton(label, x, onClick)
    local button = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    button:SetPoint("BOTTOMLEFT", x, 16)
    button:SetSize(130, 22)
    button:SetText(label)
    button:SetScript("OnClick", onClick)
end

-- Saves where a dragged frame was left, as offsets from the screen's edge in
-- screen units, so that changing its size does not move it.
local function savePosition(frame, keyX, keyY, side)
    local s = frame:GetScale()
    local left, right, top = frame:GetLeft(), frame:GetRight(), frame:GetTop()
    if not (left and right and top) then return end
    local x
    if side == "TOPRIGHT" then
        x = right * s - UIParent:GetWidth()
    else
        x = (left + right) / 2 * s - UIParent:GetWidth() / 2
    end
    ns.db[keyX] = math.floor(x + 0.5)
    ns.db[keyY] = math.floor(top * s - UIParent:GetHeight() + 0.5)
    ns.apply()
end

local function movable(frame, label, keyX, keyY, side)
    local grip = CreateFrame("Frame", nil, frame)
    grip:SetAllPoints()
    grip:SetFrameStrata("DIALOG")
    local box = grip:CreateTexture(nil, "BACKGROUND")
    box:SetAllPoints()
    box:SetTexture(WHITE)
    box:SetVertexColor(ns.BLUE[1], ns.BLUE[2], ns.BLUE[3], 0.3)
    text(grip, label):SetPoint("CENTER")
    grip:EnableMouse(true)
    grip:RegisterForDrag("LeftButton")
    frame:SetMovable(true)
    grip:SetScript("OnDragStart", function() frame:StartMoving() end)
    grip:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        savePosition(frame, keyX, keyY, side)
    end)
    grip:Hide()
    return grip
end

local grips = {}

local function setMoving(on)
    for _, grip in ipairs(grips) do grip:SetShown(on) end
    ns.tracker.unlocked = on
    ns.tracker.refresh()
end

local function build()
    window = CreateFrame("Frame", "MiniQOptions", UIParent)
    window:SetSize(WIDTH, 358)
    window:SetPoint("CENTER", 0, -40)
    window:SetFrameStrata("DIALOG")
    local back = window:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetTexture(WHITE)
    back:SetVertexColor(0.05, 0.06, 0.08, 0.95)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    if UISpecialFrames then table.insert(UISpecialFrames, "MiniQOptions") end

    text(window, "MiniQ", "GameFontNormalLarge"):SetPoint("TOPLEFT", 20, -14)
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)

    for _, spec in ipairs(CHECKS) do makeCheck(spec) end
    for _, spec in ipairs(SLIDERS) do makeSlider(spec) end

    text(window, "Drag the blue boxes to move the messages and the list.")
        :SetPoint("BOTTOMLEFT", 20, 50)
    makeButton("Test messages", 20, ns.messages.test)
    makeButton("Reset positions", 160, function()
        for _, key in ipairs({ "messageX", "messageY", "trackerX", "trackerY" }) do
            ns.db[key] = ns.DEFAULTS[key]
        end
        ns.apply()
    end)

    grips[1] = movable(ns.messages.holder, "Quest messages", "messageX", "messageY", "TOP")
    grips[2] = movable(ns.tracker.holder, "Quest list", "trackerX", "trackerY", "TOPRIGHT")

    window:SetScript("OnShow", function() setMoving(true) end)
    window:SetScript("OnHide", function() setMoving(false) end)
    window:Hide()
end

local function load()
    for key, control in pairs(controls) do
        if control.spec then
            control:SetValue(ns.db[key])
            control.value:SetText(control.spec.format:format(ns.db[key]))
        else
            control:SetChecked(ns.db[key])
        end
    end
end

function options.toggle()
    if not ns.db then return end
    if not window then build() end
    if window:IsShown() then
        window:Hide()
    else
        load()
        window:Show()
    end
end

if Settings and Settings.RegisterCanvasLayoutCategory then
    local panel = CreateFrame("Frame")
    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetPoint("TOPLEFT", 16, -16)
    open:SetSize(180, 24)
    open:SetText("Open MiniQ settings")
    open:SetScript("OnClick", options.toggle)
    Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel, "MiniQ"))
end
