local ns = NS
local passed = 0
local function check(cond, what)
  assert(cond, "FAILED: " .. what)
  passed = passed + 1
end

local function texts()
  local json = dump()
  return function(s) return json:find('["t","' .. s, 1, true) ~= nil end
end
local function button(id)
  for _, f in ipairs(ALL) do if f.kind == "Button" and f.questID == id and f.shown then return f end end
end
local function itemButtons()
  local list = {}
  for _, f in ipairs(ALL) do if f.item and f.kind == "Button" and f.link and f.shown then list[#list + 1] = f end end
  return list
end
local function log() fire("QUEST_LOG_UPDATE"); tick(0.02) end

W.log = {
  { id = 1, title = "Thinning the Pack", objectives = { { "Timber Wolf slain", 3, 8 } } },
  { id = 2, title = "A Tool for the Job", item = 777, objectives = { { "Burrow collapsed", 1, 4 }, { "Pick", 1, 1 } } },
}
W.watched = { 1, 2 }
fire("ADDON_LOADED", "MiniQ")
check(MiniQDB.messages and MiniQDB.trackerWidth == 230, "defaults filled")
fire("PLAYER_ENTERING_WORLD"); tick(0.6)

local see = texts()
check(see("Thinning the Pack") and see("Timber Wolf slain") and see("3/8"), "list shows watched quests")
check(not see("Quest accepted"), "first read is silent")
local function gone() return not ObjectiveTrackerFrame.modules[QuestObjectiveTracker] and not QuestObjectiveTracker.shown end
check(gone() and not ObjectiveTrackerFrame.modules[CampaignQuestObjectiveTracker], "game's quest sections removed")
ObjectiveTrackerManager:SetModuleContainer(QuestObjectiveTracker, ObjectiveTrackerFrame); tick(0.02)
check(gone(), "removed again if the game puts it back")
check(#itemButtons() == 1 and itemButtons()[1].item == "item:777", "item button")
check(not UIErrorsFrame.events.UI_INFO_MESSAGE, "game's yellow messages taken over")

-- The game's messages: quest ones dropped, others handed back.
fire("UI_INFO_MESSAGE", 1, "Timber Wolf slain: 4/8")
fire("UI_INFO_MESSAGE", 99, "Burrow collapsed: 2/4")
fire("UI_INFO_MESSAGE", 2, "Discovered Durotar")
check(#UIErrorsFrame.added == 1 and UIErrorsFrame.added[1] == "Discovered Durotar", "only other messages pass")

-- Progress, merged while it is still showing.
W.log[1].objectives[1][2] = 4; log(); tick(0.5)
check(texts()("Timber Wolf slain  4/8"), "progress message")
W.log[1].objectives[1][2] = 5; log(); tick(0.5)
see = texts()
check(see("Timber Wolf slain  5/8") and not see("Timber Wolf slain  4/8"), "quick update merges")
tick(3)
check(not texts()("Timber Wolf slain  5/8"), "message leaves")

-- A hidden value keeps the last known one and says nothing.
W.log[1].objectives[1].secret = true; log(); tick(0.1)
see = texts()
check(see("5/8") and not see("Timber Wolf slain  "), "secret keeps last value")
W.log[1].objectives[1].secret = nil

W.log[1].objectives[1][2], W.log[1].complete = 8, true; log(); tick(0.5)
see = texts()
check(see("Timber Wolf slain  8/8") and see("Ready to turn in"), "finished and ready")
tick(4)

-- Ready quests sort to the top.
local function top(id) local _, _, _, t = rect(button(id)); return t end
check(top(1) > top(2), "order before")
W.watched = { 2, 1 }; log(); tick(0.5)
check(top(1) > top(2), "ready to turn in comes first")
W.watched = { 1, 2 }; log(); tick(0.1)

-- Clicks.
local b = button(1)
b.scripts.OnClick(b)
check(W.opened == 1, "click opens the quest")
W.log[1].auto = true
b.scripts.OnClick(b)
check(W.completed == 1, "auto-complete quest offers completion")

-- Ready quests take one line.
check(button(1).h == 14 and button(2).h > 30, "ready quest is one line")
check(texts()("Turn in"), "with a tag")

-- Right-click: the game's menu.
check(button(1).clicks[2] == "RightButtonUp", "takes right clicks")
b = button(2)
b.scripts.OnClick(b, "RightButton")
check(MENU.title == "A Tool for the Job" and table.concat(MENU, ",") == "Focus,Open Quest Details,Show on Map,Stop Tracking,Abandon", "menu entries")
MENU.Focus(); check(W.focus == 2, "focus")
MENU.Abandon(); check(W.abandon == 2, "abandon asks the game")
W.group = true; b.scripts.OnClick(b, "RightButton")
check(MENU[1] == "Stop Focusing" and MENU.Share, "stop focusing, and share in a group")
MENU.Share(); check(W.shared == 2, "share")
W.group = false

-- Turning in: announced, slides away, leaves the list.
fire("QUEST_TURNED_IN", 1)
table.remove(W.log, 1); table.remove(W.watched, 1)
fire("QUEST_REMOVED", 1); fire("QUEST_WATCH_LIST_CHANGED"); tick(0.1)
check(texts()("Quest complete"), "turn-in message")
check(button(1), "row still sliding out")
tick(1)
check(not button(1), "row gone")
tick(3)

-- Accepting, with the title arriving late.
W.log[#W.log + 1] = { id = 3, objectives = { { "Letter delivered", 0, 1 } } }
W.watched[#W.watched + 1] = 3
fire("QUEST_ACCEPTED", 3); tick(0.1)
check(not texts()("Quest accepted"), "waits for the title")
W.log[#W.log].title = "Word from Afar"; log(); tick(0.5)
check(texts()("Quest accepted") and texts()("Word from Afar"), "accept message")
tick(3)

-- Abandoning is silent.
table.remove(W.log); table.remove(W.watched)
fire("QUEST_REMOVED", 3); tick(1)
check(not texts()("Quest "), "abandon is silent")

-- Combat: the list fades and item buttons are left alone.
W.combat = true
fire("PLAYER_REGEN_DISABLED")
check(MiniQTracker.alpha == 0.35, "fades in combat")
W.log[1].item = nil; fire("BAG_UPDATE_DELAYED"); tick(0.1)
check(#itemButtons() == 1, "item button untouched in combat")
W.combat = false
fire("PLAYER_REGEN_ENABLED"); tick(0.1)
check(MiniQTracker.alpha == 1 and #itemButtons() == 0, "catches up after combat")

-- Shift-click untracks; an empty list hides.
W.shift = true
b = button(2)
b.scripts.OnClick(b); tick(1.2)
check(#W.watched == 0 and not MiniQTracker.shown, "untracked, list hidden")
W.shift = false
W.watched = { 2 }; log(); tick(0.5)

-- Settings.
SlashCmdList.MINIQ("")
check(MiniQOptions and MiniQOptions.shown, "settings open")
SlashCmdList.MINIQ("")
MiniQDB.tracker = false; ns.apply(); tick(0.1)
check(not MiniQTracker.shown, "list off")
check(ObjectiveTrackerFrame.modules[QuestObjectiveTracker] and QuestObjectiveTracker.shown, "game's list restored")
MiniQDB.tracker = true
MiniQDB.messages = false; ns.apply()
check(UIErrorsFrame.events.UI_INFO_MESSAGE, "game's messages restored")
MiniQDB.messages = true; ns.apply()
MiniQDB.messageSize, MiniQDB.trackerSize, MiniQDB.trackerWidth = 150, 130, 300
ns.apply()
local l, _, r, t = rect(MiniQTracker)
check(math.abs(r - (SCREEN_W - 30)) < 0.1 and math.abs(t - (SCREEN_H - 260)) < 0.1 and math.abs(r - l - 390) < 0.1,
  "size changes keep the list's corner")
-- Range: folding with slack between the two distances, and by hand.
MiniQDB.tracker, MiniQDB.range = true, 300; ns.apply(); tick(0.1)
local function open() return texts()("Burrow collapsed") end
local function walk(yards) W.dist[2] = yards; tick(1) end
W.log[1].objectives[1][2] = 1
tick(100)
walk(100); check(open(), "near is open")
walk(360); check(open(), "a little past the range stays open")
walk(450); check(not open() and texts()("+") and texts()("1/2"), "far folds, with a summary")
walk(350); check(not open(), "coming back does not unfold early")
walk(280); check(open(), "in range unfolds")
walk(500); check(not open(), "folds again")
b = button(2)
b.fold.scripts.OnClick(b.fold); tick(0.1)
check(open(), "unfolded by hand")
walk(600); check(open(), "stays as chosen")
walk(100); walk(500); check(not open(), "a change of range goes back to automatic")
W.inside[2] = true; tick(1); check(open(), "inside the quest area is in range")
W.inside[2] = false; W.combat = true; fire("PLAYER_REGEN_DISABLED"); tick(1)
check(open(), "no folding in combat")
W.combat = false; fire("PLAYER_REGEN_ENABLED"); tick(1); check(not open(), "folds after combat")
W.log[1].objectives[1][2] = 2; log(); tick(1); check(open(), "progress unfolds it")
MiniQDB.collapse = false; tick(100); ns.apply(); tick(0.1); check(open(), "folding off")
MiniQDB.collapse = true

-- Regions: yours first, each under its name.
W.log = {
  { id = 4, title = "Far Fields", region = "Barrens", objectives = { { "Seed", 0, 2 } } },
  { id = 5, title = "Near Home", region = "Durotar", objectives = { { "Stone", 0, 2 } } },
}
W.watched = { 4, 5 }; log(); tick(1)
local function y(id) local _, _, _, t = rect(button(id)); return t end
check(texts()("Barrens") and texts()("Durotar") and y(5) > y(4), "your region first")
W.zone = "Barrens"; fire("ZONE_CHANGED_NEW_AREA"); tick(1)
check(y(4) > y(5), "order follows you")
W.zone = nil

-- Other zones: grey, faded and folded, until opened by hand.
fire("ZONE_CHANGED_NEW_AREA"); tick(1)
local function away() return button(4).h == 14 and button(4).alpha == 0.55 end
check(away() and texts()("Far Fields"), "other zone's quest is dimmed")
check(button(5).alpha == 1 and button(5).h > 30, "this zone's quest is not")
button(4).fold.scripts.OnClick(button(4).fold); tick(0.1)
check(button(4).alpha == 1 and button(4).h > 30 and MiniQDB.opened[4], "opened by hand")
check(y(5) > y(4), "and stays below this zone's")
W.dist[4] = 100; tick(1); W.dist[4] = 900; tick(1)
check(button(4).h > 30, "stays open whatever the distance")
W.zone = "Barrens"; tick(1); W.zone = nil; tick(1)
check(button(4).h > 30, "and after visiting its zone")
button(4).fold.scripts.OnClick(button(4).fold); tick(0.1)
check(away() and not MiniQDB.opened[4], "folded again")
W.dist[4] = nil
W.onMap[4] = true; tick(1)
check(button(4).alpha == 1 and y(4) > y(5), "shown on this map counts as here")
W.onMap[4] = nil; tick(1); check(away(), "and not once it is gone from it")
W.combat = true; fire("PLAYER_REGEN_DISABLED")
W.zone = "Barrens"; fire("ZONE_CHANGED_NEW_AREA"); tick(1)
check(away(), "holds still in combat")
W.combat = false; fire("PLAYER_REGEN_ENABLED"); tick(1)
check(button(4).alpha == 1 and button(5).alpha == 0.55, "catches up after combat")
W.zone = nil; tick(1)
W.log[1].complete = true; log(); tick(1)
check(button(4).alpha == 1 and y(4) > y(5), "ready to turn in is never greyed")
W.log[1].complete = nil; log(); tick(1)
MiniQDB.opened[4] = true; fire("QUEST_REMOVED", 4)
check(not MiniQDB.opened[4], "a removed quest is forgotten")
log(); tick(1)
MiniQDB.zones = false; ns.apply(); tick(0.1)
check(button(4).alpha == 1 and button(4).h > 30, "greying off")

-- Levels: before the name, in the color for how hard the quest is for you.
-- (Greying is still off, so both show their color.)
W.log[1].level, W.log[2].level = 17, 12; log(); tick(0.1)
check(texts()("|cffff1a1a[17]|r Far Fields") and texts()("|cffffd100[12]|r Near Home"), "level in its difficulty color")
W.level = 20; fire("PLAYER_LEVEL_UP", 20); tick(0.1)
check(texts()("|cff40bf40[17]|r Far Fields") and texts()("|cff808080[12]|r Near Home"), "colors follow your level")
MiniQDB.zones = true; ns.apply(); tick(0.1)
check(texts()("[17] Far Fields") and not texts()("|cff40bf40[17]"), "a greyed quest has a grey level")
MiniQDB.zones = false; ns.apply(); tick(0.1)
W.level = nil

SlashCmdList.MINIQ("debug")
SlashCmdList.MINIQ("test"); tick(1)
check(texts()("Ready to turn in"), "test messages")

return "MiniQ: " .. passed .. " checks passed"
