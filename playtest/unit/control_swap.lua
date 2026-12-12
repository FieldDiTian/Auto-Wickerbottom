-- Control swap: the player takes Wickerbottom's body, the robot takes the
-- player's character. Real items move between bodies, stats move as values,
-- Guides stay with the player, and logging out hands her back.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path

function shallowcopy(t) local r={} for k,v in pairs(t) do r[k]=v end return r end
function deepcopy(t) if type(t)~="table" then return t end local r={} for k,v in pairs(t) do r[k]=deepcopy(v) end return r end
function SpawnPrefab() return nil end
function IsEntityDeadOrGhost(e) return e.dead==true end

local tasks={}
TheWorld={ismastersim=true,components={}}
function TheWorld:DoTaskInTime(_,fn) tasks[#tasks+1]=fn end

local function item(prefab,slot,tags)
    local it={prefab=prefab,persists=true,slot=slot,dropped=false,valid=true}
    function it:HasTag(t) return tags~=nil and tags[t]==true end
    it.components={inventoryitem={}}
    function it.components.inventoryitem:IsHeld() return self.owner~=nil end
    function it.components.inventoryitem:OnDropped() it.dropped=true end
    function it:IsValid() return self.valid end
    it.Transform={SetPosition=function(_,x,_,z) it.x,it.z=x,z end}
    return it
end

local function inventory(owner,maxslots)
    local inv={inst=owner,itemslots={},equipslots={},maxslots=maxslots or 15}
    local function own(v,o) v.components.inventoryitem.owner=o return v end
    function inv:ReturnActiveItem() end
    function inv:CloseAllChestContainers() end
    function inv:FindItems(fn)
        local r={}
        for _,v in pairs(self.itemslots) do if fn(v) then r[#r+1]=v end end
        return r
    end
    function inv:RemoveItem(v)
        for k,x in pairs(self.itemslots) do if x==v then self.itemslots[k]=nil return own(v,nil) end end
    end
    function inv:Unequip(slot)
        local e=self.equipslots[slot]; self.equipslots[slot]=nil
        return e and own(e,nil)
    end
    function inv:Equip(e) self.equipslots[e.slot]=own(e,self.inst) return true end
    function inv:RemoveItemBySlot(k)
        local v=self.itemslots[k]; self.itemslots[k]=nil
        return v and own(v,nil)
    end
    function inv:GiveItem(v,slot)
        if not (slot and slot<=self.maxslots and not self.itemslots[slot]) then
            slot=nil
            for i=1,self.maxslots do if not self.itemslots[i] then slot=i break end end
        end
        if not slot then return false end
        self.itemslots[slot]=own(v,self.inst)
        return true
    end
    function inv:Count() local n=0 for _ in pairs(self.itemslots) do n=n+1 end for _ in pairs(self.equipslots) do n=n+1 end return n end
    return inv
end

local Swap
local survivor={}
TheWorld.components.wicker_survivor=survivor

local function body(prefab,userid,x,z,stats)
    local b={prefab=prefab,userid=userid,x=x,z=z,valid=true,tags={},rot=0,events={}}
    stats=stats or {}
    b.components={
        inventory=inventory(b),
        health={currenthealth=stats.health or 150,penalty=stats.penalty or 0},
        hunger={current=stats.hunger or 150},
        sanity={current=stats.sanity or 200},
        temperature={value=stats.temperature or 30},
        moisture={value=stats.moisture or 0},
        leader={followers={}},
        petleash={pets={}},
        builder={recipes=stats.recipes or {},buffered_builds=stats.kits or {}},
        seamlessplayerswapper={main_data={},swap_data={}},
        skilltreeupdater={names=stats.skills or {}},
    }
    local c=b.components
    function c.health:SetPenalty(p) self.penalty=p end
    function c.health:SetCurrentHealth(v) self.currenthealth=v end
    function c.health:ForceUpdateHUD() end
    function c.health:IsDead() return false end
    function c.hunger:SetCurrent(v) self.current=v end
    function c.sanity:SetCurrent(v) self.current=v end
    function c.temperature:GetCurrent() return self.value end
    function c.temperature:SetTemperature(v) self.value=v end
    function c.moisture:GetMoisture() return self.value end
    function c.moisture:SetMoistureLevel(v) self.value=v end
    function c.leader:RemoveFollower(f) self.followers[f]=nil f.leader=nil end
    function c.leader:AddFollower(f) self.followers[f]=true f.leader=b end
    function c.petleash:GetPets() return self.pets end
    function c.petleash:DetachPet(p) self.pets[p]=nil end
    function c.petleash:AttachPet(p) self.pets[p]=p return true end
    function c.builder:OnSave() return {recipes=deepcopy(self.recipes),buffered_builds=self.buffered_builds} end
    function c.builder:OnLoad(d)
        for k,v in pairs(d.recipes) do self.recipes[k]=v end
        for k in pairs(d.buffered_builds or {}) do self:SetBuildBuffered(k,true) end
    end
    function c.builder:SetBuildBuffered(k,v) self.buffered_builds[k]=v or nil end
    local tree=c.skilltreeupdater
    function tree:GetActivatedSkills() return self.names end
    function tree:SetSkipValidation() end
    function tree:ActivateSkill_Server(name) self.ran=(self.ran or 0)+1 end
    tree.skilltree={ActivateSkill=function(_,name,prefab)
        assert(prefab==b.prefab)
        if tree.names[name] then return false end
        tree.names[name]=true
        return true
    end}
    local swapper=c.seamlessplayerswapper
    -- The engine: a new player body, the old body's items (no slots kept)
    -- and stat percentages, then the swap event.
    local function engine(newPrefab)
        local nb=body(newPrefab,b.userid,b.x,b.z)
        nb.components.seamlessplayerswapper.main_data=swapper.main_data
        -- LoadForReroll: the builder (recipes, unplaced kits) moves along.
        nb.components.builder:OnLoad(deepcopy(b.components.builder:OnSave()))
        for k,v in pairs(shallowcopy(b.components.inventory.itemslots)) do
            b.components.inventory.itemslots[k]=nil
            nb.components.inventory:GiveItem(v)
        end
        for k,v in pairs(shallowcopy(b.components.inventory.equipslots)) do
            b.components.inventory.equipslots[k]=nil
            nb.components.inventory:Equip(v)
        end
        b.replacedBy=nb
        Swap.OnSwapped(nb)
        return nb
    end
    function swapper._StartSwap(_,prefab)
        swapper.main_data={prefab=b.prefab}
        return engine(prefab)
    end
    function swapper.SwapBackToMainCharacter()
        local prefab=swapper.main_data.prefab
        swapper.main_data={}
        return engine(prefab)
    end
    function b:IsValid() return self.valid end
    function b:Remove() self.valid=false end
    function b:GetPosition() return {x=self.x,z=self.z} end
    function b:AddTag(t) self.tags[t]=true end
    function b:RemoveTag(t) self.tags[t]=nil end
    function b:HasTag(t) return self.tags[t]==true end
    function b:PushEvent(e) self.events[e]=true end
    function b:DoTaskInTime() end
    b.Transform={GetRotation=function() return b.rot end,SetRotation=function(_,r) b.rot=r end,
        GetWorldPosition=function() return b.x,0,b.z end}
    b.Physics={Teleport=function(_,x,_,z) b.x,b.z=x,z end}
    return b
end

local travel={}
function travel:OwnsPlayer() return true end
travel.spawn=function()
    local r=survivor.record
    survivor.actor=body(r.prefab,"",r.x,r.z)
    survivor.record=nil
end
TheWorld.components.wicker_shard_travel=travel
package.loaded["wicker_book_shelf"]={Save=function() return {} end}
package.loaded["wicker_fauna_claims"]={Save=function() return {held={}} end}

Swap=require("wicker_control_swap")

local function inv(b) return b.components.inventory end

-- Wilson (the player) at (0,0); the robot at (50,50).
local axe,log,guide=item("axe","hands"),item("log"),item("wicker_command_quill")
local book,pack=item("book_birds"),item("backpack","body")
local wilson=body("wilson","KU_me",0,0,{health=90,hunger=40,sanity=120,recipes={spear=true},kits={treasurechest=true},skills={wilson_torch_1=true,wilson_beard_1=true}})
inv(wilson):Equip(axe); inv(wilson):GiveItem(log,3); inv(wilson):GiveItem(guide,5)
local robot=body("wickerbottom","",50,50,{health=140,hunger=120,sanity=180,temperature=12,kits={firepit=true},skills={wickerbottom_x=true}})
inv(robot):GiveItem(book,1); inv(robot):Equip(pack)
local pig={IsValid=function() return true end,components={}}
robot.components.leader:AddFollower(pig)
survivor.actor=robot

local ok,msg=Swap.Request(wilson)
assert(ok,msg)
local me=wilson.replacedBy
local bot=survivor.actor
assert(me.prefab=="wickerbottom" and bot.prefab=="wilson" and not robot:IsValid())
-- The player is where she stood, with her things and stats.
assert(me.x==50 and me.z==50 and bot.x==0 and bot.z==0)
assert(inv(me).itemslots[1]==book and inv(me).equipslots.body==pack)
assert(me.components.health.currenthealth==140 and me.components.hunger.current==120 and me.components.temperature.value==12)
assert(me.components.leader.followers[pig] and pig.leader==me)
-- The robot has the player's character, items in their slots, stats and skills.
assert(inv(bot).equipslots.hands==axe and inv(bot).itemslots[3]==log)
assert(bot.components.health.currenthealth==90 and bot.components.sanity.current==120)
local botTree=bot.components.skilltreeupdater
assert(bot.components.builder.recipes.spear and botTree.names.wilson_torch_1 and botTree.names.wilson_beard_1 and botTree.ran==2)
-- A crafted chest waiting to be placed stays with the player; the fire pit
-- she made stays with the robot.
local function kitsOf(e) return e.components.builder.buffered_builds end
assert(kitsOf(me).treasurechest and not kitsOf(me).firepit,"the player's unplaced chest stays with the player")
assert(kitsOf(bot).firepit and not kitsOf(bot).treasurechest,"the robot gets no copy of the player's chest")
-- The Guide stays with the player, never the robot.
assert(guide.components.inventoryitem.owner==me and not inv(bot):FindItems(function(v) return v==guide end)[1])
assert(me:HasTag(Swap.TAG) and survivor.swap.userid=="KU_me" and survivor.swap.robotSkills.names.wickerbottom_x)
assert(Swap.Swapped("KU_me"))

-- Someone else can't swap back.
local other=body("willow","KU_other",5,5)
assert(not Swap.Request(other))

-- The same button swaps back.
assert(Swap.Request(me))
local back=me.replacedBy
local bot2=survivor.actor
assert(back.prefab=="wilson" and bot2.prefab=="wickerbottom" and not bot:IsValid())
assert(back.x==0 and back.z==0 and bot2.x==50 and bot2.z==50)
assert(inv(back).equipslots.hands==axe and inv(back).itemslots[3]==log and guide.components.inventoryitem.owner==back)
assert(inv(bot2).itemslots[1]==book and inv(bot2).equipslots.body==pack)
assert(bot2.components.skilltreeupdater.names.wickerbottom_x,"she gets her own skills back")
assert(kitsOf(back).treasurechest and not kitsOf(back).firepit,"the chest comes back with the player")
assert(kitsOf(bot2).firepit and not kitsOf(bot2).treasurechest,"her fire pit stays with her")
-- The player's character tree goes through the stock handshake blob.
local backTree=back.components.skilltreeupdater
assert(backTree.skilltreeblob=="wilson_beard_1,wilson_torch_1|0" and backTree.skilltreeblobprefab=="wilson","Wilson's tree comes back")
assert(back.components.health.currenthealth==90 and bot2.components.health.currenthealth==140)
assert(not back:HasTag(Swap.TAG) and survivor.swap==nil)

-- A full inventory drops the Guide at the player's feet.
local w2=body("wilson","KU_two",0,0)
local g2=item("wicker_command_quill")
inv(w2):GiveItem(g2,1)
local r2=body("wickerbottom","",30,30)
local b2=item("book_gardening"); inv(r2):GiveItem(b2,1)
survivor.actor,survivor.swap=r2,nil
local realBody=body
w2.components.seamlessplayerswapper._StartSwap=function(_,prefab)
    w2.components.seamlessplayerswapper.main_data={prefab="wilson"}
    local nb=realBody(prefab,"KU_two",0,0)
    nb.components.inventory.maxslots=1
    nb.components.seamlessplayerswapper.main_data=w2.components.seamlessplayerswapper.main_data
    inv(w2).itemslots[1]=nil
    nb.components.inventory:GiveItem(g2)
    w2.replacedBy=nb
    Swap.OnSwapped(nb)
end
assert(Swap.Request(w2))
local full=w2.replacedBy
assert(inv(full).itemslots[1]==b2 and g2.dropped and g2.x==30 and g2.z==30,"Guide dropped beside the full player")

-- Logging out while swapped: she is Wickerbottom again with the player's
-- Wickerbottom things; the session keeps the character's things and stats.
local leaving=full
local wilsonBot=survivor.actor
local seed=item("seeds"); inv(wilsonBot):GiveItem(seed,2)
wilsonBot.components.hunger.current=33
Swap.Leave(leaving)
local herAgain=survivor.actor
assert(herAgain.prefab=="wickerbottom" and not wilsonBot:IsValid() and survivor.swap==nil)
assert(inv(herAgain).itemslots[1]==b2)
assert(inv(leaving).itemslots[2]==seed or inv(leaving):FindItems(function(v) return v==seed end)[1])
local store=leaving.components.seamlessplayerswapper.main_data.wicker_swap
assert(store and store.stats.hunger==33 and not leaving:HasTag(Swap.TAG))
-- Next join switches them back to Wilson with the stored stats.
leaving.components.seamlessplayerswapper.SwapBackToMainCharacter=function()
    local nb=realBody("wilson","KU_two",leaving.x,leaving.z)
    leaving.components.seamlessplayerswapper.main_data={}
    leaving.replacedBy=nb
    Swap.OnSwapped(nb)
end
Swap.Join(leaving)
local home=leaving.replacedBy
assert(home and home.prefab=="wilson" and home.components.hunger.current==33)

-- A packed building (Moving Box) or other heavy load hauled in the body slot
-- stays with the player both ways; her backpack stays with the robot.
local w3=body("wilson","KU_three",0,0)
local box=item("moving_box_full","body",{heavy=true})
inv(w3):Equip(box)
local r3=body("wickerbottom","",40,40)
local her=item("backpack","body")
inv(r3):Equip(her)
survivor.actor,survivor.swap=r3,nil
assert(Swap.Request(w3))
local p3=w3.replacedBy
local b3=survivor.actor
assert(inv(p3).equipslots.body==box and box.components.inventoryitem.owner==p3,"the packed building stays with the player")
assert(inv(b3).equipslots.body==her,"her backpack stays with the robot")
assert(Swap.Request(p3))
local p4=p3.replacedBy
assert(inv(p4).equipslots.body==box and p4.prefab=="wilson","still hauled after swapping back")
assert(inv(survivor.actor).equipslots.body==her)

-- Client guard: removing the stock hearing component also drops its equip
-- listeners and pending first update, so a late equip event can't crash.
local hearingChunk=loadstring("return function(inst) end","@scripts/components/playerhearing.lua")()
local otherFn=function() end
local cancelled=false
local task={fn=hearingChunk,Cancel=function() cancelled=true end}
local player={event_listeners={equip={},unequip={}},pendingtasks={[task]=true}}
player.event_listeners.equip[player]={hearingChunk,otherFn}
player.event_listeners.unequip[player]={hearingChunk}
function player:RemoveEventCallback(event,fn)
    local list=self.event_listeners[event][self]
    for i=#list,1,-1 do if list[i]==fn then table.remove(list,i) end end
end
local hearing={}
Swap.GuardHearing(hearing,player)
hearing:OnRemoveFromEntity()
assert(#player.event_listeners.equip[player]==1 and player.event_listeners.equip[player][1]==otherFn)
assert(#player.event_listeners.unequip[player]==0 and cancelled)
print("control swap ok")
