fire("ADDON_LOADED","SpiritSight"); fire("PLAYER_ENTERING_WORLD")
local function check(c,m) assert(c,"FAIL: "..m); print("ok  "..m) end
tick(1); check(not OVERLAY().shown, "hidden out of form")
NOW.form=1; tick(0.3); check(OVERLAY().shown, "starts fading in")
tick(1); local full=TEXTURES[1].a; check(math.abs(full-0.48)<1e-6, "default veil alpha 0.48")
check(math.abs(TEXTURES[2].a-0.45)<1e-6, "default corner alpha 0.45")
NOW.form=0; tick(0.4); check(TEXTURES[1].a<full and TEXTURES[1].a>0, "mid fade out")
local mid=TEXTURES[1].a; NOW.form=1; tick(0.25); check(TEXTURES[1].a>=mid, "recast reverses from current level")
tick(1); NOW.form=0; tick(1); check(not OVERLAY().shown, "fully faded out")
NOW.formID=16; tick(1); check(OVERLAY().shown, "form ID 16 alone is detected"); NOW.formID=nil; tick(1)
NOW.form=1; tick(1); NOW.dead=true; tick(1); check(not OVERLAY().shown, "off on death"); NOW.dead=false; NOW.form=0
NOW.secret=true; tick(1); fire("UNIT_SPELLCAST_SUCCEEDED","player","g",2645); tick(1)
check(OVERLAY().shown, "hidden form: cast turns it on"); SlashCmdList.SPIRITSIGHT("debug")
NOW.secret=false; tick(1); check(not OVERLAY().shown, "readable again: turns off")
local cmd=SlashCmdList.SPIRITSIGHT
cmd("test"); tick(1); check(OVERLAY().shown,"test on"); cmd("test"); tick(1); check(not OVERLAY().shown,"test off")
for _,c in ipairs{"clear 0","clear 100","clear 1","strength 100","strength abc","strength 500",""} do cmd(c) end
check(SpiritSightDB.strength==100 and SpiritSightDB.clear==1, "settings saved, bad input rejected")
NOW.class="DRUID"; fire("PLAYER_ENTERING_WORLD"); NOW.form=1; tick(1); check(not OVERLAY().shown,"ignores non-shamans")
