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
    if test then
        message = PT:T("PHASE_TEST_PREFIX") .. message
        if not self.active and PT.db.phasePanel then
            self.previewUntil = GetTime() + 20
            self:UpdatePanel(20, true)
        end
    end
    self.label:SetText(message)
    self.label:SetTextColor(1, soon and 0.25 or 0.8, 0.1)
    self.display:Show()
    self.hideAt = GetTime() + self:Duration()
    if PT.db.phaseChat ~= false then PT:Print(message) end
    if PT.db.phaseSound and PlaySound then
        PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
    end
end
local function Ready()
    return not InCombatLockdown() and not UnitAffectingCombat("player") and not UnitIsDeadOrGhost("player")
end
local function CanOffer()
    return PT.db.phaseOffer and IsResting and IsResting() and Ready()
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
    self:RequestTransfer()
end
function module:RequestTransfer()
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
-- Keep Blizzard's timer running. Leave protected frames and the confirmation popup alone.
local function NativeVisibility(self, frame, conceal)
    if not frame or (frame.IsProtected and frame:IsProtected()) then return end
    local saved = self.nativeState[frame]
    if conceal and frame:IsShown() then
        if not saved then
            saved = {alpha=frame:GetAlpha(), mouse=frame:IsMouseEnabled()}
            self.nativeState[frame] = saved
        end
        if frame:GetAlpha() ~= 0 then frame:SetAlpha(0) end
        if frame:IsMouseEnabled() then frame:EnableMouse(false) end
    elseif saved then
        frame:SetAlpha(saved.alpha)
        frame:EnableMouse(saved.mouse)
        self.nativeState[frame] = nil
    end
end
function module:Native(conceal)
    NativeVisibility(self, ShardTransferImminentFrame, conceal)
    NativeVisibility(self, ShardTransferImminentMinimizeButton, conceal)
end
function module:Position()
    local pos = PT.windowDB or PT.db
    self.panel:ClearAllPoints()
    if type(pos.phaseX)=="number" and type(pos.phaseY)=="number" then
        self.panel:SetPoint("CENTER", UIParent, "CENTER", pos.phaseX, pos.phaseY)
    else
        self.panel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 36, 280)
    end
end
function module:ResetPosition()
    local pos = PT.windowDB or PT.db
    pos.phaseX,pos.phaseY = nil,nil
    if self.panel then self:Position() end
end
function module:ClickPanel()
    if not PT.db.phasePanel or not self.active or self.previewUntil or not Ready() then return end
    local seconds=Remaining()
    if not seconds or seconds<=0 then return end
    if (IsResting and IsResting()) or IsShiftKeyDown() then
        self:RequestTransfer()
    elseif StaticPopup_Show then
        StaticPopup_Show("SHARD_TRANSFER_IMMINENT_EVENT")
    end
end
function module:CreatePanel()
    self.nativeState={}
    local panel=CreateFrame("Frame","PatchToolsPhasePanel",UIParent,"BackdropTemplate")
    self.panel=panel
    panel:Hide()
    panel:SetSize(356,68)
    panel:SetFrameStrata("DIALOG")
    panel:SetFrameLevel(60)
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=14,
        insets={left=3,right=3,top=3,bottom=3}})
    panel:SetBackdropColor(.045,.034,.025,.97)
    panel:SetBackdropBorderColor(.93,.73,.36,1)
    self:Position()
    panel:SetScript("OnDragStart",function(f) f:StartMoving() end)
    panel:SetScript("OnDragStop",function(f)
        f:StopMovingOrSizing()
        local x,y=f:GetCenter()
        local cx,cy=UIParent:GetCenter()
        if x and cx then
            local pos=PT.windowDB or PT.db
            pos.phaseX,pos.phaseY=x-cx,y-cy
            self:Position()
        end
    end)
    panel:SetScript("OnHide",function(f) f:StopMovingOrSizing() end)
    local title=panel:CreateFontString(nil,"OVERLAY","GameFontNormal")
    title:SetPoint("TOPLEFT",14,-11)
    title:SetText(PT:T("NAV_PHASE"))
    self.clock=panel:CreateFontString(nil,"OVERLAY","GameFontHighlightLarge")
    self.clock:SetPoint("BOTTOMLEFT",14,14)
    local button=CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
    self.action=button
    button:SetSize(166,30)
    button:SetPoint("RIGHT",-12,0)
    button:SetText(PT:T("PHASE_NOW"))
    button:SetScript("OnClick",function() self:ClickPanel() end)
    local bar=CreateFrame("StatusBar",nil,panel)
    self.progress=bar
    bar:SetPoint("BOTTOMLEFT",10,7)
    bar:SetPoint("BOTTOMRIGHT",-10,7)
    bar:SetHeight(3)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetMinMaxValues(0,1)
end
function module:UpdatePanel(seconds,preview)
    local visible=PT.db.phasePanel and (preview or self.active) and seconds and seconds>0
    if not visible then
        self.panel:Hide()
        self:Native(false)
        return
    end
    local remaining=math.ceil(seconds)
    local ready=not preview and Ready() and (not self.confirmed or GetTime()-self.confirmed>=2)
    local resting=ready and IsResting and IsResting()
    if not preview then self.span=math.max(self.span or 0,seconds) end
    if self.lastSecond~=remaining or self.lastPreview~=preview then
        self.lastSecond,self.lastPreview=remaining,preview
        self.clock:SetText((preview and PT:T("PHASE_TEST_PREFIX") or "")..("%d:%02d"):format(math.floor(remaining/60),remaining%60))
    end
    self.progress:SetValue(seconds/(preview and 20 or self.span))
    self.progress:SetStatusBarColor(1,remaining<=self:Lead() and .26 or .73,.12)
    self.action:SetEnabled(ready)
    self.action:SetAlpha(resting and (.78+.22*math.cos(GetTime()*5)) or 1)
    self.panel:Show()
    self:Native(not preview)
end
function module:Reset()
    self.previewUntil,self.span=nil,nil
    self.panel:Hide()
    self:Native(false)
    self.offerLink,self.confirmed=nil,nil
    self.active, self.initialSent, self.soonSent = false, false, false
    self.display:Hide()
    self.hideAt = nil
end
function module:Evaluate(seconds)
    if not self.active then return end
    self.previewUntil=nil
    self:UpdatePanel(seconds)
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
    if not PT.db.phasePanel then self.previewUntil=nil end
    if self.panel and not self.previewUntil then self:UpdatePanel(Remaining()) end
    -- Do not replay an already delivered alert when changing its settings.
end
function module:Initialize()
    if PT.supportsPhasing == false then self.supported = false; return end
    PT.db.phaseLead = self:Lead()
    PT.db.phaseDuration = self:Duration()
    self:CreatePanel()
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
            -- Recover pending transfers independently of the optional chat link.
            if event=="PLAYER_UPDATE_RESTING" and not IsResting() and not self.confirmed then
                self.offerLink=nil
            end
            local seconds=Remaining()
            if seconds and seconds>0 and (PT.db.phasePanel or CanOffer()) then
                self.active=true
                self.previewUntil=nil
            end
            if self.active then
                self:UpdatePanel(seconds)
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
        if self.active then
            self:Evaluate(Remaining())
        elseif self.previewUntil then
            local left=self.previewUntil-GetTime()
            if left<=0 then self.previewUntil=nil end
            self:UpdatePanel(left,true)
        end
    end)
end

function module:OpenOptions()
    if PT.supportsPhasing == false then return end
    PT:OpenOptions()
    PT:SelectOptionsPage("phase")
    self.options = PT.optionPages.phase
end
