local _, PT = ...
local module = {}
PT:RegisterModule("Phasing", module)

-- Verified against the Forever branch of Blizzard_SocialToast/SocialToast.lua.
-- SHARD_TRANSFER_IMMINENT has no documented time payload; use the native query.
local function Remaining()
    if type(GetEvictionTimeRemaining) ~= "function" then return nil end
    local ok, seconds = pcall(GetEvictionTimeRemaining)
    if ok and not (issecretvalue and issecretvalue(seconds)) and type(seconds) == "number" and seconds == seconds and math.abs(seconds) < math.huge then
        return seconds
    end
end
function module:Lead()
    local value = tonumber(PT.db.phaseLead) or 60
    if value ~= value then value = 60 end
    return math.max(1, math.min(600, math.floor(value)))
end
function module:Duration()
    local value = tonumber(PT.db.phaseDuration) or 10
    if value ~= value then value = 10 end
    return math.max(1, math.min(60, math.floor(value)))
end
function module:Alert(seconds, soon, test)
    if PT.ReportActivity then PT:ReportActivity("PhaseAlert") end
    local message
    if seconds and seconds > 0 then
        message = PT:T(soon and "PHASE_ALERT_SOON" or "PHASE_ALERT_INITIAL", PT:FormatTime(seconds))
    else
        message = PT:T("PHASE_ALERT_PENDING")
    end
    if test then message = PT:T("PHASE_TEST_PREFIX") .. message end
    self.label:SetText(message)
    self.label:SetTextColor(1, soon and 0.25 or 0.8, 0.1)
    self.display:Show()
    self.hideAt = GetTime() + self:Duration()
    if PT.db.phaseChat ~= false then PT:Print(message) end
    if PT.db.phaseSound and PlaySound then
        PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
    end
end
local function CanOffer()
    return PT.db.phaseOffer and IsResting and IsResting() and not InCombatLockdown()
        and not UnitAffectingCombat("player") and not UnitIsDeadOrGhost("player")
end
local function Confirm()
    return C_PlayerInteractionManager and C_PlayerInteractionManager.ShardTransferConfirm
end
function module:Offer(seconds)
    if not self.linkHandler or self.offerLink or not seconds or seconds<=0 or not CanOffer() then return end
    if not Confirm() and not StaticPopup_Show then return end
    self.offerNumber=(self.offerNumber or 0)+1
    self.offerLink="addon:PatchTools:refresh:"..GetServerTime()..":"..self.offerNumber
    PT:Print(PT:T("PHASE_LINK").." |H"..self.offerLink.."|h|cff44ff99["..PT:T("PHASE_NOW").."]|r|h")
end
function module:ClickOffer(link,button)
    if not self.active or not self.offerLink or not PT.db.phaseOffer
        or (issecretvalue and (issecretvalue(link) or issecretvalue(button)))
        or link~=self.offerLink or button~="LeftButton" then return end
    local seconds=Remaining()
    if not seconds or seconds<=0 then return end
    if not CanOffer() then PT:Print(PT:T("PHASE_WAIT")); return end
    -- Some clients return nil even if the request has no effect.
    -- A second deliberate click may reopen Blizzard's dialog while still pending.
    if self.confirmed then
        if GetTime()-self.confirmed>=2 and StaticPopup_Show then StaticPopup_Show("SHARD_TRANSFER_IMMINENT_EVENT") end
        return
    end
    local confirm=Confirm()
    if type(confirm)=="function" then
        local ok,result=pcall(confirm)
        if ok and result~=false then self.confirmed=GetTime(); return end
    end
    if StaticPopup_Show then StaticPopup_Show("SHARD_TRANSFER_IMMINENT_EVENT") end
end
function module:Reset()
    self.offerLink,self.confirmed=nil,nil
    self.active, self.initialSent, self.soonSent = false, false, false
    self.display:Hide()
    self.hideAt = nil
end
function module:Evaluate(seconds)
    if not self.active then return end
    self:Offer(seconds)
    local urgent = seconds ~= nil and seconds <= self:Lead()
    -- A late announcement produces one urgent alert, not two overlapping sounds.
    if urgent and PT.db.phaseSoon and not self.soonSent then
        self.soonSent, self.initialSent = true, true
        self:Alert(seconds, true)
    elseif PT.db.phaseInitial and not self.initialSent then
        self.initialSent = true
        self:Alert(seconds, false)
    end
end
function module:SettingsChanged()
    if PT.supportsPhasing == false then return end
    PT.db.phaseLead = self:Lead()
    PT.db.phaseDuration = self:Duration()
    if not PT.db.phaseInitial and not PT.db.phaseSoon then
        self.display:Hide()
        self.hideAt = nil
    end
    -- Do not replay an already delivered alert when changing its settings.
end
function module:Initialize()
    if PT.supportsPhasing == false then self.supported = false; return end
    PT.db.phaseLead = self:Lead()
    PT.db.phaseDuration = self:Duration()
    self.display = CreateFrame("Frame", "PatchToolsPhaseAlert", UIParent)
    self.display:SetSize(700, 90)
    self.display:SetPoint("TOP", UIParent, "TOP", 0, -180)
    self.display:SetFrameStrata("HIGH")
    self.display:EnableMouse(false)
    self.label = self.display:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    self.label:SetAllPoints()
    self.label:SetJustifyH("CENTER")
    self.display:Hide()
    self.frame = CreateFrame("Frame")
    self.supported = type(GetEvictionTimeRemaining) == "function"
    for _, event in ipairs({"SHARD_TRANSFER_IMMINENT", "SHARD_TRANSFER_CANCELLED", "SHARD_TRANSFER"}) do
        local ok = pcall(self.frame.RegisterEvent, self.frame, event)
        if not ok then self.supported = false end
    end
    if EventRegistry and EventRegistry.RegisterCallback then
        self.linkHandler=true
        EventRegistry:RegisterCallback("SetItemRef",function(_,link,_,button)
            self:ClickOffer(link,button)
        end,self)
    end
    self.frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    self.frame:RegisterEvent("PLAYER_UPDATE_RESTING")
    self.frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    self.frame:SetScript("OnEvent", function(_, event)
        if event == "SHARD_TRANSFER_IMMINENT" then
            if not self.active then self.initialSent, self.soonSent = false, false end
            self.active = true
            self:Evaluate(Remaining())
        elseif event == "PLAYER_UPDATE_RESTING" or event == "PLAYER_REGEN_ENABLED" then
            -- Recover a countdown even when its initial notification was missed.
            if not IsResting or not IsResting() then
                if event == "PLAYER_UPDATE_RESTING" and not self.confirmed then self.offerLink=nil end
                return
            end
            if not CanOffer() then return end
            local seconds=Remaining()
            if seconds and seconds>0 then
                self.active=true
                self:Offer(seconds)
            end
        elseif event == "PLAYER_ENTERING_WORLD" then
            self:Reset()
            local seconds = Remaining()
            if seconds and seconds > 0 then
                self.active = true
                self:Evaluate(seconds)
            end
        else
            self:Reset()
        end
    end)
    local elapsedTotal = 0
    self.frame:SetScript("OnUpdate", function(_, elapsed)
        if self.hideAt and GetTime() >= self.hideAt then
            self.display:Hide()
            self.hideAt = nil
        end
        elapsedTotal = elapsedTotal + elapsed
        if elapsedTotal < 0.1 then return end
        elapsedTotal = 0
        -- Query the server-managed countdown, never infer completion from zero.
        if self.active then self:Evaluate(Remaining()) end
    end)
end

function module:OpenOptions()
    if PT.supportsPhasing == false then return end
    PT:OpenOptions()
    PT:SelectOptionsPage("phase")
    self.options = PT.optionPages.phase
end
