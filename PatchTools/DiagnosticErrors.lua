local _, PT = ...

-- Return a bounded, read-only report of BugGrabber errors from this session.
-- No locals, saved configuration, chat, character names or active error hooks.
function PT:BuildLuaErrorReport()
    local unavailable="Lua errors: collector unavailable."
    local collector=BugGrabber
    if type(collector)~="table" or type(collector.GetDB)~="function"
        or type(collector.GetSessionId)~="function" then return unavailable end
    local ok,db=pcall(collector.GetDB,collector)
    local sessionOK,session=pcall(collector.GetSessionId,collector)
    if not ok or type(db)~="table" or not sessionOK or type(session)~="number"
        or session~=session or session<0 or session==math.huge then return unavailable end
    local function Text(value)
        if type(value)~="string" then return "" end
        value=value:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            :gsub("[%z\1-\8\11\12\14-\31]", "")
        if #value>2800 then
            -- Avoid ending a truncated string halfway through a UTF-8 codepoint.
            value=value:sub(1,2800):gsub("[\194-\244][\128-\191]*$", "").."\n[truncated]"
        end
        return value
    end
    local lines={"Lua errors (BugGrabber, current session; newest first):"}
    local count=0
    for index=#db,1,-1 do
        local entry=db[index]
        if type(entry)=="table" and entry.session==session and type(entry.message)=="string" then
            if count==5 then lines[#lines+1]="[older errors truncated]"; break end
            count=count+1
            local occurrences=type(entry.counter)=="number" and entry.counter or 1
            lines[#lines+1]="\nError "..count.." (occurrences: "..tostring(occurrences)..")"
            lines[#lines+1]=Text(entry.message)
            if type(entry.stack)=="string" then lines[#lines+1]=Text(entry.stack) end
        end
    end
    if count==0 then return "No errors captured in this session." end
    return table.concat(lines,"\n")
end
