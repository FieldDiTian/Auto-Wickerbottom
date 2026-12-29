TheSim={GetLightAtPoint=function() return 1 end}
-- The real House selects inventory/overflow slots and issues a native RUMMAGE
-- followed by MoveItemFromCountOfSlot. Simulate changes before that callback.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
package.loaded.wicker_meals={NeedsFood=function() end,Observe=function() end,IsReady=function() return false end}
package.loaded.wicker_resources={Stock={log=true,poop=true,rocks=true,lightbulb=true}}
package.loaded.wicker_farm={}
package.loaded["prefabs/farm_plant_defs"]={PLANT_DEFS={}}
local House=require("wicker_housework")
-- The larder is full here: she is not about to open any stone fruit.
require("wicker_stone_fruit").Opening=function() return 0 end
assert(type(House.materialSources)=="function" and House.materialSources==require("wicker_materials").Visible,
    "the real house must expose ground materials and tools to the workers")
local Storage=require("wicker_storage")
TUNING={PERISH_FRESH=.5,PERISH_STALE=.2,STACK_SIZE_SMALLITEM=20}
ACTIONS={RUMMAGE={id="RUMMAGE"}}
local now=0
function GetTime() return now end
TheWorld={state={isday=true},HasTag=function() return false end,
    components={wicker_hearth={reserves={},targets={}},wicker_survivor={}}}
local guid=0
local function point(x,z)
    return {x=x,z=z,Get=function(self)return self.x,0,self.z end,DistSq=function(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end,
        Dist=function(a,b) return math.sqrt(a:DistSq(b)) end}
end
function Vector3(x,y,z) return point(x,z) end
local function obj(id)
    guid=guid+1
    return {prefab=id,GUID=guid,components={},tags={},pos=point(0,0),GetPosition=function(self) return self.pos end,
        HasTag=function(self,t) return self.tags[t] end,
        IsValid=function(self) return not self.removed end}
end
local function item(id,n,options)
    local i=obj(id); i.count=n or 1
    i.components.inventoryitem={}
    if n then
        i.components.stackable={maxsize=20,CanStackWith=function(_,v)return v.prefab==id end,StackSize=function() return i.count end,RoomLeft=function() return 20-i.count end}
    end
    for k,v in pairs(options or {}) do i.components[k]=v end
    return i
end
local function box(owner,n,accept)
    local b={slots={},numslots=n,inst=owner,itemtestfn=accept,canbeopened=true}
    function b:GetNumSlots() return self.numslots end
    function b:GetItemInSlot(slot) return self.slots[slot] end
    function b:CanTakeItemInSlot(v,slot)
        return (self.inst.components.inventory==self or not v.components.inventoryitem.canonlygoinpocket)
            and (not self.itemtestfn or self.itemtestfn(v))
    end
    function b:CanAcceptCount(v,wanted)
        if not self:CanTakeItemInSlot(v,nil) then return 0 end
        local space=0
        for i=1,self.numslots do
            local x=self.slots[i]
            if not x then space=space+20
            elseif x.prefab==v.prefab and x.components.stackable then space=space+x.components.stackable:RoomLeft() end
        end
        return math.min(wanted,space)
    end
    function b:IsOpenedByOthers() return self.claimed end
    function b:IsOpenedBy(who) return self.open==who end
    function b:Close() self.open=nil end
    function b:put(v,slot)
        if not slot then for i=1,self.numslots do if not self.slots[i] then slot=i; break end end end
        assert(slot and not self.slots[slot]); self.slots[slot]=v; v.components.inventoryitem.owner=owner
    end
    function b:MoveItemFromCountOfSlot(slot,to,wanted,actor)
        local src=self.slots[slot]
        local dst=to.components.inventory or to.components.container
        if not src or not to.components.inventory and not dst:IsOpenedBy(actor or self.inst) then return end
        if self.inst.components.inventory~=self then assert(actor,"backpack requires its native opener") end
        local amount=math.min(src.count,dst:CanAcceptCount(src,wanted))
        if amount<=0 then return end
        local left=amount
        for i=1,dst.numslots do
            local dest=dst.slots[i]
            if dest and dest.prefab==src.prefab and dest.components.stackable then
                local part=math.min(left,dest.components.stackable:RoomLeft())
                dest.count=dest.count+part; left=left-part
            end
        end
        if left>0 and amount==src.count and left==amount then
            self.slots[slot]=nil; dst:put(src)
        else
            if left>0 then
                local part=item(src.prefab,left)
                for _,key in ipairs({"perishable","edible","cookable"}) do part.components[key]=src.components[key] end
                for tag,value in pairs(src.tags) do part.tags[tag]=value end
                dst:put(part)
            end
            src.count=src.count-amount
            if src.count==0 then self.slots[slot]=nil; src.removed=true end
        end
        self.moves=(self.moves or 0)+1
    end
    return b
end
local function store(id,n,accept)
    local s=obj(id)
    s.components.container=box(s,n,accept)
    return s
end
EQUIPSLOTS=EQUIPSLOTS or {HANDS="hands",HEAD="head",BODY="body"}
local function setup(mainSlots,bagSlots)
    local actor=obj("wickerbottom")
    actor.IsNear=function() return true end
    actor.GetDistanceSqToInst=function() return 4 end
    actor.components.eater={PrefersToEat=function(_,v) return v.components.edible end}
    actor.components.locomotor={GetRunSpeed=function()return 6 end}
    local inv=box(actor,mainSlots)
    actor.components.inventory=inv; inv.itemslots=inv.slots; inv.equipslots={}
    local bag=bagSlots and store("backpack",bagSlots).components.container
    function inv:GetOverflowContainer() return bag end
    local primaryAccept=inv.CanAcceptCount
    function inv:CanAcceptCount(v,n)
        local primary=primaryAccept(self,v,n)
        return math.min(n,primary+(bag and bag:CanAcceptCount(v,n-primary) or 0))
    end
    function inv:Has(id,need)
        local n=0
        for _,source in ipairs({self,bag}) do for _,v in pairs(source.slots) do if v.prefab==id then n=n+v.count end end end
        return n>=need,n
    end
    local h
    h=House.new(actor,function(a) h.actionInFlight=a end,function(list,wanted)
        for _,a in ipairs(list) do if a.action==wanted then return a end end
    end)
    actor.components.playeractionpicker={GetSceneActions=function(_,target)
        local a={target=target,action=ACTIONS.RUMMAGE,success={},failed={}}
        function a:AddSuccessAction(f) self.success[#self.success+1]=f end
        function a:AddFailAction(f) self.failed[#self.failed+1]=f end
        return {a}
    end}
    h.stores,h.nearby,h.materialHome={},{},point(0,0)
    return h,inv,bag
end
local function finish(h)
    local a=assert(h.actionInFlight); h.actionInFlight=nil
    if not a.validfn() then return false end
    a.target.components.container.open=h.actor
    for _,fn in ipairs(a.success) do fn() end
    assert(a.wickerContainerTransfer)()
    return a.wickerEffect
end
local function edible(gain)
    return {GetHunger=function() return gain end,GetHealth=function() return 1 end,GetSanity=function() return 0 end}
end
local function n(inv,id) return select(2,inv:Has(id,1)) end
local function round(h)
    assert(h:deposit())
    return finish(h)
end
do
    local house,pockets=setup(1)
    local paper=item("wicker_summoning_papyrus")
    assert(not house:available(paper) and not house:pickup(paper) and not house:fetch(paper.prefab,1))
    pockets:put(paper)
    assert(not house:counts()[paper.prefab] and Storage.PackSurplus(house,paper.prefab)==0)
end
do
    local house,pockets=setup(5)
    local function stone(temp)
        return item("heatrock",nil,{temperature={GetCurrent=function()return temp end}})
    end
    local warm,cold=stone(52),stone(6)
    pockets:put(warm);pockets:put(cold)
    local tape=item("sewing_tape",4,{sewing={}})
    pockets:put(tape)
    assert(Storage.PackSurplus(house,"sewing_tape")==3)
    TheWorld.components.wicker_hearth.reserves.sewing_tape=4
    assert(Storage.PackSurplus(house,"sewing_tape")==4)
    TheWorld.components.wicker_hearth.reserves.sewing_tape=nil
    pockets:put(item("sewing_kit",nil,{sewing={},finiteuses={GetUses=function()return 3 end,GetPercent=function()return .6 end}}))
    assert(Storage.PackSurplus(house,"sewing_tape")==4)
    assert(Storage.PackSurplus(house,"sewing_kit")==0)
    for _,season in ipairs({"winter","summer"}) do
        TheWorld.state.iswinter,TheWorld.state.issummer=season=="winter",season=="summer"
        local excess,rows=Storage.PackSurplus(house,"heatrock")
        assert(excess==1)
        for _,r in ipairs(rows) do
            if r.id=="heatrock" then assert((r.keep==1)==(r.item==(season=="winter" and warm or cold))) end
        end
    end
    TheWorld.state.iswinter,TheWorld.state.issummer=false,false
    TheWorld.components.wicker_hearth.reserves.sewing_kit=1
    assert(Storage.PackSurplus(house,"sewing_kit")==1)
    TheWorld.components.wicker_hearth.reserves.sewing_kit=nil
end
do
    local house,pockets=setup(4)
    house.stores={store("treasurechest",3)}
    TheWorld.state.issummer=true
    pockets:put(item("umbrella",nil,{equippable={}}))
    assert(Storage.PackSurplus(house,"umbrella")==0)
    TheWorld.state.issummer,TheWorld.state.israining=false,true
    assert(Storage.PackSurplus(house,"umbrella")==0,"keep the rain cover after drawing a torch")
    TheWorld.state.issummer,TheWorld.state.israining=true,false
    pockets:put(item("eyebrellahat",nil,{equippable={}}))
    assert(Storage.PackSurplus(house,"eyebrellahat")==0 and Storage.PackSurplus(house,"umbrella")==1)
    pockets:put(item("eyebrellahat",nil,{equippable={}}))
    assert(Storage.PackSurplus(house,"eyebrellahat")==1)
    TheWorld.state.issummer=false
end
do
    local house,pockets=setup(4)
    house.stores={store("treasurechest",3)}
    local cover=item("voidcloth_umbrella",nil,{equippable={equipslot=EQUIPSLOTS.HANDS}})
    pockets:put(cover)
    pockets:put(item(cover.prefab,nil,{equippable={equipslot=EQUIPSLOTS.HANDS}}))
    TheWorld.state.israining=true
    house.rainObservation={cover=cover}
    assert(Storage.PackSurplus(house,cover.prefab)==1,"protect just the rain planner's chosen umbrella")
    TheWorld.state.israining=false
    assert(Storage.PackSurplus(house,cover.prefab)==2,"a past shower cannot claim the hand slot")
    TheWorld.state.isspring=true
    TUNING.WATERPROOFNESS_HUGE=.9
    cover.components.waterproofer={GetEffectiveness=function() return 1 end}
    assert(Storage.PackSurplus(house,cover.prefab)==1,"retain one strong spring cover between showers")
    TheWorld.components.wicker_hearth.reserves[cover.prefab]=1
    assert(Storage.PackSurplus(house,cover.prefab)==1,"the existing gear reservation already keeps one copy")
    TheWorld.components.wicker_hearth.reserves[cover.prefab]=nil
    cover.components.equippable=nil
    assert(Storage.PackSurplus(house,cover.prefab)==2,"a broken cover is not usable")
    TheWorld.state.isspring=false
end
do
    local house=setup(2)
    local dark=require("wicker_dark")
    local saved=dark.WorkAccess
    local lamp,machine=item("torch"),obj("firesuppressor")
    local route,issued,picked
    TheWorld.state.isnight=true
    dark.WorkAccess=function(a,v,_,_,check,h,reserve)
        assert(a==house.actor and h==house and check and v==machine)
        return route=="lit",not reserve and route=="pack" and lamp or nil
    end
    function house:inventoryAction(v,action,valid,label)
        assert(v==lamp and label=="EQUIP_FOR_DARK_ROUTE" and valid())
        issued=valid
        return true
    end
    function house.actor.components.playeractionpicker:GetSceneActions(target)
        return {{target=target,action=picked,AddFailAction=function()end,AddSuccessAction=function()end}}
    end
    for _,name in ipairs({"TURNON","TURNOFF","ADDFUEL","ADDWETFUEL"}) do
        picked={id=name}
        ACTIONS[name]=picked
        local function submit() return house:action(machine,picked,nil,function()return true end) end
        route="dark"
        assert(not submit() and not house.actionInFlight)
        route="pack"
        local owner=TheWorld.components.wicker_survivor
        local current={id="flingomatic",tier=3,priority=0,origin={source="survival"}}
        owner.machine={current=current}
        house.needsCover=true
        machine.pos=point(23,0)
        assert(not submit() and not issued,"do not equip a torch that cannot be spent on this service trip")
        current.priority=4
        assert(submit() and issued,"an alarm may use a lamp after validating the leg")
        current.priority=0
        assert(not issued(),"a pending equip rechecks the reserve")
        issued=nil
        route="lit"
        assert(submit() and house.actionInFlight.validfn(),"fixed coverage still permits the trip")
        house.actionInFlight=nil
        route="pack"
        machine.pos=point(2,0)
        assert(submit() and issued,"short interaction keeps its ordinary light check")
        issued,house.needsCover,owner.machine=nil,nil,nil
        assert(submit() and issued and house.actor._wickerLampWalk.target==machine and not house.actionInFlight)
        route="lit"
        assert(not issued() and submit() and house.actionInFlight.validfn())
        route="dark"
        assert(not house.actionInFlight.validfn(),"recheck illumination while walking")
        issued,house.actionInFlight,ACTIONS[name]=nil,nil,nil
    end
    local owner=TheWorld.components.wicker_survivor
    local box=store("treasurechest",3)
    house.stores={box}
    local task={id="store",tier=2}
    owner.machine={current=task}
    local departure,reserved
    dark.WorkAccess=function(actor,v,_,_,check,h,reserve)
        assert(actor==house.actor and v==box and h==house)
        departure,reserved=check,reserve
        return not check or route=="lit",route=="pack" and not reserve and lamp or nil
    end
    box.pos=point(17,0)
    local fruit=item("rock_avocado_fruit",3)
    house.actor.components.inventory:put(fruit)
    assert(not house:storagePlan("tidy") and departure,"reject an unlit route before selecting a box")
    route="pack"
    assert(house:storagePlan("tidy"),"a carried lamp can unlock storage")
    local function valid() return true end
    assert(house:atContainer(box,valid,valid,"STORE_rock_avocado_fruit") and issued and departure and not reserved)
    house.needsCover=true
    assert(not issued() and reserved,"do not spend a newly reserved lamp")
    task.id="prepare_survival"
    assert(Storage.ContainerAccess(house,box) and not departure,"preserve urgent supply access")
    task.id="store"
    box.pos=point(2,0)
    assert(Storage.ContainerAccess(house,box) and not departure,"no journey for an adjacent box")
    owner.machine,house.needsCover=nil,nil
    dark.WorkAccess,TheWorld.state.isnight=saved,nil
end
do
    local house,pockets=setup(1)
    pockets:put(item("spoiled_food",3))
    house.stores={store("treasurechest",3)}
    house.fieldDoses={spoiled_food=2}
    assert(round(house) and n(pockets,"spoiled_food")==2)
    assert(not house:deposit() and house.fieldDoses.spoiled_food==2)
    house.fieldDoses=nil
    assert(round(house) and n(pockets,"spoiled_food")==0)
end
do
    local house,pockets=setup(3)
    pockets:put(item("twigs",19))
    pockets:put(item("log",3))
    local chest=store("treasurechest",3)
    house.stores={chest}
    local active=true
    local bill={recipeParts={twigs=true},slots=2,needed=function()return active end}
    assert(house:freeSlots()==1 and house:deposit(bill))
    active=false
    assert(not finish(house) and n(pockets,"log")==3,"abandoned recipe cannot unload the bag")
    active=true
    assert(house:deposit(bill) and finish(house))
    assert(n(pockets,"twigs")==19 and house:freeSlots()==2 and n(pockets,"log")==0)
    assert(not house:deposit(bill),"stop when the bill fits")
end
do
    local house,pockets=setup(1)
    local gear=require("wicker_combat_gear")
    local test=gear.PreparationArmor
    local function armor(name)
        return item(name,nil,{equippable={equipslot=EQUIPSLOTS.BODY},armor={}})
    end
    local worn,spare=armor("armorwood"),armor("armor_bramble")
    function pockets:GetEquippedItem(slot) if slot==EQUIPSLOTS.BODY then return worn end end
    gear.PreparationArmor=function(_,v) return v==worn and 60 end
    pockets:put(spare)
    house.packedFor={[spare.GUID]=GetTime()+480}
    house.stores={store("treasurechest",3)}
    assert(not house:deposit(),"ordinary sorting must preserve packed armor")
    local bill={recipeParts={rocks=true},slots=1,needed=function()return true end}
    local plan=Storage.Plan(house,{},bill)
    assert(plan and plan.item==spare and plan.ground,"set aside the spare behind working armor for the bill")
    local oldTile,map,find=TILE_SCALE,TheWorld.Map,TheSim.FindEntities
    TILE_SCALE=4
    TheWorld.Map={IsPointNearHole=function()return false end,IsPassableAtPoint=function()return true end}
    local far=armor(spare.prefab)
    far.pos=point(34,0)
    far.components.inventoryitem.canbepickedup=true
    far.IsInLimbo=function() return false end
    TheSim.FindEntities=function() return {far} end
    local destination
    function house:point(pt,v)
        assert(v==spare)
        destination=pt
        return true
    end
    assert(house:deposit(bill) and destination:Dist(house.materialHome)<=12,"never detour to the remote armor pile to free a recipe slot")
    assert(require("wicker_ground_storage").Drop(house,nil,spare) and destination==far.pos,"ordinary sorting still uses that pile")
    TILE_SCALE,TheWorld.Map,TheSim.FindEntities=oldTile,map,find
    house.resourcePlanFacts={due={[spare.prefab]=1},claims={held={[spare.prefab]=1},byID={}}}
    assert(not Storage.Plan(house,{},bill),"a ground pile cannot take the only claimed tool")
    house.resourcePlanFacts.claims.held={}
    assert(Storage.Plan(house,{},bill).item==spare,"release it when the claim expires")
    gear.PreparationArmor=test
end
-- A full primary inventory still has an available worn backpack. When both
-- fill, an existing twig stack can merge, while a new prefab needs an empty slot.
local h,inv,bag=setup(2,2)
inv:put(item("minerhat",nil,{equippable={}}))
inv:put(item("twigs",19))
bag:put(item("log",3))
assert(h:freeSlots()==1 and h:canReceive("meatballs"))
bag:put(item("lantern",nil,{equippable={}}))
assert(h:freeSlots()==0 and h:canReceive("twigs") and not h:canReceive("meatballs"))
local fridge=store("icebox",2,function(v) return v.components.perishable~=nil end)
local first,alternate=store("treasurechest",2),store("dragonflychest",3)
h.stores={fridge,first,alternate}
h.needsFodder=true
assert(h:deposit() and h.actionInFlight.target==first)
local signature=Storage.Signature(h)
first.components.container.claimed=true
assert(signature~=Storage.Signature(h) and not finish(h))
assert(h:deposit() and h.actionInFlight.target==alternate)
alternate.removed=true
assert(not finish(h) and n(inv,"log")==3)
local replacement=store("treasurechest",2)
h.stores[#h.stores+1]=replacement
assert(round(h) and h:freeSlots()==1 and n(inv,"log")==0 and bag.moves==1)
-- The same opening also stores the surplus twigs beyond the feed and torch reserve.
assert(n(inv,"twigs")<19 and n(inv,"twigs")>=4 and n(inv,"lantern")==1 and n(inv,"minerhat")==1)
-- Newly equipped backpacks cannot be debited through the old component handle.
h,inv,bag=setup(1,1); inv:put(item("torch")); bag:put(item("log",6))
local newChest=store("treasurechest",2); h.stores={newChest}
assert(h:deposit())
local old=bag; bag=box(obj("backpack"),2)
inv.GetOverflowContainer=function() return bag end
assert(not finish(h) and old.slots[1].count==6 and not newChest.components.container.slots[1])
-- Capacity may be spread across several almost-full compatible chests.
h,inv=setup(1); inv:put(item("log",5))
first,alternate=store("treasurechest",1),store("treasurechest",1)
first.components.container:put(item("log",18)); alternate.components.container:put(item("log",17))
h.stores={first,alternate}
assert(round(h) and n(inv,"log")>0 and h:freeSlots()==0)
assert(round(h) and n(inv,"log")==0 and h:freeSlots()==1)
-- Planned rations, active exchange baseline and collected rewards must survive
-- even while the actor is filling every slot and the destination has room.
h,inv,bag=setup(4,3); newChest=store("treasurechest",9); h.stores={newChest}
local food=item("jerky",4,{edible=edible(25)}); food.tags.preparedfood=true; inv:put(food)
inv:put(item("goldnugget",2)); inv:put(item("bird_egg",1)); inv:put(item("lightbulb",2))
bag:put(item("lantern")); bag:put(item("rocks",6)); bag:put(item("minerhat"))
TheWorld.components.wicker_hearth.reserves.rocks=6
TheWorld.components.wicker_survivor.exchange={id="gold_trade",phase="offering",beforeInput=1,input="bird_egg",received=2}
h.tripFood={jerky=4}
assert(round(h) and n(inv,"rocks")==0 and newChest.components.container.slots[1].count==6)
assert(n(inv,"jerky")==4 and n(inv,"bird_egg")==1 and n(inv,"goldnugget")==2 and n(inv,"lightbulb")==2)
assert(not h:deposit())
TheWorld.components.wicker_survivor.exchange=nil
-- Only duplicate tools are stowed. Keep the best available tool, including
-- one already equipped. Recompute the exact trade item at container-open time.
h,inv,bag=setup(2,2); newChest=store("treasurechest",6); h.stores={newChest}
local function axe(uses) return item("axe",nil,{tool={},equippable={},finiteuses={GetPercent=function() return uses end}}) end
local best,bad=axe(.9),axe(.1); inv:put(best); bag:put(bad); inv:put(item("torch")); bag:put(item("lantern"))
ACTIONS.CHOP={id="CHOP"}
for _,tool in ipairs({best,bad}) do
    tool.components.tool.CanDoAction=function(_,act) return act==ACTIONS.CHOP end
end
local pack=require("wicker_inventory")
h.carryWork={actions={CHOP=true},world=TheWorld,actor=h.actor,home=h.materialHome,expires=now+6}
local extra,rows=pack.PackSurplus(h,"axe")
assert(extra==1,"opening kit must not be deposited and immediately fetched")
for _,row in ipairs(rows) do
    if row.id=="axe" then assert(row.keep==(row.item==best and 1 or 0)) end
end
h.carryWork.expires=now
assert(pack.PackSurplus(h,"axe")==2,"release unused work after expiry")
h.carryWork=nil
do
    local oldMap,oldPick=TheWorld.Map,ACTIONS.PICKUP
    TheWorld.Map={IsAboveGroundAtPoint=function() return true end}
    ACTIONS.PICKUP={id="PICKUP"}
    for _,lane in ipairs({"GET_TOOL","fetch","tidy"}) do
        local house,pack=setup(2)
        house.stores={store("treasurechest",3)}
        local carried,chosen=axe(.9),axe(.4)
        function pack:GetEquippedItem() return nil end
        pack:put(carried)
        chosen.IsInLimbo=function() return false end
        chosen.Transform={GetWorldPosition=function() return 0,0,0 end}
        function house:action(v,act,_,valid,confirm)
            assert(v==chosen and act==ACTIONS.PICKUP and valid())
            assert(not self.packedFor)
            pack:put(v)
            confirm({})
            return true
        end
        local before=now
        if lane=="fetch" then
            local methods=require("robot/methods")
            local select=methods.Select
            methods.Select=function(_,_,name,rows)
                assert(name=="fetch_axe" and #rows==1 and rows[1].item==chosen)
                return rows[1]
            end
            house.nearby,house.context={chosen},{world={}}
            assert(house:fetch("axe",2))
            house.context,methods.Select=nil,select
        elseif lane=="GET_TOOL" then
            local knowledge=require("wicker_knowledge")
            local find=knowledge.FindTool
            knowledge.FindTool=function() return chosen,false,true end
            local site=obj("tree")
            site.components.workable={CanBeWorked=function() return true end,GetWorkAction=function() return ACTIONS.CHOP end}
            assert(house:work(site,ACTIONS.CHOP,"axe"))
            knowledge.FindTool=find
        else
            assert(house:pickup(chosen,function() return true end))
        end
        local surplus=Storage.PackSurplus(house,"axe")
        if lane=="tidy" then assert(surplus==2,"ordinary collection is not tool preparation")
        else
            assert(surplus==1,"keep the actual fetched tool in a full pack")
            local stow=Storage.Plan(house,{})
            assert(stow and stow.item==carried,"only the other copy may be dropped")
            now=now+31
            assert(Storage.PackSurplus(house,"axe")==2,"release an abandoned tool")
        end
        now=before
    end
    TheWorld.Map,ACTIONS.PICKUP=oldMap,oldPick
end
require("wicker_item_use").Mark(h,best,"chop")
TILE_SCALE=4
ACTIONS.DROP={id="DROP"}
TheWorld.Map={IsPointNearHole=function() return false end,IsPassableAtPoint=function() return true end}
function TheSim:FindEntities() return {} end
function bad.components.inventoryitem:GetGrandOwner() return h.actor end
local dropped
function h:point(pt,v,act,valid,settled)
    assert(v==bad and act==ACTIONS.DROP and valid())
    bag.slots[1],v.pos,v.components.inventoryitem.owner=nil,pt,nil
    assert(settled())
    dropped=v
    return true
end
assert(h:deposit() and dropped==bad and n(inv,"axe")==1 and inv:GetItemInSlot(1)==best and h:freeSlots()==1)
local payload=item("bird_egg",1)
bag:put(payload); assert(h:deposit()); h.pendingTrade={item=payload}
assert(not finish(h) and n(inv,"bird_egg")==1)
do
    local h,inv=setup(3)
    local safe,exposed=store("treasurechest",4),store("treasurechest",4)
    safe.pos,exposed.pos=point(2,0),point(-9,0)
    h.stores={exposed,safe}
    local guard={home=point(0,0),rods={point(26,0)}}
    h.stormGuard=guard
    exposed.components.container:put(item("twigs",4))
    assert(not h:fetch("twigs",1),"a targetless fuel plan must not visit the exposed box")
    safe.components.container:put(item("twigs",2))
    assert(h:fetch("twigs",1) and h.actionInFlight.target==safe and finish(h))
    assert(n(inv,"twigs")==1 and exposed.components.container:GetItemInSlot(1).count==4)
    h.context={danger="dark"}
    assert(h:available(exposed),"do not hide lifesaving supplies")
    h.stores={exposed}
    h.context={untilDark=6,lightSeconds=0}
    assert(h:fetch("twigs",2))
    guard.urgent=require("wicker_lightning").Emergency(h.context)
    h.context=nil
    assert(finish(h) and n(inv,"twigs")==2,"a last chance for light stays valid at the lid")
    guard.urgent=false
    assert(not h:available(exposed),"withdrawal rights end with the emergency")
    guard.rods={}
    assert(h:available(exposed),"a yard with no rod cannot offer a safer box")
end
-- A genuinely pocket-only target needs a free primary slot even with space
-- in the backpack. Free a compatible primary slot and wake that blocked task.
h,inv,bag=setup(1,2); newChest=store("treasurechest",2); h.stores={newChest}
inv:put(item("twigs",8)); bag:put(item("rocks",2))
local required=item("pocket_only"); required.components.inventoryitem.canonlygoinpocket=true
assert(h:freeSlots()==1 and h:needRoom(required))
assert(round(h) and inv:GetItemInSlot(1)==nil and not h:needRoom(required))
-- Without a working light, preserve the carried ingredients for one native
-- torch. All three stacks are otherwise eligible for the same shared chest.
h,inv=setup(3)
inv:put(item("twigs",2)); inv:put(item("cutgrass",2)); inv:put(item("log",4))
h.stores={store("treasurechest",3)}
h.actor.components.builder={ingredientmod=1}
RoundBiasedUp=math.ceil
GetValidRecipe=function(id)
    assert(id=="torch")
    return {ingredients={{type="twigs",amount=2},{type="cutgrass",amount=2}}}
end
assert(round(h) and n(inv,"log")==0 and n(inv,"twigs")==2 and n(inv,"cutgrass")==2)
assert(not h:deposit())
-- The real run repeatedly returned the first piece of grass to the chest
-- before another twig could be found. An incomplete recipe still has value.
for _,equipped in ipairs({false,true}) do
    h,inv=setup(3)
    h.actor.components.builder={ingredientmod=1}
    if equipped then inv.equipslots.hands=item("torch",nil,{fueled={IsEmpty=function() return false end,currentfuel=60,rate=1}}) end
    inv:put(item("cutgrass",1)); h.stores={store("treasurechest",3)}
    assert(not h:deposit() and n(inv,"cutgrass")==1)
    inv:put(item("twigs",4))
    assert(round(h) and n(inv,"twigs")==2 and n(inv,"cutgrass")==1)
    assert(not h:deposit())
end
do
    h,inv=setup(3)
    h.actor.components.builder={ingredientmod=1}
    local budget=require("wicker_light_budget")
    local window=budget.NightWindow
    budget.NightWindow=function() return 120,180 end
    TheWorld.state.season="winter"
    local tank={IsEmpty=function() return false end,accepting=true,currentfuel=1.5,rate=1}
    inv.equipslots.head=item("minerhat",nil,{fueled=tank,equippable={}})
    inv:put(item("twigs",4))
    assert(Storage.PackSurplus(h,"twigs")==0,"keep torch supplies with an almost empty hat")
    TUNING.TORCH_FUEL=75
    inv:put(item("twigs",2))
    assert(Storage.PackSurplus(h,"twigs")==0,"keep all three kits for a 180 second night")
    tank.currentfuel=194
    assert(Storage.PackSurplus(h,"twigs")==2,"keep the two-kit household reserve")
    tank.currentfuel=195
    assert(Storage.PackSurplus(h,"twigs")==6,"release the reserve when the lamp lasts")
    budget.NightWindow,TheWorld.state.season=window,nil
end
-- Returning from an outing with a team-requested item and several free
-- slots. The old store can remain a valid entity while somebody moves it.
GetValidRecipe=nil
function Class(init)
    local cls={}; cls.__index=cls
    return setmetatable(cls,{__call=function(_,...) local v=setmetatable({},cls); init(v,...); return v end})
end
local Hearth=require("components/wicker_hearth")
local Decision=require("wicker_decision")
local hearth=Hearth()
local a,b,c=obj("firepit"),obj("firepit"),obj("firepit")
b.pos,c.pos=point(100,0),point(200,0)
hearth:SetHome(a.pos)
hearth:SetReserve("sewing_tape",3)
local data,refs=hearth:OnSave()
assert(#refs==0 and data.origin.x==a.pos.x and data.origin.z==a.pos.z)
local resumed=Hearth()
resumed:OnLoad(data)
resumed:LoadPostPass({},data)
a.removed=true
assert(resumed:GetHome():DistSq(a.pos)==0)
local legacy=Hearth()
legacy:OnLoad({lastX=b.pos.x,lastZ=b.pos.z})
legacy:LoadPostPass({[52]={entity=b}},{id=52})
assert(not legacy:GetHome())
TheWorld.components.wicker_hearth=resumed
h,inv=setup(6)
local tape=item("sewing_tape",5)
inv:put(tape)
inv:put(item("meatballs",2,{edible=edible(60)})); h.tripFood={meatballs=2}
local outgoing=store("treasurechest",3)
local atB,atC=store("treasurechest",3),store("treasurechest",3)
atB.pos,atC.pos=point(105,0),point(197,0)
TheSim={GetLightAtPoint=function() return 1 end,FindEntities=function(_,x,y,z,r)
    local visible={}
    for _,v in ipairs({outgoing,atB,atC}) do
        if v:IsValid() and v.pos:DistSq(point(x,z))<=r*r then visible[#visible+1]=v end
    end
    return visible
end}
h.currentHome=function() return resumed:GetHome() end
local function rankStorage()
    local home=h.currentHome()
    h:scan(home)
    local plan=home and Storage.Plan(h,{})
    local choices=Decision.Rank({home=home,speed=5,homeDistance=0,foodSeconds=200,surplus=plan~=nil,storage=plan})
    return choices[1] and choices[1].id
end
assert(rankStorage()=="store" and h:deposit() and h.actionInFlight.target==outgoing)
outgoing.pos=point(70,0)
assert(not finish(h) and n(inv,"sewing_tape")==5 and not outgoing.components.container.slots[1])
-- A previously opened store must also pass the live range/anchor test on
-- the synchronous path, even when the actor could stand right beside it.
outgoing.components.container.open=h.actor
assert(not h:atContainer(outgoing,function() error("delivered outside the base") end))
outgoing.pos=point(1,0)
outgoing.components.container.open=nil
assert(rankStorage()=="store" and h:deposit())
resumed:SetHome(b.pos)
assert(resumed:GetHome():DistSq(b.pos)==0 and not finish(h) and n(inv,"sewing_tape")==5)
assert(rankStorage()=="store" and h:deposit() and h.actionInFlight.target==atB)
resumed:SetHome(nil)
assert(not finish(h) and not resumed:GetHome() and not rankStorage())
assert(n(inv,"sewing_tape")==5 and not h:deposit())
resumed:SetHome(c.pos)
assert(rankStorage()=="store" and h:deposit() and h.actionInFlight.target==atC)
assert(finish(h) and n(inv,"sewing_tape")==0 and atC.components.container.slots[1].count==5)
assert(n(inv,"meatballs")==2)
assert(h:counts().sewing_tape==5 and resumed.reserves.sewing_tape==3)
assert(not rankStorage() and not h:deposit() and inv.moves==1)
print("PASS persistent Singularity origin, moved chest, temporary loss of home and one delivery after relocation")
print("PASS native pack/backpack storage, slot constraints, canceled transfers, route food, active exchange, tools and actual freed slots")

-- Put acceptable ingredients in the salt box even with a nearer, empty fridge.
-- The native container filter also distinguishes cracked from whole stone fruit.
local function food(name)
    return item(name,6,{edible=edible(0),perishable={GetPercent=function()return .6 end}})
end
for _,name in ipairs({"meat","monstermeat","potato","eggplant","cave_banana","berries","rock_avocado_fruit_ripe","red_cap"}) do
    h,inv=setup(3)
    local raw=food(name); inv:put(raw)
    local cold=store("icebox",2,function(v)return v.components.perishable~=nil end)
    local salt=store("saltbox",1,function(v)return v.prefab==name end)
    local old=food(name); old.count=19
    salt.components.container:put(old)
    h.stores={store("treasurechest",4),cold,salt}
    assert(h:deposit() and h.actionInFlight.target==salt and finish(h))
    assert(n(inv,name)==5 and salt.components.container.slots[1].count==20)
    assert(h:deposit() and h.actionInFlight.target==cold)
    salt.components.container.slots[1].count=15
    assert(not finish(h),"a reopened salt-box slot changes the pending destination")
    assert(h:deposit() and h.actionInFlight.target==salt)
    salt.removed=true
    assert(not finish(h) and n(inv,name)==5)
    assert(h:deposit() and h.actionInFlight.target==cold and finish(h))
end
h,inv=setup(3)
local dish=food("meatballs"); dish.tags.preparedfood=true; inv:put(dish)
local chest,cold,salt=store("treasurechest",2),store("icebox",2),store("saltbox",2,function()return false end)
h.stores={chest,cold,salt}
assert(h:deposit() and h.actionInFlight.target==cold and finish(h))
local stone=item("rock_avocado_fruit",4);inv:put(stone)
cold.components.container.itemtestfn=function(v)return v.components.perishable~=nil end
assert(h:deposit() and h.actionInFlight.target==chest and finish(h))
print("PASS salt box before fridge, partial stacks, changing capacity, cooked food and whole stone fruit")

-- A teammate's raw ingredients are already in the refrigerator. Transfer
-- only the space available in salt, then re-observe both stores after loading.
local relocate=require("wicker_food_storage")
h,inv=setup(5)
cold,salt=store("icebox",2),store("saltbox",1)
h.stores={cold,salt}
local meat=item("monstermeat",6,{cookable={},perishable={GetPercent=function()return .4 end}})
cold.components.container:put(meat)
salt.components.container:put(item("monstermeat",18))
TheWorld.components.wicker_hearth.reserves.monstermeat=2
TheWorld.components.wicker_survivor.saltTransfer=nil
local take=assert(relocate.Observe(h))
assert(take.stage=="take" and take.count==2 and relocate.Work(h,take) and finish(h))
assert(n(inv,"monstermeat")==2 and meat.count==4)
local saved={}
for k,v in pairs(TheWorld.components.wicker_survivor.saltTransfer) do
    assert(type(v)=="number" or type(v)=="string")
    saved[k]=v
end
TheWorld.components.wicker_survivor.saltTransfer=saved
local deliver=assert(relocate.Observe(h))
assert(deliver.entity==salt and relocate.Work(h,deliver))
TheWorld.components.wicker_hearth.reserves.monstermeat=5
assert(not finish(h),"teammate's new reserve invalidates the old salt transfer")
deliver=assert(relocate.Observe(h))
assert(deliver.entity==cold and deliver.count==1 and relocate.Work(h,deliver) and finish(h))
deliver=assert(relocate.Observe(h))
assert(deliver.entity==salt and deliver.count==1 and relocate.Work(h,deliver) and finish(h))
assert(relocate.Work(h,relocate.Observe(h))=="completed" and not relocate.Observe(h))
assert(n(inv,"monstermeat")==0 and meat.count==5 and salt.components.container.slots[1].count==19)
print("PASS refrigerator to salt box, restored cargo, revised team reservation, two-sided transfer counts")
h,inv=setup(6)
cold=store("icebox",3);chest=store("treasurechest",4);salt=store("saltbox",3)
h.stores={chest,salt,cold}
TheWorld.components.wicker_hearth.reserves.lightbulb=0
TheWorld.components.wicker_survivor.saltTransfer=nil
local bulb=item("lightbulb",10,{edible=edible(0),perishable={GetPercent=function() return .72 end}})
inv:put(bulb)
assert(h:deposit() and h.actionInFlight.target==cold and finish(h),"fresh bulbs should first go to the home icebox")
local warmBulbs=item("lightbulb",4,{edible=edible(0),perishable={GetPercent=function() return .55 end}})
chest.components.container:put(warmBulbs)
local takeBulbs=assert(relocate.Observe(h))
assert(takeBulbs.mode=="icebox" and takeBulbs.entity==chest and relocate.Work(h,takeBulbs) and finish(h))
local coldJob=assert(relocate.Observe(h))
assert(coldJob.cold and coldJob.entity==cold and relocate.Work(h,coldJob) and finish(h))
assert(relocate.Work(h,relocate.Observe(h))=="completed" and not relocate.Observe(h))
assert(n(inv,"lightbulb")==0 and require("wicker_storage").CountIn(cold.components.container,"lightbulb")==14)
print("PASS fresh and exposed lightbulbs reach the home refrigerator by counted native container transfers")
h,inv=setup(3)
local old=item("petals",20,{perishable={GetPercent=function()return .25 end}})
local newer=item("petals",20,{perishable={GetPercent=function()return .75 end}})
inv:put(old);inv:put(newer)
local village={trip={pack={petals=30}}}
TheWorld.components.wicker_survivor.pigVillage=village
local free,rows=Storage.PackSurplus(h,"petals")
assert(free==10)
for _,r in ipairs(rows) do
    assert(r.keep==(r.item==old and 20 or 10),"cargo must hold the older flower stack first")
end
village.trip.back="return"
assert(Storage.PackSurplus(h,"petals")==40)

-- At home a small harvest can go directly into cold storage. A crop seed
-- is cookable in vanilla but must still be routed to the fridge.
for _,name in ipairs({"seeds","dragonfruit_seeds","potato"}) do
    h,inv=setup(5)
    local seed=name~="potato"
    local crop=item(name,1,{cookable={},edible=edible(9),perishable={GetPercent=function()return .64 end}})
    crop.tags[seed and "deployedfarmplant" or "weighable_OVERSIZEDVEGGIES"]=true
    local ice,brine,plain=store("icebox",3),store("saltbox",3),store("treasurechest",3)
    h.stores={plain,brine,ice}
    inv:put(crop)
    local dest=seed and ice or brine
    assert(h:deposit() and h.actionInFlight.target==dest and finish(h))
    assert(n(inv,name)==0 and Storage.CountIn(dest.components.container,name)==1)
    local spare=item(name,3,{cookable={},edible=edible(9),perishable=crop.components.perishable})
    spare.tags=crop.tags
    plain.components.container:put(spare)
    local take=assert(relocate.Observe(h))
    assert(take.entity==plain and relocate.Work(h,take) and finish(h))
    local put=assert(relocate.Observe(h))
    assert(put.entity==dest and relocate.Work(h,put) and finish(h))
    assert(relocate.Work(h,relocate.Observe(h))=="completed" and not relocate.Observe(h))
end
print("PASS single harvested crop to salt, typed and random seeds to fridge, and misplaced chest stock corrected")

-- Modified or older containers may already hold seeds in salt storage.
h,inv=setup(4)
local oldSalt,fridge=store("saltbox",2),store("icebox",2)
h.stores={oldSalt,fridge}
local seed=item("seeds",4,{cookable={},edible=edible(9),perishable={GetPercent=function()return .52 end}})
seed.tags.deployedfarmplant=true
oldSalt.components.container:put(seed)
local misplaced=assert(relocate.Observe(h))
assert(misplaced.entity==oldSalt and relocate.Work(h,misplaced) and finish(h))
local correction=assert(relocate.Observe(h))
assert(correction.entity==fridge and relocate.Work(h,correction) and finish(h))
assert(Storage.CountIn(fridge.components.container,"seeds")==4)

local pickedHoe=item("golden_farm_hoe",nil,{equippable={equipslot="hands"}})
local worn
local pack={Has=function() return false,0 end,GetEquippedItem=function() return worn end}
assert(Storage.PickupGain(pack,pickedHoe,0)==0)
worn=pickedHoe
assert(Storage.PickupGain(pack,pickedHoe,0)==1,"native pickup put the exact tool directly in her hand")
worn=item("golden_farm_hoe")
assert(Storage.PickupGain(pack,pickedHoe,0)==0,"a different player's tool cannot settle the pickup")

-- Ice from a home crystalizer has a cold destination even if the stash
-- already contains ice intended for another job.
do
    local Ice=require("wicker_crystal_ice")
    local yes,no=function() return true end,function() return false end
    require("wicker_field_safety").SafeAt=yes
    TUNING.DEERCLOPSEYEBALL_SENTRYWARD_ROCK_ICE_MAX_DENSITY_RAD=12
    ACTIONS.MINE={id="MINE"}
    local house,pack=setup(3)
    local ward,rock=obj("deerclopseyeball_sentryward"),obj("rock_ice_temperature")
    ward.IsInLimbo,rock.IsInLimbo=no,no
    rock.components.workable={CanBeWorked=yes,GetWorkAction=function() return ACTIONS.MINE end}
    local fridge,plain=store("icebox",1),store("treasurechest",2)
    local c=fridge.components.container
    local existing=item("ice",20)
    c:put(existing)
    local scene={rock}
    TheSim.FindEntities=function() return scene end
    house.nearby,house.stores={ward},{plain,fridge}
    local function plan()
        local result
        Ice.Observe(house,{home=house.materialHome},function(v,kind,id,_,_,_,p)
            assert(kind=="crystal_ice" and id=="ice")
            p.entity=v;result=p
        end,yes)
        return result
    end
    assert(not plan(),"do not mine when the fridge is full")
    existing.count=14
    rock.prefab="rock_ice"
    assert(not plan(),"natural glaciers do not count")
    rock.prefab="rock_ice_temperature"
    rock.pos=point(13,0)
    assert(not plan(),"the boulder must be inside the native spawn radius")
    rock.pos=point(6,0)
    assert(plan().stage=="mine")
    ward.pos=point(35,0);rock.pos=point(36,0)
    assert(not plan(),"no trip to a wild crystalizer")
    ward.pos,rock.pos=point(0,0),point(7,0)
    local carried=item("ice",3)
    pack:put(carried)
    local drop=item("ice",2)
    drop.components.inventoryitem.canbepickedup=true
    drop.IsInLimbo=no;drop.pos=point(7,1)
    scene[2]=drop
    house.pickup=function(_,v,valid,collected,label)
        assert(label=="COLLECT_CRYSTAL_ICE" and v==drop and valid())
        carried.count=carried.count+2;scene[2]=nil;collected(2)
        return true
    end
    assert(Ice.Work(house,plan()) and plan().stage=="chill")
    assert(Ice.Work(house,plan()))
    c.claimed=true
    assert(not finish(house) and not plan() and carried.count==5,"respect a teammate opening the fridge")
    c.claimed=false
    assert(Ice.Work(house,plan()) and finish(house))
    assert(carried.count==3 and existing.count==16 and not house.crystalIce)
    assert(plan().stage=="mine","resume mining only after refrigerating this load")
    print("PASS crystalizer radius, full/busy fridge, extra ice merged into a stack, counted delivery before mining")
end

-- An ice box full of rot: fresh food trades places with the smallest rot stack,
-- which then goes to an ordinary chest.
do
    local house,inv=setup(3)
    local function food(id,n) return item(id,n,{perishable={},edible={}}) end
    local fridge,chest=store("icebox",2),store("treasurechest",3)
    fridge.components.container:put(item("spoiled_food",20,{edible={}}))
    fridge.components.container:put(item("spoiled_food",3,{edible={}}))
    house.stores={fridge,chest}
    local crop=food("asparagus",12)
    inv:put(crop)
    local c=fridge.components.container
    c.open=house.actor
    function inv:GetActiveItem() return self.active end
    function inv:TakeActiveItemFromAllOfSlot(slot) self.active,self.slots[slot]=self.slots[slot],nil end
    function inv:ReturnActiveItem(slot) local v=self.active;self.active=nil;self:put(v,slot) end
    function c:SwapActiveItemWithSlot(slot)
        local out=self.slots[slot];self.slots[slot]=nil;self:put(inv.active,slot);inv.active=out
    end
    local Inv=require("wicker_inventory")
    local best,n=Inv.Destination(house,crop,12)
    assert(best==fridge and n==12,"rot does not close the ice box to fresh food")
    assert(Inv.Put(house,inv,1,crop,fridge,12)==12)
    assert(c.slots[2]==crop and c.slots[1].count==20 and inv.slots[1].prefab=="spoiled_food" and not inv.active)
    best=Inv.Destination(house,inv.slots[1],3)
    assert(best==chest,"rot goes to an ordinary chest although the ice box has a stack of it")
    house.stores={fridge}
    c.numslots=3
    assert(Inv.Destination(house,inv.slots[1],3)==fridge,"with nowhere else, the ice box still takes it")
    print("PASS fresh food takes a cold slot from rot; rot goes to a chest")
end

-- SV1: a lamp on her head, the winter hat goes with her all the same.
do
    EQUIPSLOTS=EQUIPSLOTS or {HANDS="hands",HEAD="head",BODY="body"}
    local house,inv=setup(6)
    local function hat(id,n)
        return item(id,nil,{equippable={equipslot=EQUIPSLOTS.HEAD},insulator={GetInsulation=function() return n,"winter" end}})
    end
    TheWorld.state.iswinter=true
    local warm,muffs=hat("winterhat",120),hat("earmuffshat",60)
    inv:put(muffs);inv:put(warm)
    house.stores={store("treasurechest",9)}
    local Inv=require("wicker_inventory")
    local Use=require("wicker_item_use")
    local keep=Use.Keep
    Use.Keep=function() return false end
    local function kept(hatItem)
        local _,rows=Inv.PackSurplus(house,hatItem.prefab)
        for _,r in ipairs(rows) do if r.item==hatItem then return r.keep==1 end end
    end
    assert(kept(warm) and not kept(muffs),"the warmest hat stays in her pack, the other goes home")
    inv.equipslots[EQUIPSLOTS.HEAD]=hat("beefalohat",240)
    assert(not kept(warm),"a warmer hat on her head leaves no need for it")
    Use.Keep=keep
    TheWorld.state.iswinter=false
    print("PASS the winter hat stays with her under a lamp")
end

do
    local h,inv=setup(3)
    local tree=obj("evergreen")
    local n=require("wicker_treeguard").CONES
    inv:put(item("pinecone",n+1))
    h.felling={tree=tree,expires=GetTime()+30}
    assert(Storage.PackSurplus(h,"pinecone")==1,"leave the felling kit in hand")
    tree.removed=true
    assert(Storage.PackSurplus(h,"pinecone")==n+1 and not h.felling)
    tree.removed=false
    h.felling={tree=tree,expires=GetTime()}
    assert(Storage.PackSurplus(h,"pinecone")==n+1,"release an interrupted trip")
end

-- A successful withdrawal belongs to the job which actually fetched it.
-- A different job's preparation must not put it back before use.
do
    local machine=require("wicker_task_state")
    local owner=TheWorld.components.wicker_survivor
    local oldClock=now
    for _,id in ipairs({"fertilize_field","dragonpie"}) do
        local h,inv=setup(3)
        local chest=store("treasurechest",5)
        h.stores={chest}
        local name=id=="dragonpie" and "rock_avocado_fruit" or "glommerfuel"
        chest.components.container:put(item(name,5))
        local m=machine.new(GetTime,function() end)
        owner.machine=m
        local anchor={homeX=0,homeZ=0}
        m:Begin({id=id,tier=2},anchor)
        assert(h:fetch(name,2) and finish(h) and n(inv,name)==2)
        m:Finish("interrupted","warm up",anchor)
        now=now+25
        assert(not h:deposit("tidy"),"a paused job still owns the confirmed dose")
        inv.slots[1].count=3
        assert(h:deposit("tidy") and finish(h) and n(inv,name)==2,"only the surplus goes back")
        inv.slots[1].count=1
        assert(not h:deposit("tidy"))
        inv.slots[1].count=2
        assert(h:deposit("tidy") and finish(h) and n(inv,name)==1,"a spent unit cannot be reserved twice")
        m:Reconcile({},anchor)
        assert(h:deposit("tidy") and finish(h) and n(inv,name)==0,"retirement releases the rest")
    end
    do
        local h,inv=setup(2)
        local chest=store("treasurechest",5)
        h.stores={chest}
        chest.components.container:put(item("pinecone",4))
        inv:put(item("silk",2))
        local m=machine.new(GetTime,function() end)
        owner.machine=m
        local anchor={homeX=0,homeZ=0}
        m:Begin({id="plant_trees",tier=2},anchor)
        m:BeginStep("WITHDRAW_pinecone","treasurechest",1)
        assert(h:fetch("pinecone",1) and finish(h) and h:freeSlots()==0)
        m:Confirm(true,"container contents changed",anchor)
        local plan=Storage.Plan(h,{silk=true},"tidy")
        assert(plan and plan.item.prefab=="silk","unload unrelated stock first")
        m:Finish("interrupted","make room",anchor)
        assert(h:deposit("tidy") and finish(h) and n(inv,"pinecone")==1 and n(inv,"silk")==0)
        inv:put(item("silk",1))
        assert(h:needRoom(item("rocks",1)))
        plan=Storage.Plan(h,{pinecone=true},"tidy")
        assert(plan and plan.item.prefab=="pinecone","an actual blocked transfer may release a receipt")
    end
    for _,why in ipairs({"full","changedHome","timeout"}) do
        local h,inv=setup(why=="full" and 1 or 4)
        local chest=store("treasurechest",5)
        h.stores={chest}
        chest.components.container:put(item("rock_avocado_fruit",5))
        local m=machine.new(GetTime,function() end)
        owner.machine=m
        m:Begin({id="dragonpie",tier=2},{homeX=0,homeZ=0})
        assert(h:fetch("rock_avocado_fruit",2) and finish(h))
        if why=="changedHome" then h.materialHome=point(1,0)
        elseif why=="timeout" then now=now+machine.PATIENCE end
        assert(h:deposit("tidy") and finish(h),why)
    end
    owner.machine,now=nil,oldClock
end
