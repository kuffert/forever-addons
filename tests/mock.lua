NOW = {form=0, formID=nil, class="SHAMAN", dead=false, secret=false}
SECRET = setmetatable({}, {__lt=function() error("compared secret") end})
local frames = {}
local function tex() local t={} 
  for _,m in ipairs{"SetAllPoints","SetTexture","SetVertexColor","SetBlendMode"} do t[m]=function() end end
  t.SetTexCoord=function(s,...) s.coord={...} end; t.SetAlpha=function(s,a) s.a=a end; return t end
TEXTURES = {}
function CreateFrame()
  local f={scripts={}, shown=true}
  for _,m in ipairs{"SetFrameStrata","SetFrameLevel","SetAllPoints","RegisterEvent","RegisterUnitEvent"} do f[m]=function() end end
  f.Hide=function(s) s.shown=false end; f.SetShown=function(s,v) s.shown=v end
  f.SetScript=function(s,n,fn) s.scripts[n]=fn end
  f.CreateTexture=function() local t=tex(); TEXTURES[#TEXTURES+1]=t; return t end
  frames[#frames+1]=f; return f
end
UIParent={}; SlashCmdList={}
function GetShapeshiftForm() if NOW.secret then return SECRET end return NOW.form end
function GetShapeshiftFormID() if NOW.secret then return SECRET end return NOW.formID end
function issecretvalue(v) return v==SECRET end
function UnitIsDeadOrGhost() return NOW.dead end
function UnitClass() return "x", NOW.class end
function GetBuildInfo() return "1.60.1","71619","d",16001 end
function InCombatLockdown() return false end
OVERLAY=function() return frames[1] end
DRIVER=function() return frames[2] end
function tick(sec) for i=1,math.floor(sec/0.05+0.5) do DRIVER().scripts.OnUpdate(DRIVER(),0.05) end end
function fire(...) DRIVER().scripts.OnEvent(DRIVER(),...) end
