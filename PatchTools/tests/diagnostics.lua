local pt = PatchTools
local originalAPI = C_AddOns
local entries = {
    {name="Zulu", version="3.2", loaded=true, enabled=2},
    {name="PatchToolsBags", version="0.1.2", loaded=true, enabled=2},
    {name="Alpha", version="|cffffffff1.0|r", loaded=true, enabled=2},
    {name="Demand", version="2.0", enabled=2},
    {name="Disabled", enabled=0},
}
local function entry(name)
    for _, value in ipairs(entries) do if value.name == name then return value end end
    error("Unknown addon " .. tostring(name))
end
C_AddOns = {
    GetNumAddOns=function() return #entries end,
    GetAddOnInfo=function(index) return entries[index].name, "Title", "notes" end,
    GetAddOnMetadata=function(name, field) assert(field=="Version"); return entry(name).version end,
    IsAddOnLoaded=function(name) return entry(name).loaded, false end,
    GetAddOnEnableState=function(name, character) assert(character==UnitName("player")); return entry(name).enabled end,
}
local report = pt:BuildDebugReport()
assert(report:find("Loaded addons (3):",1,true))
assert(report:find("Enabled, not loaded (including load-on-demand) (1):",1,true))
assert(report:find("Disabled addons (1):",1,true))
assert(report:find("Alpha — 1.0",1,true) < report:find("Zulu — 3.2",1,true))
assert(report:find("PatchToolsBags — 0.1.2",1,true))
assert(report:find("Disabled — unknown",1,true))
assert(not report:find(UnitName("player"),1,true) and not report:find(GetRealmName(),1,true),'no character or realm names in report')
assert(not report:find("|c",1,true))
assert(report:find('<details>',1,true) and report:find('</details>',1,true),'GitHub-ready expandable report')
pt:OpenOptions()
pt:OpenSuiteReport()
assert(pt.debugWindow:IsShown() and pt.debugWindow.strata=="FULLSCREEN_DIALOG",
    "report must appear above the settings controls")
assert(pt.debugWindow.url:IsShown() and pt.debugWindow.edit:GetText():match("^PT3|"))
pt.debugWindow:Hide()
local previousMaps=pt.reportMaps
local opened=0
pt.reportMaps={db={mapTrace=false},supportsSuiteDialog=true,OpenMapTrace=function() opened=opened+1 end}
SlashCmdList.PATCHTOOLS('report')
pt.reportMaps.db.mapTrace=true
SlashCmdList.PATCHTOOLS('debug')
assert(opened==2 and not pt.debugWindow:IsShown())
pt.reportMaps=previousMaps
SlashCmdList.PATCHTOOLS('status')
assert(pt.debugWindow:IsShown() and pt.debugWindow.edit:GetText()==report,'status opens copy window')
pt:OpenDebugReport('A supplied module status\nsecond line')
assert(pt.debugWindow.edit:GetText()=='A supplied module status\nsecond line','module text must be copied unchanged')
pt.diagnosticProviders={Synthetic=function() return 'synthetic module status' end,
    Broken=function() error('synthetic failure') end}
assert(pt:BuildDebugReport():find('synthetic module status',1,true))
assert(pt:BuildDebugReport():find('Unavailable.',1,true),'broken provider must not prevent copying')
pt.diagnosticProviders=nil
local collector=BugGrabber
BugGrabber={GetDB=function() return {{session=9,message='synthetic ``` error',stack='test stack',locals='PRIVATE'}} end,
    GetSessionId=function() return 9 end}
local errors=pt:BuildDebugReport()
assert(errors:find('synthetic ``` error',1,true) and errors:find('````text',1,true),
    'error backticks must not close the report fence')
assert(not errors:find('PRIVATE',1,true),'never copy locals')
BugGrabber=collector
SlashCmdList.PATCHTOOLS(" DEBUG ")
assert(pt.debugWindow:IsShown() and pt.debugWindow.edit:GetText():match("^PT3|"))
assert(pt.debugWindow.url:GetText()=="https://reports.taskwolf.de/")
assert(not pt.debugWindow.edit:GetText():find("Zulu"))
entries[1].version="3.3"
SlashCmdList.PATCHTOOLS("status")
assert(pt.debugWindow.edit:GetText():find("Zulu — 3.3",1,true),'each invocation refreshes the report')
pt.debugWindow.edit.scripts.OnEscapePressed()
assert(not pt.debugWindow:IsShown())
local legacy = C_AddOns
C_AddOns=nil
GetNumAddOns=legacy.GetNumAddOns; GetAddOnInfo=legacy.GetAddOnInfo
GetAddOnMetadata=legacy.GetAddOnMetadata; IsAddOnLoaded=legacy.IsAddOnLoaded
GetAddOnEnableState=function(character,index) assert(character==UnitName("player")); return entries[index].enabled end
assert(pt:BuildDebugReport():find("Disabled addons (1):",1,true),'legacy API fallback')
GetNumAddOns=nil; GetAddOnInfo=nil
assert(pt:BuildDebugReport():find("Addon list unavailable.",1,true))
C_AddOns=originalAPI
GetAddOnMetadata=nil; IsAddOnLoaded=nil; GetAddOnEnableState=nil
print("PASS: debug report with versions, load states, copy window, refresh, legacy APIs and no character names.")
