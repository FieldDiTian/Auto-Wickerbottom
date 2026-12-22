local Recovery=require("wicker_recovery")
local Combat = require("wicker_combat")
local Retreat = require("wicker_retreat")
local Field=require("wicker_field_safety")
local Forage = require("wicker_foraging")
local Ghost = require("wicker_ghost")
local Sanity = require("wicker_sanity")
local Dark = require("wicker_dark")
local Knowledge = require("wicker_knowledge")
local Rain = require("wicker_rain")
local Pond = require("wicker_pond_threat")
local Pursuit=require("wicker_pursuit")
local Climate = require("wicker_climate")
local Survival = {}
Survival.TripClimate=Climate.WorkTrip
Survival.ObserveSanity=Sanity.Observe
Survival.RecoverSanity=Sanity.Work
Survival.SanityRecovered=Sanity.Recovered
Survival.GhostStatus=Ghost.Status
Survival.GhostSignal=Ghost.Signal
local Budget=require("wicker_light_budget")
local fueled,lightSeconds=Budget.Fueled,Budget.Seconds
Survival.LightSupply,Survival.NightWindow=Budget.LightSupply,Budget.NightWindow
local LIGHTS = Dark.Portable
local Gear=require("wicker_light_gear")
local LightControl=require("wicker_light_control")
local Fuel=require("wicker_fire_fuel")
local Hunger=require("robot/homeostasis").Hunger
local WARMTH,EXCLUDE=Fuel.Warmth,Fuel.Exclude
local closest,useFuel,torchAmount=Fuel.Closest,Fuel.UseFuel,Fuel.TorchAmount
Survival.UseFuel,Survival.FuelForRoast=useFuel,Fuel.FuelForRoast
Survival.WinterCampGrass=require("wicker_camp_stock").WinterCampGrass
local COOLING = Fuel.Cooling

local function equip(house, item)
    return house:inventoryAction(item, ACTIONS.EQUIP)
end

local function clothing(house, season)
    local inv = house.actor.components.inventory
    local function value(item)
        if not item or not item.components.equippable then return 0 end
        local insulation = item.components.insulator
        return season and insulation and insulation:IsType(season) and insulation:GetInsulation() or 0
    end
    local best, gain = nil, 0
    for _, item in ipairs(inv:FindItems(function(v) return value(v) > 0 end)) do
        local worn = inv:GetEquippedItem(item.components.equippable.equipslot)
        local delta = value(item) - value(worn)
        if delta > gain and not (worn and LIGHTS[worn.prefab] and Dark.NeedsEquippedLight(house.actor,worn,item)) then
            best, gain = item, delta
        end
    end
    return best and equip(house, best)
end

-- Freezing beside a boss in a fight is mostly the boss's own and brief (a
-- crystal warg's breath, an armored deerclops's ring, Klaus's ice), not a
-- cold snap: the cold worker would walk her off to build a fire, or stand
-- there with nothing to do beside the boss. The fight goes on while she
-- keeps half her health. Near an armored deerclops the duel walks her out of
-- its ring at any health (survive_cold found nothing to do and froze there).
local function bossChill(actor)
    local health=actor.components.health
    local half=health.GetPercent and health:GetPercent()>.5
    local x,_,z=actor.Transform:GetWorldPosition()
    for _,v in ipairs(TheSim:FindEntities(x,0,z,20,{"epic","_combat"},{"INLIMBO"})) do
        if not v.components.health:IsDead() then
            if v.prefab=="mutateddeerclops" then return true end
            if half and v.components.combat:HasTarget() then return true end
        end
    end
    return false
end

function Survival.Exposure(actor)
    if Dark.Unsafe(actor) then return "dark" end
    local temperature=actor.components.temperature
    if temperature:IsFreezing() and not bossChill(actor) then return "cold" end
    if temperature:IsOverheating() then return "hot" end
end

local function immediateDanger(actor,house)
    if Ghost.Status(actor) then return "ghost" end
    if not actor._wickerWatchCombat then
        actor._wickerWatchCombat=true
        actor:ListenForEvent("firedamage",function() actor._wickerFireHit=GetTime() end)
        actor:ListenForEvent("attacked",function(_,data)
            local attacker=data and data.attacker
            if attacker and attacker~=actor and attacker:IsValid() and attacker.components.combat
                and not actor.components.combat:IsAlly(attacker) then
                actor._wickerLastAttacker,actor._wickerHitTime=attacker,GetTime()
            end
        end)
    end
    local health=actor.components.health
    if (health.takingfiredamage or actor._wickerFireHit and GetTime()-actor._wickerFireHit<.75)
        and not health:IsInvincible() and health:GetFireDamageScale()>0 then
        return "fire"
    end
    local rim=house and house.waterRim
    local offset=rim and GetTime()<=rim.untilTime and actor:GetPosition():DistSq(rim.point)
    local atBank=offset and (offset<=.55^2 and "contact" or offset<=3.5^2)
    local shade=require("wicker_brightshade").Near(actor:GetPosition(),atBank)
    if shade then return "brightshade",shade end
    -- The boss of an open commitment (E01) stays the threat for the whole
    -- window, its untargetable spawn and shield included: the fight ends
    -- by the commitment's own rules, not by the pursuit radius.
    local Live=require("wicker_commitment_live")
    local bound=Live.Boss()
    if bound and bound:IsValid() and (Live.Finale() or not (bound.components.health and bound.components.health:IsDead()))
        -- Dragonfly can be on the opposite side of its pond ring. Its
        -- reset radius is measured from home, not from the player.
        and (actor:IsNear(bound,60)
            -- A roll or spin aimed away from her can travel past 60.
            -- The commitment bounds this return to 20 seconds.
            or (bound.prefab=="alterguardian_phase1" or bound.prefab=="alterguardian_phase2") and actor:IsNear(bound,120)
            or bound.prefab=="dragonfly"
            and require("wicker_combat_dragonfly").InField(actor,bound)) then return "pursuit",bound end
    -- A real pursuer takes priority over a bird she can dispatch on the way.
    local bird,birdDistance
    local threat=closest(actor,Pursuit.range,function(ent)
        if Pursuit.Bird(ent) then
            local d=actor:GetDistanceSqToInst(ent)
            if (not birdDistance or d<birdDistance) and Combat.BirdTarget(actor,ent) then
                bird,birdDistance=ent,d
            end
            return false
        end
        return Pursuit.Active(actor,ent)
    end,{"_combat"})
    if not threat and Pursuit.Active(actor,actor._wickerPursuer) then threat=actor._wickerPursuer end
    if not threat and actor._wickerHorsemen then
        threat=closest(actor,TUNING.YOTH_KNIGHT_FLEE_RADIUS,function(v)
            return Pursuit.Knight(v) and Pursuit.Active(actor,v)
        end,{"_combat"})
    end
    actor._wickerHorsemen=Pursuit.Knight(threat) or nil
    actor._wickerPursuer=threat
    if threat then return "pursuit",threat end
    local exposure=Survival.Exposure(actor)
    if exposure then return exposure end
    local animal=Pond.Observe(actor)
    if animal then return "pond_animals",animal end
    if bird then return "mutant_bird",bird end
end

-- Resolve the whole threat picture before arbitration. Only the pursuit
-- detector above can retain an earlier target. A taunting hound has its own
-- short, targetless animation window.
function Survival.Danger(actor,house,home)
    local danger,threat=immediateDanger(actor,house)
    if not house or danger=="ghost" then return danger,threat end
    -- A dueled creature lying dizzy past the pursuit radius is the opening
    -- of the fight, not the end of the chase.
    if not danger then
        local open=require("wicker_combat_duel").Opening(house)
        if open then danger,threat="pursuit",open end
    end
    if not danger and house.rewarming and actor.components.temperature:GetCurrent()<8 then danger="cold" end
    -- An open commitment is not a raid to run from, the gap between a
    -- boss's phases included (fixture: the raid retreat took her 46 away
    -- while phase 2 rose, and she never came back to it).
    local owner=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    -- A dead phase releases its entity before its successor exists.
    -- Keep emergency responses, but do not sort away the fight's gear.
    -- Phase three has died, but the orb is not bound until the drops
    -- appear. Keep the reward slots free during that short gap (#65).
    if not danger and owner and owner.commitment
        and (owner.commitment.awaiting or owner.commitment.moonStep=="loot" or owner.commitment.atriumStep=="recover") then
        return "boss_transition"
    end
    local raid=not (owner and owner.commitment) and require("wicker_raid").Observe(actor,home) or nil
    -- A newborn spider can become the closest pursuer during the
    -- queen's swipe. Keep that same fight bound across the dodge.
    if raid and raid.boss and raid.boss.prefab=="spiderqueen" then
        local queen=raid.boss
        local c=queen.components.combat
        if danger=="pursuit" and threat~=queen and actor:IsNear(queen,15) and c.target==actor then
            local profiles=require("wicker_combat_profiles")
            if profiles.Own(queen,threat) or profiles.PackIntruder(actor,queen,threat) then
                threat=queen
            end
        end
        if TheWorld._wickerDuelTrace and threat~=queen then
            print("[Wickerbot] QUEEN scan",danger,threat and threat.prefab,queen.sg.currentstate.name,
                queen:GetPosition():Dist(actor:GetPosition()),c.target and c.target.prefab,
                c.lastattacker and c.lastattacker.prefab,GetTime()-c.lastwasattackedtime,
                house.duel and house.duel.v==queen,actor._wickerWindupBy==queen)
        end
    end
    if raid and (danger=="pond_animals" or danger=="mutant_bird") then return nil,nil,raid end
    if not raid and (not danger or danger=="mutant_bird") then
        local hound=Combat.Lingering(house)
        if hound then return "pursuit",hound end
    end
    if not raid and not danger and home then
        local plant=require("wicker_combat_brightshade").AtHome(house,home)
        if plant then return "brightshade",plant end
    end
    return danger,threat,raid
end

local function portable(actor)
    local best,seconds,total=nil,0,0
    for _,v in ipairs(actor.components.inventory:FindItems(function(i) return LIGHTS[i.prefab] end)) do
        local n=lightSeconds(v)
        total=total+n
        if Gear.Prefer(v,best) then best,seconds=v,n end
    end
    return best,seconds,total
end

function Survival.DuskTorch(h)
    if require("wicker_craft_permission").Waiting(h,"torch") then return false end
    if not TheWorld.state.isdusk or TheWorld:HasTag("cave") then return false end
    local _,night=Survival.NightWindow(h.actor)
    if night<=0 or (Survival.LightSupply(h.actor) or math.huge)>6 then return false end
    local plan=Knowledge.Plan(h,"torch",true)
    return plan and plan.kind=="craft"
end

function Survival.ReturnGear(h)
    local actor=h.actor
    local vision=actor.components.playervision
    if (TheWorld.state.isnight or TheWorld.state.isdusk or TheWorld:HasTag("cave"))
        and not Dark.AmbientLit(actor) and not (vision and vision:HasNightVision())
        and not require("wicker_equipped_light").Active(actor) then
        local lamp=portable(actor)
        if lamp and not lamp.components.equippable:IsEquipped() and equip(h,lamp) then return true end
        if not lamp and Knowledge.Craft(h,"torch",true) then return true end
    end
    return Climate.ReturnGear(h)
end

function Survival.RaidLight(house,raid)
    local actor=house.actor
    local safeToPack=not raid or not raid.boss or not raid.boss:IsValid() or not actor:IsNear(raid.boss,24)
    if safeToPack and Survival.DuskTorch(house) and Knowledge.Craft(house,"torch",true) then return true end
    if safeToPack and not TheWorld.state.isnight then
        if Survival.StowDayTorch(house,"STOW_RAID_TORCH") then return true end
        -- A lantern or miner hat left on from the night goes away too.
        local lamp=Survival.IdleLamp(house)
        if lamp and house:inventoryAction(lamp,ACTIONS.UNEQUIP,function()
            return Survival.IdleLamp(house)==lamp
        end,"STOW_RAID_LAMP") then return true end
    end
    if not Dark.RequiresLight(actor) or require("wicker_equipped_light").Active(actor) then return false end
    local lamp=portable(actor)
    if lamp and not lamp.components.equippable:IsEquipped() and equip(house,lamp) then return true end
    local function needed() return not portable(actor) and Dark.RequiresLight(actor) end
    if Dark.NearbyLamp(house,lightSeconds,true,2,needed) then return true end
    return Knowledge.Craft(house,"torch",true,needed)
end

local function shelterSpot(house)
    local actor=house.actor
    local under=actor.components.sheltered
    if under and (under.sheltered or under.presheltered) then return end
    local origin=actor:GetPosition()
    local best,point,dist
    for _,v in ipairs(TheSim:FindEntities(origin.x,0,origin.z,44,{"shelter"},EXCLUDE)) do
        local p=v:GetPosition()
        local d=origin:DistSq(p)
        if (not dist or d<dist) and house:available(v) and not v:HasOneOfTags("fire","smolder","stump","burnt") then
            local dir=origin-p
            local near=p+(dir:LengthSq()>0 and dir:GetNormalized() or Vector3(1,0,0))*1.35
            if Field.SafePoint(actor,near) and TheWorld.Pathfinder:IsClear(origin.x,0,origin.z,near.x,0,near.z,
                actor.components.locomotor.pathcaps or {}) then best,point,dist=v,near,d end
        end
    end
    return best,point
end

local function getShelter(house,raining)
    local tree,near=shelterSpot(house)
    if not tree then return false end
    if house.actor:GetPosition():DistSq(near)<.16 then return false,"waiting for tree cover",1,"rain_shelter" end
    return house:walkOut(tree,near,function()
        return (not raining or TheWorld.state.israining) and tree:HasTag("shelter")
            and not tree:HasOneOfTags("fire","smolder","stump","burnt") and Field.SafePoint(house.actor,near)
    end)
end

local function activeFire(fire)
    local burn=fire.components.burnable
    return fueled(fire) and (not burn or burn:IsBurning())
end

local function star(house,cold)
    local actor=house.actor
    local staff=house:held(cold and "opalstaff" or "yellowstaff")
    if not staff or not staff.components.finiteuses or staff.components.finiteuses:GetUses()<=0 or
        actor.components.sanity.current-TUNING.SANITY_MEDLARGE<=actor.components.sanity:GetMaxWithPenalty()*TUNING.SANITY_BECOME_SANE_THRESH then return false end
    local pos=actor:GetPosition()
    if closest(actor,12,function(v) return v.prefab==(cold and "staffcoldlight" or "stafflight") end) then return false end
    for i=0,11 do
        local angle=2*math.pi*i/12
        local pt=pos+Vector3(3.5*math.cos(angle),0,3.5*math.sin(angle))
        local function allowed()
            if not TheWorld.Map:IsPassableAtPoint(pt:Get()) or TheWorld.Map:IsGroundTargetBlocked(pt) then return false end
            if not cold then
                -- The stock dwarf star heats and ignites anything flammable
                -- around it for three and a half days. Never call one inside
                -- the base (the home hearth, furnace or a torch serve there),
                -- and keep it well clear of anything that burns.
                local home=house.materialHome
                if home and require("wicker_home_range").Contains(home,pt,require("wicker_home_range").StorageRadius+8) then return false end
                for _,v in ipairs(TheSim:FindEntities(pt.x,0,pt.z,8,nil,{"INLIMBO","FX"})) do
                    if v~=actor and (v.components.burnable or v:HasTag("player") or v:HasTag("structure")) then return false end
                end
            end
            return true
        end
        if allowed() and house:point(pt,staff,ACTIONS.CASTSPELL,allowed) then return true end
    end
    return false
end

-- A vanilla prebuilt campfire travels with the player when a raid or a
-- food trip takes her beyond the reach of the established hearth.
function Survival.FireKit(h,home)
    if not home or not TheWorld.state.isday or not TheWorld.state.season or not GetValidRecipe then return end
    local a=h.actor
    if a:GetPosition():DistSq(home)>28^2 or a.components.hunger:GetPercent()<Hunger.URGENT then return end
    local name=TheWorld.state.season=="summer" and "coldfire" or "campfire"
    if require("wicker_craft_permission").Waiting(h,name) then return end
    local recipe=GetValidRecipe(name)
    local builder=a.components.builder
    if not recipe or builder:IsBuildBuffered(name) or not builder:KnowsRecipe(recipe) then return end
    local plan=Knowledge.PlanPlacement(h,recipe)
    if not plan then return end
    if plan.kind=="fetch" or plan.kind=="craft" and plan.recipe==recipe then return plan end
end

local function bufferFire(h,r)
    return require("wicker_craft_permission").Buffer(h,r,function()
        local step=Knowledge.PlanPlacement(h,r)
        return step and step.kind=="craft" and step.recipe==r and h.actor.components.builder:HasIngredients(r)
    end)
end

function Survival.PackFireKit(h,home)
    local plan=Survival.FireKit(h,home)
    if not plan then return false end
    if plan.kind=="fetch" then
        return h:fetch(plan.prefab,plan.total,function()
            local again=Survival.FireKit(h,home)
            return again and again.kind=="fetch" and again.prefab==plan.prefab
        end)
    end
    local name=plan.recipe.name
    if bufferFire(h,plan.recipe) then
        print("[Wickerbot] PREBUILT "..name.." for travel")
        return true
    end
    return false
end

local function emergencyFire(house,cool,raid)
    local actor=house.actor
    local name=cool and "coldfire" or "campfire"
    local builder,recipe=actor.components.builder,GetValidRecipe(name)
    if not recipe or not builder:KnowsRecipe(recipe) or
        not (builder:IsBuildBuffered(name) or builder:HasIngredients(recipe)) then return false end
    local pos=actor:GetPosition()
    local grue=actor.components.grue
    local speed=math.max(1,actor.components.locomotor:GetRunSpeed())
    local function canPlace(p,dist)
        if raid and not require("wicker_raid").AllowsApproach(raid,pos,p) then return false end
        if not TheWorld.Map:CanDeployRecipeAtPoint(p,recipe,0,actor) or require("wicker_land_navigation").NearHole(TheWorld.Map,p) then return false end
        if dist>2.5 then
            if grue and grue.level~=nil and not actor:IsInLight() and (grue.nextHitTime or 0)<dist/speed+2 then return false end
            if not require("wicker_land_navigation").Leg(actor,pos,p,true) then return false end
            local steps=math.ceil(dist/3)
            for i=1,steps do
                if not Field.SafePoint(actor,pos+(p-pos)*(i/steps)) then return false end
            end
        end
        if not cool then
            for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,5,nil,{"INLIMBO","FX"})) do
                if v~=actor and v.components.burnable then return false end
            end
        end
        return true
    end
    -- A crowded farm can block every placement at the survivor's feet.
    -- The stock builder walks to an open site when the kit is already buffered.
    for _,dist in ipairs({2.5,6,10,16,22}) do
        for i=1,12 do
            local angle=i*math.pi/6
            local p=pos+Vector3(dist*math.cos(angle),0,dist*math.sin(angle))
            if canPlace(p,dist) then
                if not bufferFire(house,recipe) then return false end
                builder:MakeRecipeAtPoint(recipe,p,0)
                local a=actor:GetBufferedAction() or actor.components.locomotor.bufferedaction
                if a and a.action==ACTIONS.BUILD then house.submit(a,nil,true); return true end
                if not builder:IsBuildBuffered(name) then return true end
            end
        end
    end
    return false
end

-- A Scaled Furnace heats forever without fuel. While one is within a short
-- walk, go back to it instead of spending logs and grass on a campfire.
local FURNACE_WALK=20 -- seconds of running
local function furnaceWarmth(h,raid)
    local actor=h.actor
    local p=actor:GetPosition()
    local speed=math.max(1,actor.components.locomotor:GetRunSpeed())
    local best,dist
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,speed*FURNACE_WALK,{"HASHEATER"},{"INLIMBO","burnt"})) do
        if v.prefab=="dragonflyfurnace" and v.components.heater and h:available(v)
            and (not raid or require("wicker_raid").AllowsApproach(raid,p,v:GetPosition())) then
            local d=p:Dist(v:GetPosition())
            if not dist or d<dist then best,dist=v,d end
        end
    end
    if not best then return end
    if dist<=3.5 then return false,"warming at the Scaled Furnace",1,"temperature" end
    local q=best:GetPosition()
    local point=q+(p-q)*(2.2/dist)
    local dark=TheWorld.state.isnight and not require("wicker_equipped_light").Active(actor)
    if not Field.SafeLeg(actor,p,point,dark) then
        local path=Field.FieldRoute(actor,p,point,dark)
        point=path and path[1]
    end
    if not point or not Field.SafePoint(actor,point) then return end
    print(string.format("[Wickerbot] WARMTH walk to dragonflyfurnace dist=%.0f temp=%.1f",dist,actor.components.temperature:GetCurrent()))
    return h:walkOut(best,point,function()
        return best:IsValid() and Field.SafePoint(actor,point)
            and (not raid or require("wicker_raid").AllowsApproach(raid,actor:GetPosition(),point))
    end)
end

function Survival.FieldWarmth(h,home,raid)
    local actor=h.actor
    local t=actor.components.temperature
    -- A raid or an empty home hearth can leave a resident freezing inside camp.
    if not home or not raid and actor:GetPosition():DistSq(home)<24^2 and t:GetCurrent()>3 then return false end
    local p=actor:GetPosition()
    local seekFire=t:GetCurrent()<20 and t.rate and t.rate<0
    local radius=seekFire and 60 or 7
    local fires=TheSim:FindEntities(p.x,0,p.z,radius,{"campfire"},{"INLIMBO","burnt"})
    local saved=h.fieldFire
    local returnForFuel=false
    if raid and TheWorld.state.iswinter and saved and saved:IsValid() and saved.components.fueled
        and saved.components.burnable:IsBurning() and not actor:IsNear(saved,12) and t.rate and t.rate<0 then
        local builder=actor.components.builder
        local recipe=GetValidRecipe("campfire")
        if recipe and not builder:IsBuildBuffered("campfire") and not builder:HasIngredients(recipe) then
            local trip=p:Dist(saved:GetPosition())/math.max(1,actor.components.locomotor:GetRunSpeed())
            local fuel=saved.components.fueled
            local remaining=fuel.currentfuel/math.max(.01,fuel.rate*fuel.rate_modifiers:Get())
            returnForFuel=remaining>trip and (remaining<2*trip+18 or trip>7 and t:GetCurrent()<40)
        end
    end
    if saved and saved:IsValid() and not actor:IsNear(saved,7) and (returnForFuel or actor:IsNear(saved,35) and t:GetCurrent()<20) then
        local seen=false
        for _,v in ipairs(fires) do if v==saved then seen=true; break end end
        if not seen then fires[#fires+1]=saved end
    end
    if seekFire then table.sort(fires,function(a,b) return actor:GetDistanceSqToInst(a)<actor:GetDistanceSqToInst(b) end) end
    for _,v in ipairs(fires) do
        local f=v.components.fueled
        if WARMTH[v.prefab] and f and h:available(v) and (not raid or require("wicker_raid").AllowsApproach(raid,p,v:GetPosition())) then
            h.fieldFire=v
            local function demand()
                if not v:IsValid() or not actor:IsNear(v,7) or t:GetCurrent()>48 then return end
                local missing=f.maxfuel*.75-f.currentfuel
                if missing>f.maxfuel*.20 then return missing end
            end
            if useFuel(h,v,false,true,demand) then return true end
            local burning=v.components.burnable and v.components.burnable:IsBurning()
            local function canRelight()
                return seekFire and t:GetCurrent()<24 and v.prefab=="firepit"
                    and useFuel(h,v,false,true,function() return f.maxfuel*.75 end,true)
            end
            if burning or canRelight() then
                local q=v:GetPosition()
                local d=p:Dist(q)
                if d>2.2 and (t:GetCurrent()<24 and t.rate<0 or v==saved and returnForFuel) then
                    local point=q+(p-q)*(1.6/d)
                    if d>7 then
                        local dark=TheWorld.state.isnight and not require("wicker_equipped_light").Active(actor)
                        if not Field.SafeLeg(actor,p,point,dark) then
                            local path=Field.FieldRoute(actor,p,point,dark)
                            point=path and path[1]
                        end
                    end
                    if point and Field.SafePoint(actor,point) then
                        return h:walkOut(v,point,function() return v:IsValid() and (v.components.burnable:IsBurning() or canRelight())
                            and (not raid or require("wicker_raid").AllowsApproach(raid,actor:GetPosition(),point)) end)
                    end
                end
                if raid and d<=2.2 and t:GetCurrent()<30
                    and (t:GetCurrent()<18 or p:Dist(home)>45)
                    and (not raid.boss or not raid.boss:IsValid() or not actor:IsNear(raid.boss,24)) then
                    return "continue"
                end
                return false
            end
        end
    end
    if t:GetCurrent()>14 or t.rate>=0 and t:GetCurrent()+(t.delta or 0)>8 then return false end
    local walked,why,delay,signal=furnaceWarmth(h,raid)
    if walked~=nil then return walked,why,delay,signal end
    if emergencyFire(h,false,raid) then return true end
    local builder,recipe=actor.components.builder,GetValidRecipe("campfire")
    if not recipe or not builder:KnowsRecipe(recipe) or builder:IsBuildBuffered("campfire")
        or builder:HasIngredients(recipe) then return false end
    local inv=actor.components.inventory
    local missing={}
    for _,ingredient in ipairs(recipe.ingredients) do
        local n=math.max(1,RoundBiasedUp(ingredient.amount*builder.ingredientmod))
        if not inv:Has(ingredient.type,n) then missing[ingredient.type]=n end
    end
    local function accessible(v)
        return v:IsValid() and not v.components.inventoryitem.owner and v.components.inventoryitem.canbepickedup
            and h:available(v) and inv:CanAcceptCount(v,1)>0 and not inv:Has(v.prefab,missing[v.prefab])
            and (not raid or require("wicker_raid").AllowsApproach(raid,actor:GetPosition(),v:GetPosition()))
            and Field.SafeLeg(actor,actor:GetPosition(),v:GetPosition(),false)
            and (not TheWorld.state.isnight or Dark.WorkAccess(actor,v))
    end
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,12,{"_inventoryitem"},EXCLUDE)) do
        if missing[v.prefab] and accessible(v) and h:pickup(v,function() return accessible(v) end,nil,"COLLECT_FIRE_INGREDIENT") then return true end
    end
    return false
end

function Survival.RaidSupplies(h,raid,lightingOnly)
    local actor=h.actor
    local state=TheWorld.state
    if state.isnight or not raid or not raid.center then return false end
    local p=actor:GetPosition()
    local winter=state.season=="winter"
    local drops=TheSim:FindEntities(p.x,0,p.z,winter and 132 or 64,nil,EXCLUDE,{"_inventoryitem","pickable","CHOP_workable"})
    if #drops==0 then return false end
    local dusk,night=Survival.NightWindow()
    if dusk<6 then return false end
    local lampShort=night>0 and (Survival.LightSupply(actor) or math.huge)<night+6
    local inv=actor.components.inventory
    local campNeed={}
    local recipe=winter and GetValidRecipe("campfire")
    local builder=actor.components.builder
    if recipe and not builder:IsBuildBuffered("campfire") then
        for _,ingredient in ipairs(recipe.ingredients) do
            local amount=math.max(1,RoundBiasedUp(ingredient.amount*builder.ingredientmod))
            if not inv:Has(ingredient.type,amount) then campNeed[ingredient.type]=amount end
        end
    end
    local missingCamp=next(campNeed)~=nil
    if lightingOnly and not lampShort and not missingCamp then return false end
    -- A cold survivor with a torch still needs a fire. Scan farther for
    -- its missing ingredients while there is daylight for the return trip.
    local radius=missingCamp and math.max(64,math.min(132,(dusk-10)*actor.components.locomotor:GetRunSpeed()/2)) or 64
    local wanted={log=winter and require("wicker_climate").WoodGoal() or 4}
    if winter then
        wanted.driftwood_log=6
        if not h:held("axe") and not h:held("goldenaxe") then wanted.flint=2 end
    end
    for _,name in ipairs({"cutgrass","twigs"}) do
        wanted[name]=torchAmount(actor,name)*math.max(2,math.ceil(night/60)+1)
    end
    if winter then wanted.twigs=math.max(wanted.twigs,22) end
    if winter then wanted.cutgrass=wanted.cutgrass+Survival.WinterCampGrass(actor) end
    local route=require("wicker_raid")
    local function resource(v)
        local c=v.components
        local ii=c.inventoryitem
        if ii and not ii.owner and ii.canbepickedup and inv:CanAcceptCount(v,1)>0 then return v.prefab,"pickup" end
        if c.pickable and c.pickable.caninteractwith and c.pickable:CanBePicked()
            and (winter or lampShort and (c.pickable.product=="cutgrass" or c.pickable.product=="twigs")) then return c.pickable.product,"pick" end
        if not winter then return end
        local w=c.workable
        if (v.prefab=="evergreen" or v.prefab=="deciduoustree") and not v:HasOneOfTags("stump","burnt","fire","smolder")
            and w and w:CanBeWorked() and w:GetWorkAction()==ACTIONS.CHOP and dusk>30 and h:canReceive("log")
            and (h:held("axe") or h:held("goldenaxe") or Knowledge.Plan(h,"axe",true)) then return "log","chop" end
    end
    local function safe(v)
        if not v:IsValid() or not h:available(v) then return end
        local from,to=actor:GetPosition(),v:GetPosition()
        local distance=from:DistSq(to)
        if distance>radius^2 then return end
        local product,kind=resource(v)
        local lamp=lampShort and kind=="pickup" and lightSeconds(v)>5
            and v.components.equippable and not v.components.equippable:IsRestricted(actor)
            and require("wicker_spare_gear").Unclaimed(h,v)
        if kind=="chop" and missingCamp and not campNeed.log and actor.components.temperature:GetCurrent()<20 then return end
        if not lamp and (not wanted[product] or inv:Has(product,wanted[product])) then return end
        if lightingOnly and not lamp and not campNeed[product] and not (lampShort and (product=="twigs" or product=="cutgrass")) then return end
        if distance>64^2 and not campNeed[product] then return end
        if not winter and not lampShort and from:DistSq(to)>26^2 then return end
        if not route.AllowsApproach(raid,from,to) or not TheWorld.Pathfinder:IsClear(from.x,0,from.z,to.x,0,to.z,actor.components.locomotor.pathcaps or {})
            or TheWorld.state.isnight or Survival.NightWindow()<from:Dist(to)/math.max(1,actor.components.locomotor:GetRunSpeed())+5 then return end
        local steps=math.max(1,math.ceil(from:Dist(to)/3))
        for i=1,steps do if not Field.SafePoint(actor,from+(to-from)*(i/steps)) then return end end
        return kind,product,lamp
    end
    local best,kind,product,score
    for _,v in ipairs(drops) do
        local k,id,lamp=safe(v)
        if k then
            local value=p:Dist(v:GetPosition())+(k=="chop" and 12 or k=="pick" and 3 or 0)
            if lamp then value=value-math.min(75,lightSeconds(v))
            elseif lampShort and (id=="cutgrass" or id=="twigs") and not inv:Has(id,torchAmount(actor,id)) then
                value=value-48
            elseif campNeed[id] then
                value=value-64
            end
            if not score or value<score then best,kind,product,score=v,k,id,value end
        end
    end
    if not best then return false end
    local function needed() return safe(best)==kind end
    if kind=="pickup" then return h:pickup(best,needed,nil,"GATHER_RAID_SUPPLIES") end
    if kind=="chop" then
        if not h:held("axe") and not h:held("goldenaxe") and Knowledge.Craft(h,"axe",true,needed) then return true end
        return h:work(best,ACTIONS.CHOP,"axe",needed)
    end
    local _,before=inv:Has(product,1)
    return h:action(best,ACTIONS.PICK,nil,needed,function() return select(2,inv:Has(product,1))>before end,"PICK_RAID_SUPPLIES")
end

local function thermalFallback(house,hot)
    if Climate.LeaveExposure(house,hot) then return true end
    if hot then
        if emergencyFire(house,true) then return true end
        local acted,why,delay,signal=getShelter(house)
        -- Shade slows further heating. Continued overheating needs active cooling.
        if acted then return true end
        local t=house.actor.components.temperature
        if why and t.rate<0 and t:GetCurrent()+t.delta<t.overheattemp-2 then return acted,why,delay,signal end
    end
    if not hot then
        local walked,why,delay,signal=furnaceWarmth(house)
        if walked~=nil then return walked,why,delay,signal end
    end
    if star(house,hot) then return true end
    return emergencyFire(house,hot)
end

local function lighting(house)
    local actor=house.actor
    if require("wicker_equipped_light").Settling(actor) then
        return false,"waiting for the equipped lamp to illuminate the player",.6,"lamp_waking"
    end
    -- A refillable lantern or miner hat before a torch, then the longest-lasting.
    local lamps=actor.components.inventory:FindItems(function(i) return lightSeconds(i)>0 end)
    table.sort(lamps,function(a,b)
        local ta,tb=Gear.PackRank(a)==1,Gear.PackRank(b)==1
        if ta~=tb then return tb end
        local sa,sb=lightSeconds(a),lightSeconds(b)
        if sa~=sb then return sa>sb end
        return a.GUID<b.GUID
    end)
    for _,item in ipairs(lamps) do
        local eq=item.components.equippable
        local worn=eq and eq.equipslot and actor.components.inventory.equipslots[eq.equipslot]
        if eq and not eq:IsEquipped() and not eq:IsRestricted(actor)
            and not (worn and worn.prefab==item.prefab and lightSeconds(worn)>0) and equip(house,item) then
            actor._wickerDarkLampAt=GetTime()
            return true
        end
    end
    local function needed() return not portable(actor) and Dark.Unsafe(actor) end
    if Dark.NearbyLamp(house,lightSeconds,false,3,needed) then return true end
    if Knowledge.Craft(house,"torch",true,needed) then return true end
    local function couldLight(v)
        return (WARMTH[v.prefab] or COOLING[v.prefab]) and house:available(v)
            and not (actor._wickerDarkFuel and actor._wickerDarkFuel[v])
            and v.components.fueled and v.components.fueled:GetPercent()<.25
            and v.components.burnable and (not v.components.burnable:IsBurning() or Dark.HearthRadius(v)>0)
    end
    local fire=closest(actor,6,couldLight)
    if fire and useFuel(house,fire,false,false,function() return Dark.Unsafe(actor) and couldLight(fire) end,nil,function()
        actor._wickerDarkFuel=actor._wickerDarkFuel or setmetatable({},{__mode="k"})
        actor._wickerDarkFuel[fire]=true
    end) then return true end
    local grue=actor.components.grue
    local time=grue and grue.nextHitTime or 5
    local speed=actor.components.locomotor:GetRunSpeed()
    if Dark.WalkToLight(house,math.max(3,(time-.5)*speed)) or Dark.NearbyLamp(house,lightSeconds,false,nil,needed) then return true end
    if star(house,false) or star(house,true) then return true end
    -- Summer preparation buffers an endothermic fire. It also gives native
    -- light, including in a crowded camp where an ordinary fire could spread.
    local builder=actor.components.builder
    local cool=builder and builder.IsBuildBuffered and builder:IsBuildBuffered("coldfire") and actor.components.temperature:GetCurrent()>12
    if cool and emergencyFire(house,true) or emergencyFire(house,false) then return true end
    local radius=math.max(4,math.min(20,(time-2)*speed))
    if Forage.TorchMaterial(house,radius,false) then return true end
    if Dark.WalkToLight(house) then return true end
    return false,"in darkness; awaiting a reachable light, usable lamp, fuel or torch ingredients",1,"dark_light"
end

function Survival.BaseEmergency(house, reason, threat, home)
    local actor = house.actor
    if reason == "ghost" then return Ghost.Work(house) end
    if reason=="boss_transition" then
        -- Runtime.Update owns timeout, cancellation and successor binding.
        return false,"waiting for the next boss phase",.2,"combat_cooldown"
    end
    if reason=="fire" then
        local calm,calmWhy,calmDelay,calmSignal=require("wicker_combat_response").Fire(house)
        if calm or calmSignal then return calm,calmWhy,calmDelay,calmSignal end
        local moved,why,delay,signal,blocked=Retreat.FireEscape(house,home)
        if moved then return true end
        if TheWorld.state.isnight and blocked and Dark.RequiresLight(actor) then
            local light=portable(actor)
            if light and not light.components.equippable:IsEquipped() and equip(house,light) then return true end
            return Retreat.FireEscape(house,home,true)
        end
        return false,why,delay,signal
    end
    if reason=="brightshade" then
        local acted,why,delay,signal=require("wicker_combat_brightshade").Work(house,threat)
        if acted or signal then return acted,why,delay,signal end
        return Retreat.Escape(house,threat,home)
    end
    if reason=="mutant_bird" then return Combat.ClearBird(house,threat) end
    if reason == "pursuit" then
        if (TheWorld.state.isnight or TheWorld.state.isdusk and (not threat or not actor:IsNear(threat,12))) and Survival.RaidLight(house) then return true end
        -- Fight or leave: decided by the combat layer (wicker_combat_response).
        return require("wicker_combat_response").Pursuit(house,threat,home,lighting)
    end
    if reason == "dark" then
        if TheWorld.state.israining then
            local kind,item=Rain.Plan(house,nil,LIGHTS,portable)
            if kind=="equip" and LIGHTS[item.prefab] and Rain.Work(house,kind,item,LIGHTS) then return true end
        end
        return lighting(house)
    end
    local warm = reason == "cold"
    if Climate.ShedInsulation(house,not warm) then return true end
    if clothing(house, warm and SEASONS.WINTER or SEASONS.SUMMER) then return true end
    local function exposed()
        local t=actor.components.temperature
        return warm and t:IsFreezing() or not warm and t:IsOverheating()
    end
    local moved,resting=Climate.SeekSource(house,home,reason,exposed,useFuel)
    if moved then return true end
    if resting then return false,warm and "warming by the heat source" or "cooling beside a cold source",1,"temperature" end
    return thermalFallback(house,not warm)
end

function Survival.ObserveForage(house,s)
    local _,seconds=portable(house.actor)
    return Forage.Observe(house,s,seconds>12)
end

Survival.Forage=Forage.Work

local function lightNeed(house,home)
    local actor=house.actor
    local state=TheWorld.state
    local untilDark,left=Survival.NightWindow()
    if left==0 then return false end
    if state.isnight and Dark.LitHere(actor) or Dark.Moonlit(actor) or state.isday and untilDark>math.min(90,TUNING.TOTAL_DAY_TIME*.2) then return false end
    local _,_,supply=portable(actor)
    local trip=home and actor:GetPosition():Dist(home)/math.max(1,actor.components.locomotor:GetRunSpeed()) or left
    local shelterLight=0
    if home then
        for _,v in ipairs(house.nearby or {}) do
            local f=v:IsValid() and v.components.fueled
            if f and (WARMTH[v.prefab] or COOLING[v.prefab]) and v:GetPosition():DistSq(home)<=18^2
                and activeFire(v) and Dark.HearthRadius(v)>0 then
                local seconds=f.currentfuel/math.max(.01,f.rate*f.rate_modifiers:Get())
                shelterLight=math.max(shelterLight,seconds-math.max(untilDark,trip))
            end
        end
    end
    local goal=math.max(12,math.min(left+4,trip+18),left+4-shelterLight)
    return supply<goal,supply,goal
end

-- When daylight is running out, take the materials for a real lamp
-- while there is still enough light to reach them.
function Survival.BackupLamp(house,home)
    if require("wicker_craft_permission").Waiting(house,"torch") then return end
    if not home or TheWorld.state.isnight or not (TheWorld.state.season or TheWorld.state.isspring or TheWorld.state.issummer) then return false end
    local _,_,seconds=portable(house.actor)
    local dark,night=Survival.NightWindow()
    if dark<40 or night==0 or seconds>=math.min(night+10,100)
        or house.actor.components.hunger:GetPercent()<(seconds>0 and .40 or .24) or Recovery.Lamp(house,home) then return false end
    if Knowledge.Plan(house,"torch",true) then return "craft" end
    local localMaterial=Forage.LocalTorchMaterial(house,seconds==0)
    if localMaterial then return localMaterial end
    if house.actor:GetPosition():DistSq(home)>136^2 then return false end
    if Knowledge.Plan(house,"torch") then return "craft" end
    local radius=math.min(124,math.max(0,(dark-40)*house.actor.components.locomotor:GetRunSpeed()*.45))
    local plan=Forage.VisibleTorchMaterial(house,radius,home)
    if plan and TheWorld.state.issummer and house.summerPit and house.summerPit:IsValid() then
        local goal=plan.entity:GetPosition()
        local refuge=house.summerPit:GetPosition()
        local seconds=(plan.distance+goal:Dist(refuge))/math.max(1,house.actor.components.locomotor:GetRunSpeed())+12
        if Climate.Trip(house,refuge,seconds,plan) then return false end
    end
    return plan
end

function Survival.MakeBackupLamp(house,home)
    local plan=Survival.BackupLamp(house,home)
    if plan=="craft" then
        return Knowledge.Craft(house,"torch",false,function() return Survival.BackupLamp(house,home)=="craft" end)
    end
    if plan then return Forage.Work(house,nil,plan) end
end

function Survival.NightBudget(house,home)
    if home and (TheWorld.state.season or TheWorld.state.issummer or TheWorld.state.isspring)
        and not TheWorld:HasTag("cave") then return lightNeed(house,home) end
end

function Survival.NeedsNightSupplies(house,home)
    return (Survival.NightBudget(house,home))
end

-- An unlit pit supplies no light and spends nothing while waiting for dark.
-- In a lit pit reserve only what is missing between now and dawn.
local function nightFireDemand(house,fire)
    local actor,state=house.actor,TheWorld.state
    if not state.isnight or not fire:IsValid() or not house:available(fire) then return end
    local _,remaining=Survival.NightWindow(actor)
    if remaining<=0 or Dark.Moonlit(actor)
        or actor.components.playervision and actor.components.playervision:HasNightVision() then return end
    local f=fire.components.fueled
    if not f then return end
    if Dark.LitHere(actor) and (not activeFire(fire) or Dark.ExternalEmitterAt(actor,actor:GetPosition(),fire)) then return end
    local rate=math.max(.01,f.rate*f.rate_modifiers:Get())
    local burning=activeFire(fire)
    if burning and Dark.HearthRadius(fire)<=0 then return end
    local left=burning and f.currentfuel/rate or 0
    local eta=actor:GetPosition():Dist(fire:GetPosition())/math.max(1,actor.components.locomotor:GetRunSpeed())
    if left>=remaining or left>=eta+8 then return end
    local _,_,supplied=portable(actor)
    if left+supplied>=remaining or Dark.OtherFixedLight(actor,fire,remaining) then return end
    return (remaining-left)*rate
end

local function neededFire(house,home)
    if not TheWorld.state.isnight then return end
    local actor=house.actor
    local cool=TheWorld.state.issummer and actor.components.temperature:GetCurrent()>35
    return closest(actor,26,function(v)
        return (cool and (v.prefab=="coldfire" or v.prefab=="coldfirepit")
            or not cool and (v.prefab=="campfire" or v.prefab=="firepit"))
            and (not home or v:GetPosition():DistSq(home)<=18^2) and nightFireDemand(house,v)
    end)
end

local function rainPlan(house,home)
    local kind,item=Rain.Plan(house,home,LIGHTS,portable)
    if kind=="shelter" and not shelterSpot(house) then return end
    return kind,item
end

local coversToPack={umbrella=4,eyebrellahat=5,grass_umbrella=6}

-- Any other worn hat or garment stays on only while it does something now:
-- goggles in a storm, warmth in winter, cooling or rain cover while needed,
-- general armor, or a sanity bonus while her sanity is low. Otherwise it
-- goes back into the pack (tidying takes it home), so she does not walk
-- around in whatever she last picked up.
local function servesNow(house,item)
    local actor=house.actor
    local c=item.components
    if Climate.UnneededWinterHat(actor,item) and not c.armor and not Rain.NeedsWornCover(actor,item) then return false end
    -- Something she put on herself stays on for two minutes, so a passing
    -- forecast does not take it off and put it back on again.
    if item._wickerEquippedAt and GetTime()-item._wickerEquippedAt<120 then return true end
    if item:HasTag("goggles") and require("wicker_season_gear").InStorm(actor) then return true end
    local ins=c.insulator
    if ins then
        local amount,season=ins:GetInsulation()
        local s=TheWorld.state
        local t=actor.components.temperature
        if amount and amount>0 then
            -- The climate forecast that put it on keeps it on.
            local risk=Climate.Local(house)
            if risk and (risk.direction=="cold")==(season==SEASONS.WINTER) then return true end
            -- Warm clothes stay on through the season change and on any cold day.
            if season==SEASONS.WINTER and (require("wicker_season_gear").Phase() or (s.temperature or 30)<15
                or t and t:GetCurrent()<20) then return true end
            if season==SEASONS.SUMMER and (Climate.NeedsCover(house,item) or Rain.NeedsWornCover(actor,item)) then return true end
        end
    end
    if c.waterproofer and (c.waterproofer:GetEffectiveness() or 0)>0 and Rain.NeedsWornCover(actor,item) then return true end
    -- Keep warmth, rain cover and the equip cooldown above. A wet
    -- garment that drains sanity can go in the pack between fights.
    if Sanity.CanStowDraining(house,item) then return false end
    if c.armor and not c.armor.tags then return true end
    local dapper=c.equippable.dapperness or 0
    if dapper>0 and actor.components.sanity and actor.components.sanity:GetPercent()<.7 then return true end
    return false
end

local function idleGarment(house,item)
    local c=item.components
    local eq=c.equippable
    if not eq or c.container or c.tool or c.weapon or c.fueled and Dark.Portable[item.prefab] then return false end
    if eq.equipslot~=EQUIPSLOTS.HEAD and eq.equipslot~=EQUIPSLOTS.BODY then return false end
    if Gear.Is(item) or coversToPack[item.prefab] then return false end
    if require("wicker_amulet").Is(item) or item:HasTag("backpack") then return false end
    return not servesNow(house,item)
end

local function atCaveEntrance(actor)
    local travel=TheWorld.components.wicker_shard_travel
    local trip=travel and travel.trip
    local descent=trip and trip.kind=="bulbs" and trip.phase=="outbound" and not trip.stop and trip.atDescent
    return descent and actor:GetPosition():DistSq(Vector3(descent.x,0,descent.z))<=8^2
end

local function gearToPack(house)
    local actor=house.actor
    local inv=actor.components.inventory
    local best,rank
    local enteringCave=atCaveEntrance(actor)
    for _,item in pairs(inv.equipslots) do
        local wornOut=require("wicker_worn_out").Is(item)
        local priority=wornOut and 0 or Gear.PackRank(item) or coversToPack[item.prefab] or idleGarment(house,item) and 7
        if priority and (not rank or priority<rank) and house:available(item) then
            local ii,eq=item.components.inventoryitem,item.components.equippable
            -- Light gear comes off only through the shared light judgement:
            -- reliable outside light (never her own gear or a moving light),
            -- no dark walk under way, and not needed for IDLE seconds running.
            local idle=Gear.Is(item) and not enteringCave and LightControl.Idle(actor,item)
                or coversToPack[item.prefab] and not Rain.NeedsWornCover(actor,item) and not Climate.NeedsCover(house,item)
                or priority==7 or wornOut
            if idle and ii.cangoincontainer and not ii.islockedinslot and not eq.preventunequipping
                and not GetGameModeProperty("non_item_equips") then
                if inv:CanAcceptCount(item,1)>0 then
                    best,rank=item,priority
                elseif house.needRoom then
                    house:needRoom(item)
                end
            end
        end
    end
    return best
end

-- A worn lantern or miner hat that daylight or a lasting fire makes idle.
function Survival.IdleLamp(house)
    local gear=gearToPack(house)
    if gear and (Gear.PackRank(gear) or 0)>=2 then return gear end
end

local function refuelLamp(house,home,inspect)
    local nearStock=home and house.actor:GetPosition():DistSq(home)<=require("wicker_home_range").StorageRadius^2
    local inv=house.actor.components.inventory
    local lamps=inv:FindItems(Gear.Refillable)
    for _,v in pairs(inv.equipslots or {}) do if Gear.Refillable(v) then lamps[#lamps+1]=v end end
    table.sort(lamps,function(a,b)
        local pa,pb=a.components.fueled:GetPercent(),b.components.fueled:GetPercent()
        if pa~=pb then return pa<pb end
        return a.GUID<b.GUID
    end)
    for _,lamp in ipairs(lamps) do
        if house:available(lamp) and lamp.components.fueled:GetPercent()<.3 and useFuel(house,lamp,nearStock,false,
            function() return lamp.components.fueled:GetPercent()<.3 end,inspect) then
            return "low "..(lamp.prefab=="minerhat" and "miner hat" or lamp.prefab).." fuel"
        end
    end
end

function Survival.DayTorch(h)
    if TheWorld.state.isnight or TheWorld:HasTag("cave") then return end
    local actor=h.actor
    local item=actor.components.inventory.equipslots[EQUIPSLOTS.HANDS]
    if not item or Gear.PackRank(item)~=1 or Survival.NightWindow()<=20 then return end
    if gearToPack(h)==item then return item end
    if h.spaceFor==item and not atCaveEntrance(actor) and TheWorld.state.isday and Dark.Daylight(actor,Survival.NightWindow)
        and h:available(item) and actor.components.inventory:CanAcceptCount(item,1)==0 then
        local cane=require("wicker_walking_cane").Carried(h)
        if cane then return item,cane end
    end
end

function Survival.StowDayTorch(h,label)
    local torch,cane=Survival.DayTorch(h)
    if not torch then return false end
    return h:inventoryAction(cane or torch,cane and ACTIONS.EQUIP or ACTIONS.UNEQUIP,function()
        local current,swap=Survival.DayTorch(h)
        return current==torch and swap==cane
    end,label or "STOW_DAY_TORCH")
end

-- A lantern or miner hat already at home beats crafting torches: refill it
-- instead of burning a torch to nothing. Look in her pack, the home
-- containers, then the ground inside the home radius.
-- Light that lasts: refillable gear, or gear that needs no fuel at all.
function Survival.HomeLamp(h,home)
    local choice=Recovery.Lamp(h,home)
    if choice and choice.kind~="held" then return choice end
end

function Survival.HomeLampDue(h,home,rows)
    if rows then Recovery.Lamp(h,home,rows) end
    return Survival.HomeLamp(h,home)
end

function Survival.TakeHomeLamp(h,home,chosen)
    local p=chosen or Survival.HomeLampDue(h,home)
    if not p then return false end
    local function needed()
        local rows={}
        Recovery.Lamp(h,home,rows)
        for _,v in ipairs(rows) do if v.item==p.item and v.kind==p.kind then return true end end
        return false
    end
    if p.kind=="pickup" then return Recovery.Take(h,p.item,needed,"PICK_UP_HOME_LAMP") end
    local _,n=h.actor.components.inventory:Has(p.item.prefab,1)
    return h:fetch(p.item.prefab,n+1,needed,function(v) return v==p.item end)
end

-- Keep two real recipes' worth in the pack. A resident standing by a dying
-- fire may be unable to walk between separate grass and twig chests at night.
function Survival.TorchStock(h,home)
    if not home or not TheWorld.state.season or TheWorld.state.isnight or TheWorld:HasTag("cave")
        or h.actor:GetPosition():DistSq(home)>30^2 or h.actor.components.hunger:GetPercent()<.24 then return end
    local recipe=GetValidRecipe("torch")
    if not recipe or not h.actor.components.builder:KnowsRecipe(recipe) then return end
    local dark,night=Survival.NightWindow()
    if dark<20 or Recovery.Lamp(h,home) then return end
    local _,_,seconds=portable(h.actor)
    local needTorch=night>0 and seconds<night+15
    local campGrass=Survival.WinterCampGrass(h.actor)
    if not needTorch and campGrass==0 then return end
    local counts=h:counts()
    for _,ing in ipairs(recipe.ingredients) do
        local held=h.actor.components.inventory
        local goal=(needTorch and 2*torchAmount(h.actor,ing.type) or 0)+(ing.type=="cutgrass" and campGrass or 0)
        local wanted=math.min(goal,(counts[ing.type] or 0)-h:reserved(ing.type))
        if wanted>0 and not held:Has(ing.type,wanted) then return ing.type,wanted end
    end
end

function Survival.BaseReason(house,home)
    local actor=house.actor
    if Survival.NeedsNightSupplies(house,home) then return "insufficient light for the return trip",true end
    local upcoming=Climate.Local(house)
    if upcoming then return upcoming.reason,true end
    if rainPlan(house,home) then return "rain exposure",true end
    local gear=gearToPack(house)
    if gear then
        return Gear.Is(gear) and "save "..gear.prefab.." fuel for nightfall"
            or require("wicker_worn_out").Is(gear) and "take off worn-out "..gear.prefab
            or coversToPack[gear.prefab] and "pack unused rain gear" or "take off "..gear.prefab.." she does not need now",nil,"stow"
    end
    local fuel=refuelLamp(house,home,true)
    if fuel then return fuel end
    if lightNeed(house,home) then return "insufficient light for the return trip" end
    if neededFire(house,home) then return "campfire fuel will run out" end
end

function Survival.HoldShelter(actor)
    return Rain.HoldShelter(actor) or Rain.HoldAtLight(actor)
end

function Survival.HoldNightLight(actor)
    if not TheWorld.state.isnight or not actor:IsInLight() or Dark.AmbientLit(actor) then return false end
    local _,_,supply=portable(actor)
    if supply>=3 or actor.components.playervision and actor.components.playervision:HasNightVision() then return false end
    -- At the start of stock night the daylight fades over several seconds.
    -- Spend that time gathering torch supplies unless a lasting source
    -- actually covers this position. A hostile creature nearby does not make
    -- that light worse than the dark: an actual attack is survival work,
    -- which this hold never restricts.
    if Dark.AtRainRefuge(actor) or Dark.FixedLightAt(actor,actor:GetPosition())~=nil then return true end
    Survival.NightHoldProbe(actor,supply)
    return false
end

-- Dusk or night, no portable light, standing in a lasting fixed light, and
-- home has none: the routine walk home would end in the dark (summer trial
-- 2026-12-17, an endothermic fire 45 units from an unlit camp).
function Survival.KeepDuskLight(actor,home)
    local state=TheWorld.state
    if not (state.isdusk or state.isnight) or not home then return false end
    local _,_,supply=portable(actor)
    if supply>=3 or actor.components.playervision and actor.components.playervision:HasNightVision() then return false end
    if not Dark.FixedLightAt(actor,actor:GetPosition()) then return false end
    return Dark.FixedLightAt(actor,home)==nil
end

-- Diagnostic: at night, lit, without a portable light, and still not holding.
-- One line every 10 s with each nearby fire's native state.
function Survival.NightHoldProbe(actor,supply)
    local t=GetTime and GetTime() or 0
    if actor._wickerHoldProbe and t<actor._wickerHoldProbe then return end
    actor._wickerHoldProbe=t+10
    local p=actor:GetPosition()
    local rows={}
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,24,nil,{"INLIMBO"},{"campfire","structure","daylight"})) do
        local c=v.components
        if c.burnable or (v.Light and v.Light:IsEnabled()) then
            local f=c.fueled
            rows[#rows+1]=string.format("%s:d=%.1f:burn=%s:cons=%s:fuel=%s:r=%s",v.prefab,math.sqrt(p:DistSq(v:GetPosition())),
                tostring(c.burnable and c.burnable:IsBurning()),tostring(f and f.consuming),tostring(f and math.floor(f.currentfuel)),
                tostring(Dark.HearthRadius and Dark.HearthRadius(v)))
        end
    end
    print(string.format("[Wickerbot] NIGHT_HOLD no supply=%.0f safe=%s light=%.2f fires=%s",supply or -1,
        tostring(require("wicker_field_safety").SafePoint(actor,p)),TheSim:GetLightAtPoint(p.x,0,p.z),table.concat(rows," ")))
end

local function restBetweenNights(h)
    local owner=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    if owner and owner.playerOrder and owner.playerOrder.boxReturning then
        return require("wicker_command_terrarium").Rest(h,owner)
    end
end

function Survival.PrepareClimate(house,home,risk)
    if restBetweenNights(house) then return true end
    return Climate.Work(house,home,risk,useFuel,thermalFallback,require("wicker_summer"))
end

-- Collect live opportunities only. A rejected method is removed and the
-- remaining alternatives are searched again before another native action.
function Survival.PrepareOptions(h,home,requiredLight,requiredClimate,rows)
    local a=h.actor
    local needs=requiredLight or lightNeed(h,home)
    local function shortage()
        if type(requiredLight)=="number" then
            local _,_,seconds=portable(a)
            if seconds<requiredLight then return true end
        elseif requiredLight and not portable(a) then return true end
        return lightNeed(h,home)
    end
    local function add(id,verb,name,entity,penalty,run)
        rows[#rows+1]={kind=id,verb=verb,name=name,entity=entity,penalty=penalty,run=run,
            reason="verify "..id.." after actual action"}
    end
    local upcoming=Climate.Local(h) or requiredClimate
    if upcoming and not Survival.NeedsNightSupplies(h,home) and not (Dark.RequiresLight(a) and needs) then
        add("climate","OBSERVE",upcoming.direction or "climate",nil,0,function()
            return Survival.PrepareClimate(h,home,upcoming)
        end)
    end
    local rain,item=rainPlan(h,home)
    if rain and not (needs and Dark.RequiresLight(a) and not portable(a) and (rain=="equip" or rain=="fetch")) then
        local verbs={equip="EQUIP",fetch="FETCH",pickup="PICKUP",craft="BUILD",refuge="WALKTO",
            hold="WAIT",hold_light="WAIT",shelter="WALKTO"}
        add("rain_"..rain,verbs[rain] or "OBSERVE",type(item)=="table" and item.prefab or
            type(item)=="string" and item or "shelter",nil,rain=="hold" and 16 or 1,function()
            if rain=="shelter" then return getShelter(h,true) end
            return Rain.Work(h,rain,item,LIGHTS)
        end)
        if rain=="hold_light" and item.seconds<select(2,Survival.NightWindow())+5 then
            local fire=item.source
            if fire.components.fueled and fire.components.fueled:GetPercent()<.4 then
                add("refuge_fuel","ADDFUEL",fire.prefab,fire,0,function()
                    return useFuel(h,fire,false,false,function() return nightFireDemand(h,fire) end)
                end)
            end
        end
    end
    local gear=gearToPack(h)
    if gear then add("gear","UNEQUIP",gear.prefab,nil,7,function()
        return h:inventoryAction(gear,ACTIONS.UNEQUIP,function() return gearToPack(h)==gear end,"STOW_UNUSED_GEAR")
    end) end
    if refuelLamp(h,home,true) then add("refill","ADDFUEL","lamp",nil,4,function() return refuelLamp(h,home,false) end) end
    if needs and shortage() then
        local daylight=not TheWorld:HasTag("cave") and not TheWorld.state.isnight and Survival.NightWindow() or nil
        local radius=daylight and 80 or nil
        Dark.NearbyLamp(h,lightSeconds,true,radius,shortage,daylight,function(v,site,verb)
            add("light_"..v.GUID,verb,v.prefab,site,0,function()
                return Dark.NearbyLamp(h,lightSeconds,true,radius,shortage,daylight,nil,v)
            end)
        end)
        if home then
            h:eachStock(function(v,held)
                local ii=v.components.inventoryitem
                if not held and ii and ii.owner and lightSeconds(v)>12 and
                    (h:counts()[v.prefab] or 0)>h:reserved(v.prefab) and Dark.WorkAccess(a,ii.owner) then
                    add("stock_light_"..v.GUID,"FETCH",v.prefab,ii.owner,1,function()
                        local _,n=a.components.inventory:Has(v.prefab,1)
                        return h:fetch(v.prefab,n+1,shortage,function(x) return x==v end)
                    end)
                end
            end)
        end
        local step,why=Knowledge.Plan(h,"torch")
        if not step then require("robot/reasons").Block("cannot_craft","torch",{said=type(why)=="string" and why or nil}) end
        if step then add("torch","BUILD","torch",nil,3,function() return Knowledge.Craft(h,"torch",false,shortage) end) end
        if Survival.HoldNightLight(a) then
            local near=closest(a,3.5,function(v) return (WARMTH[v.prefab] or COOLING[v.prefab])
                and v.components.fueled and v.components.fueled:GetPercent()<.25 end)
            if near then add("warmth","ADDFUEL",near.prefab,near,1,function()
                return useFuel(h,near,false,false,function() return nightFireDemand(h,near) end)
            end) end
            add("safe_light","WAIT","refuge",nil,15,function() return false,"sheltering in light",2,"dark_light" end)
        else
            local material=Forage.LocalTorchMaterial(h,daylight~=nil)
            if material then add("forage",material.kind=="pickup" and "PICKUP" or "PICK","torch_material",
                material.entity,6,function() return Forage.Work(h,nil,material) end) end
            add("torch_supplies","FETCH","torch_material",nil,10,function()
                return Forage.TorchMaterial(h,TheWorld.state.isnight and 15 or 44,home~=nil)
            end)
            if home and a:GetPosition():DistSq(home)>144 then
                add("home","WALKTO","hearth",nil,18,function() return h:homeward(home) end)
            end
        end
    end
    local fire=neededFire(h,home)
    if fire then add("camp_fuel","ADDFUEL",fire.prefab,fire,1,function()
        return useFuel(h,fire,home~=nil,needs,function() return nightFireDemand(h,fire) end)
    end) end
    return needs
end

local Policy=require("wicker_survival_policy")
function Survival.PreparationReason(h,home)
    return Policy.Reason(Survival,h,home)
end

function Survival.Prepare(h,home,light,climate)
    return Policy.Prepare(Survival,h,home,light,climate)
end

function Survival.Emergency(h,why,threat,home)
    if (why=="cold" or why=="hot") and restBetweenNights(h) then return true end
    return Policy.Emergency(Survival,h,why,threat,home)
end

return Survival
