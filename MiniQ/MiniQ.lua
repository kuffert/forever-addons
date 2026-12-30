-- Settings, reading the quest log, and standing in for the game's own messages
-- and quest list. Messages.lua draws the top-centre messages, Tracker.lua the
-- list, Options.lua the settings window (/mq).

local ADDON_NAME, ns = ...

ns.MEDIA = "Interface\\AddOns\\MiniQ\\Media\\"
ns.WHITE = "Interface\\Buttons\\WHITE8X8"
ns.BLUE = { 0.37, 0.67, 1 }

local DEFAULTS = {
    messages = true,  merge = true,  messageSize = 100, messageX = 0, messageY = -150,
    tracker = true,   fade = true,   trackerSize = 100, trackerWidth = 230,
    trackerX = -30,   trackerY = -260,
    hideGame = true,
    collapse = true,  range = 300,  -- yards from a quest's goals
    zones = true,     awayAlpha = 55,  -- other zones' quests: grey, folded, faded
}
ns.DEFAULTS = DEFAULTS

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end
ns.isSecret = isSecret

-- A readable value, or the fallback.
local function read(value, fallback)
    if value == nil or isSecret(value) then return fallback end
    return value
end
ns.read = read

function ns.say(line)
    print("|cff5eabffMiniQ|r " .. line)
end

-------------------------------------------------------------------------------
-- The quest log
-------------------------------------------------------------------------------

local quests = {}    -- questID -> { title, complete, failed, objectives }
local accepted = {}  -- questIDs waiting for their title before they are announced
local titles = {}    -- kept after a quest leaves, for the turn-in message
ns.quests = quests

-- "Timber Wolf slain: 3/8" and "3/8 Timber Wolf slain" both become the name.
local function labelOf(value)
    value = value:gsub("%s*:%s*%d+%s*/%s*%d+%s*$", "")
    value = value:gsub("^%s*%d+%s*/%s*%d+%s+", "")
    value = value:gsub("%s*%(%d+%%%)%s*$", "")
    return value
end
ns.labelOf = labelOf

local function readObjectives(questID, before)
    local list = C_QuestLog.GetQuestObjectives(questID)
    if not list or isSecret(list) then return before or {} end
    local out = {}
    for i, o in ipairs(list) do
        local old = before and before[i]
        local value = read(o.text)
        local have, need = read(o.numFulfilled), read(o.numRequired)
        local finished = read(o.finished, old and old.finished or false)
        if read(o.type) == "progressbar" and GetQuestProgressBarPercent then
            have, need = read(GetQuestProgressBarPercent(questID)), 100
            if have then have = math.floor(have + 0.5) end
        end
        if not (value and value ~= "" and have and need) then
            out[i] = old  -- hidden or not loaded yet: keep what was last known
        else
            need = math.max(1, need)
            if finished then have = need end
            out[i] = { label = labelOf(value), have = math.min(have, need), need = need,
                       finished = finished or have >= need, percent = read(o.type) == "progressbar" }
        end
    end
    return out
end

-- The level the quest is meant for, as the game's quest log rates it.
local function levelOf(questID, info, before)
    local level = C_QuestLog.GetQuestDifficultyLevel and read(C_QuestLog.GetQuestDifficultyLevel(questID))
    if not level or level <= 0 then level = read(info.difficultyLevel) or read(info.level) end
    return level or before
end

-- Reads every quest in the log and announces what changed. A quest seen for the
-- first time is silent: only QUEST_ACCEPTED announces a new one.
function ns.scan()
    local entries = C_QuestLog.GetNumQuestLogEntries()
    local region, regionOrder
    for i = 1, read(entries, 0) do
        local info = C_QuestLog.GetInfo(i)
        if info and info.isHeader then region, regionOrder = read(info.title), i end
        local questID = info and not info.isHeader and not info.isHidden and read(info.questID)
        if questID and questID > 0 then
            local old = quests[questID]
            local q = {
                title = read(info.title, old and old.title),
                level = levelOf(questID, info, old and old.level),
                region = region or (old and old.region),
                regionOrder = regionOrder or (old and old.regionOrder) or 0,
                complete = read(C_QuestLog.IsComplete(questID), old and old.complete or false) and true or false,
                failed = read(C_QuestLog.IsFailed(questID), false) and true or false,
                objectives = readObjectives(questID, old and old.objectives),
            }
            quests[questID] = q
            titles[questID] = q.title

            if accepted[questID] and q.title then
                accepted[questID] = nil
                ns.messages.milestone("accept", q.title)
            elseif old then
                for index, o in pairs(q.objectives) do
                    local was = old.objectives[index]
                    if was and o.have > was.have then
                        ns.messages.progress(questID .. ":" .. index, o, was.have)
                        o.changed = GetTime()
                    else
                        o.changed = was and was.changed
                    end
                end
                if q.complete and not old.complete and q.title then
                    ns.messages.milestone("ready", q.title)
                end
            end
        end
    end
    if ns.tracker then ns.tracker.refresh() end
end

-------------------------------------------------------------------------------
-- The game's own messages
-------------------------------------------------------------------------------

-- Game message names that this addon shows in its own way.
local REPLACED = { "^ERR_QUEST_ADD_", "OBJECTIVE_COMPLETE", "^ERR_QUEST_UNKNOWN_COMPLETE",
                   "^ERR_QUEST_ACCEPTED", "^ERR_QUEST_COMPLETE" }
ns.seen = {}  -- message names met this session, for /mq debug

local function isQuestMessage(messageType, message)
    local name = GetGameMessageInfo and read(GetGameMessageInfo(messageType))
    if name then
        ns.seen[name] = message
        for _, pattern in ipairs(REPLACED) do
            if name:find(pattern) then return true end
        end
    end
    -- In case the client names them differently: a count for a known objective.
    local label = message:match(":%s*%d+%s*/%s*%d+%s*$") and labelOf(message)
    if label then
        for _, q in pairs(quests) do
            for _, o in pairs(q.objectives) do
                if o.label == label then return true end
            end
        end
    end
    return false
end

local infoTaken = false

-- While our messages are on, the yellow-message event comes to us, and whatever
-- is not about a quest is handed back to the game's frame.
function ns.takeMessages()
    if not UIErrorsFrame then return end
    local want = ns.db.messages
    if want == infoTaken then return end
    infoTaken = want
    if want then
        UIErrorsFrame:UnregisterEvent("UI_INFO_MESSAGE")
        ns.driver:RegisterEvent("UI_INFO_MESSAGE")
    else
        ns.driver:UnregisterEvent("UI_INFO_MESSAGE")
        UIErrorsFrame:RegisterEvent("UI_INFO_MESSAGE")
    end
end

local function infoMessage(messageType, message)
    if not isSecret(message) and not isSecret(messageType) and isQuestMessage(messageType, message) then
        return
    end
    UIErrorsFrame:AddMessage(message, 1, 0.82, 0, 1)
end

-------------------------------------------------------------------------------
-- The game's own quest list
-------------------------------------------------------------------------------

-- Only the quest sections go; scenarios, achievements and the rest of the
-- game's tracker stay. They are taken out of the tracker's layout, not just
-- hidden: a hidden section still counts, which leaves the "Objectives" title
-- and a gap behind.
local MODULES = { "QuestObjectiveTracker", "CampaignQuestObjectiveTracker" }
local removed = {}

function ns.hideGame()
    if InCombatLockdown() or not ObjectiveTrackerFrame then return end
    local want = ns.db.tracker and ns.db.hideGame
    for _, name in ipairs(MODULES) do
        local module = _G[name]
        if module then
            -- Shown again means the game has put it back.
            if want and (not removed[name] or module:IsShown()) then
                removed[name] = true
                ObjectiveTrackerFrame:RemoveModule(module)
                module:Hide()
            elseif not want and removed[name] then
                removed[name] = nil
                ObjectiveTrackerManager:SetModuleContainer(module, ObjectiveTrackerFrame)
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------

function ns.apply()
    ns.takeMessages()
    ns.hideGame()
    ns.messages.apply()
    ns.tracker.apply()
end

local dirty, warned = false, false
local driver = CreateFrame("Frame")
ns.driver = driver

for _, event in ipairs({
    "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "QUEST_WATCH_UPDATE", "QUEST_ACCEPTED",
    "QUEST_TURNED_IN", "QUEST_REMOVED", "BAG_UPDATE_DELAYED", "ZONE_CHANGED_NEW_AREA",
    "PLAYER_LEVEL_UP",  -- the level colors are relative to yours
}) do
    driver:RegisterEvent(event)
end

driver:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON_NAME then return end
        MiniQDB = MiniQDB or {}
        for key, value in pairs(DEFAULTS) do
            if MiniQDB[key] == nil then MiniQDB[key] = value end
        end
        ns.db = MiniQDB
        ns.db.opened = ns.db.opened or {}  -- greyed quests you unfolded
        ns.apply()
        return
    end
    if not ns.db then return end

    if event == "UI_INFO_MESSAGE" then
        infoMessage(...)
        return
    elseif event == "PLAYER_REGEN_DISABLED" then
        ns.tracker.combat(true)
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.tracker.combat(false)
        ns.hideGame()
    elseif event == "PLAYER_ENTERING_WORLD" then
        ns.hideGame()
        local other = C_AddOns and C_AddOns.IsAddOnLoaded("EllesmereUIQuestTracker")
        if other and ns.db.tracker and not warned then
            warned = true
            ns.say("EllesmereUI's Quest Tracker is also on. Turn it off in EllesmereUI to avoid two quest lists.")
        end
    elseif event == "QUEST_ACCEPTED" then
        local first, second = ...
        accepted[second or first] = true
    elseif event == "QUEST_TURNED_IN" then
        local questID = ...
        local title = titles[questID] or read(C_QuestLog.GetTitleForQuestID(questID))
        if title then ns.messages.milestone("turnin", title) end
        quests[questID] = nil
        ns.tracker.forget(questID)
    elseif event == "QUEST_REMOVED" then
        local questID = ...
        quests[questID], accepted[questID] = nil, nil
        ns.tracker.forget(questID)
    end
    dirty = true
end)

-- One read per frame, however many events arrived.
driver:SetScript("OnUpdate", function()
    if not ns.db then return end
    ns.hideGame()  -- the game may set its tracker up, or put a section back, at any time
    if dirty then
        dirty = false
        ns.scan()
    end
end)

SLASH_MINIQ1 = "/miniq"
SLASH_MINIQ2 = "/mq"
SlashCmdList.MINIQ = function(input)
    local word = (input or ""):lower():match("^%s*(%S*)")
    if word == "test" then
        ns.messages.test()
    elseif word == "debug" then
        local count = 0
        for _ in pairs(quests) do count = count + 1 end
        ns.say(("quests read: %d, watched: %d"):format(count, C_QuestLog.GetNumQuestWatches()))
        for _, name in ipairs(MODULES) do
            local module = _G[name]
            ns.say(name .. ": " .. (not module and "not found" or module:IsShown() and "shown" or "hidden"))
        end
        local frame = ObjectiveTrackerFrame
        ns.say("game's tracker: " .. (not frame and "not found" or frame:IsShown() and "shown" or "hidden"))
        ns.tracker.report()
        for name, message in pairs(ns.seen) do ns.say(name .. " = " .. message) end
    else
        ns.options.toggle()
    end
end
