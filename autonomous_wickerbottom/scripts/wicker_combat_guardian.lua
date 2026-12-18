-- Ancient Guardian. Stay in the commitment until the native drops have
-- changed hands. Entities and callbacks deliberately live outside save data.
local Guardian={}
local Live=require("wicker_commitment_live")
local Gear=require("wicker_combat_gear")
local Movement=require("wicker_combat_movement")
local Profiles=require("wicker_combat_profiles")
local fights=setmetatable({},{__mode="k"})
local function wait(why) return false,why,.12,"combat_cooldown" end
local function owner(v)
    return v and v:IsValid() and v.components.inventoryitem:GetGrandOwner()
end
local function around(pt,r,tags)
    return TheSim:FindEntities(pt.x,0,pt.z,r,tags,{"INLIMBO","FX"})
end

function Guardian.Watch(c,actor,v)
    local f={boss=v,opening=GetTime()+4,origin=v.spawnlocation or v:GetPosition(),old={}}
    fights[c]=f
    for _,e in ipairs(around(v:GetPosition(),80)) do
        if e.prefab=="minotaurchest" then f.old[e]=true end
    end
    Live.Hook(c,v,"loot_prefab_spawned",function(_,data)
        if data and data.loot and data.loot.prefab=="minotaurhorn" then f.horn=data.loot end
    end)
    Live.Hook(c,v,"newstate",function(_,data)
        local name=data and data.statename
        if name=="run_start" or name=="run" or name=="leap_attack_pre" or name=="stun" or name=="bite" then
            actor:DoTaskInTime(FRAMES,function()
                if Live.Bound(v) and not c.finale and actor:IsValid() and f.reflex then f.reflex() end
            end)
        end
    end)
end

function Guardian.Died(c,v)
    c.finale=GetTime()
    local f=fights[c]
    if f then f.at=v:GetPosition() end
end

-- The SG creates a non-networked spawner at death. It can move to the
-- nearest dry tile, and is replaced there by the chest three seconds later.
function Guardian.Update(c,actor)
    local f=fights[c]
    if not f or not f.at then return "lost guardian drops" end
    -- A lingering tentacle checks for removal in 30-second intervals.
    -- Leave time for a second check and the chest's real opening animation.
    if f.taken and owner(f.taken)==actor and owner(f.horn)==actor then return "victory" end
    if GetTime()-c.finale>75 then return "missing guardian loot" end
    if not f.site then
        for _,e in ipairs(around(f.at,34)) do
            if e.prefab=="minotaurchestspawner" and e.minotaur==f.boss then
                f.site=e:GetPosition()
                break
            end
        end
    end
    if not f.site and not f.scanned and GetTime()-c.finale>.1 then
        -- CLASSIFIED spawners can be absent from spatial queries. Check
        -- only the spawner whose vanilla SG explicitly names this boss.
        f.scanned=true
        for _,e in pairs(Ents) do
            if e.prefab=="minotaurchestspawner" and e.minotaur==f.boss and e:GetPosition():Dist(f.at)<=34 then
                f.site=e:GetPosition()
                break
            end
        end
    end
    if f.site and not f.chest then
        for _,e in ipairs(around(f.site,.6)) do
            if e.prefab=="minotaurchest" and not f.old[e] then
                if f.chest then return "ambiguous guardian chest" end
                f.chest=e
                print("[Wickerbot] GUARDIAN chest",e.GUID)
            end
        end
    end
    if f.horn then
        if not f.horn:IsValid() then return "lost guardian horn" end
        if owner(f.horn) and owner(f.horn)~=actor then return "horn taken" end
        if owner(f.horn)~=actor then Live.Bind(c,f.horn) return end
    else return end
    if not f.chest then return end
    if not f.chest:IsValid() then return "lost guardian chest" end
    if f.empty then return "no guardian key" end
    Live.Bind(c,f.chest)
end

local function loot(h,c,f)
    local actor=h.actor
    local horn=f.horn
    if not horn or not horn:IsValid() then return wait("waiting for guardian horn") end
    if not owner(horn) and Live.Bound(horn) then
        if actor.components.inventory:CanAcceptCount(horn,1)<1 then return wait("need horn slot") end
        local a=BufferedAction(actor,horn,ACTIONS.PICKUP)
        a.wickerStep="GUARDIAN_HORN"
        a.wickerDuelTarget=horn
        a.validfn=function() return Live.Bound(horn) and horn:IsValid() and not owner(horn) end
        h.submit(a)
        return true
    end
    local chest=f.chest
    if not chest or not Live.Bound(chest) then return wait("waiting for guardian chest") end
    local function valid() return Live.Bound(chest) and chest:IsValid() and owner(horn)==actor end
    if h:atContainer(chest,function()
        local box=chest.components.container
        if not valid() or not box:IsOpenedBy(actor) then return false end
        local key=box:FindItem(function(i) return i.prefab=="atrium_key" end)
        if not key then f.empty=true return false end
        if actor.components.inventory:CanAcceptCount(key,1)<1 then return false end
        box:MoveItemFromCountOfSlot(box:GetItemSlot(key),actor,1,actor)
        if owner(key)~=actor then return false end
        f.taken=key
        return true
    end,valid,"GUARDIAN_KEY") then return true end
    return wait("opening guardian chest")
end

-- Maximize perpendicular clearance from a charge or distance from a
-- landing. Reject blocked routes and penalize endpoints near hazards.
function Guardian.Escape(here,origin,center,axis,hazards,clear)
    local best,score
    for _,length in ipairs({8,6,4,2}) do
        for k=0,15 do
            local theta=k*math.pi/8
            local p=here+Vector3(math.cos(theta),0,math.sin(theta))*length
            local d=p-origin
            local gap=axis and math.abs(d.x*axis.z-d.z*axis.x) or d:Length()
            local cost=math.max(0,p:Dist(center)-14)*1.6
            for _,at in ipairs(hazards) do
                cost=cost+math.max(0,5-p:Dist(at))*3
            end
            local value=math.min(gap,9)-cost-length*.08
            if (not score or value>score) and clear(p) then best,score=p,value end
        end
    end
    return best
end

-- Move to the far side before his heading locks. The pillar should
-- intercept the charge while she is still out of melee reach.
function Guardian.Lure(here,boss,barriers,clear)
    local best,distance
    for _,at in ipairs(barriers) do
        local d=at-boss
        if d:Length()>8 and d:Length()<24 then
            local dir=d:GetNormalized()
            local side=Vector3(dir.z,0,-dir.x)
            for _,offset in ipairs({0,2,-2,3,-3}) do
                local p=at+dir*3.6+side*offset
                local gap=here:Dist(p)
                -- A short walk to the edge can leave a grazing charge
                -- that slides past. Prefer the center line if reachable.
                local cost=gap+2*math.abs(offset)
                if gap<7.5 and (not distance or cost<distance) and clear(p) then best,distance=p,cost end
            end
        end
    end
    return best
end

local function dangers(here)
    local spots={}
    for _,e in ipairs(around(here,13)) do
        if e.prefab=="minotaur_blood_big" or e.prefab=="bigshadowtentacle" or
            e.prefab=="ruins_cavein_obstacle" and e:GetPosition().y>0 then
            local p=e:GetPosition()
            spots[#spots+1]=Vector3(p.x,0,p.z)
        end
    end
    return spots
end
local function danger(v,actor)
    local name=v.sg.currentstate.name
    -- The ram keeps aiming until the end of its windup. At melee range
    -- an early sidestep still eats the f1 hit. Stay close under sound
    -- armor and spend that window hitting back instead.
    if actor and actor:IsNear(v,4.3) and (name=="run_start" or name=="attack" or name=="bite") then
        local body=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.BODY)
        if actor.components.health:GetPercent()>.48 and Gear.Absorbs(body,v,nil,100)>=90 then return end
    end
    if name=="run_start" or name=="run" or name=="runningattack" or name=="run_stop" then return "ram" end
    if name=="leap_attack_pre" or name=="leap_attack" then return "leap" end
    if name=="stomp" and v.sg:GetTimeInState()<2.1 then return "stomp" end
    if (name=="bite" or name=="attack") and v.sg:GetTimeInState()<16*FRAMES then return "bite" end
end

local function walk(h,v,p,step)
    Movement.Equip(h,Gear.Cane(h))
    local a=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,p)
    local untilTime=GetTime()+(step=="GUARDIAN_LURE" and .45 or .82)
    a.wickerStep=step
    a.wickerDuelTarget=v
    a.validfn=function()
        return Live.Bound(v) and v:IsValid() and GetTime()<untilTime
            and (step~="GUARDIAN_LURE" or v.sg.currentstate.name=="run_start" or not danger(v))
            and (step~="GUARDIAN_CLOSE" or not danger(v,h.actor))
    end
    h.submit(a)
    return true
end

function Guardian.Work(h,c,armorUp)
    local f=fights[c]
    if not f then return wait("locating guardian") end
    if c.finale then
        local actor=h.actor
        local here=actor:GetPosition()
        local spots=dangers(here)
        local goal=f.horn and f.horn:IsValid() and not owner(f.horn) and f.horn:GetPosition() or f.site
        for _,spot in ipairs(spots) do
            if here:Dist(spot)<6.5 then
                local pt=Guardian.Escape(here,spot,f.at,nil,spots,function(p)
                    return require("wicker_combat_duel").ClearLeg(actor,here,p)
                end)
                if pt then return walk(h,Live.Get(c),pt,"GUARDIAN_EXIT") end
            end
        end
        if actor.components.temperature then
            local dish=require("wicker_combat_duel").ClimateDish(h)
            if dish and h:inventoryAction(dish,ACTIONS.EAT,function()
                return Live.Get(c)~=nil and Gear.CanSpend(h,dish)
            end,"GUARDIAN_TEMP") then return true end
        end
        for _,spot in ipairs(spots) do
            if goal and goal:Dist(spot)<5 then return wait("waiting for tentacles to disappear") end
        end
        return loot(h,c,f)
    end
    local v,actor=f.boss,h.actor
    if not v:IsValid() or v.components.health:IsDead() then return wait("guardian death") end
    f.reflex=h.reflex
    local Duel=require("wicker_combat_duel")
    local here,there=actor:GetPosition(),v:GetPosition()
    local function clear(p) return Duel.ClearLeg(actor,here,p) end
    local name=v.sg.currentstate.name
    local risk=danger(v,actor)
    local spots=dangers(here)
    local imminent
    for _,at in ipairs(spots) do if here:Dist(at)<4.6 then imminent=at break end end
    if not risk and not imminent and GetTime()<f.opening and not actor:IsNear(v,12) then
        local posts={}
        for _,e in ipairs(around(there,24,{"quake_on_charge"})) do
            table.insert(posts,e:GetPosition())
        end
        local stand=Guardian.Lure(here,there,posts,clear)
        if stand and here:Dist(stand)>.6 then return walk(h,v,stand,"GUARDIAN_LURE") end
        if stand then return wait("waiting behind pillar") end
    end
    if risk or imminent then
        local center,axis=there,nil
        if risk=="ram" then
            -- Once a solid obstacle is on the line of charge, keep it
            -- between them until collision instead of circling back.
            local toward=here-there
            for _,e in ipairs(around(there,24,{"charge_barrier"})) do
                local d=e:GetPosition()-there
                if not imminent and e:GetPosition().y<.1 and d:Length()>3 and d:Length()+1<toward:Length()
                    and d.x*toward.x+d.z*toward.z>0
                    and math.abs(d.x*toward.z-d.z*toward.x)<2.5*toward:Length() then
                    return wait("protected by pillar")
                end
            end
            if name=="run_start" and v.sg:GetTimeInState()<.95 and not imminent then
                local obstacles={}
                for _,e in ipairs(around(there,24,{"charge_barrier"})) do
                    if e:GetPosition().y<.1 then obstacles[#obstacles+1]=e:GetPosition() end
                end
                local stand=Guardian.Lure(here,there,obstacles,clear)
                if stand and here:Dist(stand)>.6 then return walk(h,v,stand,"GUARDIAN_LURE") end
                if stand then return wait("lining up pillar") end
            end
            local rotation=-v.Transform:GetRotation()*DEGREES
            axis=Vector3(math.cos(rotation),0,math.sin(rotation))
        elseif risk=="leap" then
            local aim=v.sg.statemem.targetpos
            if aim then
                local from=v.sg.statemem.startpos or there
                center=aim+(aim-from):GetNormalized()*2
            elseif v.sg:GetTimeInState()<.65 and not imminent then
                if Duel.Heal(h,v,Profiles.Get(v)) then return true end
                return wait("waiting for leap aim")
            else center=here end
        elseif not risk then center=imminent end
        local safe=risk and not imminent and not axis and center~=here and here:Dist(center)>7
        if not safe then
            local pt=Guardian.Escape(here,center,f.origin,axis,spots,clear)
            if pt then return walk(h,v,pt,"GUARDIAN_DODGE") end
        end
        if risk then return wait("outside guardian attack") end
    end
    if armorUp(h,v) or Duel.Heal(h,v,Profiles.Get(v)) then return true end
    local combat=actor.components.combat
    local kit=Gear.Weapon(actor,v,Gear.Items(h),true,true,false,1,40,true)
    if not kit then return wait("need guardian weapon") end
    if not actor:IsNear(v,kit.reach+.1) then
        local p=here+(there-here):GetNormalized()*math.min(7,here:Dist(there)-kit.reach+.45)
        if not clear(p) then p=Duel.EyeRejoin(actor,v) end
        if p then return walk(h,v,p,"GUARDIAN_CLOSE") end
        return wait("no guardian approach")
    end
    if combat:GetWeapon()~=kit.weapon then
        Movement.Equip(h,kit.weapon)
        if combat:GetWeapon()~=kit.weapon then return wait("equipping guardian weapon") end
    end
    local a=BufferedAction(actor,v,ACTIONS.ATTACK)
    a.wickerStep="DUEL_STRIKE"
    a.wickerDuelTarget=v
    a.wickerEffect=false
    a.wickerCombat={target=v,weapon=kit.weapon,dart=kit.dart,boss=true}
    a.validfn=function()
        return Live.Bound(v) and v:IsValid() and not v.components.health:IsDead() and not danger(v,actor)
            and combat:CanTarget(v) and combat:GetWeapon()==kit.weapon and Gear.CanSpend(h,kit.weapon)
    end
    h.submit(a)
    return true
end
return Guardian
