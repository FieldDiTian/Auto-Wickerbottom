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

local Observation={}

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
    if danger or raid then
        s={home=home, danger=danger, threat=threat, raid=raid, retreat=raid, speed=1,homeDistance=0}
        s.crisisHunger=(danger=="dark" or danger=="cold" or danger=="hot" or raid~=nil) and actor.components.hunger:GetPercent()<Hunger.CRISIS
        -- A combat step that must finish (a calm read) holds the task through
        -- a danger switch (robot/tasks dangerExempt).
        s.combatCommitted=require("wicker_combat_duel").Committed(self.house) or nil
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
        Spread.Begin(self.house,Perception.Version(),home,freezeRevision)
        s=self.house:observe(home)
        local resident=TheWorld.components.wicker_survivor
        local hearth=TheWorld.components.wicker_hearth
        s.targets=hearth and hearth.targets or {}
        s.reserves=hearth and hearth.reserves or {}
        s.tradeActive=resident.exchange or resident.kingSurvey and resident.kingSurvey.trip
        s.resourceTrip=resident.pigVillage and resident.pigVillage.trip or resident.pastures and resident.pastures.trip
        s.foodUrgent=actor.components.hunger:GetPercent()<Hunger.URGENT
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
        s.hearthDeadline=night>0 and dusk<=homeward+40 and Survival.NeedsNightSupplies(self.house,home)
        if not s.hearthDeadline then
            local flinger=require("wicker_flingomatic").Plan(self.house,home,Survival.UseFuel)
            if not s.foodUrgent or flinger and (flinger.kind=="on" or flinger.kind=="fuel" and actor.components.hunger:GetPercent()>=Hunger.CRITICAL and flinger.target.components.fueled:GetPercent()<.12) then
                s.flingomatic=flinger
            end
        end
        if home then
            s.rationPlan=function(seconds,trip) return Rations.Plan(self.house,seconds,trip) end
            s.tripClimate=function(seconds,target) return Survival.TripClimate(self.house,home,seconds,target) end
        end
        s.retreat=not directedAlive and Retreat.Observe(self.house,s) or nil
        if not s.retreat then
            if s.need=="health" then s.treatment=require("wicker_medicine").Plan(self.house,s) end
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
                s.timber=require("wicker_timber").Observe(self.house)
                s.bookHarvest=BookHarvest.Observe(self.house,s)
                s.pendingBookHarvest=TheWorld.components.wicker_survivor.bookHarvest~=nil
                s.book=Books.Observe(self.house,s)
                s.dragonpie=Dragonpie.Observe(self.house,s)
            else
                self.house.bookSanityTarget=nil
            end
            s.need=Meals.NeedsFood(actor,self.house)
            s.sanityRecovery,s.sanityPassive=Survival.ObserveSanity(self.house,s)
            s.bulbExpedition=BulbExpedition.Observe(self.house,s)
            local travel=TheWorld.components.wicker_shard_travel
            s.orderedCaveTrip=not home and travel and travel.trip and travel.trip.orderId
            local meal=m:Record("self_meal")
            local shortage=s.need=="hunger" and meal and meal.wait and meal.wait.signal=="meal_shortage"
            local stranded=home and s.homeDistance>60 and s.need=="hunger" and actor.components.hunger:GetPercent()<Hunger.CRITICAL
            if not home or stranded or shortage and not m:MayInterrupt("self_meal",signature(nil,s,"meal_shortage",self.house))
                or home and s.need=="hunger" and s.foodUrgent and shortage then
                s.forageChecked=true
                if home and not s.exchange and ((s.counts.monstermeat or 0)>0 or (s.counts.cookedmonstermeat or 0)>0) then
                    s.exchange=Trade.FoodExchange(self.house,s)
                end
                s.forage=Survival.ObserveForage(self.house,s)
            elseif home and s.need=="hunger" and actor.components.hunger:GetPercent()<.5 and not s.danger and not s.hounds then
                s.forage=require("wicker_foraging").NearMeal(self.house,s)
            elseif home and s.need~="hunger" and self.house.fishedPond then
                s.forage=require("wicker_foraging").FishReserve(self.house,s)
            end
        end
        s.prepare,s.localExposure,s.preparation=Survival.PreparationReason(self.house,home)
        local temp=actor.components.temperature
        if s.localExposure and temp.overheattemp and temp.rate then
            s.thermalDeadline=TheWorld.state.issummer and (temp:GetCurrent()>=temp.overheattemp-10 and temp.rate>0
                or self.house.summerCooling and temp:GetCurrent()>temp.overheattemp-25)
                or self.house.rewarming and temp:GetCurrent()<16
        end
        s.holdNightLight=Survival.HoldNightLight(actor)
        s.holdShelter=Survival.HoldShelter(actor) or s.holdNightLight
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
    self.observation=s
    local now=snapshot(actor,home)
    s.lightSeconds=now.light
    if danger then s.emergencyBag=now.bag end
    now.threat=danger
    now.raid=raid and raid.reason
    now.hounds=s.hounds
    now.stock=s.counts
    now.twigs,now.feed=now.bag.twigs or 0,now.bag.beefalofeed or 0
    now.eggs,now.gold=now.bag.bird_egg or 0,now.bag.goldnugget or 0
    now.cowHunger=s.cow and s.cow.hunger
    now.feedPot=s.feedPotState
    if not danger and not raid then s.world=require("robot/world").Capture(self.house,s,now) end
    require("robot/atlas").Observe(self,s,now)
    return s,now
end

return Observation
