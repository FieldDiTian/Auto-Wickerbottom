local Autonomy=require("wicker_autonomy")
local History = require("wicker_history")
local Survival = require("wicker_survival")
local Retreat = require("wicker_retreat")
local Meals = require("wicker_meals")
local Rations = require("wicker_rations")
local Trade = require("wicker_trade")
local Books = require("wicker_books")
local BookHarvest = require("wicker_book_harvest")
local Resources = require("wicker_resources")
local Spread = require("wicker_observe_spread")
local BulbExpedition=require("wicker_bulb_expedition")
local Dragonpie = require("wicker_dragonpie")
local Repair = require("wicker_gear_repair")
local Cane = require("wicker_walking_cane")
local SeasonGear = require("wicker_season_gear")
local Perception = require("robot/perception")
local signature=require("robot/task_inputs")
local Hunger=require("robot/homeostasis").Hunger

local Observation={HUNGRY_WOUND=.5}

local function snapshot(actor,home)
    local c=actor.components
    local x,_,z=actor.Transform:GetWorldPosition()
    local bag,oldest=History.Pack(actor)
    local light,lightStock=Survival.LightSupply(actor)
    return {day=TheWorld.state.cycles, time=TheWorld.state.time, season=TheWorld.state.season,
        phase=TheWorld.state.phase,bag=bag,oldest=oldest,light=light,lightStock=lightStock,
        x=x,z=z, homeX=home and home.x,homeZ=home and home.z, ghost=actor:HasTag("playerghost"),
        hunger=c.hunger.current, health=c.health.currenthealth, sanity=c.sanity.current,
        temperature=c.temperature:GetCurrent(),wetness=c.moisture:GetMoisture(),rain=TheWorld.state.israining}
end

Observation.Snapshot=snapshot

function Observation.Build(self,home,danger,threat,raid,control)
    local actor,m,directedAlive=self.actor,self.machine,control.directed
    local s
    self.house.resourcePlanFacts=nil
    if danger or raid then
        s={home=home, danger=danger, threat=threat, raid=raid, retreat=raid, speed=1,homeDistance=0}
        s.crisisHunger=(danger=="dark" or danger=="cold" or danger=="hot" or raid~=nil) and actor.components.hunger:GetPercent()<Hunger.CRISIS
        -- A combat step that must finish (a calm read) holds the task through
        -- a danger switch (robot/tasks dangerExempt).
        s.combatCommitted=self.house.duelCalm and require("wicker_combat_duel").Committed(self.house) or nil
    else
        local farm=m:Record("farm")
        local field=farm and farm.binding
        local command=TheWorld.components.wicker_survivor.playerOrder
        if command and command.kind=="read" and command~=self.house.playerOrder then
            -- The wheel saw live shelves, including any just built outside
            -- her local scan. Refresh when this read reaches the queue head.
            self.house:RefreshScene()
        end
        self.house.playerOrder=command
        self.house.farmSubject=field and (field.round or field.site)
        self.house.farmFocus=field and field.site
        self.house.farmStatus=nil
        local chore=m:Chore()
        self.house.chore=chore
        -- The costly home observers take turns (wicker_observe_spread); the
        -- one feeding the chore under way always runs fresh.
        local function engaged(a,b) return m:Record(a)~=nil or b~=nil and m:Record(b)~=nil end
        self.house.observeFresh={farm=engaged("farm","fertilize_field") or self.house.farmSubject~=nil,
            food_storage=engaged("food_storage"),storage=engaged("store")}
        local freezeRevision=require("wicker_brightshade").FreezeRevision()
        if self.house.pendingInspection then
            self.house.pendingInspection=nil
            Spread.Forget(self.house,"resources")
            Perception.Bump()
        end
        Spread.Begin(self.house,Perception.Version(),home,freezeRevision)
        s=self.house:observe(home)
        local resident=TheWorld.components.wicker_survivor
        local hearth=TheWorld.components.wicker_hearth
        s.targets=hearth and hearth.targets or {}
        s.reserves=hearth and hearth.reserves or {}
        s.tradeActive=resident.exchange or resident.kingSurvey and resident.kingSurvey.trip
        s.resourceTrip=resident.pigVillage and resident.pigVillage.trip or resident.pastures and resident.pastures.trip
        s.foodUrgent=actor.components.hunger:GetPercent()<Hunger.URGENT
        s.criticalHunger=actor.components.hunger:GetPercent()<Hunger.CRITICAL
        if not s.need then self.house.foodSearchSince,self.house.foodSearchRange=nil,nil end
        s.chore=chore
        s.moveOrder=TheWorld.components.wicker_survivor.moveOrder
        s.playerOrder=self.house.playerOrder
        s.shadeRevision=freezeRevision
        s.standby=TheWorld.components.wicker_survivor.standby
        s.follow=TheWorld.components.wicker_survivor.follow
        s.commandVeto,s.commandSurvival,s.urgentRemedies=control.veto,control.admit,control.remedies
        s.untilDark,s.nightSeconds=Survival.NightWindow(actor)
        local dusk,night=Survival.NightWindow()
        local hearth=self.house.nightHearth
        local homeward=hearth and hearth:IsValid() and actor:GetPosition():Dist(hearth:GetPosition())/math.max(1,actor.components.locomotor:GetRunSpeed()) or 12
        s.hearthDeadline=false
        if night>0 and dusk<=homeward+40 then
            s.hearthDeadline,s.portableSeconds,s.lightGoal,s.needsCover,s.returnLight=Survival.NightBudget(self.house,home)
        end
        -- Nervous residents still tend the hearth for sanity. If carried
        -- light alone covers the night this can wait for the current step.
        if not s.hearthDeadline and night>0 and dusk<=0 and home and (s.portableSeconds or 0)<night then
            s.hearthDeadline=Survival.NightFireLow(self.house,home)
        end
        -- Repeatedly opening a chest and retreating empty handed burns
        -- the night reserve. A safe, ready transfer needs no more travel.
        if s.hearthDeadline and self.flight and self.flight.containerReady
            and require("wicker_dark").TransferLight(actor,s.returnLight) then
            s.hearthDeadline=false
        end
        -- A fire in the home with its machine off is worth a late meal.
        local fire=require("wicker_flingomatic")
        local alarm=fire.Urgent(self.house,home)
        s.fireReturn=not alarm and home and s.homeDistance>8 and not s.hounds
            and fire.WildfireReturn(self.house,home,actor:GetPosition())
        if not s.hearthDeadline or alarm then
            if alarm or not s.foodUrgent or actor.components.hunger:GetPercent()>=Hunger.CRITICAL then
                s.flingerOptions={}
                s.flingomatic=require("wicker_flingomatic").Plan(self.house,home,Survival.UseFuel,s.flingerOptions,s.foodUrgent,s.needsCover and not s.playerOrder)
            end
        end
        if home then
            s.rationPlan=function(seconds,trip) return Rations.Plan(self.house,seconds,trip) end
            s.tripClimate=function(seconds,target) return Survival.TripClimate(self.house,home,seconds,target) end
        end
        s.retreat=not directedAlive and Retreat.Observe(self.house,s) or nil
        if not s.retreat then
            if home then
                -- Resolve existing tools and legal farm sites before opening
                -- a material request. The shared bill includes this demand.
                s.fieldExpansionPlan,s.fieldExpansionWhy=require("wicker_field_expand").Observe(self.house,s)
                s.woodlotPlan=require("wicker_woodlot").Observe(self.house,s)
                require("wicker_resource_plan").Observe(self.house,s,resident,m)
                -- The early storage survey predates this frame's claims.
                local stow=s.storage
                if stow and stow.ground and not require("robot/resource_spend").Available(self.house,stow.item.prefab,1) then
                    s.storage=self.house:storagePlan(stow.tidy and "tidy" or nil)
                    s.surplus=s.storage~=nil
                end
            end
            s.exchange=Trade.Observe(self.house,s)
            if home and s.need and not s.hounds and not s.playerOrder and not s.moveOrder and not resident.exchange
                and ((s.counts.monstermeat or 0)>0 or (s.counts.cookedmonstermeat or 0)>0) then
                s.mealExchange=Trade.FoodExchange(self.house,s)
            end
            if home then
                local ongoing,subject=m:Record("resources")
                if ongoing and (ongoing.chore or ongoing.confirmed>0 and not ongoing.wait) then s.resourceSubject=subject end
                -- The resource survey is the costliest observer. Between chores
                -- that do not use it, it takes its turn with the other costly
                -- observers and the last survey stands in meanwhile.
                local order=s.playerOrder
                local busy=order or ongoing or m.current and m.current.id=="fertilize_transplant"
                local scope=order and table.concat({order.id,order.kind,order.cancel and "cancel" or order.remaining or ""},"/")
                s.resources=Spread.Observe(self.house,"resources",busy,s,Resources.Observe,scope)
                s.werepigWithdraw=Resources.Withdrawal(self.house,s)
                s.timberOptions={}
                s.timber=require("wicker_timber").Observe(self.house,s.timberOptions)
                s.bookHarvest=BookHarvest.Observe(self.house,s)
                s.pendingBookHarvest=TheWorld.components.wicker_survivor.bookHarvest~=nil
                s.book=Books.Observe(self.house,s)
                s.dragonpie=Dragonpie.Observe(self.house,s)
                -- Strategy S2: monster meat from lone spiders when the wild falls short.
                s.spiderHunt=require("wicker_spider_hunt").Observe(self.house,s)
                -- Strategy S2: make the agenda's next item once its materials are in.
                s.craftGoalPlan,s.craftGoalWhy=require("wicker_craft_goal").Observe(self.house,s)
                -- E05 opening: no base yet, so scout, choose a site, build it.
                s.settlePlan,s.settleWhy=require("wicker_settle").Observe(self.house,s)
                -- E11: the next step of the current mission node. It may ask
                -- for exploration, so it is read before the frontier.
                s.missionStep,s.missionStepWhy=Autonomy.Observe(self.house,s)
                -- E06: walk to unseen ground when something asked for it.
                s.explore,s.exploreWhy=require("wicker_explore").Observe(self.house,s)
            else
                self.house.bookSanityTarget=nil
            end
            s.need=Meals.NeedsFood(actor,self.house)
            -- Strategy S1: the daily ledger forecast, logged only (no effect yet).
            s.strategy=require("wicker_strategy").Observe(self.house,s)
            s.sanityRecovery,s.sanityPassive=Survival.ObserveSanity(self.house,s)
            s.bulbExpedition=BulbExpedition.Observe(self.house,s)
            local travel=TheWorld.components.wicker_shard_travel
            s.orderedCaveTrip=not home and travel and travel.trip and travel.trip.orderId
            local meal=m:Record("self_meal")
            -- Hurt, with nothing to heal her: her mind need not wait for it.
            s.healParked=s.need=="health" and meal and meal.wait and true or nil
            local shortage=s.need=="hunger" and meal and meal.wait and meal.wait.signal=="meal_shortage"
            if s.mealExchange then
                s.exchange=Trade.AfterWithdrawal(self.house,s,m:Record("bird_trade")) or s.exchange
            end
            local stranded=home and s.homeDistance>60 and s.need=="hunger" and s.criticalHunger
            if not home or stranded or shortage and not m:InputsChanged("self_meal",signature(nil,s,"meal_shortage",self.house))
                or home and s.need=="hunger" and s.foodUrgent and shortage then
                s.forageChecked=true
                if home and not s.exchange then s.exchange=s.mealExchange end
                s.forage=Survival.ObserveForage(self.house,s)
            elseif home and s.need=="hunger" and actor.components.hunger:GetPercent()<.5 and not s.danger and not s.hounds then
                s.forage=require("wicker_foraging").NearMeal(self.house,s)
            elseif home and (s.need~="hunger" or not s.foodUrgent) and not s.danger and not s.hounds
                and (TheWorld.state.isday or TheWorld.state.isdusk and (s.untilDark or 0)>require("wicker_foraging").DUSK_MARGIN)
                and require("wicker_strategy").Stocking(self.house) then
                -- Strategy S2: stock the pantry while not hungry, and also
                -- while only a welcome meal is due (hunger 50-70%). In that
                -- band she neither stocked nor searched (E05 trial 2026-12-18).
                s.stockRound=s.need=="hunger" or nil
                s.forage=Survival.ObserveForage(self.house,s)
            elseif home and s.need~="hunger" and self.house.fishedPond then
                s.forage=require("wicker_foraging").FishReserve(self.house,s)
            end
            -- Once a pickup puts a usable portion in her pack, give
            -- eating it the next turn ahead of gathering another one.
            if home and s.forage and s.criticalHunger and s.need=="hunger" then
                s.packMeal=Meals.PackMeal(self.house,true)
            end
            -- Hungry at home with no forage plan: name the reason in the trace.
            if home and s.need=="hunger" and not s.forage then
                s.forageBlocked=s.forageChecked and (self.house.forageBlocked or "nothing found")
                    or actor.components.hunger:GetPercent()<.5 and "no meal in view; the pantry is not confirmed empty"
                    or "a welcome meal does not start a search"
            end
        end
        s.prepare,s.localExposure,s.preparation=Survival.PreparationReason(self.house,home)
        -- Camp wood or rations can be offered first. Check the actual torch
        -- bill independently before a field trip takes us past the chests.
        if require("robot/tasks").PackTripLight(s) and Survival.TorchStock(self.house,home) then
            s.tripTorch=true
            s.prepare="pack torch ingredients for the night"
        end
        local temp=actor.components.temperature
        if s.localExposure and temp.overheattemp and temp.rate then
            s.thermalDeadline=TheWorld.state.issummer and (temp:GetCurrent()>=temp.overheattemp-math.max(10,math.min(require("wicker_summer").WORK_MARGIN,25*temp.rate)) and temp.rate>0
                or self.house.summerCooling and temp:GetCurrent()>temp.overheattemp-25)
                -- Let go at 16 she cooled a degree a second, and was back at the
                -- fire three seconds later, all night (SV1).
                or self.house.rewarming and temp:GetCurrent()<require("wicker_wetcold").Goal(self.house)
        end
        -- At dusk the time left to cook and the heat/light deadlines
        -- are known only after the household census and preparation pass.
        s.cookAhead=home and not s.retreat and require("wicker_cooking").AheadDue(self.house,s) or nil
        s.holdNightLight=Survival.HoldNightLight(actor)
        s.keepDuskLight=s.holdNightLight or Survival.KeepDuskLight(actor,home)
        s.holdShelter=Survival.HoldShelter(actor) and not Survival.LightBeforeRain(self.house,home) or s.holdNightLight or s.needsCover
        s.rainReturn=s.holdShelter and not s.holdNightLight and not s.needsCover
            and home and s.homeDistance>8 and require("wicker_rain").SoakedThrough(actor)
        if not s.retreat then
            s.gearRepair=Repair.Plan(self.house,home)
            s.walkingCane=Cane.Observe(self.house,s)
            local dressing=m.current and m.current.id=="season_gear"
            s.seasonGear=SeasonGear.Storm(self.house,s) or Spread.Run(self.house,"season_gear",dressing,
                function() return SeasonGear.Seasonal(self.house,s) end)
        end
    end
    Spread.End(self.house)
    self.house.pendingTrade=s.exchange
    s.provenance=require("robot/goals").For
    -- Bound action callbacks outlive the dispatch-only house.context.
    self.house.needsCover=s.needsCover
    self.house.pantryReturn=not s.playerOrder and (s.needsCover or s.hearthDeadline) and s.returnLight or nil
    self.observation=s
    local now=snapshot(actor,home)
    s.lightSeconds=now.light
    if self.house.stormGuard then
        self.house.stormGuard.urgent=require("wicker_lightning").Emergency(s) and true or false
    end
    if danger then s.emergencyBag=now.bag end
    now.threat=danger
    now.raid=raid and raid.reason
    now.hounds=s.hounds
    now.stock=s.counts
    now.twigs,now.feed=now.bag.twigs or 0,now.bag.beefalofeed or 0
    now.eggs,now.gold=now.bag.bird_egg or 0,now.bag.goldnugget or 0
    now.cowHunger=s.cow and s.cow.hunger
    now.feedPot=s.feedPotState
    if not danger and not raid then s.world=require("robot/world").Capture(self.house,s,now,require("wicker_inventory")) end
    if s.world then s.world.encounter=control.encounter end
    require("robot/atlas").Observe(self,s,now)
    -- E08: the facts the mission criteria read (rooms, sightings, sanity).
    -- A new cave resident may be attacked before the first safe scan.
    -- Subscribe to deaths now, even when the heavier survey must wait.
    Autonomy.Facts(self.actor,self.house.nearby,danger)
    -- Hungry as well, only the hunger was seen: with 98 glands in the chest she
    -- went a day and a half at 22 health and starved that night (E05).
    local life=self.actor.components.health
    if s.world and not s.retreat and (s.need=="health" or s.need=="hunger"
        and life:GetPercentWithPenalty()<Observation.HUNGRY_WOUND) then
        s.treatment=require("wicker_medicine").Plan(self.house,s)
        -- A local cooling forecast interrupted four withdrawals with
        -- the chest already in reach. Leave actual danger to Survival.
        local dose=s.treatment
        if dose and dose.distance and dose.distance<=4 and life:GetPercentWithPenalty()<.35
            and TheWorld.state.issummer and not s.danger then
            dose.atHand=true
        end
    end
    return s,now
end

return Observation
