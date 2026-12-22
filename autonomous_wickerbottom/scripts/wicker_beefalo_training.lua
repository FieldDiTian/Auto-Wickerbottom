-- The preference belongs to the home animal. The stock domesticatable
-- component remains the sole owner of obedience, tendency and domestication.
local Training={}
local names={ornery="战牛 / Ornery",rider="行牛 / Rider",pudgy="宠物牛 / Pudgy",default="普通牛 / Default"}
local axes={"pudgy","rider","ornery"}
local dummies={punchingbag=true,punchingbag_lunar=true,punchingbag_shadow=true,
    dummytarget=true,dummytarget_lunar=true,dummytarget_shadow=true}

function Training.Name(goal) return names[goal] end

function Training.Valid(goal) return names[goal]~=nil end

local Home=require("wicker_beefalo_home")
Training.Goal=Home.Goal

function Training.Assign(h,s,goal)
    if not names[goal] then return "failed","未知的驯牛方向 / Unknown training tendency" end
    if not s.home then return false,"等候家园火堆 / Waiting for the home hearth" end
    local best,priority,distance
    local finished=false
    for _,cow in ipairs(h.nearby) do
        if cow.prefab=="beefalo" and cow:IsValid() and cow.components.wicker_beefalo_training then
            if Home.Resident(h,cow,true) then
                local p=Training.Goal(cow) and 1 or 0
                local d=h.actor:GetDistanceSqToInst(cow)
                if not best or p>priority or p==priority and (d<distance or d==distance and cow.GUID<best.GUID) then
                    best,priority,distance=cow,p,d
                end
            elseif cow.components.domesticatable:IsDomesticated() and Home.AtHome(h,cow) then
                finished=true
            end
        end
    end
    if best then
        best.components.wicker_beefalo_training.goal=goal
        local msg="已为家里的牛设定持续驯养方向 / Set ongoing home training · "..names[goal]
        if not Training.CanFeed(best) then
            msg=msg.." · 已到定型阶段，暂缓喂食，等倾向改变 / Withholding the final bite until its native tendency matches"
        end
        return "done",msg
    end
    if finished then return "done","家里的牛已驯服 / Home beefalo already domesticated" end
    return false,"等候家里可照料的牛 / Waiting for an available home beefalo"
end

function Training.Points(cow,axis)
    return (cow.components.domesticatable.tendencies or {})[axis:upper()] or 0
end

-- A normal beefalo has less than 0.1 total tendency or no single tendency
-- worth half its total. With an already biased animal, train the weakest axis.
function Training.Method(cow)
    local goal=Training.Goal(cow)
    if not goal then return end
    local dom=cow.components.domesticatable
    if goal~="default" and not dom.domestication_latch then return goal end
    local total,highest,lowest,weakest=0,0,math.huge,nil
    for _,axis in ipairs(axes) do
        local n=Training.Points(cow,axis)
        total=total+n
        highest=math.max(n,highest)
        if n<lowest then lowest,weakest=n,axis end
    end
    if dom.domestication_latch then
        local matches=goal=="default" and (total<.1 or highest*2<total)
            or goal~="default" and total>=.1 and Training.Points(cow,goal)*2>total
        -- At cap, additional mount ticks accrue points but do not refresh
        -- the visible native tendency. Rest for a real domestication delta.
        if matches or cow.tendency==goal:upper() then return "rest" end
    end
    if goal~="default" then return goal end
    return total>=.09 and highest>=total*.49 and weakest or "default"
end

function Training.CanFeed(cow,item)
    local goal=Training.Goal(cow)
    if not goal then return true end
    local dom=cow.components.domesticatable
    -- The next non-full meal locks the current native tendency after latching.
    if dom.domestication_latch and cow.tendency~=goal:upper() then return false end
    if item then
        local hunger=cow.components.hunger
        local intake=item.components.edible:GetHunger(cow)*cow.components.eater.hungerabsorption
        return intake>0 and hunger.current+intake<hunger.max
    end
    return true
end

function Training.MealThreshold(cow)
    -- One stock steamed-twig meal adds 100/375. Top up the pudgy animal
    -- around half full and let ordinary/riding animals digest below half.
    return Training.Method(cow)=="pudgy" and .55 or .20
end

function Training.WantsMeal(cow)
    return Training.CanFeed(cow) and cow.components.hunger:GetPercent()<=Training.MealThreshold(cow)
end

local function combatGround(h,cow,other,origin)
    local c=other.components
    if not other:IsValid() or not c.health or c.health:IsDead() or not c.combat or c.combat.target
        or other:HasTag("burnt") or other:HasTag("fire") or h.actor.components.combat:IsAlly(other)
        or not h.actor.components.combat:CanTarget(other) then return false end
    local p=other:GetPosition()
    if origin:DistSq(p)>12^2 then return false end
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,10,nil,{"INLIMBO","FX"},{"hostile","spiderden","fire","tentacle"})) do
        if v~=other and v~=h.actor and v~=cow and (v:HasTag("fire") or not require("wicker_brightshade").Frozen(v)) then return false end
    end
    local follower=c.follower
    if follower and follower:GetLeader() then return false end
    -- Do not wear out someone's hat or armor on their training dummy.
    if dummies[other.prefab] then
        return not c.inventory or not next(c.inventory.equipslots)
    end
    return other.prefab=="butterfly" or other.prefab=="spider"
        and cow.components.health:GetPercent()>=.8 and h.actor.components.health:GetPercentWithPenalty()>=.8
end

function Training.Partner(h,cow,origin)
    local best,score
    local options={}
    local start=h.actor.components.rider:GetMount()==cow and h.actor:GetPosition() or cow:GetPosition()
    for _,other in ipairs(TheSim:FindEntities(origin.x,0,origin.z,12,{"_combat"},{"INLIMBO","FX","NOCLICK","player"})) do
        if (dummies[other.prefab] or other.prefab=="butterfly" or other.prefab=="spider") and combatGround(h,cow,other,origin)
            and require("wicker_land_navigation").Leg(h.actor,start,other:GetPosition(),true) then
            local n=origin:DistSq(other:GetPosition())+(dummies[other.prefab] and 0 or 150)
            options[#options+1]={kind="practice",entity=other,action="WALKTO",penalty=dummies[other.prefab] and 0 or 12}
            if not best or n<score then best,score=other,n end
        end
    end
    if h.context and h.context.world then
        local picked=require("robot/methods").Select(h,h.context,"training_partner",options,nil,false)
        return picked and picked.entity
    end
    return best
end

function Training.Strike(h,session,partner)
    local actor,cow=h.actor,session.cow
    local combat=actor.components.combat
    local function ready()
        return actor.components.rider:GetMount()==cow and not session.interrupted and GetTime()<session.untilTime
            and Training.Method(cow)=="ornery" and combat:GetWeapon()==nil and combatGround(h,cow,partner,session.point)
    end
    if combat:GetWeapon() and actor.components.rider:GetMount()==cow then
        local held=combat:GetWeapon()
        return h:inventoryAction(held,ACTIONS.UNEQUIP,function()
            return actor.components.rider:GetMount()==cow and combat:GetWeapon()==held and Training.Method(cow)=="ornery"
                and combatGround(h,cow,partner,session.point) and not held.components.equippable:ShouldPreventUnequipping()
        end,"STOW_RANGED_WEAPON_FOR_MOUNT")
    end
    if not ready() then return false end
    if combat:InCooldown() then return false,"等待坐骑攻击冷却 / Waiting for the mounted attack",.5,"beefalo_ride" end
    local a=BufferedAction(actor,partner,ACTIONS.ATTACK)
    local n=Training.Points(cow,"ornery")
    a.validfn=ready
    a.wickerStep="SPAR_HOME_BEEFALO"
    a:AddSuccessAction(function()
        a.wickerEffect=not a.wickerCancelled and actor.components.rider:GetMount()==cow and Training.Points(cow,"ornery")>n
        if a.wickerEffect then session.hits=session.hits+1;session.observed=true end
    end)
    h.submit(a)
    return true
end

return Training
