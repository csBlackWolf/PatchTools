local pt={}
assert(loadfile(MODULE_PATH or 'DiagnosticErrors.lua'))('PatchTools',pt)
local old=BugGrabber
BugGrabber=nil
assert(pt:BuildLuaErrorReport():find('unavailable',1,true))
local db={
    {session=1,message='OLD ERROR',stack='OLD STACK'},
    {session=2,message='|cffff0000Current error|r',stack='line one\nline two',locals='PRIVATE LOCALS',counter=3},
}
BugGrabber={GetDB=function() return db end,GetSessionId=function() return 2 end}
local report=pt:BuildLuaErrorReport()
assert(report:find('Current error',1,true) and report:find('line one\nline two',1,true))
assert(report:find('3',1,true) and not report:find('OLD',1,true))
assert(not report:find('PRIVATE',1,true) and not report:find('|c',1,true))
assert(#db==2 and db[2].counter==3,'never mutate the collector')
BugGrabber.GetDB=function() return {} end
assert(pt:BuildLuaErrorReport():find('No errors captured in this session.',1,true))
BugGrabber.GetDB=function() error('collector failed') end
assert(pt:BuildLuaErrorReport():find('unavailable',1,true),'collector failures must not throw')
BugGrabber.GetDB=function() return false end
assert(pt:BuildLuaErrorReport():find('unavailable',1,true))
BugGrabber.GetDB=function() return db end
BugGrabber.GetSessionId=function() error('failed') end
assert(pt:BuildLuaErrorReport():find('unavailable',1,true),'do not include old sessions on session API failure')
BugGrabber.GetSessionId=function() return nil end
assert(pt:BuildLuaErrorReport():find('unavailable',1,true))
BugGrabber.GetSessionId=function() return 2 end
db={false,{session=2,message={},stack={}}, {session=2,message='valid',stack=false}}
assert(pt:BuildLuaErrorReport():find('valid',1,true),'skip malformed entries and tolerate missing stack')
db={}
for i=1,8 do db[i]={session=2,message='error-'..i..' '..string.rep('x',7000),stack=string.rep('s',7000),locals='PRIVATE'} end
report=pt:BuildLuaErrorReport()
assert(report:find('error-8',1,true) and report:find('error-4',1,true))
assert(not report:find('error-3',1,true),'only newest five distinct errors')
assert(#report<32000,'bound the copied error report')
assert(report:find('truncated',1,true),'explain truncation')
assert(not report:find('PRIVATE',1,true))
BugGrabber=old
print('PASS: current-session error report, absent/broken collector, malformed entries, no locals, bounded newest errors.')
