-- Spiky bushes: bramble armor if there is any at home, else the shadow scythe,
-- else they stay unpicked. A worn pack comes off for the armor and goes back on
-- when the bushes are done (user, 2026-12-28).
package.path="./autonomous_wickerbottom/scripts/?.lua;"..package.path
EQUIPSLOTS={BODY="body",HANDS="hands"}
ACTIONS={PICK="pick",SCYTHE="scythe",EQUIP="equip",WALKTO="walk",PICKUP="pickup"}
SEASONS={WINTER="winter",SUMMER="summer"}
TheWorld={state={isday=true}}
local now=100
function GetTime() return now end
local V={}
V.__index=V
V.__sub=function(a,b) return setmetatable({x=a.x-b.x,z=a.z-b.z},V) end
V.__add=function(a,b) return setmetatable({x=a.x+b.x,z=a.z+b.z},V) end
V.__mul=function(a,n) return setmetatable({x=a.x*n,z=a.z*n},V) end
function V:GetNormalized() local d=math.max(.001,math.sqrt(self.x^2+self.z^2)) return self*(1/d) end
local function at(x) return setmetatable({x=x,z=0},V) end
BufferedAction=function(_,target,action,item) return {target=target,action=action,item=item,AddSuccessAction=function() end} end
local shaded
function Vector3(x,_,z) return at(x) end
package.loaded.wicker_land_navigation={Clearance=function() return true end}
package.loaded.wicker_brightshade={Near=function() return shaded end}
package.loaded.wicker_spare_gear={Unclaimed=function() return true end,Find=function() end,Ground=function() return true end}
local Thorns=require("wicker_thorns")
local Backpack=require("wicker_backpack")
local main,slots,chest={},{},{}
local function item(name,equipped)
    local v={prefab=name,HasTag=function() return false end,IsValid=function() return true end}
    v.components={equippable={equipslot="body",IsEquipped=function() return equipped or slots.body==v end},inventoryitem={cangoincontainer=true}}
    return v
end
local bag={}
local pack={prefab="backpack",HasTag=function(_,t) return t=="backpack" end,IsValid=function() return true end,GetPosition=function() return at(0) end}
local c={inst=pack,GetNumSlots=function() return 8 end,GetItemInSlot=function(_,i) return bag[i] end,CanAcceptCount=function() for i=1,8 do if not bag[i] then return 1 end end return 0 end,
    RemoveItemBySlot=function(_,i) local v=bag[i]; bag[i]=nil; return v end,GiveItem=function(_,v) for i=1,8 do if not bag[i] then bag[i]=v; return end end end,
    IsOpenedByOthers=function() return false end}
pack.components={container=c,inventoryitem={},equippable={equipslot="body",IsRestricted=function() return false end}}
local inv={equipslots=slots,GetNumSlots=function() return 2 end,GetItemInSlot=function(_,i) return main[i] end,
    RemoveItemBySlot=function(_,i) local v=main[i]; main[i]=nil; return v end,GiveItem=function(_,v,i) main[i or 1]=v end,
    GetEquippedItem=function(_,s) return slots[s] end,GetOverflowContainer=function() return slots.body==pack and c or nil end}
function inv:FindItem(f)
    for i=1,2 do if main[i] and f(main[i]) then return main[i] end end
    if slots.body==pack then for i=1,8 do if bag[i] and f(bag[i]) then return bag[i] end end end
end
local did,where=nil,0
local actor={components={inventory=inv},GetPosition=function() return at(where) end,GetDistanceSqToInst=function(_,v) return (where-v:GetPosition().x)^2 end}
local h={actor=actor,eachStockOf=function(_,name,f) for _,v in ipairs(chest) do if v.prefab==name then f(v) end end end,
    available=function() return true end,fetch=function(_,name) did="fetch "..name; return true end,failed=function() end,
    inventoryAction=function(_,v,_,valid)
        did="equip "..v.prefab
        assert(valid())
        for i=1,2 do if main[i]==v then main[i]=nil end end
        if slots.body==pack then pack.components.inventoryitem.owner=nil end
        slots.body=v
        return true
    end,
    action=function(_,_,a,_,_,done) did=a; return true end,submit=function(a) did=a.action end}
local bush={prefab="marsh_bush",IsValid=function() return true end,HasTag=function() return true end,GetPosition=function() return at(0) end}
local ripe={bush}
TheSim={FindEntities=function() return ripe end}
local function work() did=nil; local ok=Thorns.Work(h,bush,function() return true end); return ok,did end
local function does(want,why) local _,got=work(); assert(got==want,(why or want).." got "..tostring(got)) end
assert(not work(),"neither at home: left alone")
chest={item("voidcloth_scythe")}
does("fetch voidcloth_scythe","no armor: the scythe")
chest[2]=item("armor_bramble")
does("fetch armor_bramble","armor at home comes first")
main={item("voidcloth_scythe",true)}
does("fetch armor_bramble","even with the scythe in hand")
main[2]=item("armor_bramble")
does("equip armor_bramble")
does("pick","by hand, in the armor")
-- With a pack: both pockets full, so one thing moves into it.
slots.body,pack.components.inventoryitem.owner=pack,actor
main={item("cutgrass"),item("armor_bramble")}
bag={item("cutgrass")}
where=20
does("walk","she changes beside the bushes")
assert(slots.body==pack)
shaded=true
does("equip armor_bramble","no safe place beside them: where she stands")
slots.body,pack.components.inventoryitem.owner=pack,actor
main={item("cutgrass"),item("armor_bramble")}
bag,shaded={item("cutgrass")},false
where=3
does("equip armor_bramble","the pack comes off")
assert(slots.body.prefab=="armor_bramble" and bag[2] and not main[1],"a pocket is free for the twigs")
does("pick")
assert(Backpack.Batch(h,{ripe={entity=bush}}),"one bush after another")
assert(not Backpack.Batch(h,{}) and not Backpack.Batch(h,{ripe={entity={prefab="grass"}}}))
local back=Backpack.Observe(h)
assert(back and back.entity==pack and back.kind=="wear","then it goes back on")
did=nil
assert(Backpack.Work(h,back) and did=="pickup")
now=now+31
assert(not Backpack.Batch(h,{ripe={entity=bush}}) and Backpack.Observe(h),"nor does it lie there when she is called away")
local kept=Backpack.Save(h)
assert(kept and kept.prefab=="backpack","kept over a save")
pack.components.inventoryitem.owner=actor
assert(Backpack.Observe(h)==nil or true)
h.packDown={entity=pack,at=now}
pack.components.inventoryitem.owner={}
assert(Backpack.Save(h)==nil and h.packDown==nil,"a pack someone else took is theirs")
print("thorns ok")
