local _, PT = ...
PT.copyReportAPI = 1

local function Plain(value)
    return tostring(value or "unknown"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[%c]", " ")
end

function PT:BuildStatusReport()
    local lines={"PatchTools settings"}
    for _,key in ipairs({"autoSell","autoRepair","extendedZoom","ghostColor","cooldownNumbers","autoLoot","fastLoot","minimapIcon","boeRollConfirm","confirmLootBind","confirmEquipBind","simpleDelete","phaseInitial","phaseSoon","phaseSound","phaseLead","phaseDuration","phaseChat"}) do
        lines[#lines+1]=key..": "..tostring(self.db and self.db[key])
    end
    local read=GetCVar or (C_CVar and C_CVar.GetCVar)
    for _,key in ipairs({"cameraDistanceMaxZoomFactor","ffxDeath","countdownForCooldowns","autoLootDefault"}) do
        local ok,value=false,nil
        if read then ok,value=pcall(read,key) end
        lines[#lines+1]=key..": "..Plain(ok and value or nil)
    end
    return table.concat(lines,"\n")
end

function PT:BuildDebugReport()
    local api = C_AddOns or {}
    local count = api.GetNumAddOns or GetNumAddOns
    local info = api.GetAddOnInfo or GetAddOnInfo
    local metadata = api.GetAddOnMetadata or GetAddOnMetadata
    local loaded = api.IsAddOnLoaded or IsAddOnLoaded
    local version, build, _, interface = GetBuildInfo()
    local lines = {"PatchTools diagnostic report", "PatchTools: " .. Plain(self.version),
        "Game: " .. Plain(self.gameLabel) .. " / " .. Plain(version) .. " / build " .. Plain(build) .. " / interface " .. Plain(interface),
        "Locale: " .. Plain(GetLocale()), "Combat: " .. tostring(InCombatLockdown and InCombatLockdown() or false),
        "UI scale: " .. Plain(UIParent:GetEffectiveScale())}
    local groups = {loaded = {}, enabled = {}, disabled = {}, unknown = {}}
    if count and info then
        for index = 1, count() do
            local name = info(index)
            if name then
                local state
                if api.GetAddOnEnableState then state = api.GetAddOnEnableState(name, UnitName("player"))
                elseif GetAddOnEnableState then state = GetAddOnEnableState(UnitName("player"), index) end
                local group = loaded and loaded(name) and "loaded" or
                    (state == nil and "unknown" or (state == 0 and "disabled" or "enabled"))
                local entry = Plain(name) .. " — " .. Plain(metadata and metadata(name, "Version"))
                groups[group][#groups[group] + 1] = entry
            end
        end
        for _, key in ipairs({"loaded", "enabled", "disabled", "unknown"}) do
            local entries = groups[key]
            table.sort(entries, function(a, b) return a:lower() < b:lower() end)
            lines[#lines + 1] = ""
            local label = ({loaded="Loaded addons", enabled="Enabled, not loaded (including load-on-demand)",
                disabled="Disabled addons", unknown="Not loaded, enable state unavailable"})[key]
            lines[#lines + 1] = label .. " (" .. #entries .. "):"
            for _, entry in ipairs(entries) do lines[#lines + 1] = entry end
        end
    else
        lines[#lines + 1] = "Addon list unavailable."
    end
    lines[#lines+1]="\n"..self:BuildStatusReport()
    local keys={}
    for key,provider in pairs(self.diagnosticProviders or {}) do
        if type(key)=="string" and type(provider)=="function" then keys[#keys+1]=key end
    end
    table.sort(keys)
    for _,key in ipairs(keys) do
        local ok,result=pcall(self.diagnosticProviders[key])
        lines[#lines+1]="\n"..Plain(key).." diagnostics:"
        lines[#lines+1]=ok and type(result)=="string" and result:sub(1,16000) or "Unavailable."
    end
    if self.BuildLuaErrorReport then lines[#lines+1]="\n"..self:BuildLuaErrorReport() end
    local report=table.concat(lines,"\n")
    -- Choose a fence longer than any error text's backticks, so a pasted
    -- stack cannot accidentally break the GitHub details block.
    local fence=3
    for run in report:gmatch("`+") do fence=math.max(fence,#run+1) end
    fence=string.rep("`",fence)
    return "<details>\n<summary>PatchTools diagnostics</summary>\n\n"..fence.."text\n"..report.."\n"..fence.."\n</details>"
end

function PT:OpenDebugReport(text,portal)
    local frame = self.debugWindow
    if not frame then
        frame = CreateFrame("Frame", "PatchToolsDebugReport", UIParent, "BackdropTemplate")
        self.debugWindow = frame
        frame:SetSize(600, 440); frame:SetPoint("CENTER")
        -- Options and its nested controls already occupy the DIALOG strata.
        frame:SetFrameStrata("FULLSCREEN_DIALOG")
        frame:SetClampedToScreen(true); frame:EnableMouse(true); frame:SetMovable(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", frame.StartMoving)
        frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
        frame:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Tooltips\\UI-Tooltip-Border", edgeSize=8})
        frame:SetBackdropColor(.055, .045, .035, 1); frame:SetBackdropBorderColor(.48, .37, .23, 1)
        local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 14, -12); title:SetText(self:T("DEBUG_TITLE"))
        local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hint:SetPoint("TOPLEFT", 14, -40); hint:SetWidth(550); hint:SetJustifyH("LEFT")
        frame.hint=hint
        local url=CreateFrame("EditBox",nil,frame)
        url:SetPoint("TOPLEFT",14,-76); url:SetSize(550,24)
        url:SetAutoFocus(false); url:SetFontObject("GameFontNormal")
        url:SetScript("OnMouseUp",function(box) box:SetFocus(); box:HighlightText() end)
        url:SetScript("OnEscapePressed",function() frame:Hide() end)
        frame.url=url
        local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -2, -2)
        local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 14, -76); scroll:SetPoint("BOTTOMRIGHT", -34, 14)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true); edit:SetFontObject("ChatFontNormal"); edit:SetAutoFocus(false)
        edit:SetWidth(550); edit:SetHeight(1); edit:SetMaxLetters(0)
        edit:SetScript("OnEscapePressed", function() frame:Hide() end)
        edit:SetScript("OnTextChanged", function() scroll:UpdateScrollChildRect() end)
        scroll:SetScrollChild(edit)
        frame.edit, frame.scroll = edit, scroll
        frame:SetScript("OnHide", function() edit:ClearFocus() end)
        UISpecialFrames[#UISpecialFrames + 1] = "PatchToolsDebugReport"
    end
    local scale = math.max(.5, math.min(1, (UIParent:GetWidth()-24)/600, (UIParent:GetHeight()-24)/440))
    frame.hint:SetText(self:T(portal and "REPORT_COPY" or "DEBUG_COPY"))
    frame.url:SetText(portal and "https://reports.taskwolf.de/" or "")
    frame.url:SetShown(portal==true)
    frame.scroll:ClearAllPoints()
    frame.scroll:SetPoint("TOPLEFT",14,portal and -110 or -76)
    frame.scroll:SetPoint("BOTTOMRIGHT",-34,14)
    frame:SetScale(scale); frame:Show()
    frame.edit:SetText(type(text)=="string" and text or self:BuildDebugReport()); frame.scroll:SetVerticalScroll(0)
    frame.edit:SetFocus(); frame.edit:HighlightText()
end
