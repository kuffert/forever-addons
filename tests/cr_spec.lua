local function check(c,m) assert(c,"FAIL: "..m); print("ok  "..m) end
local driver for _,f in ipairs(FRAMES) do if f.scripts.OnEvent and not driver then driver=f end end
local function fire(e,...) driver.scripts.OnEvent(driver,e,...) end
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
check(n==17 and CastRingDB.curve==5 and CastRingDB.thickness==38 and CastRingDB.size==240,"sliders save")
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
local burst for _,f in ipairs(FRAMES) do if f.scripts.OnUpdate and not f.scripts.OnEvent then burst=f end end
CastRingDB.variants={["Lightning Shield"]="off",Hearthstone="off"}
begin("Lightning Shield",2); tick(1)
check(shown("spark.tga")>=9+6-1 and shown("glow.tga")==1,"comet, motes and glow during a cast")
W.cast=nil; fire("UNIT_SPELLCAST_SUCCEEDED","player"); check(burst.shown and shown("zap.tga")==12,"lightning burst on success")
for i=1,20 do burst.scripts.OnUpdate(burst,0.05) end check(not burst.shown,"burst ends"); tick(1)
for name,file in pairs({["Chain Heal"]="drop",["Flametongue Weapon"]="spark",["Frostbrand Weapon"]="shard",["Rockbiter Weapon"]="chunk",["Windfury Weapon"]="swirl",["Ghost Wolf"]="spark",Hearthstone="spark"}) do
  begin(name,2); tick(1); W.cast=nil; fire("UNIT_SPELLCAST_SUCCEEDED","player"); check(burst.shown and shown(file..".tga")>0,"burst for "..name)
  for i=1,20 do burst.scripts.OnUpdate(burst,0.05) end tick(1) end
begin("Healing Wave",3); tick(1); W.cast=nil; fire("UNIT_SPELLCAST_INTERRUPTED","player"); check(not burst.shown,"no burst when interrupted"); tick(1)
CastRingDB.comet=false; CastRingDB.motes=false; CastRingDB.charge=false; CastRingDB.burst=false; NS.applySettings(); for _,t in ipairs(TEX) do if t.file and (t.file:match("spark") or t.file:match("glow")) then t.shown=false end end
begin("Lightning Shield",2); tick(1); check(shown("spark.tga")==0 and shown("glow.tga")==0,"all switched off")
W.cast=nil; fire("UNIT_SPELLCAST_SUCCEEDED","player"); check(not burst.shown,"no burst when off"); tick(1)

-- instant spells
for k,v in pairs(NS.DEFAULTS) do CastRingDB[k]=v end NS.applySettings()
for i=1,20 do burst.scripts.OnUpdate(burst,0.05) end tick(1)
local function sendIt(guid,id) fire("UNIT_SPELLCAST_SENT","player","",guid,id) end
local function succeed(guid,id) fire("UNIT_SPELLCAST_SUCCEEDED","player",guid,id) end
local function cleared() for i=1,20 do burst.scripts.OnUpdate(burst,0.05) end tick(1) end
CastRingDB.variants={["Earth Shock"]="off",["Lightning Shield"]="off"}
sendIt("a",8042); succeed("a",8042); tick(.05)
check(NS.anchor.shown and NS.arc==1 and burst.shown,"instant spell flashes full with its burst")
check(shown("chunk.tga")>0 and shown("glow.tga")==0,"only the finishing effects")
cleared(); check(not NS.anchor.shown,"instant gone after flash")
succeed("proc",8042); tick(.05); check(not NS.anchor.shown,"a spell never sent is ignored")
W.cast={"Lightning Bolt",ms(),ms()+2000,403}; sendIt("b",403); fire("UNIT_SPELLCAST_START","player","b",403); tick(.5)
sendIt("c",8042); succeed("c",8042); tick(.05); check(NS.arc<1,"instant during a cast leaves the cast alone")
tick(1.5); W.cast=nil; fire("UNIT_SPELLCAST_STOP","player","b",403); tick(.1); cleared()
succeed("b",403); tick(.05); check(not NS.anchor.shown,"a late success does not replay the cast")
for _,order in ipairs({"success first","channel first"}) do
  sendIt(order,7620); W.chan={"Fishing",ms(),ms()+10000,7620}
  if order=="success first" then succeed(order,7620); fire("UNIT_SPELLCAST_CHANNEL_START","player",nil,7620)
  else fire("UNIT_SPELLCAST_CHANNEL_START","player",nil,7620); succeed(order,7620) end
  tick(1); check(NS.anchor.shown and NS.arc<1 and not burst.shown,"channel is not an instant, "..order)
  W.chan=nil; fire("UNIT_SPELLCAST_CHANNEL_STOP","player"); cleared()
end
sendIt(SEC,8042); succeed(SEC,8042); sendIt("d",SEC); succeed("d",SEC); tick(.05); check(not NS.anchor.shown,"hidden ids ignored")
CastRingDB.instant=false; sendIt("e",8042); succeed("e",8042); tick(.05); check(not NS.anchor.shown,"instants can be switched off")
CastRingDB.instant=true

-- motes
local motes={} for _,t in ipairs(TEX) do motes[#motes+1]=t end
local function reach()
  for _,t in ipairs(TEX) do if t.shown and t.rot and t.w==math.max(6,CastRingDB.size*0.13) and t.x then return math.sqrt(t.x*t.x+t.y*t.y), t.rot end end
end
W.cast={"Lightning Shield",ms(),ms()+2000,403}; fire("UNIT_SPELLCAST_START","player","f",403)
local r0=reach(); tick(1); local r1=reach(); tick(.9); local r2=reach()
check(r0>r1+20 and r1>r2+20,"motes spiral in ("..math.floor(r0)..", "..math.floor(r1)..", "..math.floor(r2)..")")
W.cast=nil; succeed("f",403); cleared()
W.chan={"Fishing",ms(),ms()+10000,7620}; fire("UNIT_SPELLCAST_CHANNEL_START","player",nil,7620)
local function turn() local _,a=reach(); tick(.5); local _,b=reach(); return (b-a)%(2*math.pi) end
local s1=turn(); tick(6); local s2=turn(); local r=reach()
check(math.abs(s1-s2)<1e-6 and r<CastRingDB.size/2+12,"channel motes circle steadily")
W.chan=nil; fire("UNIT_SPELLCAST_CHANNEL_STOP","player"); cleared()

-- swing arc
for k,v in pairs(NS.DEFAULTS) do CastRingDB[k]=v end NS.applySettings(); NS.hideDefaults()
check(SwingTimerMainHandFrame.alpha==0 and ERB_SwingTimerFrame.parent~=UIParent,"other swing timers hidden")
local sw for _,f in ipairs(FRAMES) do if f.scripts.OnEvent and f.scripts.OnUpdate and f~=driver then sw=f end end
local arc=NS.swing.anchor
local function swingEvent(d,k) sw.scripts.OnEvent(sw,"PLAYER_SWING",d,k) end
local function run(s) for i=1,math.floor(s/0.05+0.5) do T=T+0.05; sw.scripts.OnUpdate(sw,0.05) end end
W.combat=true; swingEvent(2,0); run(1); check(arc.shown and math.abs(NS.swing.fill-0.5)<0.03,"arc half filled half way through the swing")
swingEvent(2,1); check(math.abs(NS.swing.fill-0.5)<0.03,"off hand does not restart it")
run(3); check(NS.swing.fill==1 and arc.shown and arc.alpha==1,"stays full in combat")
W.combat=false; run(2); check(not arc.shown,"fades out of combat")
swingEvent(SEC,0); swingEvent(2,SEC); swingEvent(0,0); check(not arc.shown,"hidden or empty swings ignored")
CastRingDB.swing=false; NS.applySettings(); NS.hideDefaults(); swingEvent(2,0); run(.5)
check(not arc.shown and SwingTimerMainHandFrame.alpha==1 and ERB_SwingTimerFrame.parent==UIParent,"switched off: nothing drawn, other timers back")
CastRingDB.swing=true; NS.applySettings()
SlashCmdList.CASTRING(""); run(.5); check(arc.shown,"preview shows the arc"); SlashCmdList.CASTRING(""); check(not arc.shown,"closing the window ends it")

-- specials
for k,v in pairs(NS.DEFAULTS) do CastRingDB[k]=v end NS.applySettings(); cleared()
for _,spec in ipairs(NS.specials.list) do
  if spec.preview then
    local name,len=spec.preview[1],spec.preview[2] or 1
    if spec.group then NS.specials.pick(spec.group,spec.id) end
    check(NS.specials.find(name)==spec,"variant "..spec.id.." can be picked")
    NS.try(name,len); tick(len+(spec.lasts or 0.35)); cleared()
    check(not spec.broken and #NS.specials.drawn==0,"special "..spec.id.." runs a whole cast and cleans up")
    NS.try(name,len); tick(len/2); NS.finish("interrupted"); tick(1); NS.instant(name); tick(1)
    check(not spec.broken,"special "..spec.id.." survives an interrupt and an instant")
  end
end
CastRingDB.variants=nil
local function near(a,b) return math.abs(a[1]-b[1])<0.02 and math.abs(a[2]-b[2])<0.02 and math.abs(a[3]-b[3])<0.02 end
local white={1,1,1}
local function farthest() local m=0 for _,s in ipairs(NS.specials.drawn) do m=math.max(m,math.sqrt(s[2]^2+s[3]^2)) end return m end
local function colours() local seen,n={},0 for _,s in ipairs(NS.specials.drawn) do if s[1]=="glow.tga" then local k=s[5]..","..s[6]..","..s[7] if not seen[k] then seen[k]=true n=n+1 end end end return n end
NS.try("Call of the Ancestors",3); tick(0.1)
check(farthest()>CastRingDB.size*1.8 and colours()==4,"four wisps of different colours start far off")
check(shown("spark.tga")<=9+40 and not near(NS.shownColor,NS.OTHER_COLOR),"no gold ring")
local function planted() local n=0 for _,s in ipairs(NS.specials.drawn) do
  if s[1]=="flame.tga" or s[1]=="drop.tga" or s[1]=="wind.tga" or s[1]=="rock.tga" then n=n+1 end end return n end
local function top() local m=0 for _,s in ipairs(NS.specials.drawn) do if s[1]=="glow.tga" then m=math.max(m,s[3]) end end return m end
local seen,last={},nil
for i=1,48 do tick(0.05) local c=planted() if c~=last then seen[#seen+1]=c last=c end end
check(table.concat(seen," ")=="0 1 2 3","totem markers are planted one at a time")
check(not near(NS.shownColor,white),"ring not white before the last lands")
tick(0.35); check(planted()==4 and near(NS.shownColor,white),"ring turns white as the last lands")
tick(0.45); check(top()>CastRingDB.size*2.5,"all four erupt into columns")
check(not burst.shown,"no standard burst with them")
tick(0.5); check(NS.anchor.shown,"the eruption outlasts the usual flash"); tick(0.6); check(not NS.anchor.shown and #NS.specials.drawn==0,"then cleans up")
cleared()
local function count(file) local n=0 for _,s in ipairs(NS.specials.drawn) do if s[1]==file then n=n+1 end end return n end
local function highest() local m=0 for _,s in ipairs(NS.specials.drawn) do if s[1]=="streak.tga" then m=math.max(m,s[3]) end end return m end
NS.try("Lightning Bolt",3); tick(1.5); check(count("streak.tga")>3 and highest()<CastRingDB.size*2,"static crackles during Lightning Bolt")
tick(1.55); check(highest()>CastRingDB.size*3.5,"the bolt comes down from far above"); check(not burst.shown,"no standard burst with it")
tick(0.45); check(NS.anchor.shown,"the strike outlasts the usual flash"); tick(0.3); check(not NS.anchor.shown and #NS.specials.drawn==0,"then cleans up")
NS.instant("Lightning Bolt"); tick(0.05); check(highest()>CastRingDB.size*3.5 and not burst.shown,"an instant bolt strikes at once"); tick(1); cleared()
local function nodes() return count("spark.tga") end
CastRingDB.variants={["Chain Lightning"]="shaman-chain-lightning"}
NS.try("Chain Lightning",3); tick(0.5); local a=nodes(); tick(0.8); local b=nodes(); tick(0.8); local c=nodes(); tick(0.8); local d=nodes()
check(a==1 and b==2 and c==3 and d==3,"three links light one at a time ("..a..b..c..d..")")
tick(0.15); local first=nodes(); tick(0.2); local second=nodes(); tick(0.15); check(first==1 and second==2 and nodes()==3,"the bolt hops node to node")
tick(1); cleared()
local function xs() local lo,hi=0,0 for _,s in ipairs(NS.specials.drawn) do lo=math.min(lo,s[2]) hi=math.max(hi,s[2]) end return lo,hi end
sendIt("s",17364); SPELLNAMES[17364]="Stormstrike"; succeed("s",17364); tick(0.05)
local lo,hi=xs(); check(lo<-CastRingDB.size*2.5 and hi>CastRingDB.size*2.5 and not burst.shown,"Stormstrike's orbs start far to each side")
tick(0.2); check(count("streak.tga")>10 and count("shock.tga")>0,"they collide")
tick(0.3); check(NS.anchor.shown,"the clash outlasts the usual flash"); tick(0.3); check(not NS.anchor.shown and #NS.specials.drawn==0,"then cleans up")
NS.try("Stormstrike"); check(NS.arc==1,"/cr try plays an instant special as an instant"); tick(1)
CastRingDB.finishFlash=false; NS.instant("Stormstrike"); check(#NS.specials.drawn==0,"no frozen strike with the finish flash off"); tick(1); CastRingDB.finishFlash=true
cleared()
local function widest(file) local m=0 for _,s in ipairs(NS.specials.drawn) do if s[1]==file then m=math.max(m,s[4]) end end return m end
for _,heal in ipairs({{"Healing Wave",3},{"Lesser Healing Wave",1.5}}) do
  local name,len=heal[1],heal[2]
  NS.try(name,len); tick(len*0.7); local high=widest("swell2.tga")+widest("swell3.tga"); tick(len*0.25); local drawn=widest("swell2.tga")+widest("swell3.tga")
  check(high>0 and drawn<high,name.." draws its swell in before it lands")
  tick(len*0.05+0.4); check(widest("front.tga")>CastRingDB.size*2 and not burst.shown,name.." pushes a front outward"); tick(1); cleared()
  NS.instant(name); tick(0.05); check(widest("front.tga")>0,name.." bursts when instant"); tick(1); cleared()
end
SPELLNAMES[36936]="Totemic Call"
check(NS.specials.find("Totemic Call").variant=="Reel In","Totemic Call reels in by default")
sendIt("tc",36936); succeed("tc",36936); tick(0.1); check(count("streak.tga")>3 and count("totem.tga")==0 and not burst.shown,"the lines go out first")
local function reach() local m=0 for _,s in ipairs(NS.specials.drawn) do if s[1]=="totem.tga" then m=math.max(m,math.abs(s[2])) end end return m end
tick(0.2); local far=reach(); tick(0.35); check(far>CastRingDB.size*2 and reach()<CastRingDB.size*1.7 and count("totem.tga")==4,"the totems are hauled in")
tick(1); check(not NS.anchor.shown and #NS.specials.drawn==0,"Reel In cleans up")
CastRingDB.variants={["Totemic Call"]="shaman-spirit-step"}
NS.instant("Totemic Call"); tick(0.05); check(count("totem.tga")==4 and reach()>CastRingDB.size,"Spirit Step's ghosts stand far off")
tick(0.35); check(count("totem.tga")==0 and count("swirl.tga")==4,"they go round as wisps")
tick(0.4); check(count("totem.tga")==8 and reach()<CastRingDB.size*1.3,"and step out beside the ring")
tick(1); check(#NS.specials.drawn==0,"Spirit Step cleans up")
CastRingDB.variants=nil
NS.try("Chain Heal",2); tick(0.5); check(#NS.specials.drawn==0,"other spells are untouched")
NS.finish("quiet"); tick(1)
CastRingDB.specials=false; NS.try("Call of the Elements",3); tick(0.5); check(#NS.specials.drawn==0,"specials can be switched off"); NS.finish("quiet"); tick(1); CastRingDB.specials=true
SlashCmdList.CASTRING("try Call of the Spirits"); tick(0.5); check(#NS.specials.drawn>0,"/cr try plays a special"); NS.finish("quiet"); tick(1)
ns_special_count=#NS.specials.list
NS.specials.list[#NS.specials.list+1]={id="faulty",names={Faulty=true},update=function() error("boom") end}
NS.try("Faulty",2); tick(0.5); check(NS.anchor.shown and NS.specials.list[#NS.specials.list].broken,"a faulty special is dropped and the cast carries on")
NS.finish("quiet"); tick(1)

-- the shocks
CastRingDB.variants=nil
for _,shock in ipairs({{"Earth Shock","Fault Line","chunk.tga",0.95},{"Flame Shock","Flash Burn","flame.tga",1.3},{"Frost Shock","Flash Freeze","shard.tga",1.1}}) do
  local name,variant,piece,lasts=shock[1],shock[2],shock[3],shock[4]
  check(NS.specials.find(name).variant==variant,name.." has "..variant)
  NS.instant(name); tick(0.05); check(count(piece)>0 and not burst.shown,variant.." plays at once, without the standard burst")
  tick(lasts); check(not NS.anchor.shown and #NS.specials.drawn==0,variant.." cleans up")
end
NS.instant("Flame Shock"); tick(0.6); check(count("spark.tga")>0 and count("flame.tga")==0,"Flash Burn sizzles on after the blast"); tick(1)

-- icons
local icons={}
for _,spec in ipairs(NS.specials.list) do
  if spec.preview then
    local symbol=spec.look and spec.look.symbol
    check(symbol and not icons[symbol],"special "..spec.id.." has an icon of its own")
    icons[symbol or ""]=true
  end
end

-- Lightning Shield: the cage
CastRingDB.variants=nil
do
  local function drawn(file) local n=0 for _,d in ipairs(NS.specials.drawn) do if d[1]:find(file,1,true) then n=n+1 end end return n end
  NS.instant("Lightning Shield")
  check(NS.specials.find("Lightning Shield").look.symbol=="stormshield.tga","the shield has its own icon")
  tick(0.05); local early=drawn("streak"); tick(0.5); local built=drawn("streak")
  check(built>early and built>=60,"the cage wires itself up ("..early..", "..built..")")
  local most=0; for i=1,20 do tick(0.05) most=math.max(most,#NS.specials.drawn) end
  check(most<200,"the cage stays under the sprite limit ("..most..")")
  tick(1); check(#NS.specials.drawn==0,"the cage is gone afterwards")
end

-- Overload: grows as it casts, stays within the sprite limit, settles the ring
CastRingDB.variants=nil
local function ringAt() return NS.ring.x,NS.ring.y end
local function widest() local m=0; for _,s in ipairs(NS.specials.drawn) do m=math.max(m,math.abs(s[2])) end return m end
NS.try("Chain Lightning",2); tick(0.3); local early=widest(); tick(1.3); check(widest()>early,"overload swells as it charges")
local most=0; for i=1,40 do tick(0.05); most=math.max(most,#NS.specials.drawn) end
check(most<200,"overload stays under the sprite limit ("..most..")")
NS.try("Chain Lightning",2); tick(1.5); NS.finish("interrupted")
local x,y=ringAt(); check(x==0 and y==0,"an interrupted overload puts the ring back")
tick(2)

-- the specials page and variants
CastRingDB.variants=nil; NS.try("Faulty",1); NS.finish("quiet"); tick(1)
check(NS.specials.find("Chain Lightning").variant=="Overload","the first variant is the default")
NS.openOptions(); if not NS.isPreviewing() then NS.openOptions() end
local function button(label,nth) local n=0 for _,f in ipairs(FRAMES) do if f.kind=="Button" and f.text==label then n=n+1; if n==(nth or 1) then return f end end end end
local function click(f) f.scripts.OnClick(f) end
click(button("Specials"))
click(button("Forked Storm"))
check(CastRingDB.variants["Chain Lightning"]=="shaman-forked-storm" and button("Forked Storm").enabled==false and button("Three Links").enabled,"a variant button picks and is marked")
local function looping(name) for i=1,200 do tick(0.05) for _,f in ipairs(FONTS) do if f.text and f.text~=name and SPELLS[f.text] then return false end end end return true end
SPELLS={["Lightning Bolt"]=true,["Healing Wave"]=true,["Lesser Healing Wave"]=true,["Ghost Wolf"]=true,["Stormstrike"]=true,["Call of the Elements"]=true,["Hearthstone"]=true}
for _,f in ipairs(FONTS) do if SPELLS[f.text] then f.text="" end end
check(looping("Chain Lightning"),"the specials page loops only that spell")
click(button("Off",3)); check(NS.specials.find("Chain Lightning")==nil,"off gives the standard look")
click(button("Cast ring")); check(not looping("Chain Lightning"),"other pages cycle everything again")
click(button("Reset to defaults")); check(NS.specials.find("Chain Lightning").variant=="Overload","reset restores the default variants")
NS.openOptions(); tick(2)

-- special sounds
NS.openOptions() if NS.isPreviewing() then NS.openOptions() end
tick(2); SOUNDS={}
local function last() local s=SOUNDS[#SOUNDS] return s and s[1]:match("([%w_]+)%.mp3$") end
NS.instant("Stormstrike"); check(last()=="stormstrike_anvil" and SOUNDS[1][2]=="SFX","Stormstrike plays its first sound on the effects channel"); tick(1.5)
for _,spec in ipairs(NS.specials.list) do for _,sound in ipairs(spec.sounds or {}) do
  NS.specials.pickSound(spec.id,sound.id); CastRingDB.variants={[spec.group]=spec.id}; SOUNDS={}; NS.instant(spec.preview[1]); tick(1.5)
  check(#SOUNDS==1 and SOUNDS[1][1]:find(sound.file,1,true),"sound "..sound.file.." can be picked")
end end
CastRingDB.variants,CastRingDB.sounds=nil,nil
SOUNDS={}; NS.specials.pickSound("shaman-stormstrike","off"); NS.instant("Stormstrike"); tick(1); check(#SOUNDS==0,"a sound can be off")
CastRingDB.sounds=nil; CastRingDB.specialSounds=false; NS.instant("Stormstrike"); tick(1); check(#SOUNDS==0,"all special sounds can be switched off")
CastRingDB.specialSounds=true; CastRingDB.finishFlash=false; NS.instant("Stormstrike"); tick(1); check(#SOUNDS==0,"no sound without the finish effect"); CastRingDB.finishFlash=true
NS.openOptions(); click(button("Specials")); SOUNDS={}
click(button("Thunderclap")); check(last()=="stormstrike_thunder" and button("Thunderclap").enabled==false and button("Anvil Strike").enabled,"a sound button picks, marks and plays")
SOUNDS={}; tick(5); check(#SOUNDS==0,"the looping preview is silent")
click(button("Charged Sigil")); check(last()=="stormbrand_sigil" and NS.specials.chosen("Stormstrike").id=="shaman-stormstrike","the other variant's sound can be heard without switching to it")
click(button("Storm Brand")); check(last()=="stormbrand_sigil","a variant button plays its sound")
click(button("Reset to defaults")); check(not CastRingDB.sounds,"reset restores the default sounds")
NS.openOptions(); tick(2)

-- Hearthstrings: its own ring, a sound through the cast, and a look when interrupted
do
  CastRingDB.variants,CastRingDB.sounds,CastRingDB.specials=nil,nil,true
  for k,v in pairs(NS.DEFAULTS) do CastRingDB[k]=v end NS.applySettings()
  local function drawn(file) local n=0 for _,s in ipairs(NS.specials.drawn) do if s[1]==file then n=n+1 end end return n end
  local function hearth() begin("Hearthstone",10) end
  local function interrupt() W.cast=nil; fire("UNIT_SPELLCAST_INTERRUPTED","player") end
  SOUNDS,STOPPED={},{}
  hearth(); check(#SOUNDS==1 and SOUNDS[1][1]:find("hearthsong_cast") and SOUNDS[1][2]=="SFX","Hearthstone's song starts with the cast")
  local most=0 for i=1,190 do tick(0.05); most=math.max(most,#NS.specials.drawn) end
  check(drawn("cord.tga")==3*56 and drawn("note1.tga")+drawn("note2.tga")==10,"three whole strings and ten notes")
  check(drawn("tongue.tga")>20 and drawn("log.tga")==3 and most<400,"a fire, within the sprite limit ("..most..")")
  W.cast=nil; fire("UNIT_SPELLCAST_SUCCEEDED","player"); tick(0.2)
  check(#SOUNDS==2 and SOUNDS[2][1]:find("hearthsong_home") and #STOPPED==0,"landing adds its chord and lets the song ring out")
  check(drawn("shock.tga")>=3,"the strings blow out as rings"); tick(1.5)
  check(not NS.anchor.shown and #NS.specials.drawn==0,"and it all goes")
  SOUNDS,STOPPED={},{}; hearth(); tick(5); interrupt()
  check(#STOPPED==1 and STOPPED[1]==1,"an interrupt stops the song")
  tick(0.6); check(NS.anchor.shown and drawn("cord.tga")>0,"the broken strings are still falling")
  tick(1); check(not NS.anchor.shown and #NS.specials.drawn==0,"then gone")
  CastRingDB.interruptFlash=false; hearth(); tick(2); interrupt(); tick(0.2); check(#NS.specials.drawn==0,"no broken look with the interrupt flash off")
  CastRingDB.interruptFlash=true; tick(1)
  SOUNDS,STOPPED={},{}; hearth(); tick(1); begin("Healing Wave",3); check(#STOPPED==1,"a new cast cuts the song off")
  tick(4); W.cast=nil; fire("UNIT_SPELLCAST_STOP","player"); tick(1)
  SOUNDS={}; CastRingDB.specialSounds=false; hearth(); tick(1); check(#SOUNDS==0,"silent with special sounds off"); interrupt(); tick(2)
  CastRingDB.specialSounds=true; NS.openOptions(); if not NS.isPreviewing() then NS.openOptions() end
  SOUNDS={}; NS.focusPreview({"Hearthstone",10}); tick(12); check(#SOUNDS==0,"the settings window's loop is silent")
  local function find(label) for _,f in ipairs(FRAMES) do if f.kind=="Button" and f.text==label then return f end end end
  SOUNDS,STOPPED={},{}; find("Harp").scripts.OnClick(find("Harp")); check(#SOUNDS==1 and SOUNDS[1][1]:find("hearthsong_cast"),"the sound button plays the whole song")
  find("Harp").scripts.OnClick(find("Harp")); check(#STOPPED==1,"clicking again does not stack it")
  NS.openOptions(); check(#STOPPED==2,"closing the window stops it"); tick(2)
  NS.try("Healing Wave",2); tick(0.1); NS.finish("quiet"); tick(1)
end

-- one colour for the progress ring
do
  CastRingDB.variants,CastRingDB.specials=nil,true
  local function is(c,r,g,b) return math.abs(c[1]-r)<1e-6 and math.abs(c[2]-g)<1e-6 and math.abs(c[3]-b)<1e-6 end
  local storm=NS.THEMES.lightning.color
  NS.try("Healing Wave",2); tick(0.2); local own=NS.shownColor; local core=NS.shownCore; NS.finish("quiet"); tick(1)
  check(not CastRingDB.ringFixed and not is(own,1,1,1),"off by default: the ring takes the spell's colour")
  CastRingDB.ringFixed=true
  NS.try("Healing Wave",2); tick(0.2); check(is(NS.shownColor,1,1,1),"white ring")
  check(is(NS.shownCore,core[1],core[2],core[3]),"the middle keeps the spell's colour")
  CastRingDB.ringTint="gold"; NS.applySettings(); check(is(NS.shownColor,1,0.8,0.2),"a change to gold shows at once")
  NS.finish("done"); tick(0.3); check(NS.shownColor[2]>=0.8 and NS.shownColor[3]>=0.2,"the landing brightens from gold")
  tick(1)
  NS.try("Chain Lightning",2); tick(1.9); check(is(NS.shownColor,1,0.8,0.2),"a special recolouring the ring leaves the fill gold")
  NS.finish("interrupted"); NS.applySettings(); check(is(NS.shownColor,1,0.15,0.1),"interrupted is still red"); tick(1)
  NS.instant("Stormstrike"); check(is(NS.shownColor,1,0.8,0.2),"instant flashes are gold too"); tick(1.5)
  SlashCmdList.CASTRING("")
  local function button(label) for _,f in ipairs(FRAMES) do if f.kind=="Button" and f.text==label then return f end end end
  check(button("Gold").enabled==false and button("White").enabled,"the chosen colour is marked")
  button("White").scripts.OnClick(button("White")); check(CastRingDB.ringTint=="white" and button("White").enabled==false,"a colour button picks")
  button("Reset to defaults").scripts.OnClick(button("Reset to defaults"))
  check(CastRingDB.ringFixed==false and CastRingDB.ringTint=="white" and not button("White").enabled and not button("Gold").enabled,"reset turns it off and greys the colours")
  SlashCmdList.CASTRING(""); tick(1)
end
