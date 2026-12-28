package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function no() return false end
local function yes() return true end
EQUIPSLOTS={HANDS="hands"}
ACTIONS={}
for _,id in ipairs({"WALKTO","PICK","PICKUP","HARVEST","RUMMAGE","EQUIP","UNEQUIP","CHOP","GIVE","SEW"}) do ACTIONS[id]={id=id} end
local function pt(x)
    return {x=x,z=0,DistSq=function(self,q) return (self.x-q.x)^2 end}
end
local clock=0
function GetTime() clock=clock+6 return clock end
local m=require("wicker_task_state").new(GetTime,function() end)
TheWorld={components={wicker_survivor={machine=m}}}
local hand,ground,chest,bag,keep,warning,wet,heat,dark,pathLit,kit,space,heldHeavy
local actor={components={},HasTag=no,IsInLight=yes}
local inv={GetEquippedItem=function()return hand end,IsHeavyLifting=function() return heldHeavy end,
    GetActiveItem=function()end,CanAcceptCount=function() return space and 1 or 0 end}
local at=pt(0)
function actor:GetPosition() return at end
function actor:GetDistanceSqToInst(item) return at:DistSq(item:GetPosition()) end
actor.components.inventory=inv
actor.components.builder={}
actor.components.playeractionpicker={}
local function buffered(action,item,target,x)
    return {action=action,invobject=item,target=target,GetActionPoint=function()return x and pt(x) end,
        AddSuccessAction=function(a,fn) a.onSuccess=fn end,validfn=function(a)return not a.nativeDenied end}
end
function actor.components.playeractionpicker:GetInventoryActions(item) return {buffered(ACTIONS.EQUIP,item)} end
local function instance(id,x,owner)
    local v={prefab=id,guid=id,components={},GetPosition=function()return pt(x or 0) end,
        IsValid=function(self)return not self.gone end}
    local c=v.components
    c.inventoryitem={owner=owner,GetGrandOwner=function(self) return self.owner==bag and actor or self.owner end}
    c.equippable={equipslot="hands",IsRestricted=function() return v.restricted end,
        GetWalkSpeedMult=function()return id=="cane" and 1.25 or 1 end}
    return v
end
local box=instance("treasurechest",10)
box.components.container={IsOpenedByOthers=function()return box.busy end,
    FindItem=function(_,f) return chest and f(chest) and chest end}
local pending
local onHandOnly=false
local h={actor=actor,stores={box},available=function(_,v)return not v.blocked end,
    reserved=function()return keep end,canReceive=function()return space end,findAction=function(list,want) return list[1].action==want and list[1] end}
function h:eachStock(visit)
    for _,v in ipairs(bag) do if v.components.inventoryitem.owner then visit(v,true) end end
    if chest and not box.busy then visit(chest,false) end
end
function inv:Has(id)
    local n=0
    h:eachStock(function(v,held)if held and v.prefab==id then n=n+1 end end)
    return n>0,n
end
function h:inventoryAction(item,wanted,needed,label)
    assert(wanted==ACTIONS.EQUIP and needed())
    pending={item=item,kind="equip",valid=needed,label=label}
    return true
end
function h:fetch(id,n,needed,eligible)
    assert(id=="cane" and n==1 and needed() and eligible(chest))
    pending={kind="fetch",valid=needed}
    return true
end
package.loaded.wicker_spare_gear={Find=function(_,score)
    if ground and space and not ground.claimed and score(ground) then return ground end
end,Each=function(h,score,visit)
    local v=package.loaded.wicker_spare_gear.Find(h,score)
    if v then visit(v) end
end,Work=function(_,v,needed,label)
    assert(v==ground and needed() and label=="PICK_UP_WALKING_CANE")
    pending={kind="pickup",valid=needed}
    return true
end}
package.loaded.wicker_knowledge={Plan=function(_,id,onlyCarried,stockOnly)
    assert(id=="cane" and onlyCarried==onHandOnly and stockOnly)
    return kit and {kind="craft"} or nil
end,Craft=function(_,id,onHand,needed,stockOnly)
    assert(id=="cane" and onHand==onHandOnly and stockOnly and needed())
    pending={kind="craft",valid=needed}
    return true
end}
package.loaded.wicker_dark={Unsafe=function()return dark end,NeedsEquippedLight=function(_,w) return w and w.neededLight end,
    WorkAccess=function()return pathLit end}
package.loaded.wicker_rain={NeedsWornCover=function()return wet end}
package.loaded.wicker_climate={NeedsCover=function()return heat end}
package.loaded.wicker_inventory={RADIUS=28,AtHome=yes}
TheWorld.components.hounded={GetWarning=function() return warning end,GetAttacking=no}
local Cane=require("wicker_walking_cane")
local s={home=pt(0),homeDistance=0,speed=6}
keep,bag,space,pathLit=0,{},true,true
local mine=instance("cane",0,bag)
local loose=instance("cane",7)
local saved=instance("cane",10,box)
chest,kit=saved,true
local function kind() local p=Cane.Observe(h,s);return p and p.kind end
local function work(k)
    assert(kind()==k and Cane.Work(h,s) and pending.kind==k,k)
    return pending.valid
end
-- Gifts, a backpack slot and the team reserve must be re-read at the instant
-- the source would change hands or ingredients would be committed.
local fetch=work("fetch")
ground=loose
local available={}
Cane.Observe(h,s,available)
assert(#available==2 and available[1].item==loose and available[2].item==saved)
assert(not fetch())
local pickup=work("pickup")
table.insert(bag,mine)
assert(not pickup())
local equip=work("equip")
assert(pending.label=="EQUIP_WALKING_CANE")
hand=mine;table.remove(bag)
assert(not equip() and not kind())
hand=nil;ground=nil;chest=nil
local craft=work("craft")
chest=saved;assert(not craft())
box.busy=true;assert(not kind(),"do not craft a duplicate while the teammate opens the chest")
box.busy=false;keep=1;kit=false;assert(not kind())
loose.claimed=true;ground=loose;assert(not kind())
loose.claimed=false;assert(kind()=="pickup")
chest=nil;assert(not kind(),"the first cane counts toward the team reserve")
ground=nil;keep=0;assert(not kind(),"no tusk or viable native recipe")
kit=true;space=false;assert(not kind());space=true
bag[1]=mine
local returnTask={id="return_home",tier=1}
m.current=returnTask
local function shortcut(a,task) return Cane.ForWalk(h,s,a or buffered(ACTIONS.WALKTO,nil,nil,20),task or returnTask) end
local fast=assert(shortcut());assert(fast.action==ACTIONS.EQUIP and fast.wickerStep=="EQUIP_WALKING_CANE" and fast.validfn(fast))
fast.nativeDenied=true;assert(not fast.validfn(fast));fast.nativeDenied=false
warning=true;assert(not fast.validfn(fast));warning=false
mine.components.inventoryitem.owner=nil;assert(not fast.validfn(fast));mine.components.inventoryitem.owner=bag
assert(not shortcut(buffered(ACTIONS.WALKTO,nil,nil,4)))
local crop=instance("berrybush",20)
assert(shortcut(buffered(ACTIONS.PICK,nil,crop),{id="harvest"}))
assert(not shortcut(buffered(ACTIONS.CHOP,nil,crop),{id="resources"}))
assert(not shortcut(buffered(ACTIONS.PICK,nil,crop),{id="farm"}))
assert(not shortcut(buffered(ACTIONS.RUMMAGE,nil,box),{id="collect_dishes"}))
assert(not shortcut(buffered(ACTIONS.GIVE,mine,crop),{id="gold_trade"}))
local emergency=buffered(ACTIONS.WALKTO,nil,nil,50);emergency.wickerRetreat=true
assert(not shortcut(emergency));emergency.wickerRetreat=nil;emergency.wickerDuelTarget=crop;assert(not shortcut(emergency))
local helmetTrip={id="bulb_expedition"}
local walk=buffered(ACTIONS.WALKTO,nil,nil,24);walk.wickerStep="BULB_RETURN_PATH"
assert(shortcut(walk,helmetTrip));pathLit=false;assert(not shortcut(walk,helmetTrip));pathLit=true
local torch=instance("torch",0,actor);torch.neededLight=true
hand=torch;assert(not shortcut(walk,helmetTrip),"cannot replace the only torch in a cave")
local umbrella=instance("umbrella",0,actor);umbrella.components.waterproofer={}
hand=umbrella;wet=true;assert(not shortcut());wet=false;heat=true;assert(not shortcut());heat=false
local axe=instance("axe",0,actor);hand=axe
local job={id="resources"};m.current=job
local equipAxe=buffered(ACTIONS.EQUIP,axe)
assert(not shortcut(equipAxe,job));assert(not job.wickerChoseHandGear)
equipAxe.onSuccess()
assert(job.wickerChoseHandGear and not shortcut(buffered(ACTIONS.WALKTO,nil,nil,30),job))
m.current=returnTask;assert(shortcut(),"next homeward leg may equip after earlier chopping task finished")
h.workTool={item=axe,target=crop,task=returnTask};assert(not shortcut());h.workTool=nil
for _,key in ipairs({"need","raid","danger","hounds","holdShelter","treatment","prepare"}) do
    s[key]=true;assert(not shortcut(),key);s[key]=nil
end
heldHeavy=true;assert(not shortcut());heldHeavy=false
-- Making one needs neither a free hand nor an idle moment, only the materials.
bag[1]=nil;kit=true;hand=umbrella;wet=true
assert(kind()=="craft","with rain cover in hand and a job on");assert(Cane.Work(h,s) and pending.kind=="craft")
for _,key in ipairs({"need","raid","danger","hounds","holdShelter","treatment"}) do
    s[key]=true;assert(not kind(),key);s[key]=nil
end
space=false;assert(not kind(),"a full pack")
bag[1]=instance("walrus_tusk",0,bag);assert(kind()=="craft","the tusk's slot is the cane's");bag[1]=nil;space=true
s.homeDistance=60;assert(not kind(),"only at home");s.homeDistance=0
hand,wet=nil,false;bag[1]=mine
s.home=nil;m.current=nil;assert(kind()=="equip","safe carried cane before a base")
bag[1]=nil;onHandOnly=true;work("craft")
kit=false;assert(not kind(),"never seek ingredients away from home")
print("walking_cane PASS: carried/ground/store/craft, reservations, native equip validation, work and lit travel")
