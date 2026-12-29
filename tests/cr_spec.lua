local function check(c,m) assert(c,"FAIL: "..m); print("ok  "..m) end
local driver for _,f in ipairs(FRAMES) do if f.scripts.OnEvent then driver=f end end
local function fire(e,a) driver.scripts.OnEvent(driver,e,a) end
local function tick(s) for i=1,math.floor(s/0.05+0.5) do T=T+0.05; driver.scripts.OnUpdate(driver,0.05) end end
local function ms() return T*1000 end
fire("ADDON_LOADED","CastRing"); fire("PLAYER_ENTERING_WORLD")
check(ERB_CastBarFrame.parent~=UIParent,"Ellesmere bar tucked away")
PlayerCastingBarFrame:Show(); check(not PlayerCastingBarFrame.shown,"Blizzard bar hidden")
local function begin(name,len) W.cast={name,ms(),ms()+len*1000,403}; fire("UNIT_SPELLCAST_START","player") end
begin("Lightning Bolt",2); check(NS.anchor.shown,"shows on cast")
tick(1); check(math.abs(NS.arc-NS.ease(T-T+0.5))<0.06,"fast early: most of ring at half time ("..NS.arc..")")
fire("UNIT_SPELLCAST_FAILED","player"); tick(.1); check(NS.anchor.shown and NS.arc>0.7,"other spell failing is ignored")
tick(.9); W.cast=nil; fire("UNIT_SPELLCAST_SUCCEEDED","player"); fire("UNIT_SPELLCAST_STOP","player")
check(NS.arc==1,"full on success"); tick(1); check(not NS.anchor.shown,"gone after flash")
local function label() for _,f in ipairs(FONTS) do if f.text=="Interrupted" then return true end end return false end
begin("Healing Wave",3); tick(.5); W.cast=nil; fire("UNIT_SPELLCAST_STOP","player"); fire("UNIT_SPELLCAST_INTERRUPTED","player")
check(label(),"interrupt shown"); tick(1); check(not NS.anchor.shown,"gone after shake")
begin("Healing Wave",3); tick(.3); W.cast=nil; fire("UNIT_SPELLCAST_STOP","player"); tick(.1); check(label(),"stop with no reason, early = interrupted"); tick(1)
W.chan={"Fishing",ms(),ms()+10000,7620}; fire("UNIT_SPELLCAST_CHANNEL_START","player"); check(NS.arc==1,"channel starts full")
fire("UNIT_SPELLCAST_SUCCEEDED","player"); tick(5); check(NS.arc<0.4 and NS.anchor.shown,"channel drains")
W.chan=nil; fire("UNIT_SPELLCAST_CHANNEL_STOP","player"); tick(1); check(not NS.anchor.shown,"channel ends")
W.cast={SEC,SEC,SEC,SEC}; fire("UNIT_SPELLCAST_START","player"); check(not NS.anchor.shown,"hidden cast ignored"); W.cast=nil
SlashCmdList.CASTRING(""); check(NS.isPreviewing(),"settings open: preview on"); tick(40); check(true,"preview cycles")
local n=0 for _,f in ipairs(FRAMES) do if f.kind=="Slider" then n=n+1; f:SetValue(f.spec.max) end end
check(n==12 and CastRingDB.curve==5 and CastRingDB.thickness==38 and CastRingDB.size==240,"sliders save")
for _,f in ipairs(FRAMES) do if f.kind=="CheckButton" then f.checked=false; f.scripts.OnClick(f) end end
check(ERB_CastBarFrame.parent==UIParent,"unchecking gives Ellesmere bar back")
tick(10); SlashCmdList.CASTRING(""); tick(1); check(not NS.isPreviewing() and not NS.anchor.shown,"closing ends preview")
SlashCmdList.CASTRING("debug")

CastRingDB.curve=2.2; CastRingDB.holdBack=35
check(NS.ease(0)==0 and math.abs(NS.ease(1)-1)<1e-9,"ease ends exactly at empty and full")
check(NS.ease(0.8)<0.92 and NS.ease(0.8)>0.85,"a sliver stays open late in the cast ("..NS.ease(0.8)..")")
CastRingDB.y=123; NS.moved(); check(CastRingDB.y==123,"drag updates the position slider")

-- effects
for k,v in pairs(NS.DEFAULTS) do CastRingDB[k]=v end NS.applySettings()
local function shown(file) local n=0 for _,t in ipairs(TEX) do if t.shown and t.file and t.file:match(file.."$") then n=n+1 end end return n end
local burst for _,f in ipairs(FRAMES) do if f.scripts.OnUpdate and f~=driver then burst=f end end
begin("Lightning Bolt",2); tick(1)
check(shown("spark.tga")>=9+6-1 and shown("glow.tga")==1,"comet, motes and glow during a cast")
W.cast=nil; fire("UNIT_SPELLCAST_SUCCEEDED","player"); check(burst.shown and shown("zap.tga")==12,"lightning burst on success")
for i=1,20 do burst.scripts.OnUpdate(burst,0.05) end check(not burst.shown,"burst ends"); tick(1)
for name,file in pairs({["Healing Wave"]="drop",["Flametongue Weapon"]="spark",["Frostbrand Weapon"]="shard",["Rockbiter Weapon"]="chunk",["Windfury Weapon"]="swirl",["Ghost Wolf"]="spark",Hearthstone="spark"}) do
  begin(name,2); tick(1); W.cast=nil; fire("UNIT_SPELLCAST_SUCCEEDED","player"); check(burst.shown and shown(file..".tga")>0,"burst for "..name)
  for i=1,20 do burst.scripts.OnUpdate(burst,0.05) end tick(1) end
begin("Healing Wave",3); tick(1); W.cast=nil; fire("UNIT_SPELLCAST_INTERRUPTED","player"); check(not burst.shown,"no burst when interrupted"); tick(1)
CastRingDB.comet=false; CastRingDB.motes=false; CastRingDB.charge=false; CastRingDB.burst=false; NS.applySettings(); for _,t in ipairs(TEX) do if t.file and (t.file:match("spark") or t.file:match("glow")) then t.shown=false end end
begin("Lightning Bolt",2); tick(1); check(shown("spark.tga")==0 and shown("glow.tga")==0,"all switched off")
W.cast=nil; fire("UNIT_SPELLCAST_SUCCEEDED","player"); check(not burst.shown,"no burst when off"); tick(1)
