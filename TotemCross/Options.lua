-- The settings window: /tc. Stormstrike's ring and styles and the Maelstrom
-- Weapon storm cell, the Lightning Shield discharge styles, the Windfury proc
-- effects and the Ghost Wolf effect, with buttons that play them on the display.

local _, ns = ...
local WHITE = "Interface\\Buttons\\WHITE8X8"
local WIDTH = 480

local window
local rows, checks = {}, {}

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

-- The chosen style's button is the one greyed out.
local function refresh()
    for key, list in pairs(rows) do
        local chosen = list.settings()[key]
        for _, b in ipairs(list) do b:SetEnabled(b.id ~= chosen) end
    end
    for _, check in ipairs(checks) do check:SetChecked(check.settings()[check.key]) end
end

local function check(key, label, y, settings)
    settings = settings or ns.stormSettings
    local c = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    c:SetPoint("TOPLEFT", 14, y)
    c:SetSize(24, 24)
    text(label, 42, y - 6)
    c:SetScript("OnClick", function(self)
        settings()[key] = self:GetChecked() and true or false
    end)
    c.key, c.settings = key, settings
    checks[#checks + 1] = c
end

local function styles(key, label, list, y, settings, play)
    text(label, 20, y)
    rows[key] = { settings = settings }
    for i, style in ipairs(list) do
        local b = button(style[2], 20 + (i - 1) * 112, y - 16, 108, function()
            settings()[key] = style[1]
            refresh()
            play()
        end)
        b.id = style[1]
        rows[key][i] = b
    end
end

local function build()
    window = CreateFrame("Frame", "TotemCrossOptions", UIParent, "BackdropTemplate")
    window:SetPoint("CENTER", 0, 120)
    window:SetSize(WIDTH, 712)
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
    if UISpecialFrames then table.insert(UISpecialFrames, "TotemCrossOptions") end

    local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -10)
    title:SetText("TotemCross")
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT")

    check("enabled", "Show Stormstrike on the weapon circle", -34)
    check("jolt", "Shake the display on big moments", -58)
    styles("ready", "When it becomes ready", ns.storm.READY, -92, ns.stormSettings, function() ns.storm.try("ready") end)
    styles("cast", "When you cast it", ns.storm.CAST, -140, ns.stormSettings, function() ns.storm.try("both") end)
    button("Play ready", 20, -194, 108, function() ns.storm.try("ready") end)
    button("Play cast", 132, -194, 108, function() ns.storm.try("cast") end)
    button("Play both", 244, -194, 108, function() ns.storm.try("both") end)
    check("enabled", "Show Maelstrom Weapon as lightning wiring your circles", -228, ns.maelstromSettings)
    button("Play Maelstrom", 20, -260, 132, function() ns.maelstrom.try() end)
    styles("style", "When Lightning Shield fires", ns.discharge.STYLES, -298,
        ns.dischargeSettings, ns.discharge.try)
    button("Play discharge", 20, -352, 132, ns.discharge.try)
    check("cyclone", "Cyclone on a Windfury proc", -382, ns.windfurySettings)
    check("gale", "Gale punch on a Windfury proc", -406, ns.windfurySettings)
    button("Play Windfury", 20, -438, 132, ns.windfury.try)
    check("spirit", "Spirit wolf effects for Ghost Wolf", -468, ns.wolfSettings)
    button("Play Ghost Wolf", 20, -500, 132, ns.wolf.try)
    button("Proc widgets...", WIDTH - 190, -500, 170, function()
        window:Hide()
        ns.openProcOptions()
    end)
    check("enabled", "Rings round the fire totem when Fire Nova is ready (in combat)", -530, ns.novaSettings)
    button("Play Fire Nova", 20, -562, 132, ns.nova.try)
    check("enabled", "Totems step out when a shock is ready (in combat)", -592, ns.shockSettings)
    button("Play shock", 20, -624, 132, ns.shocks.try)
    check("enabled", "Rings on Earth while your Stormstrike debuff is on the target", -650, ns.debuffSettings)
    button("Play debuff rings", 160, -624, 132, ns.debuff.try)
    text("/tc unlock moves the display, /tc scale resizes it.", 20, -688)

    window:SetScript("OnShow", function() ns.preview = true end)
    window:SetScript("OnHide", function() ns.preview = false end)
end

function ns.openOptions()
    if not ns.stormSettings() then return end
    if not window then build() end
    if window:IsShown() then
        window:Hide()
    else
        window:Show()
        ns.preview = true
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
        open:SetText("Open TotemCross settings")
        open:SetScript("OnClick", ns.openOptions)
        Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel, "TotemCross"))
    end)
end
