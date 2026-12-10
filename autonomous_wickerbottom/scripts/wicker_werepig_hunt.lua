local Hunt={}
local Combat=require("wicker_combat")
local Field=require("wicker_pig_field")
local Rations=require("wicker_rations")
local wanted={meat=true,pigskin=true}
local ignore={"INLIMBO","FX","playerghost"}
local function size(item) return item.components.stackable and item.components.stackable:StackSize() or 1 end
local function owner() return TheWorld.components.wicker_survivor end

-- Do not call GenerateLoot for a prediction; it rolls the world's RNG.
local function yields(pig)
    local loot=pig.components.lootdropper
    if not loot or loot.lootsetupfn then return end
    local fixed={meat=0,pigskin=0}
    for _,name in ipairs(loot.loot or {}) do if wanted[name] then fixed[name]=fixed[name]+1 end end
    local expected={meat=fixed.meat,pigskin=fixed.pigskin}
    local total=0
    local pool=loot:GetRandomLootTable()
    for _,row in pairs(pool or {}) do total=total+row.weight end
    if total>0 and (loot.numrandomloot or 0)>0 then
        local draws=loot.numrandomloot*math.min(1,loot:GetChance(loot.chancerandomloot or 1))
        for _,row in pairs(pool) do
            if wanted[row.prefab] then expected[row.prefab]=expected[row.prefab]+draws*row.weight/total end
        end
    end
    for _,row in pairs(loot.chanceloot or {}) do
        if wanted[row.prefab] then
            if row.chance>=1 then fixed[row.prefab]=fixed[row.prefab]+1 end
            expected[row.prefab]=expected[row.prefab]+math.min(1,loot:GetChance(row.chance))
        end
    end
    return fixed,expected
end

-- The stock transformation drops its follower leader. Preserve the positive
-- ownership evidence before that happens. Unknown pre-mod households are
-- protected as well, even when their pig wanders off the home screen.
local function persist(inst,key,restore)
    local save,load=inst.OnSave,inst.OnLoad
    inst.OnSave=function(v,data,...)
        data[key]=v[key]
        if save then return save(v,data,...) end
    end
    if restore then
        inst.OnLoad=function(v,data,...)
            if load then load(v,data,...) end
            restore(v,data and data[key],data)
        end
    end
end
function Hunt.TrackWorld(world)
    local before=world.OnPreLoad
    world.OnPreLoad=function(inst,data,...)
        inst._wickerRestoredMap=data~=nil
        if before then return before(inst,data,...) end
    end
end
function Hunt.TrackHut(v)
    v:ListenForEvent("onbuilt",function()
        v._wickerPigHut="player"
        local child=v.components.spawner and v.components.spawner.child
        if child then child._wickerPigCustody="protected" end
    end)
    local before=v.OnPreLoad
    v.OnPreLoad=function(hut,data,...)
        -- PopulateWorld applies existing map persistdata before loading its
        -- entities. Only a fresh worldgen hut is known to predate all players.
        hut._wickerPigHut=data and data._wickerPigHut or
            (not data and POPULATING and not TheWorld._wickerRestoredMap and "wild" or "unknown")
        if before then return before(hut,data,...) end
    end
    persist(v,"_wickerPigHut")
end
function Hunt.Protected(pig)
    local c=pig.components
    local home=c.homeseeker and c.homeseeker.home
    local f=c.follower
    return pig._wickerPigCustody=="protected" or f and (f:GetLeader() or f.cached_player_leader_userid)
        or home and home._wickerPigHut~="wild" or pig.franken or pig:HasAnyTag("guard","shadowthrall_parasite_hosted")
end

local function credit(kind)
    if type(kind)~="string" then return end
    local id,n=kind:match("^werepig_loot/(%d+)/(%d+)$")
    return tonumber(id),tonumber(n)
end
local function label(id,n) return "werepig_loot/"..id.."/"..n end

-- An automatic stack merge is attributable only if both operands belong to
-- the same confirmed kill. A mixed pile stays where it is.
function Hunt.RestoreClaim(state,item,kind)
    local id,n=credit(kind)
    local rows=state.fauna
    if not id or item.components.inventoryitem.owner or size(item)~=n then rows[item]=nil;return end
    local st=item.components.stackable
    if st and not st._wickerHuntReceiver then
        st._wickerHuntReceiver=true
        local put=st.Put
        st.Put=function(self,donor,...)
            local source,from=credit(rows[donor])
            local dest,before=credit(rows[item])
            local old=self:StackSize()
            local known=dest and dest==source and old==before and donor:IsValid() and size(donor)==from
            local function settle(...)
                if item:IsValid() and self:StackSize()>old then
                    local left=donor:IsValid() and size(donor) or 0
                    rows[item]=known and from-left==self:StackSize()-old and label(dest,self:StackSize()) or nil
                    if source and donor:IsValid() then rows[donor]=label(source,left) end
                end
                return ...
            end
            return settle(put(self,donor,...))
        end
    end
    item:ListenForEvent("onputininventory",function() rows[item]=nil end)
end
function Hunt.TrackPig(pig)
    pig._wickerPigCustody="wild"
    -- The prefab runs SetNormalPig before mod post-inits. Keep its current
    -- ordinary loot distribution for comparison if this animal transforms.
    local _,normal=yields(pig)
    pig._wickerOrdinaryYield=normal
    local onHome=pig.homeseeker_onsethome
    pig.homeseeker_onsethome=function(v,home,old)
        if home and home._wickerPigHut~="wild" then v._wickerPigCustody="protected" end
        if onHome then return onHome(v,home,old) end
    end
    pig:ListenForEvent("leaderchanged",function(_,data)
        local a,b=data and data.old,data and data.new
        local village=require("wicker_pig_village")
        if a and a:HasTag("player") and not village.OwnRecruit(pig,a)
            or b and b:HasTag("player") and not village.OwnRecruit(pig,b) then pig._wickerPigCustody="protected" end
    end)
    persist(pig,"_wickerPigCustody",function(v,value)
        if value=="protected" or not value and v:HasTag("werepig") then v._wickerPigCustody="protected" end
    end)
    local function confirm(killer)
        local h=pig._wickerHuntedBy
        if pig._wickerHuntKilled or not h or GetTime()>pig._wickerHuntUntil or killer~=h.actor or Hunt.Protected(pig) then return end
        local last=owner().huntResult
        pig._wickerHuntKilled=last and last.id+1 or 1
        local p=pig:GetPosition()
        owner().huntResult={id=pig._wickerHuntKilled,x=p.x,z=p.z,day=TheWorld.state.cycles,produced={},collected={}}
        if pig._wickerFeedingHouse==h then require("wicker_pig_village").Killed(pig,pig._wickerHuntKilled) end
        h.werepigHunt=nil
    end
    pig:ListenForEvent("death",function(_,data)
        confirm(data and data.afflicter)
    end)
    pig:ListenForEvent("loot_prefab_spawned",function(_,data)
        local item=data and data.loot
        -- SGwerepig drops loot on entering death. Health sets causeofdeath
        -- before dispatching death, independently of listener order.
        if pig.components.health:IsDead() then confirm(pig.components.health.causeofdeath) end
        if not pig._wickerHuntKilled or not item or not wanted[item.prefab] then return end
        local r=owner().huntResult
        if r and r.id==pig._wickerHuntKilled then r.produced[item.prefab]=(r.produced[item.prefab] or 0)+1 end
        if item:IsValid() and item.components.inventoryitem and not item.components.inventoryitem.owner and size(item)==1 then
            require("wicker_fauna_claims").Mark(owner(),item,label(pig._wickerHuntKilled,1))
        end
    end)
end

local function session(h,pig,context)
    local current=h.feedingHunt
    if not current or current.pig~=pig then
        if current then current.pig._wickerFeedingHouse=nil end
        current={pig=pig}
        h.feedingHunt=current
    end
    current.context=context
    pig._wickerFeedingHouse=h
    if h.wakeForDecision and not pig._wickerWatchesFeeding then
        pig._wickerWatchesFeeding=true
        pig:ListenForEvent("newstate",function(v,data)
            local house=v._wickerFeedingHouse
            if not house or not house.feedingHunt or house.feedingHunt.pig~=v or not house.actor:IsValid()
                or not house.actor:IsNear(v,24) then return end
            -- Allow the meal to settle at frame 20. The player swings on
            -- frame 8. The werepig's own lunge stops moving on frame 21.
            local name=data.statename
            local frames=name=="eat" and 13 or name=="attack" and 21
            if frames then
                v:DoTaskInTime(frames*FRAMES,function()
                    if house.feedingHunt and house.feedingHunt.pig==v and v.sg.currentstate.name==name then house.wakeForDecision() end
                end)
            elseif name=="howl" then house.wakeForDecision() end
        end)
    end
    return current
end

local function opening(pig,ctx,travel)
    local sg=pig.sg
    if not sg or not sg.currentstate then return end
    local state=sg.currentstate.name
    local remaining=pig.AnimState:GetCurrentAnimationLength()-pig.AnimState:GetCurrentAnimationTime()
    local windup=8*FRAMES
    if state=="eat" then
        -- Start early enough to strike before the animal becomes mobile, but
        -- do not interrupt the buffered EAT before it produces manure.
        if sg:GetTimeInState()+travel+windup>=20*FRAMES and remaining>=travel+windup+FRAMES then return state end
    elseif not ctx.hasBait() then
        if state=="attack" and sg:GetTimeInState()>=21*FRAMES and not sg:HasStateTag("jumping")
            and pig.components.combat:GetCooldown()>=travel+windup+.35 then return state end
        if state=="howl" and remaining>=travel+windup+.2 then return state end
    end
end

local function leg(h,point)
    local p=h.actor:GetPosition()
    if not TheWorld.Pathfinder:IsClear(p.x,0,p.z,point.x,0,point.z,{ignorewalls=false}) then return end
    local steps=math.max(1,math.ceil(p:Dist(point)))
    local map=TheWorld.Map
    for i=0,steps do
        local v=p+(point-p)*(i/steps)
        if not map:IsAboveGroundAtPoint(v:Get()) or not map:IsPassableAtPoint(v:Get()) or require("wicker_land_navigation").NearHole(map,v) then return end
    end
    return point
end

local function edge(h,pig,exit,radius)
    local p=pig:GetPosition()
    local axis=exit-p
    if axis:LengthSq()<radius*radius then return end
    return leg(h,p+axis:GetNormalized()*radius)
end

local function finishAllowed(h,pig,ctx,kit)
    if ctx.canFinish() then return true end
    local combat=h.actor.components.combat
    -- Native bonus damage callbacks and planar damage can change the last
    -- hit. Leave the animal alive until its remaining paid bait is eaten.
    return not combat.bonusdamagefn and not pig.components.health.deltamodifierfn and
        type(kit.weapon.components.weapon.damage)=="number" and kit.damage<pig.components.health.currenthealth
end

function Hunt.FeedingStrike(h,pig,ctx)
    if not pig or not pig:IsValid() or not pig:HasTag("werepig") or pig.components.health:IsDead() then return end
    local cached=h.feedingHunt
    local withdrawing=cached and cached.pig==pig and cached.withdraw
    if not withdrawing and not ctx.allowed() then return end
    local exit=ctx.exit()
    if not exit then return end
    local here=h.actor:GetPosition()
    local distance=math.sqrt(h.actor:GetDistanceSqToInst(pig))
    local radius=math.sqrt(pig.components.combat:CalcHitRangeSq(h.actor))+2.5
    if withdrawing then
        if here:DistSq(withdrawing.start)>=2^2 and distance>=radius-.75 then
            cached.withdraw=nil
            if ctx.onWithdraw then ctx.onWithdraw() end
        else
            local point=edge(h,pig,exit,math.max(radius,distance+2.5))
            if point then return {stage="withdraw",point=point} end
            return
        end
    end
    if not ctx.allowed() then return end
    local kit=Combat.FedKit(h,pig)
    if not kit then return end
    session(h,pig,ctx)
    local movingIn=pig.sg:HasStateTag("jumping")
    if not movingIn and not kit.equip and (not ctx.readyToStrike or ctx.readyToStrike())
        and not h.actor.components.combat:InCooldown() and finishAllowed(h,pig,ctx,kit) then
        local travel=math.max(0,distance-kit.reach+.1)/math.max(1,h.actor.components.locomotor:GetRunSpeed())
        local window=opening(pig,ctx,travel)
        if window and (distance>kit.reach or h.actor.components.combat:CanAttack(pig)) and leg(h,pig:GetPosition()) then
            return {stage="strike",weapon=kit.weapon,window=window}
        end
    end
    if distance<radius-.4 then
        local point=edge(h,pig,exit,radius+.6)
        if point then return {stage="dodge",point=point} end
    elseif kit.equip then return {stage="equip",item=kit.equip}
    elseif not movingIn and distance>radius+1.2 then
        local point=edge(h,pig,exit,radius)
        if point then return {stage="stage",point=point} end
    else return {stage="wait"} end
end

function Hunt.WorkFeedingStrike(h,pig,ctx)
    local p=Hunt.FeedingStrike(h,pig,ctx)
    if not p then
        if h.feedingHunt and h.feedingHunt.pig==pig and (not pig:IsValid() or not ctx.allowed()) then
            h.feedingHunt=nil
            pig._wickerFeedingHouse=nil
            h.huntWithdrawal={target=pig,untilTime=GetTime()+8}
        end
        return false
    end
    local actor=h.actor
    if p.stage=="wait" then return false,"waiting clear of the werepig for its next opening",.25,"combat_cooldown" end
    if p.point then
        local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,p.point)
        a.wickerStep=p.stage=="stage" and "APPROACH_FEEDING_WEREPIG" or "WITHDRAW_FROM_WEREPIG"
        a.validfn=function() return pig:IsValid() and (p.stage~="stage" or ctx.allowed()
            and not pig.sg:HasStateTag("jumping")) and leg(h,p.point)~=nil end
        h.submit(a)
        return true
    end
    if p.stage=="equip" then
        return h:inventoryAction(p.item,ACTIONS.EQUIP,function()
            local nextPlan=Hunt.FeedingStrike(h,pig,ctx)
            return nextPlan and nextPlan.item==p.item
        end)
    end
    local run=h.feedingHunt
    local a=BufferedAction(actor,pig,ACTIONS.ATTACK)
    a.wickerEffect=false
    a.wickerCombat={target=pig,weapon=p.weapon,hunting=true,onConfirmed=function(data)
        if ctx.onHit then ctx.onHit(data) end
        if pig.components.health:IsDead() then
            h.feedingHunt=nil
            pig._wickerFeedingHouse=nil
        else run.withdraw={start=actor:GetPosition()} end
    end}
    a.validfn=function()
        if h.feedingHunt~=run or run.withdraw or not ctx.allowed() or ctx.readyToStrike and not ctx.readyToStrike() or not pig:IsValid()
            or not pig.sg.currentstate or pig.sg.currentstate.name~=p.window then return false end
        local kit=Combat.FedKit(h,pig)
        if not kit or kit.equip or kit.weapon~=p.weapon or not finishAllowed(h,pig,ctx,kit) then return false end
        if p.window=="attack" and (pig.sg:HasStateTag("jumping") or pig.sg:GetTimeInState()<21*FRAMES) then return false end
        return p.window=="eat" or not ctx.hasBait()
    end
    pig._wickerHuntedBy,pig._wickerHuntUntil=h,GetTime()+3
    h.submit(a)
    return true
end

local function demand(h,counts)
    local skin=math.max(h:reserved("pigskin"),h:target("pigskin",0))-(counts.pigskin or 0)
    local requested=h:target("meat",nil)
    local meat=math.max(h:reserved("meat"),requested or 0)-(counts.meat or 0)
    -- When the kitchen needs meals, prefer an existing usable meat ingredient.
    if not requested and meat<=0 and (counts.preparedfood or 0)<h:target("preparedfood",2) then
        local kitchen,pending=false,0
        for _,v in ipairs(h.nearby or {}) do
            if v:IsValid() and v.components.stewer and not v:HasAnyTag("burnt","fire") then
                kitchen=true
                pending=pending+require("wicker_meals").PendingServings(h,v)
            end
        end
        if kitchen and pending+(counts.preparedfood or 0)<h:target("preparedfood",2) then
            meat=1
            local ingredients=require("cooking").ingredients
            for name,n in pairs(counts) do
                local row=ingredients[name]
                if row and row.tags and (row.tags.meat or 0)>0 and n>h:reserved(name) then meat=0;break end
            end
        end
    end
    return meat,skin
end

local function eligible(h,s,pig,exit,manure,counts)
    if not pig or not pig:IsValid() or pig.prefab~="pigman" or not pig:HasTag("werepig")
        or not pig.components.werebeast:IsInWereState() or Hunt.Protected(pig) or pig==h.manurePig
        or pig.components.health:IsDead() or pig:HasAnyTag("fire","burning") then return end
    local target=pig.components.combat.target
    if target and target~=h.actor or not h.actor:IsNear(pig,16) then return end
    local pack=TheWorld.components.hounded
    local c=h.actor.components
    local moon=TheWorld.state.isnight and TheWorld.state.isfullmoon and not TheWorld:HasTag("cave")
    if not s.home or s.need or s.retreat or s.full or not (TheWorld.state.isday or moon) or
        c.temperature:IsFreezing() or c.temperature:IsOverheating() or c.health.takingfiredamage or
        pack and (pack:GetWarning() or pack:GetAttacking()) or h.actor.components.health:GetPercentWithPenalty()<.8 then return end
    local at=pig:GetPosition()
    if at:DistSq(s.home)<44^2 or at:DistSq(s.home)>72^2 then return end
    local meat,skin=demand(h,counts)
    if meat<=0 and skin<=0 or manure>0 then return end
    local escape=exit(h,pig)
    if not escape or Field.Unsafe(h,s,pig,function() return escape end) then return end
    if moon and (not h.actor:IsInLight() or TheSim:GetLightAtPoint(at.x,0,at.z,.09)<.09 or
        TheSim:GetLightAtPoint(escape.x,0,escape.z,.09)<.09) then return end
    local fixed=yields(pig)
    if not fixed then return end
    meat,skin=math.max(0,meat),math.max(0,skin)
    local useful=math.min(meat,fixed.meat)+math.min(skin,fixed.pigskin)
    if useful==0 then return end
    local normal=pig._wickerOrdinaryYield
    local extra=normal and math.max(0,useful-math.min(meat,normal.meat)-math.min(skin,normal.pigskin)) or 0
    -- A feeding werepig may still be producing manure after stocks changed.
    for _,v in ipairs(TheSim:FindEntities(at.x,0,at.z,9,{"_inventoryitem"},ignore)) do
        if not v.components.inventoryitem.owner and v.components.edible and v.components.edible.foodtype==FOODTYPE.VEGGIE
            and pig.components.eater:CanEat(v) then return end
    end
    local seconds=16+(h.actor:GetPosition():Dist(at)+at:Dist(s.home))*1.5/math.max(1,s.speed)
    local clock=TheWorld.net and TheWorld.net.components.clock
    if not clock or clock:GetTimeUntilPhase(moon and "day" or "dusk")<=seconds or Rations.Plan(h,seconds).kind~="ready" then return end
    return useful+extra,seconds
end

function Hunt.Observe(h,s,area,exit,safe)
    for item,kind in pairs(owner().fauna or {}) do
        local id,n=credit(kind)
        if id and item:IsValid() and not item:IsInLimbo() and not item.components.inventoryitem.owner and size(item)==n
            and h:available(item) and h.actor:IsNear(item,24) and not safe(item:GetPosition(),h.actor)
            and h.actor.components.inventory:CanAcceptCount(item,1)>0 then
            return {kind="werepig_loot",receipt=id,entity=item,item=item.prefab,urgency=72,seconds=2,reason="collect confirmed werepig drop"}
        end
    end
    if s.manureGap>0 or s.need or s.retreat or s.full then return end
    local best
    for _,pig in ipairs(area) do
        if pig.prefab=="pigman" and pig:IsValid() and pig:HasTag("werepig") and h:available(pig) then
            local useful,seconds=eligible(h,s,pig,exit,s.manureGap,s.counts)
            if useful and Combat.Plan(h,pig,true) then
                local distance=h.actor:GetDistanceSqToInst(pig)
                if not best or distance<best.d then best={kind="werepig_hunt",entity=pig,urgency=45+useful,seconds=8,
                    roundTrip=seconds,d=distance,reason="needed meat or pigskin from an isolated wild werepig"} end
            end
        end
    end
    return best
end

function Hunt.Work(h,s,p,exit,gap,danger)
    local v=p.entity
    if p.kind=="werepig_loot" then
        local state=owner()
        local function valid()
            local id,n=credit(state.fauna and state.fauna[v])
            return id==p.receipt and v:IsValid() and n==size(v)
            and not v.components.inventoryitem.owner and not danger(v:GetPosition(),h.actor) end
        if not valid() then return false end
        local name=v.prefab
        return h:pickup(v,valid,function(n)
            local r=state.huntResult
            if r and r.id==p.receipt then r.collected[name]=(r.collected[name] or 0)+n end
        end,"COLLECT_WEREPIG_LOOT")
    end
    local untilTime,lastCheck,allowed=GetTime()+12,-math.huge,false
    local function guard()
        if GetTime()>untilTime or not v:IsValid() or Hunt.Protected(v) or not v:HasTag("werepig")
            or require("wicker_meals").NeedsFood(h.actor) then return false end
        if GetTime()-lastCheck>=.5 then
            lastCheck=GetTime()
            local counts=h:counts()
            local current=h.currentHome and h.currentHome() or s.home
            allowed=current and current:DistSq(s.home)<1 and eligible(h,s,v,exit,gap(h,counts),counts)~=nil
        end
        return allowed
    end
    if not guard() then return false end
    h.werepigHunt={pig=v,guard=guard}
    return Combat.Work(h,v,guard)
end
return Hunt
