local Spend=require("robot/resource_spend")
local Knowledge=require("wicker_knowledge")
local Meals=require("wicker_meals")
local Hunger=require("robot/homeostasis").Hunger
local Medicine={}
local trigger=.55
-- Below this share of health she treats a wound even with nothing in her
-- stomach: glands keep her alive through a hungry night (E05).
Medicine.STARVING=.5
local function stack(v) return v:IsValid() and (v.components.stackable and v.components.stackable:StackSize() or 1) or 0 end

local function needs(actor,goal)
    local c=actor.components
    return c.health.canheal and not c.health:IsDead()
        and (goal and c.health.currenthealth<goal or not goal and c.health:GetPercentWithPenalty()<=trigger)
        and (c.hunger:GetPercent()>=Hunger.CRISIS or c.health:GetPercentWithPenalty()<Medicine.STARVING) and not actor:HasTag("playerghost")
end

local function doseFor(actor,v)
    local c=v.components
    local healer=c.healer
    if not healer or not c.inventoryitem or c.inventoryitem.islockedinslot or type(healer.health)~="number" or healer.health<=0 then return end
    if healer.canhealfn and not healer.canhealfn(v,actor,actor) then return end
    local efficient=actor.components.efficientuser
    return healer.health*(efficient and efficient:GetMultiplier(ACTIONS.HEAL) or 1)
end

local function available(h,v,counts)
    return v:IsValid() and h:available(v) and (counts[v.prefab] or 0)>Spend.Hold(h,v.prefab)
end

local function prefer(a,b)
    if not b then return true end
    if a.held~=b.held then return a.held end
    if a.gain~=b.gain then return a.gain>b.gain end
    if a.waste~=b.waste then return a.waste<b.waste end
    if a.distance~=b.distance then return a.distance<b.distance end
    return a.item.GUID<b.item.GUID
end

local function shelf(h,v)
    local ii=v.components.inventoryitem
    local source=ii and ii.owner
    return source and require("wicker_inventory").Usable(h,source) and source
end

local function safeTrip(h,home,source)
    if not home or not source or not h.actor.components.locomotor then return false end
    local p,q=h.actor:GetPosition(),source:GetPosition()
    local distance=p:Dist(q)
    local near=distance>1.5 and q+(p-q)*(1.5/distance) or p
    if not require("wicker_field_safety").SafeAt(h.actor,near) then return false end
    if distance<=4 then return true end
    return require("wicker_field_trip").SupplyTrip(h,near,source.prefab)~=nil
end

local function quiet(h,s,goal)
    if s.retreat or s.danger or not needs(h.actor,goal) then return false end
    local hazard=require("wicker_survival").Danger(h.actor)
    return hazard==nil
end

local function reachableIngredient(h,home,item,name)
    if not item or item.prefab~=name or item:HasTag("nocrafting") or item.components.inventoryitem.islockedinslot then return false end
    local src=shelf(h,item)
    return src and safeTrip(h,home,src) and h.actor.components.inventory:CanAcceptCount(item,1)>0
end

local function accessibleStep(h,home,step)
    if step.kind=="station" then return safeTrip(h,home,step.station) end
    if step.kind~="fetch" then return true end
    local n=0
    local _,held=h.actor.components.inventory:Has(step.prefab,1)
    h:eachStock(function(v,own)
        if not own and reachableIngredient(h,home,v,step.prefab) then n=n+stack(v) end
    end)
    return n+held>=step.total
end

function Medicine.Plan(h,s,goal,rows)
    local actor=h.actor
    if not needs(actor,goal) or s.retreat or s.danger then return end
    local health=actor.components.health
    local toSafety=math.max(1,(goal or health:GetMaxWithPenalty()*.65)-health.currenthealth)
    local buff=actor.components.debuffable
    if buff and buff:HasDebuff("tillweedsalve_buff") and health:GetPercentWithPenalty()>.30 then return end
    local counts=s.counts or h:counts()
    local best,food,blocked
    local function meal(gain,dist)
        if gain>0 and (not food or gain>food.gain or gain==food.gain and dist<food.distance) then food={gain=gain,distance=dist} end
    end
    local function access(v,held)
        if held then return 0 end
        local src=shelf(h,v)
        if not s.hounds and safeTrip(h,s.home,src) then return actor:GetPosition():Dist(src:GetPosition()),src end
    end
    h:eachStock(function(v,held)
        if not available(h,v,counts) then return end
        local dose=doseFor(actor,v)
        local edible=Meals.IsReady(actor,v) and v.components.edible
        if not dose and not edible then return end
        local dist,src=access(v,held)
        if not dist then return end
        if not held and actor.components.inventory:CanAcceptCount(v,1)<=0 then
            if dose then blocked=blocked or v end
            return
        end
        if edible and not Meals.ForPlayer(actor,v) and not Meals.PromisedToFridge(actor,v.prefab)
            and (h:reserved("preparedfood")==0 or Meals.ReadyServings(h)>h:reserved("preparedfood")) then meal(edible:GetHealth(actor)*(actor.components.eater.healthabsorption or 1),dist) end
        if dose and dose>0 and not (v.prefab=="tillweedsalve" and buff and buff:HasDebuff("tillweedsalve_buff"))
            and not (h.failedMedicine and h.failedMedicine[v.prefab] and h.failedMedicine[v.prefab]>GetTime()) then
            local option={kind=held and "use" or "fetch",held=held,item=v,name=v.prefab,entity=src,
                gain=math.min(dose,toSafety),waste=math.max(0,dose-toSafety),distance=dist}
            if rows then rows[#rows+1]=option end
            if prefer(option,best) then best=option end
        end
    end)
    if s.home and not s.hounds then
        for _,pot in ipairs(h.nearby or {}) do
            if pot.components.stewer and pot.components.container and h:available(pot) and not pot.components.container:IsOpenedByOthers(actor) then
                local gain=Meals.ReadyPotHealing(h,pot)
                local product=pot.components.stewer.product
                if gain>0 and (counts[product] or 0)>=h:reserved(product) and safeTrip(h,s.home,pot) then
                    meal(gain,actor:GetPosition():Dist(pot:GetPosition()))
                end
            end
        end
    end
    -- Let self_meal own the entire cook/harvest/eat sequence. A job
    -- already in progress must not race a separate gland treatment.
    -- A meal eaten for hunger leaves the wound: both are wanted then.
    local hungry=s.need=="hunger"
    -- At ten health, a future recipe or three points from jam cannot
    -- replace an accessible dose. A better ready dish can still win.
    local immediate=best and (best.held or health.currenthealth<health:GetMaxWithPenalty()*.35
        and (not food or food.gain<best.gain))
    if not goal and not hungry and not immediate and best and best.name=="spidergland" and (food or s.home and not s.hounds
        and require("wicker_cooking").CanHeal(h,health:GetMaxWithPenalty()*.75-health.currenthealth,s)) then return end
    if not goal and not hungry and not immediate and food and (not best or food.gain>=math.min(best.gain,toSafety) and food.distance<=best.distance+2) then return end
    if best then return best end
    if blocked then h:needRoom(blocked);return end
    if not s.home or s.hounds then return end
    -- Use only recipes whose entire bill is in the pack or accessible home
    -- storage. An injured worker does not set out to hunt glands or gather ash.
    local choices={{name="bandage",hp=TUNING.HEALING_MEDLARGE},{name="healingsalve",hp=TUNING.HEALING_MED},
        {name="tillweedsalve",hp=10}}
    table.sort(choices,function(a,b)
        local x,y=math.min(a.hp,toSafety),math.min(b.hp,toSafety)
        return x>y or x==y and a.hp<b.hp
    end)
    for _,row in ipairs(choices) do
        if not (h.failedMedicine and (h.failedMedicine[row.name] or 0)>GetTime()) then
            local step=Knowledge.Plan(h,row.name,false,true)
            if step and accessibleStep(h,s.home,step) then
                local option={kind="craft",name=row.name,distance=step.station and actor:GetPosition():Dist(step.station:GetPosition()) or 0,
                    gain=math.min(row.hp,toSafety),waste=math.max(0,row.hp-toSafety),entity=step.station}
                if not rows then return option end
                rows[#rows+1]=option
            end
        end
    end
    return rows and rows[1]
end

local function watch(actor)
    if actor._wickerWatchHealing then return end
    actor._wickerWatchHealing=true
    actor:ListenForEvent("healthdelta",function(_,e)
        local tally=actor._wickerMedicine
        if tally and e and e.cause==tally.name and e.newpercent>e.oldpercent then
            tally.gain=tally.gain+(e.newpercent-e.oldpercent)*actor.components.health.maxhealth
        end
    end)
end

-- She met every giant with no remedy in her pack: worn down to 69 health in
-- her suit, she died to the first blow after it burst with dragon pies and
-- jellybeans still in the chests, five fights of nine (E05). Two doses come
-- along while the giant is still only heard.
local RAID_DOSES=2
function Medicine.RaidDose(actor,v)
    local dose=doseFor(actor,v)
    if dose then return dose>=15 and dose or nil end
    local edible=v.components.edible
    if not edible or not v.components.inventoryitem or not Meals.IsReady(actor,v) then return end
    if v.prefab=="jellybean" then return 60 end
    local n=edible:GetHealth(actor)
    return n>=15 and n or nil
end

-- A pack comes in dozens of small bites. She met a warglet with 98 glands in
-- the chest and died after it with 13 health and none at hand (SV1).
local WAVE_DOSES=6
function Medicine.PackForRaid(h,raid)
    local actor=h.actor
    local home=h.currentHome and h.currentHome()
    if not raid or not raid.warning or not home then return false end
    local dose=raid.wave and doseFor or Medicine.RaidDose
    local function short()
        local n=0
        for _,v in ipairs(actor.components.inventory:FindItems(function(v) return dose(actor,v)~=nil end)) do n=n+stack(v) end
        return n<(raid.wave and WAVE_DOSES or RAID_DOSES) and (not raid.wave or raid.wave()) and not actor.components.health:IsDead()
    end
    if not short() then return false end
    local counts=h:counts()
    local function usable(v)
        local gain=v:IsValid() and dose(actor,v)
        local src=gain and shelf(h,v)
        if not src or not h:available(v) or Meals.ForPlayer(actor,v) or (counts[v.prefab] or 0)<=Spend.Hold(h,v.prefab)
            or actor.components.inventory:CanAcceptCount(v,1)<=0 or not safeTrip(h,home,src) then return end
        return gain,src
    end
    local best,score
    h:eachStock(function(v,held)
        if held then return end
        local gain,src=usable(v)
        local n=gain and math.min(gain,60)-actor:GetPosition():Dist(src:GetPosition())
        if n and (not score or n>score) then best,score=v,n end
    end)
    if not best then return false end
    local _,held=actor.components.inventory:Has(best.prefab,1)
    return h:fetch(best.prefab,held+(raid.wave and math.min(WAVE_DOSES,stack(best)) or 1),short,function(v) return v==best end)
end

function Medicine.Work(h,s,plan,goal)
    if not plan or not quiet(h,s,goal) then return false end
    if s.world then
        local rows,status={}
        if not Medicine.Plan(h,s,goal,rows) then return false end
        plan,status=require("robot/recovery").Treatment(h,s,rows)
        if status=="budget" then return "continue" end
        if not plan then return false end
    end
    local actor,item=h.actor,plan.item
    if goal and plan.name=="spidergland" then
        local acted,why,delay,signal=Meals.TryHealingDish(h,goal,not s.home or s.hounds)
        if acted~=nil then return acted,why,delay,signal end
    end
    local function stillNeeded()
        if not quiet(h,s,goal) then return false end
        local pack=TheWorld.components.hounded
        local live={home=s.home,hounds=pack and (pack:GetWarning() or pack:GetAttacking()),counts=h:counts()}
        local rows={}
        if not Medicine.Plan(h,live,goal,rows) then return false end
        for _,nextPlan in ipairs(rows) do
            if nextPlan.kind==plan.kind and nextPlan.name==plan.name and nextPlan.item==item then return true end
        end
        return false
    end
    if plan.kind=="craft" then
        local step=Knowledge.Plan(h,plan.name,false,true)
        if not step then return false end
        if step.kind=="fetch" then
            return h:fetch(step.prefab,step.total,function()
                if not stillNeeded() then return false end
                local fresh=Knowledge.Plan(h,plan.name,false,true)
                return fresh and fresh.kind=="fetch" and fresh.prefab==step.prefab and fresh.total==step.total
            end,function(v)return reachableIngredient(h,s.home,v,step.prefab) end)
        end
        return Knowledge.Craft(h,plan.name,false,stillNeeded,true)
    end
    if plan.kind=="fetch" then
        local _,n=actor.components.inventory:Has(plan.name,1)
        local hp=actor.components.health
        -- A load that only gets her past the critical level leaves the
        -- wound open during the next fight. Use the task's own exit.
        local missing=hp:GetMaxWithPenalty()*trigger-hp.currenthealth
        local doses=1
        if not goal and plan.name=="spidergland" and hp:GetPercentWithPenalty()<.35 and plan.gain>0 then
            doses=math.min(math.floor(missing/plan.gain)+1,stack(item),
                math.max(1,(h:counts()[plan.name] or 0)-Spend.Hold(h,plan.name)))
        end
        return h:fetch(plan.name,n+doses,stillNeeded,function(v)return v==item end)
    end
    watch(actor)
    local picker=actor.components.playeractionpicker
    local a=h.findAction(picker:GetInventoryActions(item,false),ACTIONS.HEAL)
        or h.findAction(picker:GetInventoryActions(item,true),ACTIONS.HEAL)
    if not a then return false end
    local original=a.validfn
    local tally={name=plan.name,gain=0}
    a.wickerStep="TREAT_INJURY"
    a.validfn=function(act)
        local Reasons=require("robot/reasons")
        if not item:IsValid() or item.components.inventoryitem:GetGrandOwner()~=actor then return Reasons.Say("item_not_held",{item=plan.name}) end
        if original and not original(act) then return Reasons.Else("game_check",{item=item}) end
        if not stillNeeded() then return Reasons.Else("treatment_not_needed",{item=item,health=actor.components.health.currenthealth}) end
        tally.before=stack(item)
        tally.hp=actor.components.health.currenthealth
        tally.gain=0
        actor._wickerMedicine=tally
        return true
    end
    local function clear() if actor._wickerMedicine==tally then actor._wickerMedicine=nil end end
    a:AddFailAction(clear)
    a:AddSuccessAction(function()
        clear()
        if a.wickerCancelled or not tally.before then return end
        local spent=math.min(1,math.max(0,tally.before-stack(item)))
        local hp=actor.components.health.currenthealth
        a.wickerEffect=spent>0 and tally.gain>0
        local state=TheWorld.components.wicker_survivor
        state:Record("treatment_result",{id="treat_injury"},"native HEAL "..plan.name,
            {medicine=plan.name,consumed=spent,healthBefore=tally.hp,healthAfter=hp,healing=tally.gain})
        if spent>0 and not a.wickerEffect then
            h.failedMedicine=h.failedMedicine or {}
            h.failedMedicine[plan.name]=GetTime()+30
        end
    end)
    h.submit(a,clear)
    return true
end

return Medicine
