-- Lua 5.1. Run from the project root.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local guard=require("wicker_test_observer")
local now,queue,ticket,reads=0,{},nil,0
local fakeClients={}
local function yes() return true end
function GetTime() return now end
function GetPlayerClientTable() return fakeClients end
TheNet={IsDedicated=yes,IsDedicatedOfflineCluster=yes,
    GetClientTableForUser=function(_,id)
        for _,row in ipairs(fakeClients) do if row.userid==id then return row end end
    end}
TheSim={
    CheckPersistentStringExists=function(_,key,done)
        assert(key=="server_temp/wicker_test_observer")
        reads=reads+1; done(ticket~=nil)
    end,
    GetPersistentString=function(_,key,done) done(true,ticket) end}
local function world()
    TheWorld={ismastersim=true,components={wicker_survivor={}},ListenForEvent=function(w,k,fn) w.joined=fn end,
        DoTaskInTime=function(_,delay,fn) queue[#queue+1]=fn end}
    return TheWorld
end
local function make(prefab,id,userid)
    local p={prefab=prefab,userid=userid,IsValid=yes,HasTag=function(_,t)return t=="player" end,
        Network={GetNetworkID=function() return id end},
        components={hunger={current=90},sanity={current=80},health={currenthealth=70,invincible=false,
            IsDead=function()return false end}}}
    function p:ListenForEvent(event,fn)
        assert(event=="invincibletoggle" and not self.onToggle)
        self.onToggle=fn
    end
    function p.components.health:SetInvincible(v)
        self.invincible=v
        if p.onToggle then p:onToggle({invincible=v}) end
    end
    return p
end
local function advance()
    now=now+.5; local due=queue; queue={}
    for _,fn in ipairs(due) do fn() end
end
local function guarded(p)return p.components.health.invincible end
local tok=("ab"):rep(16)
local bot=make("wickerbottom",501,"")
local test=make("wilson",502,"OU_WILSON")
local teammate=make("wilson",503,"OU_TEAM")
local unrelated=make("willow",504,"OU_WILLOW")
AllPlayers={bot,test,teammate,unrelated}
fakeClients={{prefab="wilson",userid=test.userid},{prefab="wilson",userid=teammate.userid},{prefab="willow",userid=unrelated.userid}}
local w=world(); w.components.wicker_survivor.actor=bot
TheNet.IsDedicatedOfflineCluster=function()return false end
guard.Install(w); assert(not w.joined and reads==0)
TheNet.IsDedicatedOfflineCluster=yes
guard.Install(w); assert(w.joined and not guarded(test) and #queue==0)
ticket="wait "..tok; w.joined(w,test); assert(#queue==1)
ticket="grant "..tok.." 502 OU_TEAM"; advance()
assert(not guarded(test) and not guarded(teammate),"same prefab or userid alone is insufficient")
ticket="grant "..tok.." 501 -"; advance()
assert(not guarded(bot))
ticket="grant "..tok.." 502 OU_WILSON"
table.remove(fakeClients,1); advance(); assert(not guarded(test),"puppet without a native client is ineligible")
fakeClients[#fakeClients+1]={prefab="wilson",userid=test.userid}
advance()
assert(guarded(test) and not guarded(teammate) and not guarded(unrelated) and not guarded(bot) and #queue==0)
test.components.health:SetInvincible(false)
guard.Install(w)
test.components.health:SetInvincible(false)
assert(guarded(test) and #queue==0 and not bot.onToggle and not teammate.onToggle and not unrelated.onToggle,
    "the stategraph's late clear must only rearm the registered Wilson")
assert(test.components.health.currenthealth==70 and test.components.hunger.current==90 and test.components.sanity.current==80)
ticket=nil
local rejoin=make("wilson",600,test.userid)
AllPlayers={bot,teammate,rejoin}
w.joined(w,rejoin); assert(guarded(rejoin) and not guarded(teammate) and #queue==0)
local guest=make("wilson",700,"")
local other=make("wilson",701,"")
fakeClients={{prefab="wilson",userid=""},{prefab="wilson",userid=""}}
AllPlayers={bot,guest,other}
ticket="grant "..tok.." 700 -"; w.joined(w,guest)
assert(guarded(guest) and not guarded(other) and not guarded(bot))
guest.components.health:SetInvincible(false)
test.components.health:SetInvincible(false)
assert(guarded(guest) and not guarded(test) and not other.onToggle)
ticket=nil; w.joined(w,other); assert(not guarded(other) and #queue==0,"empty userid grants no standing permission")
ticket="wait "..tok; w.joined(w,other)
for _=1,150 do advance() end
assert(#queue==0 and not guarded(other),"abandoned ticket eventually stops checking")
print("PASS private observer identity, two Wilsons, stock bot, actual network client, rejoin, blank-id, late stategraph toggles and bounded wait")
