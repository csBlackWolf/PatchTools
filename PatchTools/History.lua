local _,PT=...
local H={}
PT:RegisterModule("History",H)
local de=GetLocale()=="deDE"
local function L(en,ger) return de and ger or en end
local function secret(v) return issecretvalue and issecretvalue(v) end
local function text(v) return not secret(v) and type(v)=="string" and v~="" end
local function number(v) return not secret(v) and type(v)=="number" end
local function store(list,row,limit)
    for i,old in ipairs(list) do
        if old.key==row.key then
            if row.replies then row.at=old.at; list[i]=row; return end
            table.remove(list,i); break
        end
    end
    table.insert(list,1,row)
    if #list>limit then table.remove(list) end
end
function H:Roster()
    local raid=IsInRaid()
    local zone=GetRealZoneText()
    local n=GetNumGroupMembers()
    if not number(n) or secret(raid) then return end
    for i=1,raid and n or n-1 do
        local unit=(raid and "raid" or "party")..i
        local guid=UnitGUID(unit)
        local me=UnitIsUnit(unit,"player")
        if text(guid) and guid:match("^Player%-") and not secret(me) and not me then
            local name,realm=UnitFullName(unit)
            if text(name) and not secret(realm) then
                if text(realm) then name=name.."-"..realm end
                store(self.players,{key=guid,name=name,at=GetServerTime(),zone=text(zone) and zone or ""},100)
            end
        end
    end
end

local legacy={[0]="pass","need","greed","disenchant"}
local function kind(value)
    local e=Enum and Enum.EncounterLootDropRollState
    if not e or value==nil then return end
    if value==e.NeedMainSpec then return "need"
    elseif value==e.NeedOffSpec then return "off"
    elseif value==e.Transmog then return "transmog"
    elseif value==e.Greed then return "greed"
    elseif value==e.Pass then return "pass" end
end
local function reply(row,name,choice,roll,won)
    if not text(name) or secret(roll) or secret(won) then return end
    table.insert(row.replies,{name=name,choice=choice or "pending",roll=number(roll) and roll>0 and roll or nil,won=won==true})
end
function H:Drop(encounter,key)
    if not number(encounter) or not number(key) then return end
    local d=C_LootHistory.GetSortedInfoForDrop(encounter,key)
    if secret(d) or not d or not text(d.itemHyperlink) or not number(d.startTime)
        or secret(d.rollInfos) or type(d.rollInfos)~="table" then return end
    local row={key=table.concat({encounter,key,d.startTime,d.itemHyperlink},"/"),item=d.itemHyperlink,at=GetServerTime(),replies={}}
    for _,r in ipairs(d.rollInfos) do
        if secret(r) or secret(r.state) or secret(r.playerName) or secret(r.roll) or secret(r.isWinner) then return end
        reply(row,r.playerName,kind(r.state),r.roll,r.isWinner)
    end
    if #row.replies>0 and not self.cleared[row.key] then store(self.rolls,row,50) end
end
function H:Scan()
    local api=C_LootHistory
    if not api then return end
    if api.GetAllEncounterInfos and api.GetSortedDropsForEncounter and api.GetSortedInfoForDrop then
        local encounters=api.GetAllEncounterInfos()
        if secret(encounters) or not encounters then return end
        for _,e in ipairs(encounters) do
            if not secret(e) and number(e.encounterID) then
                local drops=api.GetSortedDropsForEncounter(e.encounterID)
                if not secret(drops) and drops then
                    for _,d in ipairs(drops) do
                        if not secret(d) then self:Drop(e.encounterID,d.lootListKey) end
                    end
                end
            end
        end
    elseif api.GetNumItems and api.GetItem and api.GetPlayerInfo then
        local count=api.GetNumItems()
        if not number(count) then return end
        for i=math.max(1,count-49),count do
            local id,item,n,_,_,master=api.GetItem(i)
            if number(id) and text(item) and number(n) and not secret(master) and not master then
                local row={key=self.session.."/"..id.."/"..item,item=item,at=GetServerTime(),replies={}}
                for j=1,n do
                    local name,_,choice,roll,won=api.GetPlayerInfo(i,j)
                    if not secret(choice) then reply(row,name,legacy[choice],roll,won) end
                end
                if #row.replies>0 and not self.cleared[row.key] then store(self.rolls,row,50) end
            end
        end
    end
end

local function canReport(row)
    if not (ReportInfo and ReportInfo.CreateReportInfoFromType and ReportFrame and ReportFrame.InitiateReport
        and Enum and Enum.ReportType and Enum.ReportType.GroupMember and PlayerLocation and PlayerLocation.CreateFromGUID
        and C_ReportSystem and C_ReportSystem.CanReportPlayer) then return end
    local location=PlayerLocation:CreateFromGUID(row.key)
    if location then
        local allowed=C_ReportSystem.CanReportPlayer(location)
        if not secret(allowed) and allowed then return location end
    end
end
function H:Report(row)
    if InCombatLockdown() then return end
    local location=canReport(row)
    if not location then PT:Print(L("Reporting unavailable.","Melden nicht verfügbar.")); return end
    local info=ReportInfo:CreateReportInfoFromType(Enum.ReportType.GroupMember)
    if info then ReportFrame:InitiateReport(info,row.name,location) end
end
local function ignore(row)
    if InCombatLockdown() then return end
    local add=C_FriendList and C_FriendList.AddIgnore or AddIgnore
    if add then add(row.name) end
end
local labels={need=L("Need","Bedarf"),off=L("Off spec","Zweitrolle"),greed=L("Greed","Gier"),
    pass=L("Pass","Gepasst"),transmog="Transmog",disenchant=L("Disenchant","Entzaubern"),pending=L("Pending","Offen")}
local function button(parent,title,x,y,width,fn)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b:SetSize(width,24); b:SetPoint("TOPLEFT",x,y); b:SetText(title); b:SetScript("OnClick",fn)
    return b
end
function H:Build()
    local f=CreateFrame("Frame","PatchToolsGroupHistory",UIParent,"BasicFrameTemplateWithInset")
    self.frame=f
    f:SetSize(610,458); f:SetPoint("CENTER"); f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",f.StartMoving); f:SetScript("OnDragStop",f.StopMovingOrSizing)
    table.insert(UISpecialFrames,"PatchToolsGroupHistory")
    local function label(x,y,w,font)
        local l=f:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
        l:SetPoint("TOPLEFT",x,y); l:SetWidth(w); l:SetJustifyH("LEFT"); l:SetWordWrap(false)
        return l
    end
    label(14,-6,500,"GameFontNormal"):SetText(L("PatchTools · History","PatchTools · Verlauf"))
    button(f,L("Group members","Gruppenmitglieder"),15,-33,165,function() self:Open(false) end)
    button(f,L("Loot rolls","Beutewürfe"),185,-33,140,function() self:Open(true) end)
    self.caption=label(19,-71,565,"GameFontNormal")
    self.lines={}
    for i=1,11 do
        local y=-96-(i-1)*28
        local line={title=label(20,y-5,344)}
        line.ignore=button(f,L("Ignore","Ignorieren"),372,y,106,function() self:Confirm(line.row) end)
        line.report=button(f,L("Report","Melden"),482,y,106,function() self:Report(line.row) end)
        line.detail=label(370,y-5,215)
        self.lines[i]=line
    end
    self.prev=button(f,"<",15,-410,42,function() self:Move(-1) end)
    self.next=button(f,">",144,-410,42,function() self:Move(1) end)
    self.page=label(67,-416,76)
    self.clear=button(f,L("Clear tab","Liste leeren"),440,-410,146,function() self:Confirm() end)
    f:EnableMouseWheel(true); f:SetScript("OnMouseWheel",function(_,d) self:Move(-d) end)
    f:SetScript("OnHide",function() self.confirm=nil end)
    self.prompt=label(196,-416,240)
end
function H:Confirm(row)
    local key=row and row.key or "clear"
    if self.confirm==key and GetTime()<self.untilTime then
        if row then
            ignore(row)
        else
            if self.showRolls then
                for _,entry in ipairs(self.rolls) do self.cleared[entry.key]=true end
            end
            wipe(self.list); self.index=1
        end
        self.confirm=nil; self:Render()
        return
    end
    self.confirm=key; self.untilTime=GetTime()+5
    self.prompt:SetText(L("Click again to confirm","Zum Bestätigen erneut klicken"))
    C_Timer.After(5,function()
        if self.confirm==key and GetTime()>=self.untilTime then self.confirm=nil; self.prompt:SetText("") end
    end)
end
function H:Move(delta)
    self.index=math.max(1,math.min(self.count,self.index+delta))
    self:Render()
end
function H:Render()
    if not self.frame or not self.frame:IsShown() then return end
    self.confirm=nil; self.prompt:SetText("")
    local rolls=self.showRolls
    local pages={}
    if rolls then
        for _,drop in ipairs(self.rolls) do
            for offset=0,#drop.replies-1,11 do pages[#pages+1]={drop=drop,offset=offset} end
        end
    end
    self.count=rolls and #pages or math.ceil(#self.players/11)
    self.index=math.max(1,math.min(self.count,self.index))
    local page=pages[self.index]
    local rows=rolls and (page and page.drop.replies or {}) or self.players
    local start=rolls and (page and page.offset or 0) or (self.index-1)*11
    self.caption:SetText(self.count==0 and L("No entries yet","Noch keine Einträge")
        or rolls and (date("%d.%m. %H:%M",page.drop.at).."   "..page.drop.item)
        or L("Last grouped · Player · Zone","Zuletzt in Gruppe · Spieler · Gebiet"))
    self.page:SetText((self.count>0 and self.index or 0).." / "..self.count)
    self.prev:SetEnabled(self.index>1); self.next:SetEnabled(self.index<self.count)
    for i,line in ipairs(self.lines) do
        local row=rows[start+i]
        line.row=row
        line.ignore:SetShown(not rolls and row~=nil)
        line.report:SetShown(not rolls and row~=nil)
        line.detail:SetText(""); line.title:SetText("")
        if row and rolls then
            line.title:SetText((row.won and "|cffffd064★ |r" or "")..row.name)
            line.detail:SetText((labels[row.choice] or "–").."    "..(row.roll or "–"))
        elseif row then
            line.title:SetText(date("%d.%m. %H:%M",row.at).."   "..row.name.."   "..row.zone)
            line.ignore:SetEnabled(not InCombatLockdown() and not not ((C_FriendList and C_FriendList.AddIgnore) or AddIgnore))
            line.report:SetEnabled(not InCombatLockdown() and not not canReport(row))
        end
    end
end
function H:Open(rolls)
    if not self.frame then self:Build() end
    self.showRolls=rolls
    self.list=rolls and self.rolls or self.players
    self.index=1
    self.frame:Show(); self:Render()
end
function H:Initialize()
    local db=PT.windowDB
    db.history=db.history or {players={},rolls={}}
    self.players,self.rolls=db.history.players,db.history.rolls
    self.cleared={}
    self.session=tostring(GetServerTime())
    local f=CreateFrame("Frame")
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","GROUP_ROSTER_UPDATE","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED",
        "LOOT_HISTORY_UPDATE_DROP","LOOT_HISTORY_ROLL_CHANGED","LOOT_HISTORY_ROLL_COMPLETE","LOOT_HISTORY_UPDATE_ENCOUNTER","LOOT_HISTORY_FULL_UPDATE"}) do
        pcall(f.RegisterEvent,f,event)
    end
    f:SetScript("OnEvent",function(_,event,encounter,key)
        if event=="GROUP_ROSTER_UPDATE" or event=="PLAYER_ENTERING_WORLD" then self:Roster() end
        if not InCombatLockdown() then
            if event=="LOOT_HISTORY_UPDATE_DROP" and C_LootHistory and C_LootHistory.GetSortedInfoForDrop then
                self:Drop(encounter,key)
            elseif event~="GROUP_ROSTER_UPDATE" then self:Scan() end
        end
        self:Render()
    end)
    SLASH_PATCHTOOLSGROUP1="/ptgroup"
    SlashCmdList.PATCHTOOLSGROUP=function() self:Open(false) end
    SLASH_PATCHTOOLSROLLS1="/ptrolls"
    SlashCmdList.PATCHTOOLSROLLS=function() self:Open(true) end
end
