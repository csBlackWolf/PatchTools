local now, seconds, sounds = 0, nil, 0
function GetTime() return now end
function GetEvictionTimeRemaining() return seconds end
function PlaySound() sounds = sounds + 1 end
local function Widget()
    return setmetatable({scripts = {}}, {__index = function(_, key)
        if key == "SetScript" then return function(self, event, fn) self.scripts[event] = fn end end
        if key == "SetAlpha" then return function(self,a) self.alpha=a end end
        if key == "GetAlpha" then return function(self) return self.alpha end end
        if key == "EnableMouse" then return function(self,v) self.mouse=v end end
        if key == "IsMouseEnabled" then return function(self) return self.mouse end end
        if key == "IsShown" then return function(self) return self.shown end end
        if key == "SetEnabled" then return function(self,v) self.enabled=v end end
        if key == "SetText" then return function(self,v) self.text=v end end
        if key == "GetCenter" then return function(self) return self.x,self.y end end
        if key == "CreateFontString" then return Widget end
        if key == "Show" then return function(self) self.shown = true; if self.scripts.OnShow then self.scripts.OnShow() end end end
        if key == "Hide" then return function(self) self.shown = false end end
        return function() end
    end})
end
function CreateFrame() return Widget() end
UIParent = Widget()
local pt = {db = {phaseInitial = true, phaseSoon = true, phaseSound = true, phaseLead = 10}, messages = {}}
function pt:RegisterModule(_, module) self.module = module end
function GetLocale() return os.getenv("PATCHTOOLS_TEST_LOCALE") or "enUS" end
assert(loadfile("Locales.lua"))("PatchTools", pt)
function pt:Print(message) table.insert(self.messages, message) end
assert(loadfile("Phasing.lua"))("PatchTools", pt)
local m = pt.module
local callback,rest,combat,confirmed,popup=nil,false,false,0,nil
EventRegistry={RegisterCallback=function(_,event,fn) if event=="SetItemRef" then callback=fn end end}
function IsResting() return rest end
function InCombatLockdown() return combat end
function UnitAffectingCombat() return combat end
function UnitIsDeadOrGhost() return false end
function GetServerTime() return 100 end
C_PlayerInteractionManager={ShardTransferConfirm=function() confirmed=confirmed+1 end}
function StaticPopup_Show(name) popup=name end
m:Initialize()
local function Event(event) m.frame.scripts.OnEvent(m.frame, event) end
local function Tick(value) seconds = value; now = now + 0.2; m.frame.scripts.OnUpdate(m.frame, 0.2) end
seconds = 40; Event("SHARD_TRANSFER_IMMINENT")
assert(#pt.messages == 1 and sounds == 1)
Event("SHARD_TRANSFER_IMMINENT"); Tick(30)
assert(#pt.messages == 1)
Tick(10); Tick(9); Event("SHARD_TRANSFER_IMMINENT")
assert(#pt.messages == 2 and sounds == 2)
Tick(0); Tick(-1); assert(#pt.messages == 2 and m.active)
Event("SHARD_TRANSFER_CANCELLED"); assert(not m.active and not m.display.shown)
Tick(5); assert(#pt.messages == 2)
seconds = 5; Event("SHARD_TRANSFER_IMMINENT")
assert(#pt.messages == 3 and pt.messages[3] == pt:T("PHASE_ALERT_SOON", pt:FormatTime(5)))
Event("SHARD_TRANSFER"); assert(not m.active)
seconds = 30; Event("SHARD_TRANSFER_IMMINENT"); Tick(50); Tick(11)
assert(#pt.messages == 4); Tick(8); assert(#pt.messages == 5)
Event("SHARD_TRANSFER_CANCELLED")
pt.db.phaseInitial = false; pt.db.phaseSoon = false
seconds = 30; Event("SHARD_TRANSFER_IMMINENT"); Tick(5); assert(#pt.messages == 5)
pt.db.phaseSoon = true; Tick(4); assert(#pt.messages == 6)
Event("SHARD_TRANSFER_CANCELLED")
pt.db.phaseSound = false
seconds = 8; Event("PLAYER_ENTERING_WORLD"); assert(#pt.messages == 7 and sounds == 6)
seconds = nil; Event("PLAYER_ENTERING_WORLD"); assert(not m.active)
pt.db.phaseInitial = true; Event("SHARD_TRANSFER_IMMINENT")
assert(#pt.messages == 8); Tick(nil); assert(#pt.messages == 8)
Tick(0); assert(#pt.messages == 9)
Event("SHARD_TRANSFER_CANCELLED")
seconds = 0; Event("PLAYER_ENTERING_WORLD"); assert(not m.active)
pt.db.phaseLead = 999; m:SettingsChanged(); assert(pt.db.phaseLead == 600)
pt.db.phaseLead = -9; m:SettingsChanged(); assert(pt.db.phaseLead == 1)
pt.db.phaseLead = 0/0; m:SettingsChanged(); assert(pt.db.phaseLead == 60)
m:Alert(10, true, true); assert(not m.active and m.display.shown)
now = now + 6; Tick(nil); assert(m.display.shown)
now = now + 5; Tick(nil); assert(not m.display.shown)
pt.db.phaseDuration = 30; pt.db.phaseChat = false
local beforeMessages = #pt.messages
m:Alert(40, false)
assert(m.hideAt == now + 30 and #pt.messages == beforeMessages)
now = now + 15; Tick(nil); assert(m.display.shown)
now = now + 16; Tick(nil); assert(not m.display.shown)
pt.db.phaseChat = true; m:Alert(40, false)
assert(#pt.messages == beforeMessages + 1)
pt.db.phaseDuration = 999; m:SettingsChanged(); assert(pt.db.phaseDuration == 60)
pt.db.phaseDuration = 0/0; m:SettingsChanged(); assert(pt.db.phaseDuration == 10)
print("PASS: phasing deadlines, deduplication, cancellation, completion, rescheduling, late announcements, toggles, reload recovery, unavailable time, bounds and preview expiry.")

assert(pt:FormatTime(150)==pt:T("TIME_MINUTES_SECONDS",2,30))
assert(pt:FormatTime(60)==pt:T("TIME_MINUTES",1))
assert(pt:FormatTime(30)==pt:T("TIME_SECONDS",30))
assert(pt:FormatTime(59.1)==pt:T("TIME_MINUTES",1))
assert(pt:FormatTime(600)==pt:T("TIME_MINUTES",10))
assert(pt:FormatTime(0/0)==nil and pt:FormatTime(math.huge)==nil)
pt.db.phaseChat=true
m:Alert(150,false,true)
assert(pt.messages[#pt.messages]==pt:T("PHASE_TEST_PREFIX")..pt:T("PHASE_ALERT_INITIAL",pt:FormatTime(150)))
m:Alert(0,false)
assert(pt.messages[#pt.messages]==pt:T("PHASE_ALERT_PENDING"))
print("PASS: localized minute/second formatting, rounding boundaries, chat/preview output and pending transfers.")

Event("SHARD_TRANSFER_CANCELLED")
pt.db.phaseOffer,pt.db.phaseInitial,pt.db.phaseSoon,pt.db.phaseChat=true,false,false,false
seconds=50; Event("SHARD_TRANSFER_IMMINENT"); assert(not m.offerLink)
rest,combat=true,true; Tick(49); assert(not m.offerLink)
combat=false; Tick(48); local link=assert(m.offerLink)
local count=#pt.messages; Tick(45); assert(#pt.messages==count)
local function click(l) callback(m,l,"","LeftButton") end
rest=false; click(link); assert(confirmed==0)
rest=true; click(link); click(link); assert(confirmed==1 and not popup)
now=now+3; click(link); assert(popup=="SHARD_TRANSFER_IMMINENT_EVENT"); popup=nil
Event("SHARD_TRANSFER_CANCELLED"); Event("SHARD_TRANSFER_IMMINENT")
click(link); assert(confirmed==1)
C_PlayerInteractionManager=nil
click(m.offerLink); assert(popup=="SHARD_TRANSFER_IMMINENT_EVENT")

Event("SHARD_TRANSFER_CANCELLED")
rest=false; seconds=120; Event("SHARD_TRANSFER_IMMINENT")
local before=#pt.messages
rest=true; Event("PLAYER_UPDATE_RESTING"); Event("PLAYER_UPDATE_RESTING")
assert(m.offerLink and #pt.messages==before+1)
rest=false; Event("PLAYER_UPDATE_RESTING"); assert(not m.offerLink)
rest=true; combat=true; Event("PLAYER_UPDATE_RESTING"); assert(not m.offerLink)
combat=false; Event("PLAYER_REGEN_ENABLED"); assert(#pt.messages==before+2)
Event("SHARD_TRANSFER_CANCELLED")
seconds=0; Event("PLAYER_UPDATE_RESTING"); assert(not m.offerLink)
seconds=80; Event("PLAYER_UPDATE_RESTING"); assert(m.active and m.offerLink and #pt.messages==before+3)

Event("SHARD_TRANSFER_CANCELLED")
local shift,dead=false,false
function IsShiftKeyDown() return shift end
function UnitIsDeadOrGhost() return dead end
C_PlayerInteractionManager={ShardTransferConfirm=function() confirmed=confirmed+1 end}
pt.db.phasePanel,pt.db.phaseOffer=true,false
pt.windowDB={}
local native,mini=Widget(),Widget()
ShardTransferImminentFrame,ShardTransferImminentMinimizeButton=native,mini
native:Show(); native:SetAlpha(.8); native:EnableMouse(true)
mini:Show(); mini:SetAlpha(1); mini:EnableMouse(true)
local action=m.action.scripts.OnClick
local start=confirmed
m:Alert(10,true,true)
assert(m.panel.shown and not m.action.enabled and native.alpha==.8)
action(); assert(confirmed==start)
UIParent.x,UIParent.y=500,350
m.panel.x,m.panel.y=250,400
m.panel.scripts.OnDragStart(m.panel); m.panel.scripts.OnDragStop(m.panel)
assert(pt.windowDB.phaseX==-250 and pt.windowDB.phaseY==50)
m:ResetPosition(); assert(not pt.windowDB.phaseX and not pt.windowDB.phaseY)
now=now+21; Tick(nil); assert(not m.panel.shown)
rest=false; seconds=140; Event("SHARD_TRANSFER_IMMINENT")
assert(m.panel.shown and m.clock.text=="2:20" and m.action.enabled and m.action.alpha==1)
assert(native.alpha==0 and not native.mouse and mini.alpha==0 and not mini.mouse)
popup=nil; action(); assert(popup=="SHARD_TRANSFER_IMMINENT_EVENT" and confirmed==start)
popup=nil; shift=true; combat=true; Tick(130); action()
assert(not m.action.enabled and confirmed==start and not popup)
combat=false; dead=true; action(); assert(confirmed==start)
dead=false; Tick(129); action(); action(); assert(confirmed==start+1)
Event("SHARD_TRANSFER_CANCELLED")
assert(not m.panel.shown and native.alpha==.8 and native.mouse and mini.alpha==1 and mini.mouse)
shift=false; rest=true; seconds=60; Event("PLAYER_UPDATE_RESTING")
assert(m.panel.shown and m.action.enabled and m.action.alpha<1)
action(); assert(confirmed==start+2 and not popup)
pt.db.phasePanel=false; m:SettingsChanged()
assert(not m.panel.shown and native.mouse and native.alpha==.8)
pt.db.phasePanel=true; m:SettingsChanged(); assert(m.panel.shown)
Tick(0); action(); assert(not m.panel.shown and native.mouse and confirmed==start+2)
Event("SHARD_TRANSFER")
print("PASS: movable world refresh, preview, dialog, shift, rest, combat, expiry and native recovery")
