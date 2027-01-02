NS={}; T=100; SEC=setmetatable({}, {__lt=function() error("compared secret") end, __le=function() error("compared secret") end})
W={slots={}, hidden=false, pos={0,0}, auras={}, combat=false, empty={}, containers={}, bars={}, barFrames={}}
FRAMES={}
local function obj(extra)
  local o={shown=true, scripts={}}
  return setmetatable(o,{__index=function(_,k)
    if k=="Hide" then return function(s) local was=s.shown; s.shown=false; if was and s.scripts.OnHide then s.scripts.OnHide(s) end end end
    if k=="Show" then return function(s) local was=s.shown; s.shown=true; if not was and s.scripts.OnShow then s.scripts.OnShow(s) end end end
    if k=="SetShown" then return function(s,v) s.shown=v and true or false end end
    if k=="IsShown" then return function(s) return s.shown end end
    if k=="SetScript" then return function(s,n,f) s.scripts[n]=f end end
    if k=="SetAlpha" then return function(s,v) s.alpha=v end end
    if k=="SetIgnoreParentAlpha" then return function(s,v) s.solo=v end end
    if k=="CreateMaskTexture" or k=="GetStatusBarTexture" then return function() return obj() end end
    if k=="SetApplicationBar" then return function(s,bar,o) W.bars[#W.bars+1]=o.maxApplications; W.barFrames[#W.bars]=bar end end
    if k=="alpha" then return nil end
    if k=="GetFrameLevel" then return function() return 1 end end
    if k=="CreateMaskTexture" or k=="CreateAnimationGroup" or k=="CreateAnimation" or k=="GetStatusBarTexture" then return function() return obj() end end
    if k=="CreateTexture" or k=="CreateFontString" or k=="CreateLine" then return function() return obj() end end
    if k=="state" or k=="full" or k=="half" or k=="spotMoves" then return nil end
    return function() end end})
end
function CreateFrame(kind,name,parent,tpl)
  local f=obj(); FRAMES[#FRAMES+1]=f
  if kind=="AuraContainer" then W.containers[#W.containers+1]=f
    f.SetUnit=function(s,u) s.unit=u end; f.UpdateAllAuras=function(s) if s.unit=="target" then W.target[s]=(W.target[s] or 0)+1 end end
    f.AddAuraSlot=function(s,key,filter,o) assert(filter=="HELPFUL" or filter=="HARMFUL|PLAYER"); s.ids=o.candidateFilters.includeSpellIDs; o.initializeFrame(obj()) end end
  return f
end
UIParent=obj(); SlashCmdList={}; math.rad=math.rad
function GetTime() return T end
function issecretvalue(v) return v==SEC end

function wipe(t) for k in pairs(t) do t[k]=nil end end
function InCombatLockdown() return W.combat end
function UnitClass() return "x","SHAMAN" end
function UnitPosition() if not W.pos then return nil end return W.pos[1],W.pos[2],0,1 end
NAMES={[8075]="Strength of Earth Totem",[3599]="Searing Totem",[5394]="Healing Stream Totem",[36936]="Totemic Recall",[8227]="Flametongue Totem",[8512]="Windfury Totem",[66842]="Call of the Elements"}
NAMES[17364]="Stormstrike"
W.ss={known=true, active=false, gcd=false}
W.nova={known=false, active=false, gcd=false}; NAMES[408343]="Fire Nova"
W.shock={known=false, active=false, gcd=false}; NAMES[8042]="Earth Shock"; NAMES[8050]="Flame Shock"; NAMES[8056]="Frost Shock"
W.target={}
C_Spell={GetSpellName=function(id) return NAMES[id] end, GetSpellDescription=function() return "" end,
  GetSpellInfo=function(n) if n=="Earth Shock" and W.shock.known then return {spellID=8042} end if n=="Fire Nova" and W.nova.known then return {spellID=408343} end if n=="Stormstrike" and W.ss.known then return {spellID=17364} end end,
  GetSpellCooldown=function(id) local s=id==408343 and W.nova or id==8042 and W.shock or W.ss return {isActive=s.active, isOnGCD=s.gcd} end,
  GetSpellCooldownDuration=function() return {} end}
C_Secrets={ShouldSpellAuraBeSecret=function() return W.combat end}
C_UnitAuras={GetPlayerAuraBySpellID=function(id) return W.auras[id] end}
C_AddOns={IsAddOnLoaded=function() return true end}
function GetTotemInfo(s) if W.hidden then return SEC,SEC,SEC,SEC,SEC,SEC,SEC end
  local t=W.slots[s]; if not t then return false,"",0,0,0,1,0 end return true,"n",t[2],t[3],0,1,t[1] end
function GetTotemDuration(s) return {IsZero=function() return W.empty[s]==true end} end
Enum={ItemEnchantType={Imbue=2,Temporary=1}, WeaponSlot={MainHand=0}}
W.imbue=nil
C_Item={GetWeaponEnchantInfo=function() if W.imbueHidden then return SEC end if not W.imbue then return {} end
  return {{hasEnchant=true,enchantType=1,enchantID=283},{hasEnchant=true,enchantType=2,enchantID=W.imbue}} end}
NAMES[8024]="Flametongue Weapon"; NAMES[8017]="Rockbiter Weapon"

function IsInGroup() return W.group==true end
function UnitExists(u) return u=="pet" and W.pet==true end
C_CombatText={SetActiveUnit=function(u) W.textUnit=u end}
NAMES[8232]="Windfury Weapon"
W.form=0
function GetShapeshiftForm() return W.form end
function GetShapeshiftFormID() return nil end
function UnitIsDeadOrGhost() return false end
