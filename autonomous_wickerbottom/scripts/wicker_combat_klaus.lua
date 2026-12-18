-- One stash, one commander, two lives. Only the game may create the party,
-- resurrect Klaus or consume either key. Never select a gem deer as an add.
local Klaus={}
local Live=require("wicker_commitment_live")
local Gear=require("wicker_combat_gear")
local Movement=require("wicker_combat_movement")
local Profiles=require("wicker_combat_profiles")
local fights=setmetatable({},{__mode="k"})
local function wait(why) return false,why,.12,"combat_cooldown" end
local function tracked(s,name) return s.components.entitytracker:GetEntity(name) end
local function antler(actor)
    return actor.components.inventory:FindItem(function(i)
        local k=i.components.klaussackkey
        return k and not k.truekey
    end)
end
local function owner(item)
    return item and item:IsValid() and item.components.inventoryitem:GetGrandOwner()
end

-- Conservative admission for spending an antler, not a claim of optimal
-- equipment. Count only gear she can actually swap in and food she can eat.
function Klaus.Supplies(actor,sack,items)
    local body,head,damage,healing=0,0,0,0
    local warm,cool=false,false
    for _,item in ipairs(items) do
        local c=item.components
        local eq,e=c.equippable,c.edible
        if eq and Gear.Swappable(actor,item) then
            if c.armor then
                local rating=c.armor:GetAbsorption(nil,nil) or 0
                local wear=c.armor.indestructible and math.huge or c.armor.condition
                if eq.equipslot==EQUIPSLOTS.BODY and rating>=.9 then body=body+wear
                elseif eq.equipslot==EQUIPSLOTS.HEAD and rating>=.8 then head=head+wear end
            elseif Gear.BossWeapon(actor,item,sack) and c.weapon.damage>=50 then
                damage=damage+c.weapon.damage*Gear.WearLeft(actor,item)
            end
        elseif e and actor.components.eater:CanEat(item) and (not c.perishable or not c.perishable:IsSpoiled()) then
            local hp=e:GetHealth(actor)
            if hp>=15 then healing=healing+hp*(c.stackable and c.stackable:StackSize() or 1) end
            if hp>=0 and (e.temperatureduration or 0)>0 then
                local delta=(e.temperaturedelta or 0)*(1-(e.chill or 0))
                warm,cool=warm or delta>=5,cool or delta<=-5
            end
        end
    end
    if damage<15000 then return "weapon durability" end
    -- Trial 8 ran out with 5670 total nominal armor before resurrection.
    if body<3000 or body+head<5800 then return "armor durability" end
    if healing<480 then return "healing meals" end
    if not warm or not cool then return "temperature meals" end
end

function Klaus.Check(actor,v)
    if v.prefab=="klaus_sack" then
        if not v.components.klaussacklock or tracked(v,"klaus") or tracked(v,"key") then return "occupied stash" end
        if not actor:IsNear(v,25) then return "distant stash" end
        if not antler(actor) then return "deer antler" end
        return Klaus.Supplies(actor,v,actor.components.inventory:FindItems(function() return true end))
    elseif v.prefab~="klaus" or v.enraged or v.components.commander:GetNumSoldiers()~=2 then
        return "unsafe commander"
    end
end

local function bind(c,actor,f,v)
    f.boss=v
    c.boss="klaus"
    Live.Bind(c,v)
    f.deer=v.components.commander:GetAllSoldiers()
    for _,deer in ipairs(f.deer) do
        Live.Hook(c,deer,"newstate",function(source,d)
            local red=source.prefab=="deer_red"
            if not d or d.statename~=(red and "magic_pst" or "magic_pre") then return end
            -- Ice is placed at f19.5 of pre, fire at f25 of post. Cross
            -- the cast point at a run before the radius starts expanding.
            actor:DoTaskInTime((red and 10 or 5)*FRAMES,function()
                if actor:IsValid() and source:IsValid() and source.sg.currentstate.name==d.statename
                    and Live.Bound(v) and actor:IsNear(source,15) and f.reflex then
                    f.cast=GetTime()+.55
                    f.reflex()
                end
            end)
        end)
    end
    Live.Hook(c,v,"death",function()
        if v:IsUnchained() then f.dead=GetTime() else f.revive=GetTime() end
        c.finale=GetTime()
    end)
    Live.Hook(c,v,"dropkey",function(_,key)
        if f.dead and key and key.prefab=="klaussackkey" then f.key=key end
    end)
    Live.Hook(c,v,"newstate",function(_,d)
        if d and (d.statename=="attack_chomp" or d.statename=="attack" or d.statename=="quickattack") then
            actor:DoTaskInTime(FRAMES,function()
                if Live.Bound(v) and actor:IsValid() and f.reflex then f.reflex() end
            end)
        end
    end)
end

function Klaus.Start(c,actor,target)
    local f={}
    fights[c]=f
    if target.prefab=="klaus_sack" then
        f.sack=target
        Live.Bind(c,target)
    else
        bind(c,actor,f,target)
    end
end

function Klaus.Update(c,actor)
    local f=fights[c]
    -- Never replay a consumed antler or accept a replacement boss on reload.
    if not f then return "recheck stash" end
    local s,v,now=f.sack,f.boss,GetTime()
    if f.opened then return "victory" end
    if f.unarmed and now-f.unarmed>3 then return "weapon exhausted" end
    if s and not s:IsValid() then return "stash lost" end
    if not v then
        v=tracked(s,"klaus")
        if v then bind(c,actor,f,v)
        elseif now-c.since>18 or tracked(s,"key") then return "summon failed"
        else return end
    end
    if f.dead then
        if now-f.dead>40 then return "lost stash key" end
        if not f.key then return end
        if not s then return "victory" end
        if not f.key:IsValid() or tracked(s,"key")~=f.key then return "wrong key" end
        local who=owner(f.key)
        if who and who~=actor then return "key taken" end
        Live.Bind(c,who and s or f.key)
        return
    end
    if not v:IsValid() or s and tracked(s,"klaus")~=v then return "lost commander" end
    if v.enraged or v.components.commander:GetNumSoldiers()<2 then return "deer lost" end
    if not actor:IsNear(v,50) then return "out of range" end
    if f.revive then
        if not v.components.health:IsDead() and v:IsUnchained() then c.finale,f.revive=nil,nil
        elseif now-f.revive>15 then return "resurrection failed" end
    end
end

local function unlock(h,f,key,real)
    local actor,s=h.actor,f.sack
    if not key or owner(key)~=actor or tracked(s,"klaus") then return wait("waiting for stash") end
    -- SGwilson reports WRONGKEY even on a successful summon. Do not
    -- blacklist the sack or spend a second antler while observing the result.
    local picker=actor.components.playeractionpicker
    local a=h.findAction(picker:GetUseItemActions(s,key,true),ACTIONS.USEKLAUSSACKKEY)
        or h.findAction(picker:GetUseItemActions(s,key,false),ACTIONS.USEKLAUSSACKKEY)
    if not a then return wait("waiting for stash action") end
    a.wickerStep=real and "KLAUS_UNLOCK" or "KLAUS_SUMMON"
    a.wickerDuelTarget=s
    a.validfn=function()
        return Live.Bound(s) and s:IsValid() and s.components.klaussacklock~=nil and not tracked(s,"klaus")
            and owner(key)==actor and (real and tracked(s,"key")==key or not real and not tracked(s,"key"))
    end
    if real then
        a:AddSuccessAction(function()
            f.opened=s:IsValid() and not s.components.klaussacklock and not key:IsValid()
        end)
    end
    h.submit(a)
    return true
end

local tags={"deer_fire_circle","deer_ice_circle"}
local function circles(p)
    local zones={}
    for _,e in ipairs(TheSim:FindEntities(p.x,0,p.z,14,nil,nil,tags)) do
        zones[#zones+1]={p=e:GetPosition(),r=e:HasTag("deer_fire_circle") and 4 or 3.4}
    end
    return zones
end

local function inside(p,zones)
    for _,z in ipairs(zones) do if p:Dist(z.p)<z.r then return true end end
    return false
end

-- Leave a newly cast circle by a short leg that still leaves Klaus in
-- reach. For a bite prefer a perpendicular leg, for a swipe open the gap.
function Klaus.Escape(here,there,zones,risk,clear,obstacles,center)
    local best,score
    local axis=(here-there):GetNormalized()
    for _,length in ipairs({3.5,5,7}) do
        for i=0,15 do
            local theta=i*math.pi/8
            local delta=Vector3(math.cos(theta),0,math.sin(theta))*length
            local p=here+delta
            local d=p:Dist(there)
            local side=math.abs(delta.x*axis.z-delta.z*axis.x)
            local cost=math.abs(d-(risk and 5.5 or 2.8))+.25*length
            -- A target on the far side of the commander is geometrically
            -- clear to the map but her physics capsule cannot run through him.
            local outward=axis.x*delta.x+axis.z*delta.z
            if outward<0 then cost=cost-outward*5 end
            if center then cost=cost+math.max(0,p:Dist(center)-17)*2 end
            for _,spot in ipairs(obstacles or {}) do
                local offset=spot-here
                local t=math.min(1,math.max(0,(offset.x*delta.x+offset.z*delta.z)/(length*length)))
                cost=cost+math.max(0,1.6-(offset-delta*t):Length())*8
            end
            if risk=="cast" then cost=cost+math.max(0,9-length)*5+math.abs(outward)*.7 end
            if risk=="bite" then cost=cost+math.max(0,7-side)*4 end
            if risk=="swipe" then cost=cost+math.max(0,5.2-d)*5 end
            if (not score or cost<score) and not inside(p,zones) and clear(p) then best,score=p,cost end
        end
    end
    return best
end

local function danger(v)
    local name=v.sg.currentstate.name
    local frame=Profiles.TimeInState(v)*30
    if name=="attack_chomp" and frame<=35 then return "bite" end
    if name=="attack" and frame<=27 or name=="quickattack" and frame<=12 then return "swipe" end
end

local function walk(h,v,pt,dodge)
    Movement.Equip(h,Gear.Cane(h))
    local a=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,pt)
    local deadline=GetTime()+(dodge and 1.32 or .65)
    a.wickerStep=dodge and "KLAUS_DODGE" or "KLAUS_CLOSE"
    a.wickerDuelTarget=v
    a.validfn=function()
        return Live.Bound(v) and v:IsValid() and GetTime()<deadline and (dodge or not danger(v))
    end
    h.submit(a)
    return true
end

local function finish(h,f)
    local key,actor=f.key,h.actor
    if not key then return wait("waiting for stash key") end
    if owner(key)==actor then return unlock(h,f,key,true) end
    if Live.Bound(key) and actor.components.inventory:CanAcceptCount(key,1)>0 then
        local a=BufferedAction(actor,key,ACTIONS.PICKUP)
        a.wickerStep="KLAUS_KEY"
        a.wickerDuelTarget=key
        a.validfn=function() return Live.Bound(key) and key:IsValid() and not owner(key) end
        h.submit(a)
        return true
    end
    return wait("need stash key slot")
end

local function pursuer(actor)
    local p=actor:GetPosition()
    local best,distance
    for _,e in ipairs(TheSim:FindEntities(p.x,0,p.z,6,{"_combat"},{"INLIMBO","FX"})) do
        if (e.prefab=="krampus" or e.prefab=="hound" or e.prefab=="crawlinghorror" or e.prefab=="terrorbeak")
            and e.components.combat.target==actor and not e.components.health:IsDead() then
            local d=actor:GetDistanceSqToInst(e)
            if not distance or d<distance then best,distance=e,d end
        end
    end
    return best
end

function Klaus.Work(h,c,armorUp)
    local f,actor=fights[c],h.actor
    if not f then return wait("rechecking stash") end
    local v=f.boss
    if not v then return unlock(h,f,antler(actor),false) end
    local Duel=require("wicker_combat_duel")
    if not f.dead and (f.cast or 0)>GetTime() then
        local here=actor:GetPosition()
        local spots={}
        for _,e in ipairs(f.deer) do if e:IsValid() then spots[#spots+1]=e:GetPosition() end end
        local pt=Klaus.Escape(here,v:GetPosition(),circles(here),"cast",function(p)
            return Duel.ClearLeg(actor,here,p)
        end,spots,f.sack and f.sack:GetPosition())
        if pt then return walk(h,v,pt,true) end
    end
    if f.dead or f.revive then
        local dish=Duel.ClimateDish(h)
        if dish and h:inventoryAction(dish,ACTIONS.EAT,function() return Live.Get(c)~=nil end,"KLAUS_MEAL") then return true end
        if f.dead then return finish(h,f) end
        return wait("watching for resurrection")
    end
    f.reflex=h.reflex
    local here,there=actor:GetPosition(),v:GetPosition()
    local zones,risk=circles(here),danger(v)
    if inside(here,zones) or risk and (risk=="bite" or here:Dist(there)<5.1) then
        local spots={}
        for _,e in ipairs(f.deer) do if e:IsValid() then spots[#spots+1]=e:GetPosition() end end
        local pt=Klaus.Escape(here,there,zones,risk,function(p) return Duel.ClearLeg(actor,here,p) end,
            spots,f.sack and f.sack:GetPosition())
        if pt then return walk(h,v,pt,true) end
    end
    if armorUp(h,v) or Duel.Heal(h,v,Profiles.Get(v)) then return true end
    if risk then return wait("waiting for second swipe") end
    local target=pursuer(actor) or v
    local combat=actor.components.combat
    local kit=Gear.Weapon(actor,target,Gear.Items(h),true,true,false,1,40,true)
    if not kit or kit.weapon.prefab=="cane" then
        if not actor.components.inventory:FindItem(function(i) return Gear.BossWeapon(actor,i,v) end) then
            f.unarmed=f.unarmed or GetTime()
            return wait("need weapon")
        end
        if not kit then return wait("no weapon in range") end
    end
    f.unarmed=nil
    if not actor:IsNear(target,kit.reach+.1) then
        local diff=target:GetPosition()-here
        local pt=here+diff:GetNormalized()*math.min(7,diff:Length()-kit.reach+.45)
        if not Duel.ClearLeg(actor,here,pt,zones) then
            if #zones>0 then return wait("let Klaus cross the circle") end
            pt=Duel.EyeRejoin(actor,target)
        end
        if pt then return walk(h,v,pt,false) end
        return wait("blocked approach")
    end
    if combat:GetWeapon()~=kit.weapon then
        Movement.Equip(h,kit.weapon)
        if combat:GetWeapon()~=kit.weapon then return wait("equipping weapon") end
    end
    local a=BufferedAction(actor,target,ACTIONS.ATTACK)
    a.wickerStep="DUEL_STRIKE"
    a.wickerDuelTarget=v
    a.wickerEffect=false
    a.wickerCombat={target=target,weapon=kit.weapon,dart=kit.dart,boss=target==v}
    a.validfn=function()
        return Live.Bound(v) and v:IsValid() and not v.components.health:IsDead() and not danger(v) and (f.cast or 0)<=GetTime()
            and target:IsValid() and combat:CanTarget(target) and combat:GetWeapon()==kit.weapon
            and Gear.CanSpend(h,kit.weapon) and not inside(actor:GetPosition(),circles(actor:GetPosition()))
    end
    h.submit(a)
    return true
end
return Klaus
