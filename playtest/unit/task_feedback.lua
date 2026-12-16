-- Server decisions -> local client or linked shard -> in-game Wickerbottom line.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local feedback=require("wicker_feedback")
local log=require("wicker_debug_log")
local language="zh"
package.loaded["languages/loc"]={GetLocaleCode=function() return language end}
local elapsed=1
GetTime=function() return elapsed end
STRINGS={NAMES={WICKERBOTTOM="薇克巴顿",BOOK_GARDENING="应用园艺学",ICEBOX="冰箱"},ACTIONS={RUMMAGE="打开"}}
local function player(name,bot) return {userid=name,HasTag=function() return bot end} end
local holder,friend,bot=player("holder"),player("friend"),player("bot",true)
AllPlayers={holder,friend,bot}
TheWorld={meta={session_identifier="surface"},components={},state={cycles=1,time=.2,phase="day"}}
local owner={}
TheWorld.components.wicker_survivor=owner
local lines,user,wire={},nil,{}
ChatHistory={OnSay=function(_,_,_,_,name,prefab,s)
    assert(name=="薇克巴顿" and prefab=="wickerbottom")
    lines[#lines+1]={user=user,text=s}
end}
local client,shard
feedback.Register({
    AddClientModRPCHandler=function(_,_,f) client=f end,
    AddShardModRPCHandler=function(_,_,f) shard=f end,
    GetClientModRPC=function(_,k) return k end, GetShardModRPC=function(_,k) return k end,
    SendModRPCToClient=function(k,id,...) assert(k=="explain");user=id;client(...) end,
    SendModRPCToShard=function(k,id,...)
        assert(k=="relay" and id=="cave")
        wire[#wire+1]={...}
    end,
})
log.Install(nil,"test",true)
local o={id=42,kind="read",user="holder",book="book_gardening"}
owner.playerOrder=o
local t={id="player_order"}
local why="理智不足，当前 67.50，至少需要 76.75 / Not enough sanity (67.50, need 76.75)"
feedback.Order(o,"failed",why)
owner.lastPlayerOrder="#42 "..why
owner.playerOrder={id=43,kind="mine",user="friend"}
feedback.Task(owner,"failed",t,owner.lastPlayerOrder)
assert(#lines==1 and lines[1].user=="holder")
local msg=lines[1].text
assert(msg:find("应用园艺学") and msg:find("理智不足") and msg:find("76.75",1,true) and not msg:find("Not enough"))
local rows=log.Lines()
assert(#rows==1 and rows[1]:find("order=42") and rows[1]:find("book=book_gardening") and rows[1]:find("67.50",1,true))
feedback.Task(owner,"waiting",t,"重新检查当前指令 / Rechecking the order · target changed")
feedback.Task(owner,"waiting",t,"重新检查当前指令 / Rechecking the order · target changed")
assert(#lines==2 and lines[2].user=="friend" and lines[2].text:find("目标状态已改变"))
feedback.Order(owner.playerOrder,"timeout","矿石无法到达 / Cannot reach the rocks")
assert(#lines==3 and lines[3].text:find("等待超时") and lines[3].text:find("矿石无法到达"))
local chore={id="store",inProgress={target="icebox",action="RUMMAGE"}}
feedback.Task(owner,"failed",chore,"container in use")
feedback.Task(owner,"failed",chore,"container in use")
assert(#lines==5 and lines[4].text:find("冰箱") and lines[5].text:find("其他玩家"))
feedback.Task(owner,"unavailable",{id="standby"},"待机中 / Standing by at the mark")
feedback.Task(owner,"waiting",t,"等候出锅，已做 5 锅 / Waiting for the pots, 5 made")
feedback.Task(owner,"waiting",{id="player_order",wait={signal="combat_cooldown"}},"native attack cooldown")
feedback.Task(owner,"replanned",{id="survive_pursuit"},"combat window changed")
assert(#lines==5)
language="en"
feedback.Refused(holder,"move","目标不可到达 / Cannot reach the mark")
assert(#lines==6 and lines[6].text:find("Cannot reach") and not lines[6].text:find("目标"))
-- The sender stays in the caves, with only her Guide holder on the surface.
AllPlayers={friend,bot}
TheWorld.components.wicker_shard_travel={peers={cave=true},Peer=function()return {session="elsewhere"} end}
feedback.Order(o,"failed",why)
assert(#lines==6 and #wire==1)
AllPlayers={holder,friend}
shard("other",unpack(wire[1]))
assert(#lines==6,"stale session")
TheWorld.meta.session_identifier="elsewhere"
shard("other",unpack(wire[1]))
assert(#lines==7 and lines[7].user=="holder" and lines[7].text:find("Not enough sanity"))
print("PASS Guide failures, native chat, local and remote delivery, deduplication, bilingual causes and debug log")
