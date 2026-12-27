local PT={db={autoQuestAccept=false,autoQuestTurnIn=false,pawnQuestRewards=false},modules={}}
function PT:RegisterModule(name,module) self.modules[name]=module end
assert(loadfile("Quests.lua"))("PatchTools",PT)
local Q=PT.modules.Quests
local shift,combat,id,choices,player=false,false,101,0,"Hunter"
local actions={}
function UnitName() return player end
function UnitGUID() return player end
function GetRealmName() return "Test" end
function UnitClass() return "Hunter","HUNTER",3 end
function UnitLevel() return 60 end
function IsShiftKeyDown() return shift end
function InCombatLockdown() return combat end
function GetQuestID() return id end
function GetNumQuestChoices() return choices end
function AcceptQuest() actions[#actions+1]="accept" end
function CompleteQuest() actions[#actions+1]="complete" end
function GetQuestReward(index) actions[#actions+1]="reward"..index end
function IsQuestCompletable() return true end
local function Reset() Q:Handle("QUEST_FINISHED"); actions={} end
Q:Handle("QUEST_DETAIL"); Q:Handle("QUEST_COMPLETE"); assert(#actions==0)
PT.db.autoQuestAccept=true; PT.db.autoQuestTurnIn=true
Q:Handle("QUEST_DETAIL"); Q:Handle("QUEST_DETAIL"); assert(#actions==1 and actions[1]=="accept")
Q:Handle("QUEST_PROGRESS"); assert(actions[2]=="complete")
Q:Handle("QUEST_COMPLETE"); Q:Handle("QUEST_ITEM_UPDATE"); assert(#actions==3 and actions[3]=="reward1")
Reset(); choices=3; Q:Handle("QUEST_COMPLETE"); assert(#actions==0,"multiple rewards stay manual without Pawn")
Reset(); shift=true; Q:Handle("QUEST_DETAIL"); Q:Handle("QUEST_COMPLETE"); assert(#actions==0)
shift=false; combat=true; Q:Handle("QUEST_DETAIL"); assert(#actions==0); combat=false
local selected
C_GossipInfo={GetActiveQuests=function() return {{questID=201,isComplete=false},{questID=202,isComplete=true}} end,
    GetAvailableQuests=function() return {{questID=203}} end,
    SelectActiveQuest=function(quest) selected=quest end,
    SelectAvailableQuest=function(quest) selected=quest end}
Q:Handle("GOSSIP_SHOW"); assert(selected==202,"completed quest has priority")
Reset(); PT.db.autoQuestTurnIn=false; Q:Handle("GOSSIP_SHOW"); assert(selected==203)
PT.db.autoQuestTurnIn=true
C_GossipInfo=nil
function GetNumActiveQuests() return 1 end
function GetActiveTitle() return "Legacy",true end
function SelectActiveQuest(index) selected="legacy"..index end
Q:Handle("QUEST_GREETING"); assert(selected=="legacy1")
print("PASS: quest events, defaults off, duplicate guard, legacy greeting, Shift and combat bypass.")

PT.db.pawnQuestRewards=true; PawnPlayerFullName="Hunter-Test"
assert(PawnIsInitialized==nil,"Pawn readiness is private, not a global API")
PawnCommon={Scales={BM={ClassID=3},MM={ClassID=3},Warrior={ClassID=1}}}
local scales={{Name="BM",LocalizedName="Beast Mastery",IsVisible=true},{Name="Warrior",IsVisible=true}}
function PawnGetAllScalesEx() return scales end
assert(#Q:GetScales()==1 and Q:ResolveScale()=="BM")
Q:SetSelectedScale("BM"); player="Other"; assert(Q:GetSelectedScale()==nil); player="Hunter"
scales[#scales+1]={Name="MM",IsVisible=true}
Q:SetSelectedScale(nil); assert(Q:ResolveScale()==nil,"ambiguous auto scale remains manual")
Q:SetSelectedScale("BM"); assert(Q:ResolveScale()=="BM")
Q:SetSelectedScale("Removed"); assert(Q:ResolveScale()==nil,"missing saved scale must not fall back")
Q:SetSelectedScale("BM")
local links={"one","two","three"}
function GetQuestItemLink(_,index) return links[index] end
local pending,tooHigh,fail,missingStats,enhancements
C_Item={GetItemInfo=function(link) if link==pending then return end; return link,nil,nil,nil,link==tooHigh and 61 or 1 end}
function PawnCanItemHaveStats(link) return link~="three" end
function PawnGetItemData(link) return {Link=link,Stats=not missingStats and {} or nil} end
local upgrades={one={{ScaleName="BM",PercentUpgrade=.2}},two={{ScaleName="MM",PercentUpgrade=.4}}}
function PawnIsItemAnUpgrade(item,noRescan)
    assert(noRescan==nil,"allow Pawn to populate missing best-item data")
    if fail then error("Pawn unavailable") end
    return upgrades[item.Link],nil,nil,nil,enhancements
end
Reset(); Q:Handle("QUEST_COMPLETE"); assert(actions[1]=="reward1")
Q:Handle("QUEST_ITEM_UPDATE"); assert(#actions==1,"reward only once")
upgrades.two={{ScaleName="BM",PercentUpgrade=.1}}
Reset(); Q:Handle("QUEST_COMPLETE"); assert(actions[1]=="reward1","choose the largest improvement among upgrades")
upgrades.one={{ScaleName="BM",PercentUpgrade=.4}}; upgrades.two={{ScaleName="BM",PercentUpgrade=.25}}
Reset(); Q:Handle("QUEST_COMPLETE"); assert(actions[1]=="reward1","starter boots 40% beat bracers 25%")
upgrades.two={{ScaleName="BM",PercentUpgrade=.4}}
Reset(); Q:Handle("QUEST_COMPLETE"); assert(#actions==0,"equal upgrades remain manual")
upgrades.two={{ScaleName="BM",PercentUpgrade=.6}}
Reset(); Q:Handle("QUEST_COMPLETE"); assert(actions[1]=="reward2","higher later choice wins")
upgrades.one={{ScaleName="BM",PercentUpgrade=0/0}}
Reset(); Q:Handle("QUEST_COMPLETE"); assert(#actions==0,"invalid selected-scale result must not choose")
upgrades.one={{ScaleName="BM",PercentUpgrade=.2}}
upgrades.two=nil; links[2]=nil
Reset(); Q:Handle("QUEST_COMPLETE"); assert(#actions==0,"missing reward link must not guess")
links[2]="two"; pending="two"; Q:Handle("QUEST_ITEM_UPDATE"); assert(#actions==0)
pending=nil; Q:Handle("QUEST_ITEM_UPDATE"); assert(actions[1]=="reward1","retry item updates only in current reward dialogue")
Reset(); Q:Handle("QUEST_ITEM_UPDATE"); assert(#actions==0,"no automation after closing dialogue")
for _,case in ipairs({"level","stats","enhancements","pawn-error","not-ready"}) do
    Reset()
    tooHigh=case=="level" and "two" or nil
    missingStats=case=="stats"; enhancements=case=="enhancements"; fail=case=="pawn-error"
    PawnPlayerFullName=case~="not-ready" and "Hunter-Test" or nil
    Q:Handle("QUEST_COMPLETE"); assert(#actions==0,case.." must remain manual")
end
print("PASS: Pawn named result fields, largest percentage upgrade, ties, invalid data, per-character scale and pending recovery.")

PawnPlayerFullName="Hunter-Test"
local prices={one=100,two=70,three=5}
C_Item.GetItemInfo=function(link) return link,nil,nil,nil,1,nil,nil,nil,nil,nil,prices[link] end
function GetQuestItemInfo(_,i) return "Test",nil,i==2 and 2 or 1 end
upgrades={}
assert(not Q:ChooseReward(3))
PT.db.pawnVendorFallback=true
assert(Q:ChooseReward(3)==2)
prices.two=50; assert(not Q:ChooseReward(3))
prices.two=nil; assert(not Q:ChooseReward(3))
prices.two=70
upgrades.one={{ScaleName="BM",PercentUpgrade=.1}}
assert(Q:ChooseReward(3)==1)
upgrades.two=upgrades.one; assert(not Q:ChooseReward(3))
print("PASS optional vendor choice, quantity, unknown prices, ties and upgrade priority")

-- A single service, or the specific Uldaman story chain, never arbitrary gossip.
local timer,chosen,unit,opts,active,available,body,onQuest,force
local private={}
function issecretvalue(v) return v==private end
function UnitGUID(token) assert(token=="npc"); return unit end
C_Timer={After=function(_,fn) assert(not timer); timer=fn end}
local function flush() local f=timer; timer=nil; if f then f() end end
local function choose(index,...)
    assert(select("#",...)==0)
    chosen[#chosen+1]=index
end
C_GossipInfo={
    GetOptions=function() return opts end,
    GetNumActiveQuests=function() return active end,
    GetNumAvailableQuests=function() return available end,
    GetText=function() return body end,
    SelectOptionByIndex=choose,
    ForceGossip=function() return force end,
}
C_QuestLog={IsOnQuest=function(q) assert(q==2278); return onQuest end}
local function show() Q:Handle("GOSSIP_SHOW") end
local function setup(icon,npc)
    Q:Handle("GOSSIP_CLOSED")
    unit="Creature-0-1-70-1-"..(npc or 42).."-ABC"
    opts={{icon=icon,orderIndex=3,gossipOptionID=912,status=0,flags=0,rewards={}}}
    active,available,shift,combat,force=0,0,false,false,true
    chosen={}
end
PT.db.autoQuestTurnIn=false; PT.db.autoQuestAccept=false
setup(132050); show(); assert(not timer)
PT.db.autoServices=true
for _,icon in ipairs({132050,132060,528409}) do
    setup(icon); show(); show(); flush(); show()
    assert(#chosen==1 and chosen[1]==3 and not timer)
end
for _,field in ipairs({"status","cost","spellID","flags","overrideIconID","rewards","icon"}) do
    setup(132060)
    opts[1][field]=field=="rewards" and {1} or field=="icon" and private or 5
    show(); assert(not timer,field)
end
setup(132053); show(); assert(not timer)
setup(132060); opts[2]=opts[1]; show(); assert(not timer)
setup(132060); active=1; show(); assert(not timer)
setup(132060); available=1; show(); assert(not timer)
setup(132050); unit=private; show(); assert(not timer)
setup(132050); combat=true; show(); assert(not timer)
setup(132050); shift=true; show(); shift=false; show(); assert(not timer)
setup(132060); opts[1].selectOptionWhenOnlyOption=true; force=false; show(); assert(not timer)
setup(132060); show(); Q:Handle("GOSSIP_CLOSED"); flush(); assert(#chosen==0)
setup(132060); show(); opts[1].icon=132053; flush(); assert(#chosen==0)
setup(132060); show(); unit="Creature-0-1-70-1-999-ABC"; flush(); assert(#chosen==0)
setup(132060); show(); combat=true; flush(); assert(#chosen==0)
setup(132060); C_GossipInfo.SelectOptionByIndex=nil; C_GossipInfo.SelectOption=choose
show(); flush(); assert(chosen[1]==912)
PT.db.autoServices=false
setup(132053,7172); onQuest=true; show(); assert(not timer)
PT.db.autoDiscs=true
onQuest=false; show(); assert(not timer)
onQuest=true; body="First"; show(); flush(); show(); assert(#chosen==1 and not timer)
body="Next"; show(); flush(); assert(#chosen==2)
body="End"; show(); shift=true; flush(); assert(#chosen==2)
setup(132053,7172); show(); onQuest=false; flush(); assert(#chosen==0)
setup(132053); onQuest=true; show(); assert(not timer)
print("PASS single service, native skip, Shift, combat, context changes and Uldaman pages")

PT.db.autoDiscs=false
PT.isForever=true
local listeningQuest,finished=false,false
C_QuestLog.IsOnQuest=function(q) return q==93461 or (q==92596 and listeningQuest) end
C_QuestLog.IsComplete=function(q) assert(q==92596); return finished end
local function rathiril()
    setup(132053,251903)
    active=1
    opts[1].gossipOptionID=136139
end
rathiril(); PT.db.autoRathiril=true; show(); assert(not timer)
listeningQuest=true; PT.db.autoRathiril=false; show(); assert(not timer)
PT.db.autoRathiril=true; PT.isForever=false; show(); assert(not timer)
PT.isForever=true; finished=true; show(); assert(not timer)
finished=false; shift=true; show(); shift=false; show(); assert(not timer)
rathiril(); show(); shift=true; flush(); assert(#chosen==0)
rathiril(); show(); finished=true; flush(); assert(#chosen==0)
finished=false; rathiril(); show(); listeningQuest=false; flush(); assert(#chosen==0)
listeningQuest=true; rathiril(); opts[1].gossipOptionID=136140; show(); assert(not timer)
rathiril(); opts[1].cost=10; show(); assert(not timer)
rathiril(); C_GossipInfo.SelectOptionByIndex=function() error("must use option ID") end
for i=136139,136133,-1 do
    opts[1].gossipOptionID=i; show(); show(); flush(); show()
    assert(chosen[136140-i]==i and not timer)
end
assert(#chosen==7)
print("PASS Rathiril listening objective, exact dialogue IDs, Shift, quest and version gates")
