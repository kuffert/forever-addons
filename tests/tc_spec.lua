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
check(state(1)=="empty" and state(2)=="empty", "starts empty")
-- Searing: no buff, range by distance
cast(3599); W.slots[1]={3599,T,55}; tick(1); check(state(1)=="full","searing in range")
W.pos={25,0}; tick(.3); check(state(1)=="empty","searing out of range (20 yd)")
W.pos=nil; tick(.3); check(state(1)=="half","position unavailable -> half")
W.pos={0,0}; W.slots[1]=nil; fire("PLAYER_TOTEM_UPDATE",1); tick(.3); check(state(1)=="empty","destroyed totem clears")
-- buff totem out of combat
cast(8075); W.slots[2]={8075,T,300}; W.auras[8076]={}; tick(1); check(state(2)=="full","buff up -> full")
W.auras[8076]=nil; tick(1); check(state(2)=="empty","buff lost -> empty even though near")
-- combat: buffs and totem info hidden
W.combat=true; W.hidden=true; tick(.3); W.pos={0,0}; check(state(2)=="full","combat with position: by distance"); W.pos=nil; tick(.3)
local function totems() local r={} for _,f in ipairs(W.containers) do if not f.ids[324] then r[#r+1]=f end end return r end
check(state(2)=="empty" and #totems()==1 and totems()[1].shown, "combat: aura display over empty dot")
check(totems()[1].ids[8076], "display watches the buff")
W.pos={0,0}; cast(3599); tick(.3); check(state(1)=="full","combat: searing from own cast"); W.pos=nil; tick(.3)
W.empty[1]=true; T=T+1; fire("PLAYER_TOTEM_UPDATE",1); tick(.3); check(state(1)=="empty","combat: emptied slot clears"); W.empty[1]=nil
cast(36936); tick(.3); check(state(2)=="empty" and not totems()[1].shown,"recall clears all and hides display")
-- Call spells are learned out of combat and replayed in combat
W.combat=false; W.hidden=false; W.slots={[1]={3599,T,55},[3]={5394,T,300}}
cast(66842); W.slots[1][2]=T; W.slots[3][2]=T; tick(1)
check(TotemCrossDB.calls["Call of the Elements"][3]==5394,"call learned")
W.pos={0,0}; cast(36936); W.slots={}; W.combat=true; W.hidden=true; cast(66842); tick(1)
check(state(1)=="full","call replayed in combat")
tick(60); check(state(1)=="empty","expires on time")
fire("PLAYER_DEAD"); tick(.3); check(state(3)=="empty","death clears")
W.combat=false; W.hidden=false
local c=SlashCmdList.TOTEMCROSS
c("test"); tick(.3); check(true,"test mode runs"); c("test")
for _,a in ipairs{"unlock","lock","scale 150","scale 9","reset","debug",""} do c(a) end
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
NAMES[99999]="Lightning Shield"; cast(99999); W.auras={[99999]={applications=2}}; tick(.5); check(shield()==2,"unfamiliar rank learned from cast")
c("test"); tick(8); check(true,"test mode with shield"); c("test"); c("debug")
assert(not NS.containerError, NS.containerError)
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
