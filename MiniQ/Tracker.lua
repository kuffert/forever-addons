-- The compact quest list: the watched quests, each objective line filling up
-- behind its own text. Quest item buttons are secure, so they hang off the
-- screen, not the list, and are only placed or changed out of combat.

local _, ns = ...
local MEDIA, WHITE, BLUE, read = ns.MEDIA, ns.WHITE, ns.BLUE, ns.read

local HEAD, TITLE_H, ROW_H, ROW_GAP, BLOCK_GAP, ITEM = 20, 17, 12, 2, 7, 17
local READY_H, READY_GAP, INDENT = 14, 1, 10
local GOAL = { 0.74, 0.78, 0.85 }  -- goals are greyer and smaller than quest names
local LEAVE, ENTER, FADED = 0.7, 0.35, 0.35
local REGION_H = 12
local AWAY = { 0.62, 0.63, 0.66 }  -- quests of other zones are all this grey
local FARTHER = 1.35  -- a quest folds this much farther out than it unfolds
local BUSY = 90       -- seconds a quest stays open after it last moved on

local tracker = {}
ns.tracker = tracker

local blocks, order, items = {}, {}, {}  -- blocks by questID; order as drawn
local headings = {}
local ranges = {}  -- questID -> { far, manual, here }: out of range, the player's own choice, in this zone
local inCombat, itemsStale, moving = false, false, false

local holder = CreateFrame("Frame", "MiniQTracker", UIParent)
holder:SetSize(230, HEAD)
holder:SetFrameStrata("LOW")
holder:SetClampedToScreen(true)
tracker.holder = holder

local function clamp(v) return v < 0 and 0 or v > 1 and 1 or v end
local function out(v) return 1 - (1 - clamp(v)) ^ 3 end

local function solid(parent, layer)
    local t = parent:CreateTexture(nil, layer)
    t:SetTexture(WHITE)
    return t
end

local function fontString(parent, size, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

local shade = solid(holder, "BACKGROUND")
shade:SetPoint("TOPLEFT", -12, 6)
shade:SetPoint("BOTTOMRIGHT", 12, -4)
-- Clear on the left, darker toward the screen's edge.
shade:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.45))

local heading = fontString(holder, 9)
heading:SetPoint("TOPLEFT", 0, -2)
heading:SetTextColor(0.78, 0.8, 0.84)
heading:SetText("Quests")

local rule = solid(holder, "ARTWORK")
rule:SetPoint("TOPLEFT", 0, -15)
rule:SetPoint("TOPRIGHT", 0, -15)
rule:SetHeight(1)
rule:SetVertexColor(1, 1, 1, 0.5)

-------------------------------------------------------------------------------
-- Range
-------------------------------------------------------------------------------

local function distance(questID)
    if not C_QuestLog.GetDistanceSqToQuest then return end
    local squared, onContinent = C_QuestLog.GetDistanceSqToQuest(questID)
    squared = read(squared)
    if read(onContinent) == false then return math.huge end
    if squared then return math.sqrt(squared) end
end

-- Whether a quest's goals are out of range. What cannot be told stays as it was,
-- and a quest never judged counts as near.
local function isFar(questID, was)
    if C_Minimap and C_Minimap.IsInsideQuestBlob and read(C_Minimap.IsInsideQuestBlob(questID)) then
        return false
    end
    local q = ns.quests[questID]
    for _, o in pairs(q and q.objectives or {}) do
        if o.changed and GetTime() - o.changed < BUSY then return false end
    end
    local yards = distance(questID)
    if not yards then return was or false end
    if was == false then return yards > ns.db.range * FARTHER end
    return yards > ns.db.range
end

-------------------------------------------------------------------------------
-- Zone
-------------------------------------------------------------------------------

local function zoneName()
    local name = GetRealZoneText and read(GetRealZoneText())
    if name ~= "" then return name end
end

-- The quests the game's map shows in the zone you are in.
local function onThisMap()
    local found = {}
    local map = C_Map and C_Map.GetBestMapForUnit and read(C_Map.GetBestMapForUnit("player"))
    local list = map and C_QuestLog.GetQuestsOnMap and C_QuestLog.GetQuestsOnMap(map)
    if not list or ns.isSecret(list) then return found end
    for _, entry in ipairs(list) do
        local questID = read(entry.questID)
        if questID then found[questID] = true end
    end
    return found
end

-- A quest is here when the quest log files it under this zone, when the map
-- shows it here, or when you stand in its area. With no zone name, all are.
local function isHere(questID, zone, map)
    local q = ns.quests[questID]
    if not zone or (q and q.region == zone) or map[questID] then return true end
    return C_Minimap and C_Minimap.IsInsideQuestBlob
        and read(C_Minimap.IsInsideQuestBlob(questID)) and true or false
end

-- Greyed and folded as another zone's quest.
local function isAway(questID)
    local state = ranges[questID]
    return ns.db.zones and state and state.here == false or false
end

-- Judges a quest again. A change of range puts it back to automatic.
local function judge(questID, zone, map)
    local state = ranges[questID]
    if not state then
        state = {}
        ranges[questID] = state
    end
    local here = isHere(questID, zone, map)
    local moved = here ~= state.here
    state.here = here
    local far = isFar(questID, state.far)
    if far == state.far then return moved end
    if state.far ~= nil then state.manual = nil end
    state.far = far
    return true
end

local function isCollapsed(questID)
    local state = ranges[questID]
    if not state then return false end
    -- Another zone's quest stays folded until you open it.
    if isAway(questID) then return not ns.db.opened[questID] end
    if state.manual ~= nil then return state.manual end
    return ns.db.collapse and state.far or false
end

function tracker.toggle(questID)
    local state = ranges[questID]
    if not state then return end
    local folded = isCollapsed(questID)
    -- Opening a greyed quest is remembered, over a reload too, until you fold it.
    if not folded then
        ns.db.opened[questID] = nil
    elseif isAway(questID) then
        ns.db.opened[questID] = true
    end
    state.manual = not folded
    tracker.refresh()
end

-- A quest that has left the log takes its choices with it.
function tracker.forget(questID)
    ranges[questID], ns.db.opened[questID] = nil, nil
end

function tracker.report()
    for _, b in ipairs(order) do
        local yards = distance(b.questID)
        local inside = C_Minimap and C_Minimap.IsInsideQuestBlob and C_Minimap.IsInsideQuestBlob(b.questID)
        local q = ns.quests[b.questID] or {}
        ns.say(("%s (%s, you are in %s): %s, %s, %s, %s"):format(read(q.title, "?"),
            q.region or "no region", zoneName() or "?", (ranges[b.questID] or {}).here and "this zone" or "another zone",
            yards and (yards == math.huge and "other continent" or ("%d yards"):format(yards)) or "no distance",
            read(inside, false) and "inside its area" or "not inside", isCollapsed(b.questID) and "folded" or "open"))
    end
end

-- The right-click menu, entry for entry the one on the game's own list.
local function menu(block, questID)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(block, function(_, root)
        root:CreateTitle(read(C_QuestLog.GetTitleForQuestID(questID), "Quest"))
        if C_SuperTrack then
            if read(C_SuperTrack.GetSuperTrackedQuestID()) ~= questID then
                root:CreateButton(SUPER_TRACK_QUEST or "Focus", function() C_SuperTrack.SetSuperTrackedQuestID(questID) end)
            else
                root:CreateButton(STOP_SUPER_TRACK_QUEST or "Stop Focusing", function() C_SuperTrack.SetSuperTrackedQuestID(0) end)
            end
        end
        if QuestUtil and QuestUtil.OpenQuestDetails then
            local open = QuestUtil.IsShowingQuestDetails and QuestUtil.IsShowingQuestDetails(questID)
            local label = open and (OBJECTIVES_HIDE_VIEW_IN_QUESTLOG or "Hide Quest Details")
                or (OBJECTIVES_VIEW_IN_QUESTLOG or "Open Quest Details")
            root:CreateButton(label, function() QuestUtil.OpenQuestDetails(questID) end)
        end
        if QuestMapFrame_OpenToQuestDetails then
            root:CreateButton(OBJECTIVES_SHOW_QUEST_MAP or "Show on Map", function() QuestMapFrame_OpenToQuestDetails(questID) end)
        end
        root:CreateButton(OBJECTIVES_STOP_TRACKING or "Stop Tracking", function() C_QuestLog.RemoveQuestWatch(questID) end)
        if C_QuestLog.IsPushableQuest and C_QuestLog.IsPushableQuest(questID) and IsInGroup()
            and QuestUtil and QuestUtil.ShareQuest then
            root:CreateButton(SHARE_QUEST or "Share", function() QuestUtil.ShareQuest(questID) end)
        end
        if QuestMapQuestOptions_AbandonQuest then
            root:CreateButton(ABANDON_QUEST_ABBREV or "Abandon", function() QuestMapQuestOptions_AbandonQuest(questID) end)
        end
    end)
end

-- A click does what it does on the game's own list.
local function onClick(block, mouse)
    local questID = block.questID
    -- With the chat box open, a modified click links the quest instead.
    if ChatFrameUtil and ChatFrameUtil.TryInsertQuestLinkForQuestID
        and ChatFrameUtil.TryInsertQuestLinkForQuestID(questID) then return end
    if mouse == "RightButton" then
        menu(block, questID)
        return
    end
    if IsShiftKeyDown() then
        C_QuestLog.RemoveQuestWatch(questID)
        return
    end
    local q = ns.quests[questID]
    local auto = q and q.complete and ShowQuestComplete and C_QuestLog.GetLogIndexForQuestID(questID)
    local info = auto and C_QuestLog.GetInfo(auto)
    if info and read(info.isAutoComplete) then
        ShowQuestComplete(questID)
    elseif QuestMapFrame_OpenToQuestDetails then
        QuestMapFrame_OpenToQuestDetails(questID)
    elseif ToggleQuestLog then
        ToggleQuestLog()
    end
end

local function buildBlock(questID)
    local b = CreateFrame("Button", nil, holder)
    b.questID, b.rows = questID, {}
    b.born = GetTime()
    b.title = fontString(b, 11)
    b.note = fontString(b, 8, "RIGHT")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", onClick)
    -- Folds or unfolds the goals by hand.
    b.fold = CreateFrame("Button", nil, b)
    b.fold:SetSize(12, 12)
    b.fold:SetPoint("TOPLEFT", -12, -1)
    b.fold.sign = fontString(b.fold, 10)
    b.fold.sign:SetPoint("CENTER")
    b.fold.sign:SetTextColor(GOAL[1], GOAL[2], GOAL[3])
    b.fold:SetScript("OnClick", function() tracker.toggle(b.questID) end)
    return b
end

local function buildRow(b)
    local row = {}
    row.back = solid(b, "BACKGROUND")
    row.back:SetVertexColor(0, 0, 0, 0.35)
    row.fill = solid(b, "BORDER")
    row.flash = solid(b, "ARTWORK")
    row.label = fontString(b, 8)
    row.count = fontString(b, 8, "RIGHT")
    return row
end

local function showRow(row, shown)
    for _, part in pairs({ row.back, row.fill, row.flash, row.label, row.count }) do
        part:SetShown(shown)
    end
end

-- The quest's name behind its level in brackets. The level takes the game's
-- difficulty color for your own level: red, orange, yellow, green or grey.
local function titleText(q, grey)
    local title, level = q.title or "", q.level
    if not level or level <= 0 then return title end
    local color = not grey and GetQuestDifficultyColor and GetQuestDifficultyColor(level)
    if not color then return ("[%d] %s"):format(level, title) end
    return ("|cff%02x%02x%02x[%d]|r %s"):format(math.floor(color.r * 255 + 0.5),
        math.floor(color.g * 255 + 0.5), math.floor(color.b * 255 + 0.5), level, title)
end

-- Puts a quest's text and bars into its block and notes its height.
local function fill(b, q, width)
    local ready = q.complete and not q.failed
    local collapsed = not (ready or q.failed) and isCollapsed(b.questID)
    local short = ready or q.failed or collapsed  -- one line: the name and a small tag
    -- Another zone's quest, unless you opened it. Ready ones are never greyed.
    local grey = not ready and isAway(b.questID) and not ns.db.opened[b.questID]
    b.dim = grey and ns.db.awayAlpha / 100 or 1
    b.fold:SetShown(not (ready or q.failed))
    b.fold.sign:SetText(collapsed and "+" or "-")
    local room = width - (b.item and ITEM + 6 or 0)
    b.title:ClearAllPoints()
    b.title:SetPoint("TOPLEFT", 0, short and -1 or -2)
    b.title:SetWidth(room - (short and 36 or 0))
    b.title:SetText(titleText(q, grey))
    if grey then
        b.title:SetTextColor(AWAY[1], AWAY[2], AWAY[3])
    elseif ready then
        b.title:SetTextColor(BLUE[1], BLUE[2], BLUE[3])
    else
        b.title:SetTextColor(1, 1, 1)
    end

    local used = 0
    if not short then
        for index = 1, #q.objectives do
            local o = q.objectives[index]
            if o then
                used = used + 1
                local row = b.rows[used] or buildRow(b)
                b.rows[used] = row
                local y = -(TITLE_H + (used - 1) * (ROW_H + ROW_GAP))
                row.back:SetPoint("TOPLEFT", INDENT, y)
                row.back:SetSize(width - INDENT, ROW_H)
                row.fill:SetPoint("TOPLEFT", INDENT, y)
                row.fill:SetSize(math.max(0.5, (width - INDENT) * o.have / o.need), ROW_H)
                row.flash:SetPoint("TOPLEFT", INDENT, y)
                row.flash:SetSize(width - INDENT, ROW_H)
                local color = o.finished and BLUE or GOAL
                row.fill:SetVertexColor(color[1], color[2], color[3], 0.25)
                row.flash:SetVertexColor(color[1], color[2], color[3], 0)
                row.changed, row.color = o.changed, color
                row.label:SetPoint("TOPLEFT", INDENT + 3, y - 2)
                row.label:SetWidth(width - INDENT - 42)
                row.label:SetText(o.label)
                row.label:SetTextColor(color[1], color[2], color[3])
                row.count:SetPoint("TOPRIGHT", b, "TOPLEFT", width - 2, y - 2)
                row.count:SetText(o.percent and (o.have .. "%") or (o.have .. "/" .. o.need))
                row.count:SetTextColor(color[1], color[2], color[3])
                showRow(row, true)
            end
        end
    end
    for i = used + 1, #b.rows do showRow(b.rows[i], false) end

    local height = TITLE_H + used * (ROW_H + ROW_GAP)
    if short then
        local tag, color = "Turn in", BLUE
        if q.failed then
            tag, color = "Failed", { 1, 0.35, 0.3 }
        elseif collapsed then
            -- The one count, or how many of the goals are done.
            local done, total, only = 0, 0, nil
            for _, o in pairs(q.objectives) do
                total, only = total + 1, o
                if o.finished then done = done + 1 end
            end
            tag, color = done .. "/" .. total, GOAL
            if total == 1 then tag = only.percent and (only.have .. "%") or (only.have .. "/" .. only.need) end
            if total == 0 then tag = "" end
        end
        if grey then color = AWAY end
        b.note:SetText(tag)
        b.note:SetTextColor(color[1], color[2], color[3])
        b.note:ClearAllPoints()
        b.note:SetPoint("TOPRIGHT", b, "TOPLEFT", room - 2, -3)
        b.note:Show()
        height = READY_H
    else
        b.note:Hide()
    end
    b.body, b.short = math.max(height, b.item and ITEM + 1 or 0), ready
    b:SetSize(width, b.body)
end

local function heading(i)
    local fs = headings[i]
    if not fs then
        fs = fontString(holder, 8)
        fs:SetTextColor(0.6, 0.68, 0.8)
        headings[i] = fs
    end
    return fs
end

-- Where each block and region name stands now, including blocks arriving or
-- leaving. b.top is where a block will be once they have, which is where its
-- item button belongs.
local function place(now)
    local y, settled = HEAD + 3, HEAD + 3
    moving = false
    for i = #order, 1, -1 do
        local b = order[i]
        if b.left and now - b.left >= LEAVE then
            b:Hide()
            blocks[b.questID] = nil
            table.remove(order, i)
        end
    end
    local used, named = 0, {}
    for _, b in ipairs(order) do
        local enter = out((now - b.born) / ENTER)
        local leave = b.left and clamp((now - b.left) / LEAVE) or 0
        if enter < 1 or b.left then moving = true end
        if b.section and not named[b.section] then
            named[b.section] = true
            used = used + 1
            local fs = heading(used)
            fs:SetText(b.section)
            local grey = ns.db.zones and b.away
            local c = grey and AWAY or { 0.6, 0.68, 0.8 }
            fs:SetTextColor(c[1], c[2], c[3])
            fs:SetAlpha(grey and ns.db.awayAlpha / 100 or 1)
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -y)
            fs:Show()
            y, settled = y + REGION_H, settled + REGION_H
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", holder, "TOPLEFT", (1 - enter) * 30 + leave * 60, -y)
        b:SetAlpha(enter * (1 - leave) * b.dim)
        b.top = settled
        y = y + b.height * (1 - out(leave))
        if not b.left then settled = settled + b.height end
    end
    for i = used + 1, #headings do headings[i]:Hide() end
    holder:SetHeight(math.max(HEAD, y - (order[#order] and order[#order].gap or 0)))
    holder:SetShown(ns.db.tracker and (#order > 0 or tracker.unlocked))
end

local function itemFor(questID, q)
    if not GetQuestLogSpecialItemInfo then return end
    local index = C_QuestLog.GetLogIndexForQuestID(questID)
    if not index then return end
    local link, icon, _, whenComplete = GetQuestLogSpecialItemInfo(index)
    link = read(link)
    if not link or (q.complete and not whenComplete) then return end
    local id = link:match("item:(%d+)")
    if id then return { item = "item:" .. id, icon = icon, link = link } end
end

local function buildItem()
    local b = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    b:SetSize(ITEM, ITEM)
    b:SetFrameStrata("MEDIUM")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetHyperlink(self.link)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

-- Item buttons sit beside their quest's title. The game forbids moving them in
-- combat, so a change then waits until the fight ends.
local function placeItems()
    if InCombatLockdown() then
        itemsStale = true
        return
    end
    itemsStale = false
    local used = 0
    local s = ns.db.trackerSize / 100
    for _, b in ipairs(order) do
        if b.item and not b.left and ns.db.tracker then
            used = used + 1
            local button = items[used] or buildItem()
            items[used] = button
            button:SetAttribute("type", "item")
            button:SetAttribute("item", b.item.item)
            button.link = b.item.link
            button.icon:SetTexture(b.item.icon)
            button:SetScale(s)
            button:ClearAllPoints()
            button:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", ns.db.trackerX / s, ns.db.trackerY / s - b.top)
            button.dim = b.dim
            button:SetAlpha((holder.faded or 1) * b.dim)
            button:Show()
        end
    end
    for i = used + 1, #items do items[i]:Hide() end
end

function tracker.refresh()
    if not ns.db then return end
    local now, width = GetTime(), ns.db.trackerWidth
    local watched, list = {}, {}
    local zone, map = zoneName(), onThisMap()
    for i = 1, read(C_QuestLog.GetNumQuestWatches(), 0) do
        local questID = C_QuestLog.GetQuestIDForQuestWatchIndex(i)
        if questID and ns.quests[questID] and not watched[questID] then
            watched[questID] = true
            local b = blocks[questID]
            if not b then
                b = buildBlock(questID)
                blocks[questID] = b
            elseif b.left then
                b.left, b.born = nil, now
            end
            b.item = itemFor(questID, ns.quests[questID])
            -- In combat only a new quest is judged: the list holds still.
            if not inCombat or not ranges[questID] then judge(questID, zone, map) end
            fill(b, ns.quests[questID], width)
            b:Show()
            list[#list + 1] = b
        end
    end
    -- Those ready to turn in come first, then this zone's under its name, then
    -- the rest by region as the quest log has them.
    local rank = {}
    for i, b in ipairs(list) do
        local quest = ns.quests[b.questID]
        local ready = quest.complete and not quest.failed
        local here = zone and ranges[b.questID].here
        b.away = not ready and ranges[b.questID].here == false
        b.section = not ready and (here and zone or quest.region or "Other") or nil
        local region = ready and -2 or (here and -1) or quest.regionOrder
        rank[b] = region * 1000 + i
    end
    table.sort(list, function(a, b) return rank[a] < rank[b] end)
    -- Quests that have gone keep their place while they slide away.
    for i, b in ipairs(order) do
        if not watched[b.questID] then
            b.left = b.left or now
            table.insert(list, math.min(i, #list + 1), b)
        end
    end
    order = list
    -- Quests ready to turn in stack tightly together.
    for i, b in ipairs(order) do
        local after = order[i + 1]
        b.gap = (b.short and after and after.short) and READY_GAP or BLOCK_GAP
        b.height = b.body + b.gap
    end
    holder:SetWidth(width)
    place(now)
    placeItems()
end

local function setFade()
    local alpha = (inCombat and ns.db.fade) and FADED or 1
    holder.faded = alpha
    holder:SetAlpha(alpha)
    for _, button in ipairs(items) do button:SetAlpha(alpha * (button.dim or 1)) end
end

function tracker.combat(now)
    inCombat = now
    setFade()
    if not now and itemsStale then tracker.refresh() end
end

function tracker.apply()
    local s = ns.db.trackerSize / 100
    holder:SetScale(s)
    holder:ClearAllPoints()
    holder:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", ns.db.trackerX / s, ns.db.trackerY / s)
    setFade()
    tracker.refresh()
end

local nextLook = 0
local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function()
    if not ns.db then return end
    local now = GetTime()
    -- Walking raises no event, so range is looked at twice a second. Not in
    -- combat: the list would move away from the item buttons.
    if now >= nextLook and not inCombat then
        nextLook = now + 0.5
        local changed = false
        local zone, map = zoneName(), onThisMap()
        for _, b in ipairs(order) do
            if not b.left and judge(b.questID, zone, map) then changed = true end
        end
        if changed then tracker.refresh() end
    end
    if moving then place(now) end
    for _, b in ipairs(order) do
        for _, row in ipairs(b.rows) do
            if row.changed then
                local since = now - row.changed
                local c = row.color
                row.flash:SetVertexColor(c[1], c[2], c[3], 0.35 * clamp(1 - since))
                if since > 1 then row.changed = nil end
            end
        end
    end
end)
