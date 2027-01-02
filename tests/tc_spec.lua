local driver
for _,f in ipairs(FRAMES) do if f.scripts.OnUpdate then driver=f end end
local function fire(...) driver.scripts.OnEvent(driver,...) end
local function tick(s) for i=1,math.floor(s/0.1+0.5) do T=T+0.1; driver.scripts.OnUpdate(driver,0.1) end end
local function state(slot) 
  -- dots are the frames that received a painted state
  local n=0; for _,f in ipairs(FRAMES) do if rawget(f,"state") then n=n+1; if n==slot then return f.state end end end end
local function check(c,m) assert(c,"FAIL: "..m); print("ok  "..m) end
local function cast(id) fire("UNIT_SPELLCAST_SUCCEEDED","player","g",id) end
fire("ADDON_LOADED","TotemCross"); fire("PLAYER_ENTERING_WORLD"); tick(1)
check(state(1)=="bare" and state(2)=="bare", "starts with no totems")
-- Searing: no buff, range by distance
cast(3599); W.slots[1]={3599,T,55}; tick(1); check(state(1)=="full","searing in range")
W.pos={25,0}; tick(.3); check(state(1)=="empty","searing out of range (20 yd)")
W.pos=nil; tick(.3); check(state(1)=="half","position unavailable -> half")
W.pos={0,0}; W.slots[1]=nil; fire("PLAYER_TOTEM_UPDATE",1); tick(.3); check(state(1)=="bare","destroyed totem clears")
-- buff totem out of combat
cast(8075); W.slots[2]={8075,T,300}; W.auras[8076]={}; tick(1); check(state(2)=="full","buff up -> full")
W.auras[8076]=nil; tick(1); check(state(2)=="empty","buff lost -> empty even though near")
-- combat: buffs and totem info hidden
W.combat=true; W.hidden=true; tick(.3); W.pos={0,0}; check(state(2)=="full","combat with position: by distance"); W.pos=nil; tick(.3)
local function totems() local r={} for _,f in ipairs(W.containers) do if not f.ids[324] and not f.ids[17364] then r[#r+1]=f end end return r end
check(state(2)=="empty" and #totems()==1 and totems()[1].shown, "combat: aura display over empty dot")
check(totems()[1].ids[8076], "display watches the buff")
W.pos={0,0}; cast(3599); tick(.3); check(state(1)=="full","combat: searing from own cast"); W.pos=nil; tick(.3)
W.empty[1]=true; T=T+1; fire("PLAYER_TOTEM_UPDATE",1); tick(.3); check(state(1)=="bare","combat: emptied slot clears"); W.empty[1]=nil
cast(36936); tick(.3); check(state(2)=="bare" and not totems()[1].shown,"recall clears all and hides display")
-- Call spells are learned out of combat and replayed in combat
W.combat=false; W.hidden=false; W.slots={[1]={3599,T,55},[3]={5394,T,300}}
cast(66842); W.slots[1][2]=T; W.slots[3][2]=T; tick(1)
check(TotemCrossDB.calls["Call of the Elements"][3]==5394,"call learned")
W.pos={0,0}; cast(36936); W.slots={}; W.combat=true; W.hidden=true; cast(66842); tick(1)
check(state(1)=="full","call replayed in combat")
tick(60); check(state(1)=="bare","expires on time")
fire("PLAYER_DEAD"); tick(.3); check(state(3)=="bare","death clears")
W.combat=false; W.hidden=false
local c=SlashCmdList.TOTEMCROSS
c("test"); tick(.3); check(true,"test mode runs"); c("test")
for _,a in ipairs{"unlock","lock","scale 150","scale 9","reset","debug",""} do c(a) end
check(NS.preview, "bare /tc opens the settings, which shows the display"); c("")
-- Flametongue and Windfury: only one buff at a time
cast(36936); W.auras={}; W.pos={0,0}; cast(8227); cast(8512); W.slots={[1]={8227,T,300},[4]={8512,T,300}}
W.auras[8515]={}; tick(3); check(state(1)=="full" and state(4)=="full","both filled with only windfury buff")
W.auras={[8230]={}}; tick(1); check(state(1)=="full" and state(4)=="full","both filled with only flametongue buff")
W.pos={50,0}; tick(.3); check(state(1)=="empty" and state(4)=="empty","both empty out of range")
W.pos=nil; tick(.3); check(state(1)=="full" and state(4)=="full","no position: either buff fills both")
W.combat=true; W.hidden=true; local before=#W.containers; tick(.3)
local n=0; for i=before+1,#W.containers do local c=W.containers[i]; if c.shown and c.ids[8230] and c.ids[8515] then n=n+1 end end
check(n==2,"combat without position: each circle watches both buffs")
W.combat=false; W.hidden=false; c("debug"); check(#TotemCrossDB.report>=5,"report saved")
local function weapon() for _,f in ipairs(FRAMES) do local s=rawget(f,"state"); if s=="none" or s=="unknown" or s=="rockbiter" or s=="flametongue" or s=="windfury" or s=="frostbrand" then return s end end end
tick(1); check(weapon()=="none","no imbue")
W.imbue=29; tick(.3); check(weapon()=="rockbiter","rockbiter by id (totem enchant ignored)")
W.imbue=nil; tick(.3); check(weapon()=="none","imbue lost")
cast(8024); tick(.3); check(weapon()=="flametongue","shows on cast before the weapon updates")
W.imbue=7777; tick(1); check(weapon()=="flametongue" and TotemCrossDB.imbues[7777]=="flametongue","unfamiliar id learned")
W.imbueHidden=true; tick(.5); check(weapon()=="flametongue","hidden: keeps last")
W.imbueHidden=false; W.imbue=8888; T=T+5; tick(.5); check(weapon()=="flametongue" or weapon()=="unknown","id after cast handled")
-- shield
local function shield() for _,f in ipairs(FRAMES) do local s=rawget(f,"state"); if type(s)=="number" or s=="hidden" then return s end end end
W.auras={}; tick(.5); check(shield()==0,"shield down")
check(#W.bars==3,"one charge display per charge, built out of combat")
W.auras[324]={applications=3}; tick(.5); check(shield()==3,"three charges")
W.auras[324]={applications=1}; tick(.5); check(shield()==1,"one charge")
W.combat=true; tick(.5); check(shield()=="hidden","combat: handed to the game display")
W.combat=false; W.auras[324]={applications=SEC}; tick(.5); check(shield()=="hidden","secret count never compared")
W.auras={[10432]={applications=5}}; tick(.5); check(shield()==5 and TotemCrossDB.shieldMax==5 and #W.bars==8,"more charges learned, display rebuilt")
NAMES[99999]="Lightning Shield"; fire("UNIT_SPELLCAST_SENT","player","x","g",99999); cast(99999); W.auras={[99999]={applications=2}}; tick(.5); check(shield()==2,"unfamiliar rank learned from cast")
c("test"); tick(8); check(true,"test mode with shield"); c("test"); c("debug")
assert(not NS.containerError, NS.containerError)
-- a missing imbue or shield stays bright while the rest is dimmed
do
  local function loud() local n=0; for _,f in ipairs(FRAMES) do if rawget(f,"loud") and rawget(f,"solo") then n=n+1 end end return n end
  local auras,imbue=W.auras,W.imbue
  W.combat=false; W.auras={}; W.imbue=nil; T=T+5; tick(1); check(loud()==2,"both missing: both bright")
  W.combat=true; fire("PLAYER_REGEN_DISABLED"); tick(.3); check(loud()==0,"not set apart in combat")
  W.combat=false; fire("PLAYER_REGEN_ENABLED"); W.auras={[324]={applications=2}}; W.imbue=29; tick(1); check(loud()==0,"nothing missing: all dimmed")
  W.auras,W.imbue=auras,imbue; tick(1)
end
-- idle opacity
local root for _,f in ipairs(FRAMES) do if rawget(f,"alpha") and not root then root=f end end
W.combat=false; tick(1); check(math.abs(root.alpha-0.33)<0.001,"33% out of combat")
W.combat=true; tick(1); check(root.alpha==1,"full in combat")
W.combat=false; tick(1); check(math.abs(root.alpha-0.33)<0.001,"fades back after combat")
c("unlock"); tick(1); check(root.alpha==1,"full while unlocked"); c("lock")
-- ghost wolf
W.form=1; tick(1); check(math.abs(root.alpha-0.2)<0.001,"20% in ghost wolf")
W.combat=true; tick(1); check(math.abs(root.alpha-0.2)<0.001,"20% in wolf during combat")
W.form=SEC; tick(1); check(math.abs(root.alpha-0.2)<0.001,"hidden form keeps last")
W.form=0; tick(1); check(root.alpha==1,"back to full after wolf")
W.combat=false; tick(1); c("debug")
-- Stormstrike
local S=NS.storm
local function cooldown(active,gcd) W.ss.active,W.ss.gcd=active,gcd or false; fire("SPELL_UPDATE_COOLDOWN") end
cooldown(false); tick(.3); check(S.state=="ready","stormstrike ready")
cast(17364); tick(.1); check(S.state=="cooling","cast starts the cooldown, even before the game says so")
tick(.6); cooldown(true); tick(.3); check(S.state=="cooling","real cooldown")
tick(3); W.ss.active=false; tick(.3); check(S.state=="ready","ready once the cooldown ends, with no event")
cooldown(true,true); tick(.3); check(S.state=="ready","the global cooldown does not count")
W.ss.active=SEC; tick(.3); check(S.state=="ready","hidden: keeps last")
W.ss.active=false; W.ss.known=false; TotemCrossDB.storm.id=nil; tick(.3); check(S.state=="absent","not learned: nothing shown")
W.ss.known=true
-- every style, ready and cast, with and without combat
for _,fight in ipairs{false,true} do
  W.combat=fight
  for _,style in ipairs{"conduit","thunderclap","drums","off"} do
    TotemCrossDB.storm.ready, TotemCrossDB.storm.cast = style, style
    S.try("both"); tick(3.5)
    cooldown(true); tick(2.5); cooldown(false); tick(1.5); cast(17364); tick(1.5)
  end
end
W.combat=false; check(true,"all styles run")
c("test"); tick(14); c("test"); check(true,"test mode with stormstrike")
c(""); check(NS.preview,"settings window opens and previews"); c(""); check(not NS.preview,"and closes"); c("options"); tick(.3); c("options"); c("debug")
assert(TotemCrossDB.storm.enabled and TotemCrossDB.storm.jolt)

-- Maelstrom Weapon
local M=NS.maelstrom
local function mw(n) W.auras[408498]=n and {applications=n} or nil; fire("UNIT_AURA","player") end
local function shows(n) return M.describe():find("addon shows "..n,1,true)~=nil end
NAMES[403]="Lightning Bolt"
W.combat=false
check(M.showing()==0,"no stacks: nothing drawn")
mw(1); tick(1); check(shows("1"),"one stack")
for n=2,5 do mw(n); tick(.4) end; tick(1)
check(M.showing()==5 and M.step(false)==nil,"five stacks wire the circles and move none")
M.draw()
cast(403); mw(nil); tick(.3); check(M.showing()=="spend" and M.step(false).fire[1]<-3,"cast then buff gone: spend effect, circles thrown out"); tick(1.2); check(M.showing()==0 and M.step(false)==nil,"and it ends")
mw(5); tick(1); mw(nil); cast(403); tick(.1); check(M.showing()=="spend","buff gone then cast: spend effect"); tick(1.2)
mw(3); tick(1); mw(nil); tick(.1); check(M.showing()==3,"expiry fades"); tick(.5); check(M.showing()==0,"away with no effect")
mw(SEC); tick(.3); check(M.showing()==0 and shows("nothing (hidden)"),"secret count never compared")
mw(4); tick(1); W.combat=true; tick(.3); check(M.showing()==0,"hidden in combat: no stale wiring")
local log=TotemCrossDB.maelstrom.log
check(log[#log]:find("combat | stacks hidden | id 408498 secret",1,true)~=nil,"history says why it went")
local size=#log; tick(1); check(#log==size,"history only grows on a change")
W.combat=false; tick(1); check(M.showing()==4,"back when readable")
TotemCrossDB.maelstrom.enabled=false; tick(.1); check(M.showing()==0,"can be turned off")
TotemCrossDB.maelstrom.enabled=true
M.try(); tick(8); check(not M.busy(),"demonstration plays and ends")
c("test"); tick(8); c("test"); check(true,"test mode with maelstrom")
mw(nil); tick(1); c(""); c(""); c("debug")

-- Lightning Shield discharge
local D=NS.discharge
NAMES[324]="Lightning Shield"; NAMES[26364]="Lightning Shield"
local function sendcast(id) fire("UNIT_SPELLCAST_SENT","player","target","g",id); cast(id) end
local function said(part) return D.describe():find(part,1,true)~=nil end
tick(2); W.combat=true
sendcast(324); tick(.1)
check(said("seen 0 by cast") and D.step(false,nil)==nil and TotemCrossDB.shieldIds[324],"casting the shield is not a discharge")
cast(26364); tick(.1); D.draw()
check(said("seen 1 by cast") and D.step(false,nil).shield[2]~=0,"a shield spell you did not send is one")
check(not TotemCrossDB.shieldIds[26364] and said("(26364)"),"it is not learned as a shield, and debug names it")
tick(1.5); check(D.step(false,nil)==nil,"and it ends")
local under={}; for _,w in ipairs{"weapon","shield","earth","fire","water","air"} do under[w]={1,1} end
check(D.step(false,under)==under,"other movement passes through")
for _,s in ipairs{"lash","orb","ring","off"} do
  TotemCrossDB.discharge.style=s; D.try(); for i=1,10 do tick(.1); D.draw() end
end
check(not D.busy(),"all styles play and end")
TotemCrossDB.discharge.style="ring"; cast(26364); tick(.2)
check(D.step(false,under).fire[1]~=1,"thunder ring knocks the other circles")
TotemCrossDB.discharge.style="off"; check(D.step(false,under)==under,"can be turned off")
TotemCrossDB.discharge.style="lash"; tick(1.5)
W.combat=false
D.charges(3); D.charges(2); check(said("1 by count"),"a readable charge dropping is a discharge")
tick(1); D.charges(0); D.charges(nil); D.charges(0); check(said("1 by count"),"losing the shield or hiding it is not")
tick(1); D.charges(3); cast(26364); D.charges(2)
check(said("seen 3 by cast, 1 by count"),"both signs of one discharge count once")
c("test"); tick(8); c("test"); check(true,"test mode with discharge")
c(""); c(""); c("debug")

-- Maelstrom Weapon numbered differently
W.combat=false
local byName=C_UnitAuras.GetAuraDataBySpellName
C_UnitAuras.GetAuraDataBySpellName=function() return {applications=3,spellId=777} end
W.auras[408498]=nil; fire("UNIT_AURA","player")
check(TotemCrossDB.maelstrom.buffID==777,"the real buff ID is learned from its name")
local secrecy=C_Secrets.ShouldSpellAuraBeSecret
C_Secrets.ShouldSpellAuraBeSecret=function(id) return W.combat and id~=777 end
W.combat=true; W.auras[777]={applications=4}; tick(1)
check(NS.maelstrom.describe():find("stacks=4",1,true)~=nil,"and it is that ID whose secrecy counts")
W.combat=false; C_Secrets.ShouldSpellAuraBeSecret=secrecy; C_UnitAuras.GetAuraDataBySpellName=byName

-- Maelstrom Weapon drawn by the game in a fight
local mael=NS.maelstrom
local function drawing() return mael.describe():find("display drawing",1,true)~=nil end
TotemCrossDB.maelstrom.enabled=true; W.auras={}; tick(2)
check(mael.describe():find("display ready",1,true)~=nil and mael.showing()==0,"built beforehand, idle at rest")
fire("PLAYER_REGEN_DISABLED"); check(drawing(),"a fight hands over at once")
W.combat=true
for _,f in ipairs(FRAMES) do rawset(f,"spotMoves",0); rawset(f,"SetPoint",function(s) s.spotMoves=s.spotMoves+1 end) end
tick(1)
local moved=0; for _,f in ipairs(FRAMES) do if f.spotMoves and f.spotMoves>=5 then moved=moved+1 end end
check(moved>=15,"the pieces of every layer move in a fight")
local function follows(n) return mael.describe():find("following "..n,1,true)~=nil end
local function aura(what) fire("UNIT_AURA","player",{[what]={7}}) end
local function proc(what) fire("PLAYER_SWING",3,0); aura(what); tick(1) end
check(follows(0) and mael.showing()==0,"no stacks followed yet")
aura("addedAuras"); tick(1); check(follows(0),"a new buff without a swing is not a stack")
proc("updatedAuraInstanceIDs"); check(follows(0),"nor a buff changing before the first stack")
proc("addedAuras"); check(follows(1),"a new buff with a swing is the first")
aura("updatedAuraInstanceIDs"); tick(1); check(follows(1),"a buff changing without a swing is not one")
aura("updatedAuraInstanceIDs"); cast(17364); tick(1); check(follows(2),"Stormstrike brings one, in either order")
fire("PLAYER_SWING",3,0); fire("UNIT_AURA","player",{updatedAuraInstanceIDs=SEC}); tick(1); check(follows(3),"a hidden list counts as a change")
for i=1,4 do proc("updatedAuraInstanceIDs") end
check(follows(5) and mael.showing()==5,"up to five")
aura("removedAuraInstanceIDs"); tick(1); check(follows(5),"another buff going changes nothing")
cast(403); tick(.7); check(follows(5),"nor a cast that spends nothing")
aura("removedAuraInstanceIDs"); cast(403); check(follows(0) and (tick(.1) or true) and mael.showing()=="spend","a cast as they go spends them")
tick(2); check(mael.showing()==0,"and the effect ends")
proc("addedAuras"); tick(31); aura("removedAuraInstanceIDs"); tick(1); check(follows(0),"they run out")
-- One of the owner's fights, as the client reported it: it ended on five.
for _,e in ipairs{{.9,"addedAuras",true},{7.7,"updatedAuraInstanceIDs",true},{.4,"updatedAuraInstanceIDs",true},{6.3,"updatedAuraInstanceIDs",true},{1.9,"updatedAuraInstanceIDs",true},{1.4,"updatedAuraInstanceIDs",true},{3.1,"updatedAuraInstanceIDs"},{4,"updatedAuraInstanceIDs"},{4,"removedAuraInstanceIDs"}} do
  tick(e[1]); if e[3] then fire("PLAYER_SWING",3,0) end; aura(e[2])
end
check(follows(5),"a recorded fight is followed to its real count")
W.combat=false; fire("PLAYER_REGEN_ENABLED"); tick(1)
check(not drawing() and mael.step(false)==nil,"and come back after it")
-- a discharge in a fight
W.combat=true; W.auras={[324]={applications=3}}; tick(1.5)
local function byHit(n) return D.describe():find(n.." by nature hit",1,true)~=nil end
local changed={updatedAuraInstanceIDs={7}}
tick(2); D.hit("target","WOUND",8); check(byHit(0),"a nature hit alone is not a discharge")
tick(2); D.buffs(changed); D.hit("target","WOUND",4); D.hit("player","WOUND",8); check(byHit(0),"nor fire damage, nor a hit on you")
tick(2); D.hit("target","WOUND",8); D.buffs(changed); check(byHit(1),"a nature hit with a buff changing is")
tick(2); D.buffs({removedAuraInstanceIDs={7}}); D.hit("target","WOUND",8); check(byHit(2),"the last charge, in either order")
tick(2); D.succeeded(999,"Lightning Bolt"); D.hit("target","WOUND",8); D.buffs(changed); check(byHit(2),"your Lightning Bolt is ruled out")
tick(2); D.hit("target","WOUND",8); D.buffs({updatedAuraInstanceIDs={}}); check(byHit(2),"a buff being added is not enough")
check(TotemCrossDB.maelstrom.engine~=nil,"display history kept")
-- The game cannot show a bar by a secret count if the bar has any script on it.
local scripted=0; for _,bar in ipairs(W.barFrames) do if next(bar.scripts) then scripted=scripted+1 end end
check(#W.barFrames>=8 and scripted==0,"no scripts on the bars the game shows")
check(#TotemCrossDB.discharge.log>0 and not NS.containerError,"history kept, no display errors")
W.combat=false

-- Windfury procs
do
    local WF = NS.windfury
    local function seen() return tonumber(WF.describe():match("seen (%d+) procs")) end
    local function logged(text)
        for _, line in ipairs(TotemCrossDB.windfury.log) do
            if line:find(text, 1, true) then return true end
        end
        return false
    end
    tick(2)
    local before = seen()
    check(not WF.succeeded(8232, "Windfury Weapon") and not WF.succeeded(8512, "Windfury Totem"), "casting the imbue or totem is not a proc")
    check(WF.succeeded(25504, "Windfury Attack") and seen() == before + 1, "a Windfury success is a proc")
    tick(2); fire("COMBAT_TEXT_UPDATE", "EXTRA_ATTACKS")
    check(seen() == before + 2, "so is the combat text's extra attacks")
    tick(2); fire("COMBAT_TEXT_UPDATE", SEC)
    check(seen() == before + 2, "a hidden combat text type is not read")
    fire("UNIT_COMBAT", "target", "WOUND", "", 40, 1)
    fire("PLAYER_SWING", 2.6, 0)
    fire("UNIT_COMBAT", "target", "WOUND", "", SEC, SEC)
    check(logged("success 25504 Windfury Attack") and logged("hit target WOUND school 1")
        and logged("swing 0 2.6") and logged("school hidden"), "what arrived is kept")
    for i = 1, 500 do WF.hit("target", "WOUND", 1) end
    check(#TotemCrossDB.windfury.log == 400, "and capped")

    -- Extra hits
    check(W.textUnit == "player", "combat text is asked for")
    tick(3)
    W.imbue = 283; cast(8232); tick(3)
    check(NS.windfuryPossible(), "possible with the imbue")
    local function hit(action, school) fire("UNIT_COMBAT", "target", action or "WOUND", "", SEC, school or 1) end
    local function count(what) local b = seen(); what(); tick(2); return seen() - b end
    check(count(function() fire("PLAYER_SWING", 3, 0); tick(.5); hit() end) == 0, "a swing's own hit is not a proc")
    check(count(function() cast(17364); hit() end) == 0, "nor is Stormstrike's")
    check(count(function() fire("PLAYER_SWING", 3, 0); cast(17364); hit(); tick(1.4); hit() end) == 0, "nor both at once")
    check(count(function() fire("PLAYER_SWING", 3, 0); tick(.3); hit(); tick(.4); hit(); tick(.5); hit() end) == 1, "weapon: two extra hits, one proc")
    check(count(function() fire("PLAYER_SWING", 3, 0); tick(.3); hit(); hit() end) == 1, "one extra hit is a proc")
    check(count(function() hit("WOUND", 4); hit("HEAL") end) == 0, "fire and heals are not")
    check(count(function() cast(421); tick(.6); hit("MISS") end) == 0, "nor a spell missing")
    check(count(function() fire("PLAYER_SWING", 3, 0); tick(.3); hit(); fire("COMBAT_TEXT_UPDATE", "EXTRA_ATTACKS"); tick(.8); hit() end) == 1, "text and hit count once")
    W.group = true; check(count(function() hit() end) == 0, "others' hits are not taken for yours in a group"); W.group = false
    W.pet = true; check(count(function() hit() end) == 0, "nor a pet's"); W.pet = false
    W.imbue = 29; T = T + 5; tick(1); cast(36936); tick(1)
    check(count(function() hit() end) == 0, "not without Windfury")
    W.slots = { [4] = { 8512, T, 300 } }; cast(8512); tick(1)
    check(count(function() hit() end) == 1, "the totem is enough")

    -- Two real fights
    local found = {}
    for i, fight in ipairs(FIGHTS) do
        T = T + 10
        local shift, b, at = T - fight[1][1], seen(), {}
        for _, e in ipairs(fight) do
            T = e[1] + shift
            local was = seen()
            if e[2] == "swing" then fire("PLAYER_SWING", 3.33, 0)
            elseif e[2] == "cast" then WF.succeeded(e[3], e[4])
            else hit(e[3], e[4]) end
            if seen() > was then at[#at + 1] = ("%.2f"):format(e[1]) end
        end
        found[i] = table.concat(at, " ")
        print("    fight " .. i .. ": " .. found[i])
    end
    check(found[1] == "453844.86 453927.12 454027.96 454028.88 454081.65", "first fight's extra hits")
    check(found[2] == "454150.60 454156.11", "second fight's extra hits")
    W.slots = {}; W.imbue = nil
end


-- ghost wolf: wisps in, mist while in the form, wisps out
do
  W.combat=false; W.hidden=false; W.form=0; tick(1.5)
  check(not NS.wolf.on(), "out of the form to start")
  W.form=1; tick(0.2); check(NS.wolf.on() and root.alpha>0.5, "circles stay lit while the wisps leave them")
  tick(0.4); check(math.abs(root.alpha-0.2)<0.001, "dimmed once the wisps have arrived")
  tick(2); check(NS.wolf.on(), "still the wolf")
  W.form=0; tick(0.1); check(not NS.wolf.on(), "leaving")
  tick(2); check(math.abs(root.alpha-0.33)<0.001, "back to 33% after leaving")
  TotemCrossDB.wolf.spirit=false; W.form=1; tick(1); check(math.abs(root.alpha-0.2)<0.001, "plain head dims too")
  W.form=0; tick(1); TotemCrossDB.wolf.spirit=true
  NS.wolf.try(); tick(1); check(NS.wolf.on(), "settings Play enters the form")
  tick(4); check(not NS.wolf.on(), "and leaves it again")
  NAMES[2645]="Ghost Wolf"; W.combat=true; W.form=1; tick(2); W.form=SEC; tick(1); check(NS.wolf.on(), "hidden form keeps the wolf"); W.form=0; W.combat=false; tick(1)
end

-- Proc widgets: Maelstrom at five and Stormstrike ready, away from the cross
do
  local P=NS.procs
  local function ss(active) W.ss.active,W.ss.gcd=active,false; fire("SPELL_UPDATE_COOLDOWN") end
  local function stacks(n) W.auras[777]=n and {applications=n} or nil; W.auras[408498]=W.auras[777]; fire("UNIT_AURA","player") end
  W.combat=false; W.ss.known=true; TotemCrossDB.maelstrom.buffID=408498
  stacks(5); ss(false); tick(1)
  check(P.state("maelstrom")==nil and P.state("strike")==nil,"proc widgets: nothing out of combat")
  W.combat=true; C_Secrets.ShouldSpellAuraBeSecret=function() return false end; tick(1)
  check(P.state("maelstrom")=="lit" and P.state("strike")=="lit","both show in a fight")
  cast(17364); tick(.1); check(P.state("strike")=="used" and P.state("maelstrom")=="lit","Stormstrike uses its own")
  ss(true); tick(1); check(P.state("strike")==nil,"and it stays away while cooling")
  cast(403); stacks(nil); tick(.1); check(P.state("maelstrom")=="used","Lightning Bolt uses the Maelstrom one")
  tick(1); check(P.state("maelstrom")==nil,"and it ends")
  stacks(4); tick(.5); cast(403); tick(.1); check(P.state("maelstrom")==nil,"no burst below five")
  stacks(5); tick(.5); stacks(nil); cast(403); tick(.1); check(P.state("maelstrom")=="used","buff gone before the cast is reported")
  tick(1); stacks(5); tick(.5); cast(421); NAMES[421]="Chain Lightning"; cast(421); stacks(nil); tick(.1)
  check(P.state("maelstrom")==nil,"another spender just lets it fade")
  TotemCrossDB.procs.maelstrom.enabled=false; stacks(5); tick(.5); check(P.state("maelstrom")==nil,"can be turned off")
  TotemCrossDB.procs.maelstrom.enabled=true; TotemCrossDB.procs.maelstrom.burst=false; tick(.5); cast(403); tick(.1)
  check(P.state("maelstrom")==nil,"the effect can be turned off")
  TotemCrossDB.procs.maelstrom.burst=true; W.combat=false; tick(1)
  check(P.state("maelstrom")==nil,"gone when the fight ends")
  local before=#W.containers
  C_Secrets.ShouldSpellAuraBeSecret=secrecy; stacks(nil); tick(1)
  c("widgets"); tick(3); P.try("maelstrom"); P.try("strike"); tick(3); c("widgets"); tick(.5)
  c("test"); tick(9); c("test"); c("unlock"); tick(1); c("lock"); tick(.5)
  TotemCrossDB.procs.strike.x=200; P.apply(); P.reset("strike"); check(TotemCrossDB.procs.strike.x==90,"reset")
  assert(not NS.containerError, NS.containerError)
  check(true,"settings window, test mode and unlock run")
end

-- Fire Nova's rings round the fire totem
do
  local N=NS.nova
  local function cd(active,gcd) W.nova.active,W.nova.gcd=active,gcd or false; fire("SPELL_UPDATE_COOLDOWN") end
  W.combat=false; W.hidden=false; W.nova.known=true; W.slots={[1]={3599,T,55}}; cast(3599); fire("PLAYER_TOTEM_UPDATE",1); cd(false); tick(.5)
  check(not N.showing(),"Fire Nova: no rings out of combat")
  W.combat=true; tick(.3); check(N.showing(),"rings in a fight with a fire totem and the spell ready")
  cd(true,true); tick(.3); check(N.showing(),"the global cooldown does not count")
  cast(408343); tick(.1); check(not N.showing(),"casting it stops them, before the game says so")
  tick(.6); cd(true); tick(.3); check(not N.showing(),"none while it cools")
  W.nova.active=false; tick(.3); check(N.showing(),"back once the cooldown ends, with no event")
  TotemCrossDB.nova.enabled=false; tick(.1); check(not N.showing(),"can be turned off")
  TotemCrossDB.nova.enabled=true; cast(36936); W.slots={}; fire("PLAYER_TOTEM_UPDATE",1); tick(1)
  check(not N.showing(),"none without a fire totem")
  N.try(); tick(.1); check(N.showing(),"Play shows them"); tick(3.5); check(not N.showing(),"and it ends")
  W.nova.known=false; IsPlayerSpell=function() return false end; cast(3599); tick(.3); check(not N.showing(),"none before the spell is learned"); IsPlayerSpell=nil
  W.combat=false; tick(.3)
end

-- Shocks: the circles step out, and a cast strikes the middle
do
  local K=NS.shocks
  local function cd(active,gcd) W.shock.active,W.shock.gcd=active,gcd or false; fire("SPELL_UPDATE_COOLDOWN") end
  W.combat=false; W.shock.known=true; cd(false); tick(.5)
  check(K.state()=="home","shocks: circles stay home out of combat")
  W.combat=true; tick(1); check(K.state()=="out","they step out in a fight with shocks ready")
  cd(true,true); tick(.3); check(K.state()=="out","the global cooldown does not count")
  cast(8042); tick(.1); check(K.state()=="cast","a shock strikes the middle")
  tick(1); cd(true); tick(.3); check(K.state()=="home","home while it cools")
  W.shock.active=false; tick(.5); check(K.state()=="out","out again when the cooldown ends")
  for _,id in ipairs{8050,8056} do cast(id); tick(1.2); tick(.5) end
  TotemCrossDB.shocks.enabled=false; tick(.5); check(K.state()=="home","can be turned off")
  TotemCrossDB.shocks.enabled=true; K.try(); tick(1); W.combat=false; tick(3); check(K.state()=="home","Play ends at home")
  W.combat=true; W.target={}; fire("PLAYER_TARGET_CHANGED")
  local n=0; for _ in pairs(W.target) do n=n+1 end
  check(n==3,"a new target refreshes the three debuff displays")
  NS.debuff.try(); tick(.5); tick(3); check(not NS.debuff.busy(),"debuff rings demo ends")
  assert(NS.debuff.describe():find("display built",1,true), NS.debuff.describe())
  W.combat=false; tick(.5); c("test"); tick(13); c("test"); tick(2); c("debug")
  check(K.state()=="home","test mode runs the shocks and ends at home")
end
