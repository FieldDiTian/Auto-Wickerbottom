package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Rock=require("wicker_combat_rock")
local Live=require("wicker_commitment_live")
local function yes() return true end
local function no() return false end
local function entity(name)
    local i={prefab=name,IsValid=yes,components={}}
    function i:ListenForEvent(k,fn) self[k]=fn end
    function i:RemoveEventCallback(k,fn) if self[k]==fn then self[k]=nil end end
    return i
end
ACTIONS={MINE={},ATTACK={}}
local t=0
GetTime=function() return t end
local a,boss=entity("wickerbottom"),entity("rocky_boss")
local state={name="shield"}
boss.sg={currentstate=state}
local work={CanBeWorked=yes,GetWorkAction=function() return ACTIONS.MINE end,GetWorkLeft=function() return 4 end}
boss.components.workable=work
assert(Rock.Shell(boss)==work)
state.name="shield_end"
assert(not Rock.Shell(boss))
state.name="shield"
work.GetWorkLeft=function() return 0 end
assert(not Rock.Shell(boss))
boss.components.workable=nil
assert(not Rock.Shell(boss))
boss.components.health={IsDead=no}
a.IsNear=yes
a.Transform={GetWorldPosition=function() return 0,0,0 end}
local npc=entity("stalker_npc")
npc.cancorrupt=true
local nearby={}
TheSim={FindEntities=function() return nearby end}
local tracker={NeedsRitualOrgan=no}
TheWorld={HasTag=yes,components={atriumritualorgantracker=tracker}}
local blade,tool,censer=entity("sword_lunarplant"),entity("goldenpickaxe"),entity("thurible")
tool.components.tool={CanDoAction=yes}
censer.components.fueled={IsEmpty=yes}
local stock={blade,tool,censer}
a.components.inventory={Has=yes,FindItems=function(_,fn)
    local r={}
    for _,i in ipairs(stock) do if fn(i) then r[#r+1]=i end end
    return r
end}
assert(Rock.Plan(a,boss,false).key=="rocky_boss")
tracker.NeedsRitualOrgan=yes
assert(not Rock.Plan(a,boss,false))
assert(not Rock.Plan(a,boss,true))
nearby={npc}
assert(not Rock.Plan(a,boss,true))
censer.components.fueled.IsEmpty=no
assert(Rock.Plan(a,boss,true).npc==npc)
tool.components.finiteuses={GetUses=function() return 0 end}
assert(Rock.Plan(a,boss,true))
nearby={}
tracker.NeedsRitualOrgan=no
assert(not Rock.Plan(a,boss,false))

-- A shell, a disappearing original or a different shadow lobster isn't a win.
local c={key="rocky_boss_shadow"}
boss.GetPosition=function() return {} end
Rock.Start(c,a,boss,npc)
boss:newstate({statename="stalker_corruption_pre"})
boss.IsValid=no
local replacement=entity(c.key)
replacement.sg={currentstate={name="stalker_corruption_pst"}}
replacement.components.health={IsDead=no}
local distance=12
replacement.GetPosition=function() return {Dist=function() return distance end} end
nearby={replacement}
assert(not Rock.Update(c,a) and Live.Get(c)==boss)
distance=0
assert(not Rock.Update(c,a) and Live.Get(c)==replacement)
replacement:healthdelta({oldpercent=1,newpercent=.9,afflicter=a})
replacement:death({afflicter=a})
local claw,sketch=entity("atrium_ritual_organ_rocky"),entity("sketch")
sketch.GetSpecificSketchPrefab=function() return "chesspiece_rockyboss_shadow_sketch" end
local holder=npc
claw.components.inventoryitem={GetGrandOwner=function() return a end}
sketch.components.inventoryitem={GetGrandOwner=function() return holder end}
replacement:loot_prefab_spawned({loot=claw})
assert(not Rock.Update(c,a))
replacement:loot_prefab_spawned({loot=sketch})
assert(not Rock.Update(c,a))
-- A drop near a bank must allow the land planner to pick a waypoint.
holder=nil
assert(not Rock.Update(c,a))
a.sg={HasStateTag=no}
a.wormlight=entity("glow")
a.wormlight.components.spell={active=true,duration=100,lifetime=0}
a.components.health={GetPercent=function() return 1 end}
package.loaded.wicker_combat_duel={ClimateDish=no}
ACTIONS.PICKUP={}
BufferedAction=function(_,i,act) return {target=i,action=act} end
TheWorld.components.wicker_survivor={commitment=c}
local submitted
assert(Rock.Work({actor=a,submit=function(act) submitted=act end},c))
assert(submitted.target==sketch and not submitted.wickerDuelTarget and submitted.validfn())
holder=a
assert(not submitted.validfn())
assert(Rock.Update(c,a)=="victory")
Live.Unbind(c)
assert(not replacement.death and not replacement.healthdelta)

-- Assembly must not turn a wrong heart, an old mound or another
-- creature registered elsewhere into a successful NPC handoff.
local Stalker=require("wicker_combat_stalker")
local manager={StalkerExists=no}
TheWorld.components.stalkermanager=manager
TheWorld.state={isnight=true}
a.components.areaaware={CurrentlyInTag=no}
local heart=entity("shadowheart_infused")
heart.components.inventoryitem={GetGrandOwner=function() return a end}
local chosen
a.components.inventory.FindItem=function(_,test)
    if chosen and test(chosen) then return chosen end
end
local amount=8
a.components.inventory.Has=function() return amount>=8,amount end
chosen=entity("shadowheart")
local plan,why=Stalker.RitualPlan(a,{})
assert(not plan and why=="need infused heart and eight fossils")
chosen=heart
amount=7
assert(not Stalker.RitualPlan(a,{}))
TheWorld.state.isnight=false
amount=8
assert(not Stalker.RitualPlan(a,{}))
TheWorld.state.isnight=true
local mound=entity("fossil_stalker")
mound.form=2
local summoned
manager.GetStalker=function() return summoned end
local job={heart=heart,started=t,mound=mound,pt={}}
local who,reason=Stalker.RitualUpdate(a,job)
assert(not who and reason=="wrong ritual mound")
summoned=npc
job.given=t
mound.IsValid=no
npc.GetPosition=function() return {Dist=function() return distance end} end
distance=12
assert(not Stalker.RitualUpdate(a,job))
distance=0
assert(Stalker.RitualUpdate(a,job)==npc)


-- Stay on the far side of the player when a boss is walking closer.
-- If that patch is blocked, select the safest remaining deployable one.
summoned=nil
local piece=entity("fossil_piece")
local blocked=false
piece.components.deployable={CanDeploy=function(_,p) return not blocked or p.x> -2.99 end}
a.components.inventory.FindItem=function(_,test)
    for _,i in ipairs({heart,piece}) do if test(i) then return i end end
end
local vector={}
vector.__index=vector
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},vector) end
function vector.__add(p,q) return Vector3(p.x+q.x,0,p.z+q.z) end
function vector.__mul(p,n) return Vector3(p.x*n,0,p.z*n) end
function vector:Dist(q) return math.sqrt((self.x-q.x)^2+(self.z-q.z)^2) end
a.GetPosition=function() return Vector3(0,0,0) end
package.loaded.wicker_combat_duel.ClearLeg=yes
local target=Vector3(20,0,0)
assert(Stalker.RitualPlan(a,target).pt:Dist(target)==23)
blocked=true
local other=Stalker.RitualPlan(a,target).pt:Dist(target)
assert(other>22 and other<23)
assert(not Stalker.RitualPlan(a,Vector3(10,0,0)))
