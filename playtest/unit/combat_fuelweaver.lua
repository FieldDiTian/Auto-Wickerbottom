package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local bound,drop
package.loaded.wicker_commitment_live={
    Bind=function(_,v)bound=v end,
    Hook=function(_,_,event,fn)assert(event=="loot_prefab_spawned") drop=fn end,
}
package.loaded.wicker_combat_gear={DarkHelm=function(_,v)return v and v.prefab=="lunarplanthat" end}
package.loaded.wicker_combat_stalker={}
package.loaded.wicker_combat_duel={}
local ritual=require("wicker_combat_fuelweaver")
local ticks,active,other=0,false,nil
GetTime=function()return ticks end
local function origin()return {x=0,z=0}end
local gate={prefab="atrium_gate",IsValid=yes,IsNear=yes,IsWaitingForStalker=function()return active end,
    components={trader={enabled=true},entitytracker={GetEntity=function()return other end}}}
local mound={prefab="fossil_stalker",form=1,moundsize=5,IsValid=yes,GetPosition=origin}
local area={mound,gate}
TheSim={FindEntities=function()return area end}
TheWorld={HasTag=yes,state={isnight=true},components={stalkermanager={
    StalkerExists=function()return other~=nil end,GetStalker=function()return other end}}}
local inv,stock={},{}
local a={components={areaaware={CurrentlyInTag=yes},inventory=inv},GetPosition=origin,IsNear=yes}
local function thing(name)
    return {prefab=name,IsValid=yes,components={inventoryitem={GetGrandOwner=function()return a end}}}
end
for _,k in ipairs({"shadowheart","atrium_key","lunarplanthat","green_cap","staff_lunarplant","leafymeatsouffle"}) do
    stock[k]=thing(k)
end
local caps,parts=5,3
stock.green_cap.components.perishable={IsFresh=yes}
stock.green_cap.components.stackable={StackSize=function()return caps end}
stock.staff_lunarplant.components.finiteuses={GetUses=function()return 45 end}
function inv:FindItem(test)for _,i in pairs(stock)do if test(i)then return i end end end
function inv:FindItems(test)
    local out={}
    for _,i in pairs(stock)do if test(i)then table.insert(out,i)end end
    return out
end
function inv:Has(k,n)return k=="fossil_piece" and n<=parts end
local function refused(expected)
    local spec,reason=ritual.Plan(a)
    assert(not spec and reason==expected,tostring(reason))
end
assert(ritual.Plan(a).atrium.mound==mound)
TheWorld.state.isnight=false
refused("need Atrium night")
TheWorld.state.isnight=true
other={}
refused("another stalker")
other=nil
mound.form=2
refused("ambiguous or malformed mound")
mound.form=1
parts=2
refused("missing fossils")
parts=3
caps=4
refused("need fresh green caps")
caps=5
stock.atrium_key=nil
refused("inactive gate needs key")
active=true
local f=assert(ritual.Plan(a)).atrium
stock.shadowheart=nil
refused("need ordinary heart")
local c={since=0}
ritual.Start(c,f)
assert(bound==gate and ritual.Update(c,a)==nil)
other={prefab="stalker_atrium"}
assert(ritual.Update(c,a)=="wrong gate summon")
mound.IsValid=function()return false end
f.given=0
local reason,boss=ritual.Update(c,a)
assert(not reason and boss==other and not c.atriumStep)
assert(not ritual.Died(c,{}) and ritual.Died(c,other))
assert(c.atriumStep=="recover")
for _,name in ipairs({"thurible","armorskeleton","skeletonhat"})do
    assert(not ritual.Update(c,a))
    drop(other,{loot=thing(name)})
end
assert(ritual.Update(c,a)=="victory")
f.drops.thurible.components.inventoryitem={owner={},GetGrandOwner=function()return {} end}
assert(ritual.Update(c,a)=="Atrium reward taken")
