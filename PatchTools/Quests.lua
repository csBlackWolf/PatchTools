local _, PT = ...
local Quests = {}
PT:RegisterModule("Quests", Quests)

local function CharacterKey()
    if UnitGUID and UnitGUID("player") then return UnitGUID("player") end
    return (UnitName("player") or "player") .. "-" .. (GetRealmName() or "")
end

function Quests:GetScales()
    local result = {}
    -- PawnIsInitialized is private to Pawn.lua, not an exported global.
    -- Its public character identity and scale API become available on login.
    if not PawnPlayerFullName or not PawnGetAllScalesEx or not PawnCommon
        or (IsLoggedIn and not IsLoggedIn()) then return result end
    local _, _, classID = UnitClass("player")
    local ok, scales = pcall(PawnGetAllScalesEx)
    if not ok or type(scales) ~= "table" then return result end
    for _, entry in ipairs(scales) do
        local scale = PawnCommon.Scales and PawnCommon.Scales[entry.Name]
        if entry.IsVisible and scale and (not scale.ClassID or scale.ClassID == classID) then
            result[#result + 1] = {name=entry.Name, label=entry.LocalizedName or entry.Name}
        end
    end
    return result
end

function Quests:GetSelectedScale()
    local saved = PT.db.questScales
    return type(saved) == "table" and saved[CharacterKey()] or nil
end

function Quests:SetSelectedScale(name)
    if type(PT.db.questScales) ~= "table" then PT.db.questScales = {} end
    PT.db.questScales[CharacterKey()] = name
end

function Quests:ResolveScale()
    local scales, selected = self:GetScales(), self:GetSelectedScale()
    for _, scale in ipairs(scales) do
        if scale.name == selected then return selected end
    end
    -- A saved but unavailable scale must never silently choose another spec.
    if not selected and #scales == 1 then return scales[1].name end
end

function Quests:ChooseReward(count)
    if not PT.db.pawnQuestRewards or not PawnGetItemData or not PawnIsItemAnUpgrade
        or not PawnCanItemHaveStats or not GetQuestItemLink then return end
    local scale = self:ResolveScale()
    if not scale then return end
    local candidate, best, tied = nil, 0, false
    local vendor, highest, priceTie, pricesReady = nil, 0, false, PT.db.pawnVendorFallback and GetQuestItemInfo
    for index = 1, count do
        local link = GetQuestItemLink("choice", index)
        if not link then return end -- Wait for all rewards, including competing choices.
        local info = C_Item and C_Item.GetItemInfo or GetItemInfo
        if not info then return end
        local name, _, _, _, level, _, _, _, _, _, price = info(link)
        if not name or not level or level > UnitLevel("player") then return end
        if pricesReady then
            local _, _, quantity = GetQuestItemInfo("choice", index)
            if type(price) ~= "number" or not (price >= 0 and price < math.huge)
                or type(quantity) ~= "number" or not (quantity >= 1 and quantity < math.huge) then
                pricesReady = false
            else
                local total = price * quantity
                if total > highest then
                    vendor, highest, priceTie = index, total, false
                elseif total == highest then priceTie = true end
            end
        end
        if PawnCanItemHaveStats(link) then
            local ok, item = pcall(PawnGetItemData, link)
            if not ok or not item or not item.Link or not item.Stats then return end
            local success, upgrades, _, _, _, needsEnhancements = pcall(PawnIsItemAnUpgrade, item)
            if not success or needsEnhancements then return end
            for _, upgrade in ipairs(upgrades or {}) do
                local name = upgrade.ScaleName or upgrade[1]
                local gain = upgrade.PercentUpgrade or upgrade[3]
                if name == scale then
                    if type(gain) ~= "number" or gain ~= gain or math.abs(gain) == math.huge then return end
                    if gain > 0 then
                        if gain > best + 0.00000001 then
                            candidate, best, tied = index, gain, false
                        elseif math.abs(gain - best) <= 0.00000001 and candidate ~= index then
                            tied = true
                        end
                    end
                end
            end
        end
    end
    if tied then return end
    if candidate then return candidate end
    if pricesReady and not priceTie then return vendor end
end

function Quests:RunOnce(stage, id, fn, ...)
    local key = stage .. ":" .. tostring(id)
    if self.lastAction == key then return end
    self.lastAction = key
    fn(...)
end

local function secret(v)
    return issecretvalue and issecretvalue(v)
end

local function empty(count, list)
    if count then
        local n=count()
        return not secret(n) and n==0
    end
    local rows=list and list()
    return not secret(rows) and type(rows)=="table" and next(rows)==nil
end

-- GossipOptionUIInfo.icon is a file ID, not Enum.GossipNpcOption.
local services={[132050]=true, [132060]=true, [528409]=true} -- banker, vendor, auctioneer
-- 93461 only asks for an introduction. The seven listening prompts belong
-- to 92596 and can remain available as lore after the objective is done.
local rathirilOptions={[136139]=true,[136138]=true,[136137]=true,[136136]=true,
    [136135]=true,[136134]=true,[136133]=true}
local function listening()
    local log=C_QuestLog
    if not PT.isForever or not PT.db.autoRathiril or not log or not log.IsOnQuest then return false end
    local active=log.IsOnQuest(92596)
    if secret(active) or not active then return false end
    if log.IsComplete then
        local done=log.IsComplete(92596)
        if secret(done) or done then return false end
        if done==false then return true end
    end
    local rows=log.GetQuestObjectives and log.GetQuestObjectives(92596)
    if secret(rows) or type(rows)~="table" then return false end
    local row=rows[1]
    return not secret(row) and type(row)=="table" and not secret(row.finished) and row.finished==false
end
local function singleOption()
    local api=C_GossipInfo
    if not api or not api.GetOptions then return end
    local options=api.GetOptions()
    if secret(options) or type(options)~="table" or #options~=1 then return end
    local opt=options[1]
    if secret(opt) or type(opt)~="table" then return end
    for _,field in ipairs({"icon","status","rewards","spellID","cost","flags","selectOptionWhenOnlyOption",
        "gossipOptionID","orderIndex","name","overrideIconID"}) do
        if secret(opt[field]) then return end
    end
    if (opt.status or 0)~=0 or (opt.cost or 0)~=0 or (opt.spellID or 0)~=0
        or (opt.rewards and next(opt.rewards)) or (opt.flags or 0)>=4 then return end
    -- The stock frame already handles some single options. Never select twice.
    if opt.selectOptionWhenOnlyOption and api.ForceGossip and not api.ForceGossip() then return end
    local guid=UnitGUID("npc")
    if secret(guid) or type(guid)~="string" then return end
    local npc=guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    if not npc then return end
    if npc=="251903" and rathirilOptions[opt.gossipOptionID] then
        if not api.SelectOption or not listening() then return end
        return guid.."|"..opt.gossipOptionID,api.SelectOption,opt.gossipOptionID,true
    end
    if not empty(api.GetNumActiveQuests,api.GetActiveQuests)
        or not empty(api.GetNumAvailableQuests,api.GetAvailableQuests) then return end
    local discs=npc=="7172"
    if discs then
        if not PT.db.autoDiscs or not C_QuestLog or not C_QuestLog.IsOnQuest then return end
        local active=C_QuestLog.IsOnQuest(2278)
        if secret(active) or not active then return end
    elseif not PT.db.autoServices or not services[opt.icon] or
        ((opt.overrideIconID or 0)~=0 and opt.overrideIconID~=opt.icon) then return end
    local selectOption,id
    if api.SelectOptionByIndex and type(opt.orderIndex)=="number" then
        selectOption,id=api.SelectOptionByIndex,opt.orderIndex
    elseif api.SelectOption and type(opt.gossipOptionID)=="number" then
        selectOption,id=api.SelectOption,opt.gossipOptionID
    else return end
    local key=guid.."|"..tostring(opt.icon).."|"..tostring(id)
    if discs then
        -- Consecutive pages can reuse the same index and option ID.
        local body=api.GetText and api.GetText()
        if secret(body) then return end
        key=table.concat({guid,opt.gossipOptionID or "",opt.name or "",body or ""},"|")
    end
    return key,selectOption,id,discs
end

function Quests:ScheduleGossip()
    if self.gossipManual or (not PT.db.autoServices and not PT.db.autoDiscs and not PT.db.autoRathiril) then return end
    local key,_,_,dialogue=singleOption()
    if not key or self.gossipLast==key or (self.gossipPending and self.gossipPending.key==key) then return end
    local ticket={key=key}
    self.gossipPending=ticket
    C_Timer.After(dialogue and .25 or 0,function()
        if self.gossipPending~=ticket then return end
        self.gossipPending=nil
        if IsShiftKeyDown() then self.gossipManual=true; return end
        if InCombatLockdown() then return end
        local current,selectOption,id=singleOption()
        if current~=key then return end
        self.gossipLast=key
        selectOption(id) -- Leave all confirmation dialogs to the player.
    end)
end

function Quests:Handle(event)
    if event=="GOSSIP_CLOSED" then
        self.gossipLast,self.gossipManual=nil,nil
    elseif event=="GOSSIP_SHOW" and IsShiftKeyDown and IsShiftKeyDown() then
        self.gossipManual=true
    end
    if event~="GOSSIP_SHOW" or self.gossipManual then self.gossipPending=nil end
    if PT.ReportActivity then PT:ReportActivity("QuestEvent") end
    if event == "QUEST_FINISHED" or event == "GOSSIP_CLOSED" then
        self.lastAction, self.rewardQuest = nil, nil
        return
    end
    if not PT.db or (IsShiftKeyDown and IsShiftKeyDown())
        or (InCombatLockdown and InCombatLockdown()) then return end
    if event == "GOSSIP_SHOW" then
        self.rewardQuest = nil
        if PT.db.autoQuestTurnIn and C_GossipInfo and C_GossipInfo.GetActiveQuests then
            for _, quest in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
                if quest.isComplete and quest.questID and C_GossipInfo.SelectActiveQuest then
                    self:RunOnce("active", quest.questID, C_GossipInfo.SelectActiveQuest, quest.questID)
                    return
                end
            end
        end
        if PT.db.autoQuestAccept and C_GossipInfo and C_GossipInfo.GetAvailableQuests then
            local quest = (C_GossipInfo.GetAvailableQuests() or {})[1]
            if quest and quest.questID and C_GossipInfo.SelectAvailableQuest then
                self:RunOnce("available", quest.questID, C_GossipInfo.SelectAvailableQuest, quest.questID)
                return
            end
        end
        self:ScheduleGossip()
    elseif event == "QUEST_GREETING" then
        self.rewardQuest = nil
        if PT.db.autoQuestTurnIn and GetNumActiveQuests and GetActiveTitle and SelectActiveQuest then
            for index = 1, GetNumActiveQuests() do
                local title, complete = GetActiveTitle(index)
                if complete then self:RunOnce("greeting-active", title, SelectActiveQuest, index); return end
            end
        end
        if PT.db.autoQuestAccept and GetNumAvailableQuests and GetNumAvailableQuests() > 0 and SelectAvailableQuest then
            self:RunOnce("greeting-available", 1, SelectAvailableQuest, 1)
        end
    elseif event == "QUEST_DETAIL" then
        self.rewardQuest = nil
        local id = GetQuestID and GetQuestID()
        if PT.db.autoQuestAccept and id and id > 0 and AcceptQuest then
            self:RunOnce("accept", id, AcceptQuest)
        end
    elseif event == "QUEST_PROGRESS" then
        self.rewardQuest = nil
        local id = GetQuestID and GetQuestID()
        if PT.db.autoQuestTurnIn and id and id > 0 and IsQuestCompletable and IsQuestCompletable() and CompleteQuest then
            self:RunOnce("complete", id, CompleteQuest)
        end
    elseif event == "QUEST_COMPLETE" or event == "QUEST_ITEM_UPDATE" then
        local id = GetQuestID and GetQuestID()
        if event == "QUEST_ITEM_UPDATE" and (not self.rewardQuest or id ~= self.rewardQuest) then return end
        if not PT.db.autoQuestTurnIn or not id or id <= 0 or not GetNumQuestChoices or not GetQuestReward then return end
        self.rewardQuest = id
        local count = GetNumQuestChoices()
        if type(count) ~= "number" or count < 0 then return end
        local choice = count <= 1 and 1 or self:ChooseReward(count)
        if choice then self:RunOnce("reward", id, GetQuestReward, choice) end
    end
end

function Quests:Initialize()
    if self.events then return end
    self.events = CreateFrame("Frame")
    for _, event in ipairs({"GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS",
        "QUEST_COMPLETE", "QUEST_ITEM_UPDATE", "QUEST_FINISHED", "GOSSIP_CLOSED"}) do
        self.events:RegisterEvent(event)
    end
    self.events:SetScript("OnEvent", function(_, event) self:Handle(event) end)
end
