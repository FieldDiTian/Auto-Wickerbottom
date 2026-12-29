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
local range=require("wicker_home_range")
range.StorageRadius=30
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
    local v={prefab=name,at=v3(x,0),state=state,IsValid=yes,HasTag=function(_,tag) return tag=="structure" and name=="beebox" end}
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
do
    local site=v3(-38.53,0)
    local twigs=thing("twigs",9.65,"smoke")
    things={twigs}
    range.StorageRadius=28
    assert(not F.ByHand(h,site))
    TheWorld.components.wicker_hearth={areas={{x=10,z=0,r=5}}}
    assert(F.ByHand(h,site).target==twigs,"protect smoke in the extension before ignition")
    TheWorld.components.wicker_hearth=nil
    things={}
    range.StorageRadius=30
end
assert(not F.Plan(h,home) and not F.Urgent(h,home),"nothing alight")
do
    local pouch=thing("redpouch_yoth",10,"smoke")
    pouch.components.inventoryitem={}
    things={pouch}
    h.available=function(_,v,step) return v==pouch and step=="SMOTHER_SMOKE" end
    local plan=assert(F.ByHand(h,home),"a smoking item at a wire is not a pickup")
    assert(plan.kind=="smother" and plan.urgent and F.Work(h,home,plan))
    assert(did.action==ACTIONS.SMOTHER and did.label=="SMOTHER_SMOKE")
    pouch.state="burning"
    assert(not F.ByHand(h,home) and not F.Work(h,home,plan),"smothering cannot put out open fire")
    h.available,did=yes,nil
end
local chest=thing("treasurechest",8,"smoke")
things={chest}
local rows={}
local p=F.Plan(h,home,nil,rows)
assert(p.kind=="smother" and p.target==chest and p.urgent and rows[1]==p and F.Urgent(h,home))
do
    local decision=require("wicker_decision")
    local warning={id="hound_shelter",priority=5,tier=4,urgency=93,eta=2}
    for _,row in ipairs({{kind="fuel"},{kind="off"},{kind="on"},{kind="fuel",urgent=true}}) do
        for _,post in ipairs({warning,{id="retreat_recover",tier=4,hold=true,eta=2}}) do
            local opts=decision.Rank({speed=6,homeDistance=10,retreat=post,flingomatic=row},nil,function(_,_,_,eta) return eta,0 end)
            local offered=false
            for _,o in ipairs(opts) do if o.id=="flingomatic" then offered=true end end
            assert(offered==(row.kind=="on" or row.urgent==true))
        end
    end
    local function first(danger)
        local s={speed=6,homeDistance=10,retreat=warning,flingomatic=F.Plan(h,home),danger=danger}
        local options=decision.Rank(s,nil,function(id,_,_,eta) return eta,id=="flingomatic" and 1 or 0 end)
        decision.Sequence(s,options,nil,nil,0,warning)
        return options[1]
    end
    chest.at=v3(10.54,0)
    local near=first()
    assert(near.id=="flingomatic" and decision.Preempt(warning,near),"put out nearby smoke before departing on a warning")
    local chase=first("pursuit")
    assert(chase.id=="survive_pursuit" and decision.Preempt(near,chase),"escape actual pursuit")
    chest.at=v3(24,0)
    assert(first().id=="hound_shelter","do not abandon shelter for distant smoke")
    chest.at=v3(8,0)
end
assert(F.Work(h,home,p) and did.action==ACTIONS.SMOTHER and not did.item)
do
    local inv=actor.components.inventory
    local find,work=inv.FindItem,h.action
    local count,keep=2,0
    local ii={GetGrandOwner=function() return actor end}
    local rot={prefab="spoiled_food",HasTag=function() return false end,IsValid=function() return count>0 end,
        components={inventoryitem=ii,smotherer={},stackable={StackSize=function() return count end}}}
    inv.FindItem=function(_,fn) if count>0 and fn(rot) then return rot end end
    h.reserved=function() return keep end
    h.action=function(_,v,verb,item,valid,settled)
        assert(verb==ACTIONS.SMOTHER and item==rot and valid())
        ii.islockedinslot=true
        assert(not valid())
        ii.islockedinslot=nil
        v.state=nil
        assert(not settled(),"the smoke alone clearing is not a paid smother")
        count=count-1
        assert(settled())
        return true
    end
    chest.state="smoke"
    health.currenthealth=5
    keep=2
    assert(not F.ByHand(h,home),"leave the reserve and do not burn her hands")
    keep=0
    local first=F.ByHand(h,home)
    assert(first.item==rot and F.Work(h,home,first))
    chest.state="smoke"
    local last=F.ByHand(h,home)
    assert(last.item==rot and F.Work(h,home,last))
    chest.state="smoke"
    assert(not F.Work(h,home,last) and not F.ByHand(h,home))
    health.currenthealth=100
    assert(F.ByHand(h,home).kind=="smother" and not F.ByHand(h,home).item)
    inv.FindItem,h.action,h.reserved=find,work,nil
end
chest.state="burning"
assert(not F.ByHand(h,home),"flames need water")
can={HasTag=function(_,t) return t=="wateringcan" end,IsValid=yes,components={finiteuses={GetUses=function() return 5 end},
    inventoryitem={GetGrandOwner=function() return actor end}}}
p=F.ByHand(h,home)
local held=false
can.components.equippable={IsEquipped=function() return held end}
h.inventoryAction=function(_,item,action,valid) assert(item==can and valid());held=true;return true end
function BufferedAction(_,v,action,item) return {v=v,action=action,item=item,AddSuccessAction=function(self,fn) self.done=fn end} end
h.submit=function(a) assert(a.validfn());did=a end
did=nil
do
    local dark,slots,act=require("wicker_dark"),EQUIPSLOTS,h.inventoryAction
    local access,night=dark.WorkAccess,TheWorld.state.isnight
    local lamp,worn
    EQUIPSLOTS={HANDS="hands"}
    TheWorld.state.isnight=true
    dark.WorkAccess=function(_,target,_,slot)
        assert(target==chest and slot==EQUIPSLOTS.HANDS)
        return worn,lamp
    end
    assert(not F.ByHand(h,home) and not F.Work(h,home,p) and not held,"an old target cannot send her back into darkness")
    lamp={prefab="minerhat"}
    h.inventoryAction=function(_,item,_,valid,step)
        assert(item==lamp and valid() and step=="EQUIP_FIRE_LIGHT")
        worn=true
        return true
    end
    assert(F.Work(h,home,F.ByHand(h,home)) and worn and not held and not did)
    assert(not F.Overtakes(p,{wickerStep="EQUIP_FIRE_LIGHT"}))
    dark.WorkAccess,TheWorld.state.isnight,EQUIPSLOTS,h.inventoryAction=access,night,slots,act
end
assert(p.kind=="douse" and F.Work(h,home,p) and held and not did,"in the hand first")
assert(F.Work(h,home,p) and did.action==ACTIONS.POUR_WATER and did.item==can)
do
    local hive=thing("beebox",8,"smoke")
    things={hive}
    local water=F.ByHand(h,home)
    assert(water.kind=="douse" and water.item==can)
    assert(not F.Overtakes(water,{wickerStep="FIND_ROUTE",wickerIntent="DOUSE_FIRE"}))
    assert(not F.Overtakes(water,{wickerStep="FOLLOW_COAST",wickerIntent="SMOTHER_SMOKE"}))
    assert(F.Overtakes(water,{wickerStep="FOLLOW_COAST",wickerIntent="ADDFUEL"}))
    local bee=thing("killerbee",10,"smoke")
    bee.components.health,bee.components.inventoryitem,bee.components.combat={},{},{}
    things={bee}
    h.available=function(_,v,step) return v==bee and step=="DOUSE_FIRE" end
    local plan=assert(F.ByHand(h,home),"a loose creature beside a wire needs the longer reach")
    assert(plan.kind=="douse" and F.Work(h,home,plan) and did.action==ACTIONS.POUR_WATER)
    bee.state=nil
    did.done()
    assert(not did.wickerEffect,"losing the smoke alone is not a successful pour")
    local prior=can.components.finiteuses.GetUses
    can.components.finiteuses.GetUses=function() return 4 end
    did.done()
    assert(did.wickerEffect)
    can.components.finiteuses.GetUses=prior
    bee.state="smoke"
    bee.components.combat.target=actor
    assert(not did.validfn() and not F.ByHand(h,home),"do not follow an attacker")
    h.available=yes
end
-- Winter D270: a retreat from a temporary fire must not start another
-- approach through the very same damage radius.
do
    local drop=thing("houndfire",2,"burning")
    local other=thing("beebox",-9,"smoke")
    actor.GetPhysicsRadius=function() return .5 end
    drop.GetPhysicsRadius,other.GetPhysicsRadius=actor.GetPhysicsRadius,actor.GetPhysicsRadius
    ACTIONS.POUR_WATER.extra_arrive_dist=function() return 1.5 end
    drop.components.propagator={damages=true,spreading=true,heatoutput=8,damagerange=3,propagaterange=7}
    drop.Remove=function() drop.IsValid=function() return false end end
    drop.components.burnable.onextinguish=drop.Remove
    things={drop}
    local close=assert(F.ByHand(h,home))
    assert(F.Work(h,home,close),"immediate pour in reach")
    drop.at=v3(7,0)
    assert(not F.ByHand(h,home) and not F.Work(h,home,close),"do not reverse the escape")
    things={drop,other}
    assert(F.ByHand(h,home).target==other,"a different threatened structure remains eligible")
    other.at=v3(14,0)
    assert(not F.ByHand(h,home),"approaching smoke across a burning drop would trigger escape")
    drop.at=v3(10,4)
    assert(F.ByHand(h,home).target==other,"a real gap to the side reopens access")
    drop.at=v3(7,0)
    things={drop}
    TheWorld.state.isspring,TUNING.SPRING_FIRE_RANGE_MOD=true,.67
    assert(F.ByHand(h,home) and F.Work(h,home,close),"reconsider if the damage zone shrinks")
    TheWorld.state.isspring,TUNING.SPRING_FIRE_RANGE_MOD=nil,nil
    drop.Remove()
    did.done()
    assert(not did.wickerEffect,"expiry alone is not enough")
    local prior=can.components.finiteuses.GetUses
    can.components.finiteuses.GetUses=function() return 4 end
    did.done()
    assert(did.wickerEffect,"native extinguish removes a fire drop before success")
    can.components.finiteuses.GetUses=prior
    local wall=thing("beebox",8,"burning")
    things={wall}
    assert(F.Work(h,home,F.ByHand(h,home)))
    wall.IsValid=function() return false end
    can.components.finiteuses.GetUses=function() return 4 end
    did.done()
    assert(not did.wickerEffect,"a destroyed building is never a successful pour")
    can.components.finiteuses.GetUses=prior
end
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
assert(not F.ByHand(h,home),"do not approach a hound")
do
    local rabbit=thing("rabbit",22.5,"smoke")
    rabbit.HasTag=hound.HasTag
    rabbit.components.health={}
    rabbit.components.inventoryitem={}
    things={rabbit}
    local water=can
    assert(F.ByHand(h,home).kind=="douse","use the extra reach on a loose animal")
    can=nil
    local work=h.action
    h.action=function(self,v,verb,item,valid,settled,label)
        assert(valid() and verb==ACTIONS.SMOTHER and not item)
        v.at=v3(32,0)
        assert(not valid() and not F.ByHand(self,home))
        v.at=v3(20,0)
        v.components.inventoryitem.owner=actor
        assert(not valid() and not F.ByHand(self,home))
        v.components.inventoryitem.owner=nil
        return work(self,v,verb,item,valid,settled,label)
    end
    local plan=F.ByHand(h,home)
    assert(plan.target==rabbit and F.Work(h,home,plan) and did.v==rabbit)
    h.action,can=work,water
end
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
    assert(not F.Plan(h,home,nil,{}) and h.fireCan==pail,"hold water after the last fill")
    things={}
    for i=0,4 do things[#things+1]=thing("treasurechest",6+i,"smoke") end
    assert(F.ByHand(h,home).kind=="douse","a cluster of smoke is for the water")
    local find,time=TheSim.FindEntities,GetTime
    local unit=thing("firesuppressor",0)
    unit.components.machine={IsOn=yes,CanInteract=function() return false end}
    unit.components.fueled={IsEmpty=function() return false end,GetPercent=function() return .4 end}
    local hive=thing("beebox",20)
    TheSim.FindEntities=function(_,x,y,z,r,must,except,any)
        if any then return {} end
        if must and must[1]=="hasemergencymode" then return {unit} end
        return {hive}
    end
    GetTime=function() return 1 end
    uses=0
    local plan=F.Plan(h,home,nil,{})
    assert(plan and plan.kind=="pail","the active detector misses the apiary")
    unit.components.fueled.GetPercent=function() return .1 end
    F.Plan(h,home,yes,{})
    assert(h.fireCan==pail,"keep water while servicing a low machine")
    unit.components.fueled.GetPercent=function() return .4 end
    local recovery=require("wicker_recovery")
    local loose,take=recovery.Loose,recovery.Take
    local carried=false
    actor.components.inventory.FindItem=function(_,fn) return carried and fn(pail) and pail or nil end
    pail.components.inventoryitem.GetGrandOwner=function() return carried and actor or nil end
    recovery.Loose=function(_,_,visit) visit(pail) end
    recovery.Take=function(_,v,needed)
        assert(v==pail and needed())
        carried=true
        return true
    end
    plan=assert(F.Plan(h,home,nil,{}),"recover the dropped can before the next fire")
    assert(F.Work(h,home,plan) and carried and F.Plan(h,home,nil,{}).kind=="pail")
    recovery.Loose,recovery.Take=loose,take
    GetTime,TheSim.FindEntities=time,find
end
print("PASS a pail of ice water where no machine reaches")

-- A nearby single attacker, outside any swing. The machine just misses.
do
    local now,covered,second,swing,armor,water=9,false,false,false,true,5
    FRAMES=1/30
    GetTime=function() return now end
    EQUIPSLOTS={HANDS="hands",HEAD="head",BODY="body"}
    local foe=thing("lordfruitfly",2)
    foe.HasTag=function(_,t) return t=="epic" or t=="hound" and foe.pack end
    foe.components.combat={min_attack_period=2,GetWeapon=function() end,CalcDamage=function() return 25 end}
    actor.IsNear=yes
    health.currenthealth,health.maxhealth=125,125
    health.GetPercent=function() return health.currenthealth/health.maxhealth end
    local body={components={armor={indestructible=true,GetAbsorption=function() return .9 end}}}
    actor.components.inventory.GetEquippedItem=function(_,slot)
        if slot=="body" and armor then return body end
        if slot=="hands" and held then return inhand end
    end
    actor.components.inventory.FindItem=function(_,fn) if fn(inhand) then return inhand end end
    inhand.components.finiteuses.GetUses=function() return water end
    actor.components.combat={externaldamagetakenmultipliers={Get=function() return 1 end}}
    local v=thing("redpouch_yoth",24.73,"smoke")
    things={thing("grass",5,"smoke"),v}
    local find=TheSim.FindEntities
    TheSim.FindEntities=function(self,x,y,z,r,must,except,any)
        if must and must[1]=="_combat" then return second and {{components={combat={target=actor}}}} or {} end
        if must and must[1]=="hasemergencymode" then
            if r>=15.228 or covered then
                return {{prefab="firesuppressor",components={machine={IsOn=yes},fueled={IsEmpty=function() return false end}}}}
            end
            return {}
        end
        return find(self,x,y,z,r,must,except,any)
    end
    package.loaded.wicker_combat_profiles={Get=function() return {} end,Danger=function() return swing end,Recovering=function() return false end}
    local response=require("wicker_combat_response")
    local function react() return response.SwitchOn(h,foe,home) end
    h.smokeAlarm={target=v,at=now}
    covered=true;assert(not react());covered=false
    swing=true;assert(not react());swing=false
    second=true;assert(not react());second=false
    foe.pack=true;assert(not react());foe.pack=false
    armor=false;assert(not react());armor=true
    water=0;assert(not react());water=5
    held=false
    h.inventoryAction=function(_,item,verb,valid) assert(valid() and item==inhand and verb==ACTIONS.EQUIP);held=true;return true end
    assert(react() and held)
    assert(react() and did.action==ACTIONS.POUR_WATER and did.v==v and did.validfn())
    second=true;now=now+.3;assert(not did.validfn(),"new attacker on approach")
    second=false;swing=true;now=now+.3;assert(not did.validfn(),"abort before a new swing")
    swing=false;now=now+.3;assert(react())
    health.currenthealth=51;assert(not did.validfn());health.currenthealth=125
    v.state=nil;water=4;did.done()
    assert(did.wickerEffect and not react() and h.smokeAlarm==nil)
    v.state="smoke";h.smokeAlarm={target=v,at=now};now=now+9.5
    assert(not react(),"not enough time to finish pouring")
    now=now+1
    assert(not react())
end
