local _,PT=...
-- Persistent, finite diagnostic vocabulary. Never record item links, names,
-- action arguments, chat, arbitrary module output or error text.
local sources={PatchTools="PT",PatchToolsBags="Bags",PatchToolsMaps="Maps"}
local allowed={}
for file in ("Client Core DiagnosticErrors Diagnostics SuiteReport Extensions ItemRules Vendor Tooltips Loot LootConfirmations DeleteConfirmation Minimap Phasing Quests ActionBars OptionsWindow Options Locales"):gmatch("%S+") do allowed[file]=true end
local bagFiles={Core=true,Bank=true,Model=true,Options=true,Pawn=true,Window=true}
local actions,probes={},{}
for key in ("UseContainerItem PickupContainerItem SplitContainerItem UseAction CastSpellByID PickupAction PlaceAction AcceptQuest CompleteQuest GetQuestReward SellCursorItem RepairAllItems RollOnLoot ConfirmLootRoll LootSlot DeleteCursorItem SetCVar"):gmatch("%S+") do
    actions[key]=true
end
local function secret(v) return issecretvalue and issecretvalue(v) end
local function enabled() return PT.db and PT.db.suiteTrace end
local function safeString(v)
    return not secret(v) and type(v)=="string" and v or ""
end
local function version(name)
    local get=C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    if get then
        local ok,v=pcall(get,name,"Version")
        if ok then
            local suffix=safeString(v):match("^v?%d%d?%d?%.%d%d?%d?%.%d%d?%d?(.*)$")
            if suffix=="" then return v end
            if suffix then
                local tag,num=suffix:match("^%-([a-z%.]+)%.(%d+)$")
                if num and #num<=5 and (tag=="local.diagnostics" or tag=="alpha" or tag=="beta" or tag=="rc" or tag=="terrain") then return v end
            end
        end
    end
    return "unknown"
end
local counts={}
local loaded
-- Only restore keys the current instrumentation can emit.
local function known(key)
    if type(key)~="string" then return false end
    if key=="PT.MoreErrors" or key=="PT.Taint" or key=="Bags.Taint" then return true end
    local probe=key:match("^Activity%.(%w+)$")
    if probe then return probes[probe] end
    local source,file,line=key:match("^(%w+)%.(%w+):(%d+)$")
    if line then return #line<=6 and (source=="PT" and allowed[file] or source=="Bags" and bagFiles[file]) end
    local module,event,fn,state=key:match("^(%w+)%.([A-Z_]+)%.(%w+)%.(%w+)$")
    return (module=="PT" or module=="Bags" or module=="Maps")
        and (event=="ADDON_ACTION_BLOCKED" or event=="ADDON_ACTION_FORBIDDEN")
        and (actions[fn] or fn=="Other") and (state=="combat" or state=="outside")
end
local function restore()
    if loaded or not enabled() then return end
    loaded=true
    local revision=table.concat({version("PatchTools"),version("PatchToolsBags"),version("PatchToolsMaps"),PT.clientBuild or 0},"/")
    local old=PT.db.suiteCounters
    if type(old)=="table" and type(old.counts)=="table" then
        local clean={}
        for key,n in pairs(old.counts) do
            if known(key) and type(n)=="number" and n>0 and n<=99999999 and n==math.floor(n) then clean[key]=n end
        end
        if old.revision==revision then counts=clean
        else PT.db.previousSuiteCounters={revision=old.revision,counts=clean} end
    end
    PT.db.suiteCounters={revision=revision,counts=counts}
end
local pending,nextNotice
local link="addon:PatchTools:report"
local function notice()
    if not pending or InCombatLockdown() or not DEFAULT_CHAT_FRAME then return end
    pending=nil
    PT:Print(PT:T("REPORT_FAULT").." |H"..link.."|h|cff44ff99["..PT:T("REPORT_OPEN").."]|r|h")
end
local function hit(key,fault)
    if not enabled() then return end
    restore()
    counts[key]=math.min((counts[key] or 0)+1,99999999)
    if fault and not pending and GetTime and GetTime()>=(nextNotice or 0) then
        pending,nextNotice=true,GetTime()+300
        if C_Timer and C_Timer.After then C_Timer.After(0,notice) end
    end
end
function PT:ClearSuiteTrace()
    counts,pending,nextNotice,loaded={},nil,nil,nil
    self.db.suiteCounters,self.db.previousSuiteCounters=nil,nil
end
local events=CreateFrame("Frame")
for _,event in ipairs({"ADDON_ACTION_BLOCKED","ADDON_ACTION_FORBIDDEN","PLAYER_REGEN_ENABLED","PLAYER_LOGIN"}) do events:RegisterEvent(event) end
local function location(entry)
    if secret(entry) or type(entry)~="table" then return end
    for _,field in ipairs({"message","stack"}) do
        local text=safeString(entry[field]):sub(1,4096)
        local addon,file,line=text:match("(PatchTools%a*)[/\\](%a+)%.lua:%s*(%d+)")
        if (addon=="PatchTools" and allowed[file] or addon=="PatchToolsBags" and bagFiles[file]) and #line<=6 then
            return sources[addon].."."..file..":"..tonumber(line)
        end
        for _,name in ipairs({"PatchToolsBags","PatchTools"}) do
            if text:find("tainted by '"..name.."'",1,true) then return sources[name]..".Taint" end
        end
    end
end
local function inspect(id)
    if not enabled() or not BugGrabber or not BugGrabber.GetErrorByID then return end
    local ok,entry=pcall(BugGrabber.GetErrorByID,BugGrabber,id)
    if not ok then return end
    local key=location(entry)
    if not key then return end
    if not counts[key] then
        local n=0
        for k in pairs(counts) do if k:find(":",1,true) then n=n+1 end end
        if n>=16 then key="PT.MoreErrors" end
    end
    hit(key,true)
end
events:SetScript("OnEvent",function(_,event,source,action)
    if event=="PLAYER_REGEN_ENABLED" then notice(); return end
    if event=="PLAYER_LOGIN" then
        if enabled() then restore() else PT:ClearSuiteTrace() end
        if EventRegistry and EventRegistry.RegisterCallback then
            EventRegistry:RegisterCallback("SetItemRef",function(_,target)
                if safeString(target)==link then PT:OpenSuiteReport() end
            end,events)
            EventRegistry:RegisterCallback("BugGrabber.BugGrabbed",function(_,id) pcall(inspect,id) end,events)
        end
        return
    end
    local module=sources[safeString(source)]
    if not module or not enabled() then return end
    if module=="Maps" and not (PT.reportMaps and PT.reportMaps.db.mapTrace) then return end
    local fn=safeString(action):gsub("%(%s*%)$",""):gsub("^C_Container%.","")
    hit(module.."."..event.."."..(actions[fn] and fn or "Other").."."..(InCombatLockdown() and "combat" or "outside"),module~="Maps")
end)
for key in ("VendorOpen Repair LootSweep QuestEvent BagsRefresh BankRefresh SortStart SortComplete SortInterrupted MinimapUpdate PhaseAlert BarsApply TooltipItem RollPrompt DeletePrompt"):gmatch("%S+") do probes[key]=true end
function PT:ReportActivity(key)
    if probes[key] then hit("Activity."..key) end
end
local function snapshot(lines,obj,label,key)
    if not obj or not issecurevariable or type(obj)~="table" or rawget(obj,key)==nil then return end
    local ok,secure,owner=pcall(issecurevariable,obj,key)
    if not ok or secret(secure) then return end
    lines[#lines+1]="Security "..label.."="..(secure and "secure" or sources[safeString(owner)] or "other")
end
function PT:BuildPortalReport()
    local lines={"PT3|"..(self.isForever and "F" or "E").."|"..version("PatchTools").."|"..tostring(tonumber(self.clientBuild) or 0)}
    local function flag(name,v) lines[#lines+1]="Flag "..name.."="..(v and "1" or "0") end
    flag("suiteTrace",enabled())
    flag("combat",InCombatLockdown())
    flag("collector",BugGrabber and BugGrabber.GetErrorByID)
    for _,name in ipairs({"Vendor","Loot","LootConfirmations","DeleteConfirmation","Minimap","Quests","Tooltips","ActionBars","Phasing"}) do
        flag(name,self.modules[name])
    end
    for _,key in ipairs({"autoSell","autoRepair","extendedZoom","ghostColor","cooldownNumbers","autoLoot","fastLoot","simpleDelete","autoQuestAccept","autoQuestTurnIn","modernActionBar","tooltipIDs","tooltipPrices"}) do flag(key,self.db[key]) end
    local bags=_G.PatchToolsBags
    if bags and bags.db then
        lines[#lines+1]="Bags "..version("PatchToolsBags")
        for _,key in ipairs({"replaceBags","replaceBank","autoSortOnOpen","pawnUpgrades"}) do flag(key,bags.db[key]) end
        flag("nativeFallback",bags.nativeAfterBlockedUse)
        flag("bankOpen",bags.bankOpen)
        flag("sorting",bags.sorting)
    end
    if enabled() then
        restore()
        snapshot(lines,_G,"ContainerClick","ContainerFrameItemButton_OnClick")
        snapshot(lines,C_Container,"Use","UseContainerItem")
        snapshot(lines,C_Container,"Pickup","PickupContainerItem")
        snapshot(lines,_G,"UseAction","UseAction")
        snapshot(lines,_G,"Loot","LootSlot")
        snapshot(lines,_G,"Repair","RepairAllItems")
        snapshot(lines,_G,"Quest","GetQuestReward")
        snapshot(lines,ObjectiveTrackerFrame,"Tracker","Update")
        snapshot(lines,EditModeManagerFrame,"EditMode","editModeSystemAnchorDirty")
        local keys={}
        for key in pairs(counts) do
            if not key:match("^Maps%.") or self.reportMaps and self.reportMaps.db.mapTrace then keys[#keys+1]=key end
        end
        table.sort(keys)
        for _,key in ipairs(keys) do lines[#lines+1]="Count "..key.."="..counts[key] end
    end
    local maps=self.reportMaps
    if maps and maps.db.mapTrace then
        local ok,text=pcall(maps.MapReport,maps,true)
        if ok and type(text)=="string" and #text<=16000 then lines[#lines+1]=text
        else flag("mapUnavailable",true) end
    end
    return table.concat(lines,"\n")
end
function PT:OpenSuiteReport()
    if not self.db or InCombatLockdown() then
        if self.db then self:Print(self:T("REPORT_COMBAT")) end
        return
    end
    local maps=self.reportMaps
    if maps and maps.OpenMapTrace and (maps.supportsSuiteDialog or maps.db.mapTrace) then
        return maps:OpenMapTrace()
    end
    self:OpenDebugReport(self:BuildPortalReport(),true)
end
