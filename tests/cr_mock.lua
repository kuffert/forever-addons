NS={}; T=100; SEC=setmetatable({}, {__lt=function() error("compared secret") end})
W={}; FRAMES={}; SlashCmdList={}; UISpecialFrames={}; STANDARD_TEXT_FONT="f"
local function obj(kind)
  local o={shown=true,scripts={},kind=kind,hooks={}}
  local m
  m={ Hide=function(s) s.shown=false; if s.scripts.OnHide then s.scripts.OnHide(s) end end, Show=function(s) s.shown=true; if s.hooks.OnShow then s.hooks.OnShow(s) end; if s.scripts.OnShow then s.scripts.OnShow(s) end end,
    GetWidth=function(s) return s.w end, SetEnabled=function(s,v) s.enabled=v end, SetShown=function(s,v) s.shown=v and true or false end, IsShown=function(s) return s.shown end,
    SetScript=function(s,n,f) s.scripts[n]=f end, HookScript=function(s,n,f) s.hooks[n]=f end,
    SetText=function(s,v) s.text=v end, SetTexture=function(s,v) s.file=v end, SetRotation=function(s,v) s.rot=v end,
    SetAlpha=function(s,v) s.alpha=v end, GetFrameLevel=function() return 1 end, SetPoint=function(s,...) for _,v in ipairs({...}) do if type(v)=="number" then assert(v==v and math.abs(v)<1e5,"bad offset") end end local p,rel,rp,x,y=...; s.x,s.y=x,y end, SetSize=function(s,w,h) assert(w==w and w>0,"bad size") s.w=w end, SetValue=function(s,v) s.val=v; if s.scripts.OnValueChanged then s.scripts.OnValueChanged(s,v) end end,
    SetChecked=function(s,v) s.checked=v end, GetChecked=function(s) return s.checked end,
    SetParent=function(s,p) s.parent=p end, GetParent=function(s) return s.parent end,
    CreateTexture=function() local t=obj("tex"); TEX[#TEX+1]=t; return t end,
    CreateFontString=function() local t=obj("font"); FONTS[#FONTS+1]=t; return t end, CreateMaskTexture=function() return obj() end }
  return setmetatable(o,{__index=function(_,k)
    if m[k] then return m[k] end
    if type(k)=="string" and k:match("^%u") then return function() end end
  end})
end
TEX={}; FONTS={}
function CreateFrame(kind,name) local f=obj(kind); FRAMES[#FRAMES+1]=f; if name then _G[name]=f end return f end
UIParent=obj(); PlayerCastingBarFrame=obj(); ERB_CastBarFrame=obj(); ERB_CastBarFrame.parent=UIParent
function GetTime() return T end
SOUNDS={}; function PlaySoundFile(file,channel) SOUNDS[#SOUNDS+1]={file,channel}; return true, #SOUNDS end
STOPPED={}; function StopSound(handle) STOPPED[#STOPPED+1]=handle end
function UnitClass() return "Shaman","SHAMAN" end
-- Helpers for scripts that drive the addon from outside the spec.
local function driverFrame() for _,f in ipairs(FRAMES) do if f.scripts.OnEvent then return f end end end
function fire(e,...) local d=driverFrame(); d.scripts.OnEvent(d,e,...) end
function tick(s) local d=driverFrame(); for i=1,math.floor(s/0.02+0.5) do T=T+0.02; d.scripts.OnUpdate(d,0.02) end end
C_SwingTimer={}; Enum={PlayerSwingType={MainHand=0,OffHand=1,Ranged=2}}
function UnitAffectingCombat() return W.combat end
SwingTimerMainHandFrame=obj(); ERB_SwingTimerFrame=obj(); ERB_SwingTimerFrame.parent=UIParent
function issecretvalue(v) return v==SEC end
SPELLNAMES={[8042]="Earth Shock",[51730]="Earthliving",[7620]="Fishing",[403]="Lightning Bolt"}
C_Spell={GetSpellTexture=function() return "spellicon" end, GetSpellName=function(id) return SPELLNAMES[id] end}
C_Timer={After=function(_,f) f() end}
function UnitCastingInfo() local c=W.cast; if c then return c[1],"",c.tex,c[2],c[3],false,"g",false,c[4] end end
function UnitChannelInfo() local c=W.chan; if c then return c[1],"",nil,c[2],c[3],false,false,c[4] end end
