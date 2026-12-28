-- The actual server and client handlers connected by a local RPC loop.
local fixture=assert(loadfile("playtest/unit/brain_meal_recovery.lua"))("fixture")
local a=fixture.actor
local s=TheWorld.components.wicker_survivor
local policy=require("wicker_craft_permission")
local clock=100
os.time=function() return clock end
local noop=function() end
local yes=function() return true end
local no=function() return false end
local client,server={},{}
local sent,shown,echo=0,{},0
local p={userid="player",IsValid=yes,HasTag=no,GUID=22}
AllPlayers={a,p}
a.userid=""
a._wickerBrain=nil
local G={TheNet={IsDedicated=no},ThePlayer=p,Networking_Say=function() echo=echo+1 end}
package.loaded["languages/loc"]={GetLocaleCode=function() return "zh" end}
STRINGS={NAMES={WICKERBOTTOM="薇克巴顿",EYEBRELLAHAT="眼球伞"}}
ChatHistory={OnSay=function(_,_,_,_,name,prefab,msg)
    assert(name=="薇克巴顿" and prefab=="wickerbottom")
    shown[#shown+1]=msg
end}
policy.Register({
    AddClientModRPCHandler=function(_,key,fn) client[key]=fn end,
    AddModRPCHandler=function(_,key,fn) server[key]=fn end,
    GetModRPC=function(_,key) return key end,
    GetClientModRPC=function(_,key) return key end,
    SendModRPCToClient=function(key,id,...) assert(id==p.userid);client[key](...) end,
    SendModRPCToServer=function(key,...) sent=sent+1;server[key](p,...) end
},G)
s._craftChat=policy.Send
function s.inst:DoPeriodicTask(_,fn) return {Cancel=noop,tick=fn} end
local function say(text,userid,private,emote)
    G.Networking_Say(p.GUID,userid or p.userid,"player","wilson",text,{},private,emote)
end
function GetValidRecipe(name) return {name=name,product=name=="eye_recipe" and "eyebrellahat" or name} end
local paid,buffered=0,{}
local builder={IsBuildBuffered=function(_,name) return buffered[name] end}
function builder:DoBuild(name)
    if self.fail then return false end
    if not buffered[name] then paid=paid+1 end
    buffered[name]=nil
    return true
end
function builder:BufferBuild(name) paid=paid+1;buffered[name]=true end
a.components.builder=builder
policy.Attach(s,a)
local h={actor=a}
assert(policy.Check({actor=p},{name="torch"}))
assert(not builder:DoBuild("eye_recipe") and paid==0 and shown[1]:find("眼球伞"))
local first=s._craftQuestion.id
assert(policy.Waiting(h,"eyebrellahat") and policy.Waiting(h,"torch"))
s.craftPermissions={axe=1}
assert(not policy.Waiting(h,"axe") and not policy.Waiting({actor=p},"axe"))
assert(not builder:DoBuild("torch") and #shown==1)
say("1","another")
say("1",nil,true)
say("2",nil,false,true)
say("pick 1")
say("12")
assert(echo==5 and sent==0 and paid==0)
say(" 1 ")
assert(sent==1 and builder:DoBuild("eye_recipe") and builder:DoBuild("eyebrellahat") and paid==2)
say("1");assert(sent==1)
assert(not builder:DoBuild("torch"))
server.reply(p,first,1)
server.reply(p,s._craftQuestion.id,8)
assert(s._craftQuestion and paid==2)
say("2")
builder.fail=true
assert(not builder:DoBuild("torch"))
builder.fail=false
assert(builder:DoBuild("torch") and not builder:DoBuild("torch") and paid==3)
say("3")
assert(not builder:DoBuild("torch") and not s._craftQuestion and paid==3)
assert(not builder:BufferBuild("campfire") and not buffered.campfire)
say("2")
builder:BufferBuild("campfire")
assert(buffered.campfire and builder:DoBuild("campfire") and paid==4)
builder:BufferBuild("campfire")
local q=s._craftQuestion
clock=159;q.timer.tick()
assert(s._craftQuestion==q)
clock=160;say("1")
assert(not s._craftQuestion and not buffered.campfire and paid==4)
builder:BufferBuild("campfire")
assert(not s._craftQuestion and paid==4)
TheWorld.state.cycles=TheWorld.state.cycles+1
assert(not builder:DoBuild("campfire") and s._craftQuestion)
clock=220;s._craftQuestion.timer.tick()
assert(not s._craftQuestion and paid==4)
function a:GetSaveRecord() return {prefab=self.prefab},{} end
package.loaded.wicker_resources.SavePigWaits=function() return {},{} end
s.soloPlayer=true
TheNet={IsDedicatedOfflineCluster=yes}
local clients={}
function GetPlayerClientTable() return clients end
assert(builder:DoBuild("pickaxe") and not s._craftQuestion)
assert(not builder:DoBuild("torch"),"explicit denial still applies")
clients[1]=p
assert(not builder:DoBuild("shovel") and s._craftQuestion)
say("3")
-- An empty live server is not a development run. The offline grant
-- never edits the player's stored decision or spends a one-shot answer.
s.soloPlayer=nil
s._developmentTest=true
assert(not builder:DoBuild("torch"))
clients[1]=nil
assert(builder:DoBuild("torch") and builder:DoBuild("campfire"))
assert(not policy.Blocked(h,{name="torch"}) and not policy.Waiting(h,"torch"))
assert(s.craftPermissions.torch==3 and not s._craftQuestion)
TheNet.IsDedicatedOfflineCluster=no
assert(not builder:DoBuild("torch"))
TheNet.IsDedicatedOfflineCluster=yes
s._developmentTest=nil
assert(not builder:DoBuild("torch"))
s._developmentTest=true
local saved=s:OnSave()
local restored=require("components/wicker_survivor")(TheWorld)
restored:OnLoad(saved)
assert(restored.craftPermissions.eyebrellahat==1 and restored.craftPermissions.torch==3)
assert(not restored.soloPlayer and not restored._developmentTest)
assert(not restored._craftQuestion and not restored._craftOnce and restored.craftSerial==s.craftSerial)
print("PASS public chat, per-product permissions, single-use receipts, timers and world save round trip")
