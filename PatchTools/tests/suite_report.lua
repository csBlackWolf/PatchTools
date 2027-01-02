local env=setmetatable({}, {__index=_G})
env._G=env
local callbacks,combat,notices={},true,0
local handler
env.CreateFrame=function() return {RegisterEvent=function() end,SetScript=function(_,_,fn) handler=fn end} end
env.GetTime=function() return 5 end
env.InCombatLockdown=function() return combat end
env.EventRegistry={RegisterCallback=function(_,key,fn) callbacks[key]=fn end}
env.C_AddOns={GetAddOnMetadata=function(name) return name=="PatchTools" and "0.9.0-local.diagnostics.1" or "0.1.6" end}
env.DEFAULT_CHAT_FRAME={}
env.C_Timer={After=function(_,fn) fn() end}
env.C_Container={UseContainerItem=function() end}
env.issecurevariable=function() return false,"PatchToolsBags" end
env.issecretvalue=function(x) return x=="hidden" end
env.BugGrabber={GetErrorByID=function() return {message="PatchTools/Vendor.lua:31: PRIVATE"} end}
local pt={db={suiteTrace=true},modules={Vendor={}},clientBuild="70938",isForever=true,
    Print=function() notices=notices+1 end,T=function(_,s) return s end}
assert(loadfile("SuiteReport.lua","t",env))("PatchTools",pt)
handler(nil,"PLAYER_LOGIN")
handler(nil,"ADDON_ACTION_BLOCKED","hidden","UseAction")
handler(nil,"ADDON_ACTION_FORBIDDEN","PatchToolsBags","C_Container.UseContainerItem()")
callbacks["BugGrabber.BugGrabbed"](nil,1)
assert(notices==0)
combat=false
handler(nil,"PLAYER_REGEN_ENABLED")
assert(notices==1)
pt:ReportActivity("VendorOpen")
pt:ReportActivity("PRIVATE")
local bare=pt:BuildPortalReport()
assert(not bare:find("PRIVATE") and not bare:find("BLOCKED") and not bare:find("PatchToolsMaps"))
assert(bare:find("PT.Vendor:31=1",1,true) and bare:find("Security Use=Bags",1,true))
assert(bare:find("Bags.ADDON_ACTION_FORBIDDEN.UseContainerItem.combat=1",1,true))
env.PatchToolsBags={db={replaceBags=true}}
pt.reportMaps={db={mapTrace=true},MapReport=function() return "PatchToolsMaps 0.4.0-terrain.42 / Forever\nBuild 70938 / BugGrabber yes\nRecording=true customFrame=true\nRefresh n=2" end}
local combined=pt:BuildPortalReport()
assert(combined:find("Bags 0.1.6",1,true) and combined:find("Refresh n=2",1,true))
pt.db.suiteCounters.counts["PRIVATE"]=1
assert(loadfile("SuiteReport.lua","t",env))("PatchTools",pt)
handler(nil,"PLAYER_LOGIN")
local restored=pt:BuildPortalReport()
assert(restored:find("PT.Vendor:31=1",1,true) and not restored:find("PRIVATE"))
assert(restored:find("Bags.ADDON_ACTION_FORBIDDEN.UseContainerItem.combat=1",1,true))
assert(notices==1)
pt.clientBuild="70939"
assert(loadfile("SuiteReport.lua","t",env))("PatchTools",pt)
handler(nil,"PLAYER_LOGIN")
assert(not pt:BuildPortalReport():find("PT.Vendor:31",1,true))
assert(pt.db.previousSuiteCounters.counts["PT.Vendor:31"]==1)
pt:ClearSuiteTrace()
assert(not pt.db.previousSuiteCounters and not pt.db.suiteCounters)
pt.db.suiteTrace=false
pt.reportMaps.db.mapTrace=false
pt.isForever=false
handler(nil,"ADDON_ACTION_BLOCKED","PatchTools","UseAction")
local era=pt:BuildPortalReport()
assert(not era:find("Count ") and not era:find("Security ") and not era:find("PatchToolsMaps"))
print("PASS suite reports and combat suppression")
return bare,combined,era
