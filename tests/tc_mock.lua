NS={}; T=100; SEC=setmetatable({}, {__lt=function() error("compared secret") end, __le=function() error("compared secret") end})
W={slots={}, hidden=false, pos={0,0}, auras={}, combat=false, empty={}, containers={}, bars={}}
FRAMES={}
local function obj(extra)
  local o={shown=true, scripts={}}
  return setmetatable(o,{__index=function(_,k)
    if k=="Hide" then return function(s) s.shown=false end end
    if k=="SetShown" then return function(s,v) s.shown=v and true or false end end
    if k=="IsShown" then return function(s) return s.shown end end
    if k=="SetScript" then return function(s,n,f) s.scripts[n]=f end end
    if k=="SetAlpha" then return function(s,v) s.alpha=v end end
    if k=="CreateMaskTexture" or k=="GetStatusBarTexture" then return function() return obj() end end
    if k=="SetApplicationBar" then return function(s,bar,o) W.bars[#W.bars+1]=o.maxApplications end end
    if k=="alpha" then return nil end
    if k=="GetFrameLevel" then return function() return 1 end end
    if k=="CreateTexture" or k=="CreateFontString" then return function() return obj() end end
    if k=="state" or k=="full" or k=="half" then return nil end
    return function() end end})
end
function CreateFrame(kind,name,parent,tpl)
  local f=obj(); FRAMES[#FRAMES+1]=f
  if kind=="AuraContainer" then W.containers[#W.containers+1]=f
    f.AddAuraSlot=function(s,key,filter,o) assert(filter=="HELPFUL"); s.ids=o.candidateFilters.includeSpellIDs; o.initializeFrame(obj()) end end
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
C_Spell={GetSpellName=function(id) return NAMES[id] end, GetSpellDescription=function() return "" end}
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

W.form=0
function GetShapeshiftForm() return W.form end
function GetShapeshiftFormID() return nil end
function UnitIsDeadOrGhost() return false end
