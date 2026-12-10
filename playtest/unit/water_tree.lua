-- Lua 5.1. Keep the route, crop policy and settlement logic live. The
-- fixture controls native land/boat support, stock counters and actions.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local recipe={ingredients={{type="fig",amount=2},{type="glommerfuel",amount=1}}}
function GetValidRecipe(id) return id=="treegrowthsolution" and recipe end
RoundBiasedUp=math.ceil
TUNING={SHADE_CANOPY_RANGE_SMALL=8,WATERTREE_PILLAR_CANOPY_BUFFER=2}
local vec={};vec.__index=vec
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},vec) end
vec.__add=function(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
vec.__sub=function(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
vec.__mul=function(a,n) return Vector3(a.x*n,0,a.z*n) end
function vec:Get() return self.x,0,self.z end
function vec:DistSq(b) return (self.x-b.x)^2+(self.z-b.z)^2 end
function vec:Dist(b) return math.sqrt(self:DistSq(b)) end
local function pt(x,z) return Vector3(x,0,z or 0) end
local function yes() return true end
local function no() return false end
ACTIONS={PICK={extra_arrive_dist=function(_,dest)
    local x=dest:GetPoint()
    return x>0 and .75 or 0
end},ADVANCE_TREE_GROWTH={},WALKTO={}}
function BufferedAction(a,target,action,item,p)
    return {action=action,GetActionPoint=function() return p end}
end
local guid=0
local function entity(name,x,radius)
    guid=guid+1
    local v={prefab=name,GUID=guid,p=pt(x),components={},tags={},IsInLimbo=no}
    function v:IsValid() return not self.removed end
    function v:GetPosition() return self.p end
    function v:GetPhysicsRadius() return radius end
    function v:HasAnyTag(...) for _,id in ipairs({...}) do if self.tags[id] then return true end end end
    v.Transform={GetWorldPosition=function() return v.p:Get() end}
    return v
end
local deck=entity("boat",3,2)
deck.components.walkableplatform={}
local map={IsPointNearHole=no}
function map:GetPlatformAtPoint(x,y,z)
    if deck and pt(x,z):DistSq(deck.p)<=2^2 then return deck end
end
function map:IsPassableAtPoint(x,y,z,water,landOnly) return x<=0 or not landOnly and self:GetPlatformAtPoint(x,y,z)~=nil end
TheWorld={Map=map,Pathfinder={IsClear=yes}}
local tree=entity("oceantree",1,.8)
tree.override_treegrowthsolution_fn=yes
tree.components.growable={stage=1};tree.components.timer={TimerExists=function() return tree.cooldown end}
local vine=entity("oceanvine",1,0)
vine.components.pickable={product="fig",CanBePicked=function() return not vine.empty end,caninteractwith=true}
local actor=entity("wickerbottom",-4,.5)
local counts,held,reserve={fig=2,glommerfuel=1},{},{}
local inv={Has=function(_,id,n) return (held[id] or 0)>=n,held[id] or 0 end}
actor.components.inventory,actor.components.builder=inv,{ingredientmod=1}
actor.components.embarker={}
function actor:GetCurrentPlatform() return map:GetPlatformAtPoint(self.p:Get()) end
local loco={allow_platform_hopping=true,GetHopDistance=function() return 3 end,GetSpeedMultiplier=function() return 1 end,IsValidDestinationPlatform=yes}
function loco:ScanForPlatformInDir_Internal(from,m,x,z,dx,dz,steps,_,step,nodelay)
    assert(nodelay and step==.5)
    for i=1,steps do
        local p=pt(x+dx*i*step,z+dz*i*step)
        if m:IsPassableAtPoint(p:Get()) then
            local nextBoat=m:GetPlatformAtPoint(p:Get())
            if nextBoat~=from then return true,p.x,p.z,nextBoat end
        end
    end
    return false
end
actor.components.locomotor=loco
package.loaded.wicker_knowledge={Plan=function(h,id)
    assert(id=="treegrowthsolution")
    return counts.fig-(reserve.fig or 0)>=2 and counts.glommerfuel>(reserve.glommerfuel or 0)
        and h.technology and {kind="craft"} or nil
end}
local WaterTree=require("wicker_watertree")
local tool=entity("treegrowthsolution",0,0)
tool.components.inventoryitem={GetGrandOwner=function() return actor end}
function inv:FindItem(fn)
    if (held.treegrowthsolution or 0)>0 and fn(tool) then return tool end
end
local h={actor=actor,technology=true,available=yes,nearby={},room=true,goal=0}
function h:reserved(id) return reserve[id] or 0 end
function h:target() return self.goal end
function h:canReceive() return self.room end
function h:held(id) return (held[id] or 0)>0 and tool end
function h:counts() return counts end
function h:fetch(id,n,valid) self.last={"fetch",id,n,valid}; return true end
function h:craft(id) self.last={"craft",id}; return true end
function h:action(v,action,item,valid,settled)
    assert(valid());self.last={"action",action,valid,settled};return true
end
h.submit=function(leg) h.last={"walk",leg} end
local s={home=pt(-12),counts=counts}
local function options()
    local result={}
    WaterTree.Observe(h,s,{tree,vine},function(v,kind,item,_,_,_,extra)
        local p=extra or {};p.entity,p.kind,p.item=v,kind,item;result[item]=p
    end)
    return result
end
local function work(p) assert(WaterTree.Work(h,s,p));return h.last end
-- Growing by itself at stages 1 and 2 costs no figs or Glommer's goop.
tree.components.growable.stage=1;assert(not next(options()))
tree.components.growable.stage=2;assert(not next(options()))
tree.components.growable.stage=3
local p=assert(options().treegrowthsolution)
assert(work(p)[1]=="craft")
h.technology=false;assert(not options().treegrowthsolution);h.technology=true
counts.treegrowthsolution=1
local withdraw=work(p);assert(withdraw[1]=="fetch" and withdraw[4]())
reserve.treegrowthsolution=1;assert(not withdraw[4]());reserve.treegrowthsolution=nil
held.treegrowthsolution=1
local step=work(p);assert(step[1]=="walk" and step[2].validfn())
actor.p=step[2]:GetActionPoint()
assert(actor.p.x<=0 and actor.p:Dist(tree.p)<1.45)
local use=work(p);assert(use[2]==ACTIONS.ADVANCE_TREE_GROWTH)
tool.components.inventoryitem.islockedinslot=true;assert(not use[3]());tool.components.inventoryitem.islockedinslot=nil
reserve.treegrowthsolution=1;assert(not use[3]());reserve.treegrowthsolution=nil
held.treegrowthsolution,counts.treegrowthsolution=0,0
assert(not use[4]({}))
tree.supertall_growth_progress=1;tree.cooldown=true;tree.components.growable=nil
assert(use[4]({}) and not options().treegrowthsolution)
tree.cooldown=false;assert(options().treegrowthsolution)
-- Respect team fig reserves while collecting the missing crafting ingredient,
-- including when the main fridge target has already been met.
reserve.fig=2
local fig=assert(options().fig);assert(fig.supplyTree==tree)
h.room=false;assert(not options().fig and not WaterTree.Work(h,s,fig));h.room=true
actor.p=pt(-.1)
local pick=work(fig);assert(pick[2]==ACTIONS.PICK)
held.fig,counts.fig=1,3;assert(not pick[4]({wickerPicked=false}));assert(pick[4]({wickerPicked=true}))
vine.empty=true;assert(not options().fig);vine.empty=false
-- A distant boat is not a bridge. If already standing aboard, its deck
-- can be used; sliding away during an approach immediately cancels it.
tree.p=pt(10);vine.p=pt(10);deck.p=pt(9)
actor.p=pt(-5);h.goal=8;assert(not next(options()))
actor.p=pt(7.1);fig=assert(options().fig)
local deckLeg=work(fig);assert(deckLeg[1]=="walk" and deckLeg[2].validfn())
deck.p=pt(20);assert(not deckLeg[2].validfn())
-- A moored boat within one native hop offers a working stand. On an
-- ordinary full pack the matching fig stack is admissible if it still fits.
deck.p=pt(3);vine.p=pt(4.9);actor.p=pt(-2)
fig=assert(options().fig)
local boarding=work(fig);assert(boarding[1]=="walk" and boarding[2].validfn())
deck.p=pt(15);assert(not boarding[2].validfn() and not options().fig)
-- A home canopy can hang over the edge of the 28-unit work area.
deck=nil;actor.p=pt(-39);vine.p=pt(-42);tree.p=pt(100)
s.home=pt(-10);h.nearby={entity("oceantree_pillar",-36,1)}
assert(options().fig);h.nearby={};assert(not options().fig)
print("PASS mature water-tree care, native growth and stock evidence, fig budget, coastal and boat approaches")
