-- Smoke at home is put out by hand, flames with a filled watering can (E05).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local V={};V.__index=V
local function v3(x,z) return setmetatable({x=x,y=0,z=z},V) end
function V:DistSq(q) return (q.x-self.x)^2+(q.z-self.z)^2 end
function V:Dist(q) return math.sqrt(self:DistSq(q)) end
TUNING={FIRE_DETECTOR_RANGE=15}
ACTIONS={SMOTHER={},POUR_WATER={},EQUIP={}}
TheWorld={state={issummer=true,isday=true,temperature=90,wetness=0},components={},HasTag=function() return false end}
package.loaded.wicker_home_range={StorageRadius=30}
local things={}
TheSim={FindEntities=function(_,x,_,z,r,must,_,any)
    local out={}
    for _,v in ipairs(things) do
        local tag=v.state=="burning" and "fire" or v.state=="smoke" and "smolder"
        local ok=tag and v.at:Dist(v3(x,z))<=r and (not must or must[1]==tag)
        if ok and any then ok=any[1]==tag or any[2]==tag end
        if ok then out[#out+1]=v end
    end
    return out
end}
local function thing(name,x,state)
    local v={prefab=name,at=v3(x,0),state=state,IsValid=yes}
    v.GetPosition=function() return v.at end
    v.components={burnable={IsBurning=function() return v.state=="burning" end,IsSmoldering=function() return v.state=="smoke" end}}
    return v
end
local can
local health={currenthealth=100}
local actor={HasTag=function() return false end,GetPosition=function() return v3(0,0) end,
    components={health=health,inventory={FindItem=function(_,fn) return can and fn(can) and can or nil end}}}
local did
local h={actor=actor,available=yes,action=function(_,v,action,item,valid,settled,label)
    assert(valid());did={v=v,action=action,item=item,label=label};v.state=nil;assert(settled());return true end}
local F=require("wicker_flingomatic")
local home=v3(0,0)
assert(not F.Plan(h,home) and not F.Urgent(h,home),"nothing alight")
local chest=thing("treasurechest",8,"smoke")
things={chest}
local rows={}
local p=F.Plan(h,home,nil,rows)
assert(p.kind=="smother" and p.target==chest and p.urgent and rows[1]==p and F.Urgent(h,home))
assert(F.Work(h,home,p) and did.action==ACTIONS.SMOTHER and not did.item)
chest.state="burning"
assert(not F.ByHand(h,home),"flames need water")
can={HasTag=function(_,t) return t=="wateringcan" end,IsValid=yes,components={finiteuses={GetUses=function() return 5 end},
    inventoryitem={GetGrandOwner=function() return actor end}}}
p=F.ByHand(h,home)
local held=false
can.components.equippable={IsEquipped=function() return held end}
h.inventoryAction=function(_,item,action,valid) assert(item==can and valid());held=true;return true end
function BufferedAction(_,v,action,item) return {v=v,action=action,item=item,AddSuccessAction=function() end} end
h.submit=function(a) assert(a.validfn());did=a end
did=nil
assert(p.kind=="douse" and F.Work(h,home,p) and held and not did,"in the hand first")
assert(F.Work(h,home,p) and did.action==ACTIONS.POUR_WATER and did.item==can)
chest.state="burning"
local crate=thing("treasurechest",13,"smoke")
things={chest,crate}
assert(F.ByHand(h,home).target==crate,"smoke before flame")
crate.at=v3(10,0)
assert(F.ByHand(h,home).kind=="douse","not into the flames bare-handed")
-- It runs in from the fences outside the yard, and a fence has health (SV1).
local fence=thing("fence",28,"smoke")
fence.components.health={}
fence.HasTag=function(_,tag) return tag=="wall" end
things={fence}
actor.GetPosition=function() return v3(12,0) end
assert(F.ByHand(h,v3(-15,0)).target==fence,"the fence round the yard")
actor.GetPosition=function() return v3(0,0) end
local hound=thing("hound",8,"smoke");hound.components.health={};hound.HasTag=function() return false end
things={hound}
assert(not F.ByHand(h,home),"not a creature")
things={thing("sapling",28,"smoke")}
assert(not F.ByHand(h,v3(-40,0)),"home only")
-- With 15 health left she let a tent and a pot burn ten steps away (SV1).
things={crate};health.currenthealth=15
crate.state="smoke";assert(F.ByHand(h,home).kind=="smother","low health does not stop her")
health.currenthealth=5
do
    local held=can
    can=nil;assert(not F.ByHand(h,home),"it costs health")
    can=held;if can then assert(F.ByHand(h,home).kind=="douse","water costs none") end
end
-- The can in her hand counts (SV1).
health.currenthealth=100
EQUIPSLOTS={HANDS="hands"}
local inhand=can;can=nil
actor.components.inventory.GetEquippedItem=function() return inhand end
crate.state="burning"
assert(F.ByHand(h,home).kind=="douse","water in the hand")
-- Smoke is told once, as it starts.
local Burnable={StartWildfire=function(self) self.smoldering=true end}
package.loaded["components/burnable"]=Burnable
local told=0
TheWorld.PushEvent=function(_,e,d) assert(e=="wicker_smoke" and d.target==crate);told=told+1 end
F.WatchSmoke();F.WatchSmoke()
local b=setmetatable({inst=crate},{__index=Burnable})
b:StartWildfire();b:StartWildfire()
assert(told==1)
print("PASS fires at home put out by hand")
-- SV1 day257 day 346: five chests smoke at once, no machine in reach, the can
-- in her pack empty and ice in the kitchen.
do
    local uses,ice,inpack=0,8,0
    actor.components.inventory.GetEquippedItem=function() end
    local pail={prefab="wateringcan",HasTag=function(_,t) return t=="wateringcan" end,IsValid=yes,
        components={finiteuses={GetUses=function() return uses end},fillable={},inventoryitem={GetGrandOwner=function() return actor end}}}
    local cube={prefab="ice",HasTag=function(_,t) return t=="watersource" end,components={watersource={}}}
    actor.components.inventory.FindItem=function(_,fn)
        if fn(pail) then return pail end
        if inpack>0 and fn(cube) then return cube end
    end
    actor.components.inventory.Has=function() return inpack>0,inpack end
    ACTIONS.FILL={}
    h.counts=function() return {ice=ice+inpack} end
    h.fetch=function(_,name,n,valid) assert(name=="ice" and valid());inpack,ice=n,ice-n;return true end
    h.action=function(_,v,action,item,valid,settled)
        assert(v==pail and action==ACTIONS.FILL and item==cube and valid())
        uses,inpack=uses+1,inpack-1;assert(settled());return true
    end
    things={}
    for _=1,F.POURS+1 do
        local row=assert(F.Plan(h,home,nil,{}))
        assert(row.kind=="pail" and F.Work(h,home,row))
    end
    assert(uses==F.POURS and inpack==0,"filled in one round")
    assert(not F.Plan(h,home,nil,{}),"and then left alone")
    things={}
    for i=0,4 do things[#things+1]=thing("treasurechest",6+i,"smoke") end
    assert(F.ByHand(h,home).kind=="douse","a cluster of smoke is for the water")
end
print("PASS a pail of ice water where no machine reaches")
