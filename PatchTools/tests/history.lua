local secret={}
function issecretvalue(v) return v==secret end
local pt={windowDB={},RegisterModule=function(self,_,m) self.h=m end}
function GetLocale() return os.getenv("PATCHTOOLS_TEST_LOCALE") or "enUS" end
function GetServerTime() return 1000 end
GetTime=GetServerTime
function IsInRaid() return false end
function GetRealZoneText() return "Test" end
function GetNumGroupMembers() return 3 end
function UnitGUID(unit) return unit=="party1" and "Player-1" or secret end
function UnitIsUnit() return false end
function UnitFullName() return "Alpha","Realm" end
local event,combat
function InCombatLockdown() return combat end
local function noop() end
local frames={}
function CreateFrame()
    local f={shown=true}
    function f:SetScript(k,v) self[k]=v; if k=="OnEvent" then event=v end end
    function f:SetFrameStrata(s) self.strata=s end
    function f:SetText(s) self.text=s end
    function f:SetShown(s) self.shown=s end
    function f:SetEnabled(s) self.enabled=s end
    function f:IsShown() return self.shown end
    f.CreateFontString=CreateFrame
    frames[#frames+1]=f
    return setmetatable(f,{__index=function() return noop end})
end
function date() return "date" end
SlashCmdList={}; UISpecialFrames={}; C_Timer={After=noop}
assert(loadfile("History.lua"))("PatchTools",pt)
local h=pt.h
h:Initialize()
event(nil,"GROUP_ROSTER_UPDATE"); event(nil,"GROUP_ROSTER_UPDATE")
assert(#h.players==1 and h.players[1].name=="Alpha-Realm")
function GetNumGroupMembers() return 0 end
event(nil,"GROUP_ROSTER_UPDATE")
assert(#h.players==1)
local ignored,reported
C_FriendList={AddIgnore=function(n) ignored=n end}
h:Open(false)
assert(h.frame.strata=="FULLSCREEN_DIALOG", "group history must be above settings")
assert(not h.lines[1].report.enabled)
h.lines[1].ignore.OnClick(); assert(not ignored)
h.lines[1].ignore.OnClick(); assert(ignored=="Alpha-Realm")
Enum={ReportType={GroupMember=1},EncounterLootDropRollState={NeedMainSpec=0,Greed=3,Pass=5}}
PlayerLocation={CreateFromGUID=function(_,g) return g end}
ReportInfo={CreateReportInfoFromType=function(_,k) return k end}
ReportFrame={InitiateReport=function(_,k,n,g) reported=g end}
C_ReportSystem={CanReportPlayer=function(g) return g=="Player-1" end}
h:Render(); assert(h.lines[1].report.enabled and not reported)
h.lines[1].report.OnClick(); assert(reported=="Player-1")
local data={itemHyperlink="item",startTime=22,rollInfos={{playerName="Alpha",state=0,roll=97,isWinner=true},{playerName="Beta",state=5}}}
C_LootHistory={GetSortedInfoForDrop=function() return data end,GetAllEncounterInfos=function() return {{encounterID=1}} end,
    GetSortedDropsForEncounter=function() return {{lootListKey=2}} end}
combat=true; event(nil,"LOOT_HISTORY_UPDATE_DROP",1,2); assert(#h.rolls==0)
combat=false; event(nil,"PLAYER_REGEN_ENABLED")
event(nil,"LOOT_HISTORY_UPDATE_DROP",1,2)
assert(#h.rolls==1 and h.rolls[1].replies[1].won and h.rolls[1].replies[2].choice=="pass")
h:Open(true); assert(h.frame.strata=="FULLSCREEN_DIALOG", "loot history must be above settings")
assert(h.lines[1].detail.text:find("97"))
data.rollInfos[1].roll=secret; h:Scan(); assert(h.rolls[1].replies[1].roll==97)
C_LootHistory={GetNumItems=function() return 1 end,GetItem=function() return 123,"item",2,true,1,false end,
 GetPlayerInfo=function(_,i) return "Test"..i,nil,2,70+i,i==2 end}
h:Scan(); h:Scan()
assert(#h.rolls==2 and h.rolls[1].replies[2].roll==72 and h.rolls[1].replies[2].choice=="greed")
print("PASS history and player actions")

function wipe(list) for k in pairs(list) do list[k]=nil end end
h:Confirm(); h:Confirm(); h:Scan()
assert(#h.rolls==0 and #h.players==1)
