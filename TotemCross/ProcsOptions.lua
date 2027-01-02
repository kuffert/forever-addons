-- The proc widgets' settings window: /tc widgets. A column for each widget. While
-- it is open both widgets show and can be dragged.

local _, ns = ...
local WHITE = "Interface\\Buttons\\WHITE8X8"
local WIDTH, HEIGHT, COLUMN, BAR = 520, 500, 260, 210

local window
local controls = {}          -- refresh functions

local function text(value, x, y, font)
    local fs = window:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(value)
    return fs
end

local function button(label, x, y, width, onClick)
    local b = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    b:SetPoint("TOPLEFT", x, y)
    b:SetSize(width, 22)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

local function refresh()
    for _, update in ipairs(controls) do update() end
end

local function check(key, name, label, x, y)
    local c = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    c:SetPoint("TOPLEFT", x - 4, y)
    c:SetSize(24, 24)
    text(label, x + 24, y - 6)
    c:SetScript("OnClick", function(self)
        ns.procs.settings(key)[name] = self:GetChecked() and true or false
    end)
    controls[#controls + 1] = function() c:SetChecked(ns.procs.settings(key)[name]) end
end

local function slider(key, name, label, x, y, low, high, step, format)
    local s = CreateFrame("Slider", nil, window)
    s:SetPoint("TOPLEFT", x, y - 14)
    s:SetSize(BAR, 16)
    s:SetOrientation("HORIZONTAL")
    local rail = s:CreateTexture(nil, "BACKGROUND")
    rail:SetColorTexture(1, 1, 1, 0.15)
    rail:SetPoint("LEFT")
    rail:SetPoint("RIGHT")
    rail:SetHeight(4)
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:SetMinMaxValues(low, high)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    text(label, x, y)
    local value = text("", x, y)
    value:ClearAllPoints()
    value:SetPoint("TOPRIGHT", window, "TOPLEFT", x + BAR, y)
    local setting = false
    s:SetScript("OnValueChanged", function(_, v)
        -- Snap: the slider can report in-between numbers.
        v = math.floor(v / step + 0.5) * step
        value:SetText((format or "%d"):format(v))
        if setting then return end
        ns.procs.settings(key)[name] = v
        ns.procs.apply()
    end)
    controls[#controls + 1] = function()
        local v = ns.procs.settings(key)[name]
        -- Dragging can leave a value past the slider's ends; keep it.
        setting = true
        s:SetValue(v)
        setting = false
        value:SetText((format or "%d"):format(v))
    end
end

local function pick(key, name, color)
    ns.procs.settings(key)[name] = color
    ns.procs.apply()
    refresh()
end

-- The game's own color picker, where there is one.
local function custom(key, name)
    local before = ns.procs.settings(key)[name]
    local r, g, b = unpack(ns.procs.color(before))
    ColorPickerFrame:SetupColorPickerAndShow({
        r = r, g = g, b = b, hasOpacity = false,
        swatchFunc = function() pick(key, name, { ColorPickerFrame:GetColorRGB() }) end,
        cancelFunc = function() pick(key, name, before) end,
    })
end

local function swatches(key, name, label, x, y)
    text(label, x, y)
    for i, color in ipairs(ns.procs.COLORS) do
        local b = CreateFrame("Button", nil, window)
        b:SetPoint("TOPLEFT", x + (i - 1) * 24, y - 14)
        b:SetSize(20, 20)
        local edge = b:CreateTexture(nil, "BACKGROUND")
        edge:SetAllPoints(b)
        local face = b:CreateTexture(nil, "ARTWORK")
        face:SetPoint("TOPLEFT", 3, -3)
        face:SetPoint("BOTTOMRIGHT", -3, 3)
        face:SetColorTexture(color[3][1], color[3][2], color[3][3], 1)
        b:SetScript("OnClick", function() pick(key, name, color[1]) end)
        -- The chosen one has a bright edge.
        controls[#controls + 1] = function()
            local chosen = ns.procs.settings(key)[name] == color[1]
            edge:SetColorTexture(1, 1, 1, chosen and 1 or 0.12)
        end
    end
    if ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow then
        button("Other...", x, y - 38, 80, function() custom(key, name) end)
    end
end

local function column(key, title, x)
    text(title, x, -38, "GameFontNormal")
    check(key, "enabled", "Show in combat", x, -56)
    check(key, "burst", "Effect when used", x, -80)
    slider(key, "x", "Left / right", x, -112, -700, 700, 1)
    slider(key, "y", "Down / up", x, -148, -450, 450, 1)
    slider(key, "scale", "Size", x, -184, 50, 300, 5, "%d%%")
    slider(key, "alpha", "Opacity", x, -220, 20, 100, 5, "%d%%")
    swatches(key, "arc", "Arc and glow color", x, -262)
    swatches(key, "icon", "Icon color", x, -328)
    button("Play", x, -402, 100, function() ns.procs.try(key) end)
    button("Reset", x + 110, -402, 100, function()
        ns.procs.reset(key)
        refresh()
    end)
end

local function build()
    window = CreateFrame("Frame", "TotemCrossProcOptions", UIParent, "BackdropTemplate")
    -- To the right, clear of where the widgets start out.
    window:SetPoint("CENTER", 470, 0)
    window:SetSize(WIDTH, HEIGHT)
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
    if UISpecialFrames then table.insert(UISpecialFrames, "TotemCrossProcOptions") end

    local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -10)
    title:SetText("TotemCross proc widgets")
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT")

    column("maelstrom", "Maelstrom Weapon at five", 24)
    column("strike", "Stormstrike ready", COLUMN + 24)
    text("Drag either widget while this window is open. In a fight, changes to place,", 24, -446)
    text("size, opacity or the Maelstrom colors wait until it ends.", 24, -462)

    window:SetScript("OnShow", function() ns.procs.configure(true) end)
    window:SetScript("OnHide", function() ns.procs.configure(false) end)
    ns.procs.moved = refresh
end

function ns.openProcOptions()
    if not ns.procs.settings("strike") then return end
    if not window then build() end
    if window:IsShown() then
        window:Hide()
        ns.procs.configure(false)
    else
        window:Show()
        ns.procs.configure(true)
        refresh()
    end
end
