-- One server-owned choice per incoming wave. Never turn a temporary escort
-- into a saved Guide order, or interpret a crafting chat answer as a vote.
local Response={}
Response.DRAW_REACH=9
-- The crystal Deerclops beams 11 out from where it stands. On the way round it
-- she stays that much outside the yard, unless she is nearer already (SV1).
Response.BEAM_SPARE=14

local function lightInHand(a)
    local dark=require("wicker_dark")
    -- The campfire she stands at does not light the walk to the giant.
    return TheWorld.state.isnight and not dark.Moonlit(a) and dark.WornLightSeconds(a,EQUIPSLOTS.HANDS)<=0
end
local namespace="wicker_raid_response"
local choices={"solo","follow","chores"}
local serial=0
local giants={"deerclops","bearger"}

local function human(s,p)
    return p~=s.actor and p.userid and p.userid~="" and not p:HasTag("wicker_autonomous_survivor")
        and require("wicker_combat_assist").Usable(p)
end

local function settle(s,q,choice,p)
    q.choice=choice
    q.user=p and p.userid
    for _,who in ipairs(AllPlayers or {}) do
        if q.sent[who] and who:IsValid() then s._raidDialog(who,q.id,q.kind,false) end
    end
    print("[Wickerbot] RAID_RESPONSE",q.kind,choice or "ended")
    local brain=s.actor and s.actor._wickerBrain
    if brain and choice then brain:WakeForDecision() end
end

function Response.Reply(s,p,id,index)
    if not s or not p or not p:IsValid() or type(index)~="number" or not choices[index] then return end
    for _,q in pairs(s._raidQuestions or {}) do
        if q.id==id and not q.choice and q.sent[p] and q.actor==s.actor and human(s,p) then
            settle(s,q,choices[index],p)
            return true
        end
    end
end

local function question(s,kind,active)
    local list=s._raidQuestions
    local q=list and list[kind]
    if q and (not active or s.actor~=q.actor) then
        list[kind]=nil
        if q.cancel then
            q.actor:RemoveEventCallback("onremove",q.cancel)
            q.actor:RemoveEventCallback("death",q.cancel)
        end
        if not q.choice then settle(s,q) end
        q=nil
    end
    if not active then return end
    if not q then
        serial=serial+1
        q={kind=kind,id=serial,actor=s.actor,sent={}}
        s._raidQuestions=list or {}
        s._raidQuestions[kind]=q
        if q.actor.ListenForEvent then
            q.cancel=function()
                if s._raidQuestions[kind]==q then question(s,kind,false) end
            end
            q.actor:ListenForEvent("onremove",q.cancel)
            q.actor:ListenForEvent("death",q.cancel)
        end
    end
    if not q.choice then
        if require("wicker_craft_permission").Development(s) then
            settle(s,q,"solo")
        else
            for _,p in ipairs(AllPlayers or {}) do
                if not q.sent[p] and human(s,p) then
                    q.sent[p]=true
                    s._raidDialog(p,q.id,kind,true)
                end
            end
        end
    end
    return q
end

local function pack()
    local h=TheWorld.components.hounded
    return h and (h:GetWarning() or h:GetAttacking())
end

function Response.Hounds(s)
    return s and s._raidQuestions and s._raidQuestions.hound
end

function Response.IgnoreHound(s)
    local q=Response.Hounds(s)
    return q and q.choice=="chores"
end

function Response.Wave()
    local q=Response.Hounds(TheWorld.components.wicker_survivor)
    if q then return q.choice=="solo" or q.choice=="follow" end
    return pack()
end

-- GetAttacking() ends at the last spawn. The hounds can still be
-- traveling to their vanilla targets when the next timer starts.
local function arriving(s)
    local q=Response.Hounds(s)
    if not q or not TheSim then return end
    local player=q.user and require("wicker_combat_assist").Player(q.user)
    q.arrivals=q.arrivals or {}
    local function inbound(who)
        local p=who:GetPosition()
        local watch=q.arrivals[who] or {}
        q.arrivals[who]=watch
        local active=false
        -- Observe the whole pack, so the last stationary member does not
        -- get a fresh grace period each time another one leaves.
        for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,PLAYER_CAMERA_SEE_DISTANCE*2,{"hound"},{"INLIMBO","pet_hound"})) do
            local c=v.components
            if c.combat and c.combat.target==who and c.health and not c.health:IsDead() then
                local d=math.sqrt(p:DistSq(v:GetPosition()))
                local hit=math.max(c.combat.lastdoattacktime or -math.huge,
                    c.combat.lastwasattackedbytargettime or -math.huge,
                    v==who._wickerLastAttacker and who._wickerHitTime or -math.huge)
                if require("wicker_pursuit").Progress(who,v,watch,d,GetTime(),hit) then active=true end
            end
        end
        return active
    end
    local defending=inbound(s.actor)
    return player and human(s,player) and inbound(player) or defending
end

function Response.Observe(s,raid,threat)
    if not s or not s._raidDialog then return raid end
    if not raid and not s._raidQuestions and not pack() then return end
    local q
    -- A distant wild animal encountered on a supply trip is not an incoming raid.
    local incoming=raid and (raid.deadline or raid.home and raid.boss and
        -- A returning giant seen by the home scan must not trigger a
        -- retreat while the response waits for a smaller radius.
        (raid.approachingHome or raid.boss:GetPosition():Dist(raid.home)<=
            (raid.kind=="deerclops" and require("wicker_raid").INBOUND or require("wicker_raid").HOME_SIGHT)) or
        raid.boss and raid.boss.components.combat and raid.boss.components.combat.target==s.actor or
        s._raidQuestions and s._raidQuestions[raid.kind])
    for _,kind in ipairs(giants) do
        local event=question(s,kind,raid and raid.kind==kind and (incoming or raid.warning))
        if event then q=event end
    end
    -- The native spawner may finish before the last hound reaches us.
    local dogs=question(s,"hound",not (TheWorld.HasTag and TheWorld:HasTag("cave"))
        and (pack() or Response.Hounds(s) and threat and threat:HasTag("hound") or arriving(s)))
    if q then
        q.warning=raid.warning
        if raid.boss and (raid.kind=="deerclops" or raid.kind=="bearger") and raid.boss~=q.foe then
            q.foe,q.rally,q.holding,q.pickupChecked,q.routeChecked,q.firePoint=raid.boss,nil,nil,nil,nil,nil
        end
        raid.choice,raid.event=q.choice,q.id
        raid.recoverHeat=q.recoverHeat
        raid.site=q.site
        if not q.choice then return nil end
        if q.choice=="chores" then
            return nil,threat and threat.prefab==q.kind
        end
    end
    return raid,dogs and dogs.choice=="chores" and threat and threat:HasTag("hound")
end

function Response.FireAllowed(s)
    local q=s._raidQuestions and s._raidQuestions.deerclops
    local raid=s.retreat and s.retreat.raid
    return q and q.actor==s.actor and q.warning and (q.choice=="solo" or q.choice=="follow")
        and raid and raid.kind==q.kind and raid.warnUntil
        and (TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME<=raid.warnUntil
end

local function current(s,plan)
    local q=s._raidQuestions and s._raidQuestions[plan.kind]
    return q and q.id==plan.event and q.choice==plan.choice and q.actor==s.actor
        and not (s.moveOrder or s.playerOrder or s.follow or s.standby)
end

function Response.Leader(s,plan)
    if not current(s,plan) or plan.choice~="follow" then return end
    local q=s._raidQuestions[plan.kind]
    local best,dist
    for _,p in ipairs(AllPlayers or {}) do
        if human(s,p) and not p:GetCurrentPlatform() then
            if p.userid==q.user then return p end
            local d=s.actor:GetDistanceSqToInst(p)
            if not best or d<dist then best,dist=p,d end
        end
    end
    if best then q.user=best.userid end
    return best
end

function Response.Join(h,plan)
    local s=TheWorld.components.wicker_survivor
    local player=Response.Leader(s,plan)
    if not player then return false,"no available player for this raid",1,"retreat" end
    local function valid(v)
        return Response.Leader(s,plan)==player and (not v or v.prefab==plan.kind
            or plan.kind=="hound" and v:HasTag("hound"))
    end
    return require("wicker_player_orders").Follow(h,player,valid)
end

-- A berry in storage does not illuminate the road. Only count a live
-- native spell while the light watcher also sees the player in light.
function Response.Glow(a)
    return require("wicker_equipped_light").Glow(a)
end

local function unlitTrip(a)
    return not TheWorld.state.isday and not require("wicker_dark").BrightNightForecast()
        and not require("wicker_equipped_light").Active(a) and not Response.Glow(a)
end

local function edible(h,item)
    local a=h.actor
    local c=item.components
    local mind=a.components.sanity
    return c.edible and h:reserved(item.prefab)==0 and (not c.perishable or not c.perishable:IsSpoiled())
        and a.components.eater:CanEat(item) and mind.current+c.edible:GetSanity(a)>
            mind:GetMaxWithPenalty()*TUNING.SANITY_BECOME_SANE_THRESH
end

function Response.Illuminate(h,plan)
    local a=h.actor
    if plan.kind~="deerclops" or plan.choice~="solo" or a.wormlight or not unlitTrip(a) then return false end
    local item=h:held("wormlight")
    if not item then return false end
    local function valid()
        return current(TheWorld.components.wicker_survivor,plan) and not a.wormlight and unlitTrip(a) and edible(h,item)
    end
    return valid() and h:inventoryAction(item,ACTIONS.EAT,valid,"RAID_GLOW")
end

-- Apply the duel's actual damage and wear test before committing to
-- a walk. Tools with incidental attack damage are not a raid loadout.
local function raidBlade(h,item,v)
    return item.components.weapon and not item.components.tool and require("wicker_combat_gear").BossWeapon(h.actor,item,v,true)
        and item.components.weapon.damage>(TUNING.CANE_DAMAGE or TUNING.UNARMED_DAMAGE)
end
-- What the other blades she carries still have in them. Counted one at a time,
-- a half-worn dark sword and a lance were no weapon at all: she watched the
-- Deerclops from 40 off for two minutes of daylight, 100 from home, went in
-- cold, and it broke two iceboxes, the birdcage and a furnace (SV1).
local function otherBlows(h,item,v,near)
    local gear=require("wicker_combat_gear")
    local sum,seen=0,{}
    local function add(other)
        if other==item or seen[other] or not other.components.equippable or not raidBlade(h,other,v)
            or not gear.CanSpend(h,other,v) then return end
        seen[other]=true
        local damage=other.components.weapon.damage
        local uses=gear.WearLeft(h.actor,other)
        if type(damage)=="number" and damage>0 and uses>0 then
            sum=sum+uses*damage*(h.actor.components.combat.damagemultiplier or 1)
        end
    end
    for _,worn in pairs(h.actor.components.inventory.equipslots or {}) do add(worn) end
    h:eachStock(function(other,held) if held or near and near(other) then add(other) end end)
    if near then
        local p=h.actor:GetPosition()
        for _,other in ipairs(TheSim:FindEntities(p.x,0,p.z,40,{"weapon","_inventoryitem"},{"INLIMBO","fire"})) do
            if near(other) and (not h.available or h:available(other)) then add(other) end
        end
    end
    return sum
end
local function raidWeapon(h,item,v,other,near)
    if not raidBlade(h,item,v) then return end
    local health=v and v.components.health
    local required=not other and (health and health.currenthealth or TUNING.DEERCLOPS_HEALTH) or nil
    if required then required=math.max(1,required-otherBlows(h,item,v,near)) end
    return require("wicker_combat_gear").HuntWeapon(h,item,required)
end

local function lasting(h,v)
    local gear=require("wicker_combat_gear")
    local items={}
    for _,item in ipairs(gear.Items(h,true,v)) do
        if raidWeapon(h,item,v) then items[#items+1]=item end
    end
    -- raidWeapon has already checked that together they last the fight.
    return gear.Weapon(h.actor,v,items,true,true,true,1,math.huge,false)
end

-- One worn spear, short of the whole 4000, counted as no weapon. Whole and at 44
-- degrees she stood thirty steps from the Deerclops all morning; it came for her
-- at noon when she was down to 30, and she had to break off with half its health
-- to go. That evening it was in the yard (SV1). What it has lost it does not get
-- back: by day a blade good for half of what is left is enough to begin with.
Response.BEGIN=.5
local function weapon(h,v)
    local pick=lasting(h,v)
    if pick~=nil or not v or v.prefab~="deerclops" or TheWorld.state.isnight or not v.components.health
        or otherBlows(h,nil,v)<Response.BEGIN*(v.components.health.currenthealth or TUNING.DEERCLOPS_HEALTH or 0) then return pick end
    local gear=require("wicker_combat_gear")
    local items={}
    for _,item in ipairs(gear.Items(h,true,v)) do
        if raidBlade(h,item,v) and gear.CanSpend(h,item,v) then items[#items+1]=item end
    end
    return gear.Weapon(h.actor,v,items,true,true,true,1,math.huge,false)
end

-- Worn blades that came to its 4000 health on paper ran out with 1314 to go:
-- some blows miss. She froze leading it about and it followed her home (SV1).
Response.SPARE=1.5
function Response.Armed(h,v,spare)
    if lasting(h,v)==nil then return false end
    local health=v and v.components.health
    return not spare or not health or otherBlows(h,nil,v)>=spare*(health.currenthealth or TUNING.DEERCLOPS_HEALTH or 0)
end

-- A slot for a blade that lies in the yard, when every one is taken.
function Response.ArmsRoom(h,home,v,due)
    local inv=h.actor.components.inventory
    local range=require("wicker_home_range").StorageRadius
    if not inv.IsFull or not inv:IsFull() or h.actor:GetPosition():Dist(home)>range then return end
    local waiting
    local function look(item)
        waiting=waiting or raidBlade(h,item,v) and item:GetPosition():Dist(home)<=range
            and (not h.available or h:available(item)) and item or nil
    end
    h:eachStock(function(item,held) if not held then look(item) end end)
    -- The spares lie on the ground round the hearth more often than in a chest.
    for _,item in ipairs(TheSim:FindEntities(home.x,0,home.z,range,{"weapon","_inventoryitem"},{"INLIMBO","fire"})) do look(item) end
    if not waiting then return end
    return function() return require("wicker_storage").ShedGear(h,due,"a weapon against the giant",1,true) end
end

-- The same need spans picking up equipment and sorting inventory.
function Response.Packing(h)
    local world=TheWorld
    local timer=world.components and world.components.worldsettingstimer
    local s=world.components and world.components.wicker_survivor
    if not s or s.actor~=h.actor or s.playerOrder or s.moveOrder or s.follow or s.standby or s.commitment then return false end
    local q=s._raidQuestions and s._raidQuestions.deerclops
    if q then return q.actor==h.actor and q.choice=="solo" end
    if not timer or not world.state.iswinter or s.retreat and s.retreat.raid
        or timer:IsPaused("deerclops_timetoattack") then return false end
    local left=timer:GetTimeLeft("deerclops_timetoattack")
    return left and left<=TUNING.TOTAL_DAY_TIME and left>FRAMES
end

-- The last half day before it is due.
function Response.Eve()
    local timer=TheWorld.components and TheWorld.components.worldsettingstimer
    if not timer or not timer.IsPaused or not TheWorld.state.iswinter or timer:IsPaused("deerclops_timetoattack") then return false end
    local left=timer:GetTimeLeft("deerclops_timetoattack")
    return left~=nil and left<=TUNING.TOTAL_DAY_TIME/2 and left>FRAMES
end

-- The two seasons of the giants. A Bearger came to a worn-out dark sword: 185
-- of her 210 blows were a pickaxe, a hoe and a shovel, five minutes of it, and
-- what rose from the corpse met a watering can. In the chests lay 101 fuel and
-- 97 living logs (SV1). The trials that beat both giants unhurt carried two
-- real weapons and armor for head and body; so does she, all year, and again
-- after each fight.
Response.STRONG,Response.SECOND=2500,1500
Response.SHADE=4500 -- a Brightshade and its vines take most of a dark sword
local BLADE=50
-- She may be out at the lances when the rule is asked again.
local function nearArms(h,home)
    return h.actor:GetPosition():Dist(home)<=(TheWorld.state.isday and require("wicker_village_gear").ARMS_WALK or require("wicker_home_range").StorageRadius)
end
function Response.Arsenal(h,home)
    local gear,kit=require("wicker_village_gear"),require("wicker_combat_gear")
    local function shade() return require("wicker_brightshade").Present() and require("wicker_combat_brightshade").Unarmed(h,home) end
    local function due()
        local w=TheWorld.state
        local o=TheWorld.components and TheWorld.components.wicker_survivor
        local q=o and o._raidQuestions and o._raidQuestions.deerclops
        if o and (o.playerOrder or o.moveOrder or o.follow or o.standby or o.commitment) or q and q.choice~="solo" then return false end
        -- Not only before the winter: two moose in one spring took the last
        -- blade, and a summer's fire hounds met her without a suit (SV1).
        return home and not w.isnight and not TheWorld:HasTag("cave")
            and not h.actor.components.combat.target and nearArms(h,home)
    end
    if GetTime()<(h.arsenalRest or 0) or not due() then return end
    local function blade(_,item,left)
        if item.components.tool or not kit.BossWeapon(h.actor,item,nil,true) then return end
        return kit.HuntWeapon(h,item,left)
    end
    local function strong(_,item)
        local damage=blade(h,item,Response.STRONG)
        return damage and damage>=BLADE and damage or nil
    end
    local function main()
        local best,most
        h:eachStock(function(item,held)
            local n=held and strong(h,item)
            if n and (not most or n>most) then best,most=item,n end
        end)
        local hand=h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
        return best or hand and strong(h,hand) and hand
    end
    local function second(_,item)
        local n=item~=main() and blade(h,item,Response.SECOND)
        return n and n>=(TUNING.SPEAR_DAMAGE or 34) and n or nil
    end
    local function helm(_,item)
        local eq=item.components.equippable
        return eq and eq.equipslot==EQUIPSLOTS.HEAD and gear.Coat(h,item) or nil
    end
    local function suit(_,item)
        local eq=item.components.equippable
        return eq and eq.equipslot==EQUIPSLOTS.BODY and gear.Coat(h,item) or nil
    end
    -- What sets a crystal Deerclops's eye ice alight: a torch blow does it,
    -- and grass and twigs are cheaper than a fire staff's red gem.
    local function lighter(_,item)
        local f=item.prefab=="torch" and item.components.fueled
        if f then return f.currentfuel>=require("wicker_corpse_fire").TORCH and f.currentfuel or nil end
        return kit.Igniter(item) and item.components.finiteuses:GetUses() or nil
    end
    local skins=require("wicker_rain_kit").Spares(h,"pigskin",1)
    local corpses=require("wicker_corpse_fire").Kit()
    local rift=corpses and true or false
    local function lasting(_,item)
        local damage=blade(h,item,Response.SHADE)
        return damage and damage>=BLADE and damage or nil
    end
    local first=shade()
    local ham=skins and {"hambat","nightsword"} or {"nightsword"}
    -- Three grew in one yard: 3000 health and three sets of vines. Whatever is
    -- not yet in her pack counts, until what she carries is enough.
    local function another(_,item)
        if item.components.inventoryitem:GetGrandOwner()==h.actor then return end
        return blade(h,item,Response.SECOND)
    end
    for _,want in ipairs(first and {{lasting,ham},{another,ham},{another,{"spear"}}} or {
        {strong,skins and {"nightsword","hambat"} or {"nightsword"}},
        -- What rises from a Bearger under an open rift has 8000 health.
        rift and {function(_,item) return item~=main() and strong(h,item) or nil end,skins and {"nightsword","hambat"} or {"nightsword"}}
            or {second,{"spear"}},
        {suit,{"armorwood","armorgrass"}},
        {gear.SpareSuit,{"armorwood","armorgrass"}},
        {helm,skins and {"footballhat"} or {}},
        rift and TheWorld.state.iswinter and {lighter,{"torch"}} or nil,
    }) do
        local step,run=gear.RaidStock(h,due,want[1],true,nil,true,home,want[2])
        -- Two materials and one free slot: the sword was never made (SV1).
        -- Nor with 26 nightmare fuel, 68 living logs and a full pack: she met the
        -- winter's Deerclops with 34 blows, and it had the kitchen (SV1).
        local function room()
            -- A slot for each part still in the chests, and one to spare.
            local recipe,slots=GetValidRecipe and GetValidRecipe(step and step.name or want[2][1]),1
            local parts={nightmarefuel=true,livinglog=true,pigskin=true,rope=true,flint=true}
            for _,i in ipairs(recipe and recipe.ingredients or {}) do
                parts[i.type]=true
                if not h.actor.components.inventory:Has(i.type,i.amount) then slots=slots+1 end
            end
            return require("wicker_storage").ShedGear(h,due,first and "a Brightshade" or "weapons to be made",math.min(3,slots),not first and parts)
        end
        if step and step.kind=="craft" then return step,function() return room() or run() end end
        if not step and #want[2]>0 and h.actor.components.inventory.IsFull and h.actor.components.inventory:IsFull() then
            local have
            h:eachStock(function(item,held) if held and not have and want[1](h,item) then have=true end end)
            for _,item in pairs(h.actor.components.inventory.equipslots or {}) do have=have or want[1](h,item) end
            for _,name in ipairs(have and {} or want[2]) do
                if require("wicker_knowledge").Plan(h,name,false,true) then return {name="room"},room end
            end
        end
        if step then return step,run end
    end
    h.arsenalRest=GetTime()+10
end

-- A winter day is 150 s long. Fruit flies wore out the new spear in it, and by
-- dusk, with four minutes left and flint in the chest, she no longer looked: the
-- Deerclops met a spear with a few blows in it (E05). Dusk counts too.
-- Prepare before night against a running world timer. This grants no
-- authority to start a fight or to override the player's wave choice.
function Response.Provision(h,home)
    local function due()
        local s=TheWorld.components and TheWorld.components.wicker_survivor
        return home and not TheWorld.state.isnight and Response.Packing(h)
            and not (s._raidQuestions and s._raidQuestions.deerclops) and nearArms(h,home)
    end
    if due() then
        local gear=require("wicker_village_gear")
        -- With 12 nightmare fuel and 248 living logs at home and no rope, the
        -- eve of the raid knew only the spear. She met it with a lance of 17
        -- blows, then a watering can, all day, and starved (SV1).
        local blades=require("wicker_rain_kit").Spares(h,"pigskin",1) and {"nightsword","hambat","spear"} or {"nightsword","spear"}
        local step,run=gear.RaidStock(h,due,raidWeapon,false,
            TUNING.DEERCLOPS_DAMAGE*TUNING.DEERCLOPS_DAMAGE_PLAYER_PERCENT,true,home,blades)
        if step then return step,run end
        -- Her only suit wore out with 260 of its 4000 health left, and the
        -- next two blows killed her (E05). Eight logs and two ropes, or
        -- grass where no tree stands.
        return gear.RaidStock(h,due,gear.SpareSuit,true,nil,true,home,{"armorwood","armorgrass"})
    end
    -- 64 is that fight's own reach and garden: most days there is no bulb.
    if home and TheWorld.state.isday and #TheSim:FindEntities(home.x,0,home.z,64,{"lureplant"},{"INLIMBO"})>0 then
        local step,run=require("wicker_combat_lureplant").Provision(h,home)
        if step then return step,run end
    end
    local step,run=Response.Arsenal(h,home)
    if step then return step,run end
    return Response.Sidearm(h,home)
end

-- A pack with a warglet kept her fighting three minutes. Her one grass suit
-- wore out halfway, with 86 grass in the chest, and the rest of the bites took
-- 64 health (SV1). Told of the hounds, she packs a second suit.
function Response.WaveSuit(h,home,warned)
    local gear=require("wicker_village_gear")
    local function due()
        return warned() and not TheWorld.state.isnight
            and h.actor:GetPosition():Dist(home)<=require("wicker_home_range").StorageRadius
    end
    local step,run=gear.RaidStock(h,due,gear.SpareSuit,true,nil,true,home,{"armorwood","armorgrass"})
    if step then return step,run end
    -- A grass suit stops some thirteen bites. A warglet, four hounds and the
    -- shadows that came with them wore out two, and she died in the second (SV1).
    step,run=gear.RaidStock(h,due,function(house,item) return gear.SpareSuit(house,item,2) end,true,nil,true,home,{"armorgrass","armorwood"})
    if step then return step,run end
    if not due() then return end
    return {name="dose"},function() return due() and require("wicker_medicine").PackForRaid(h,{warning=true,wave=due}) end
end

function Response.Sidearm(h,home)
    -- Below half her sanity the shadows can come at any hour. A terrorbeak
    -- killed her with one use left on her sword and a spike in the chest.
    local gear=require("wicker_village_gear")
    local function unarmed()
        return home and not TheWorld.state.isnight and h.actor:GetPosition():Dist(home)<=require("wicker_home_range").StorageRadius
    end
    local mind=h.actor.components.sanity
    if mind and mind.GetPercent and unarmed() then
        -- Sane, she still met three hounds with a farm hoe, beside flint and
        -- twigs for a hundred spears (E05). The dark sword costs sanity to
        -- hold, so it is made only once the shadows are the danger.
        local haunted=mind:GetPercent()<.5
        local step,run=gear.RaidStock(h,unarmed,gear.Sidearm,true,nil,true,home,
            haunted and {"nightsword","spear","goldenaxe"} or {"spear","goldenaxe"})
        if step then return step,run end
        -- Bare, a hound costs her 20 and a warglet 40 a bite.
        return gear.RaidStock(h,unarmed,gear.Coat,true,nil,true,home,{"armorgrass","armorwood"})
    end
end

-- Gathering is optional. The live target can change between selecting
-- a box or plant and reaching it. A structure under attack also needs us.
function Response.SupplyWindow(h,plan)
    local v=plan.boss
    return current(TheWorld.components.wicker_survivor,plan)
        and (not v or v:IsValid() and v.components.combat and not v.components.combat.target
            and not (v.bufferedaction and v.bufferedaction.action==ACTIONS.HAMMER)
            and not h.actor:IsNear(v,require("wicker_pursuit").range))
end

-- A warning can begin in the middle of a job. Withdraw existing kit
-- only while still in camp and with time left for the actual exit.
local NIGHT_LOGS=6 -- two for the fire, four of 90 s to feed it
function Response.Prepare(h,plan)
    local s=TheWorld.components.wicker_survivor
    if plan.choice~="solo" or not plan.home or not current(s,plan) then return false end
    local actor=h.actor
    -- A reload can start after the warning with no weapon. Only use
    -- accessible stores while the attacker is detached and still far.
    local function detached()
        local v=plan.boss
        return plan.kind=="deerclops" and require("wicker_raid").Detached(v)
            and not actor:IsNear(v,require("wicker_pursuit").range)
    end
    if not plan.warning and not detached() then return false end
    local range=require("wicker_home_range").StorageRadius
    local function enoughTime()
        local state=TheWorld.state
        local distance=actor:GetPosition():Dist(plan.home)
        if distance>range or not current(s,plan) then return false end
        local now=(state.cycles+state.time)*TUNING.TOTAL_DAY_TIME
        if plan.leaveBy and now>=plan.leaveBy then return false end
        local left=plan.deadline-now
        -- A paid fire still needs a lit walk and the native build. Let
        -- the shorter deadline end optional packing, including a pending
        -- withdrawal. A light that reaches dawn imposes no extra limit.
        if state.isnight and plan.kind=="deerclops" and actor.components.builder:IsBuildBuffered("campfire") then
            local _,night=require("wicker_survival").NightWindow(actor)
            local light=math.max(require("wicker_dark").WornLightSeconds(actor),Response.Glow(actor) or 0)
            if light>0 and light<night then left=math.min(left,light-2) end
        end
        return left*actor.components.locomotor:GetRunSpeed()>require("wicker_raid").StagingDistance(plan.center or plan.home)+36+distance
    end
    local q=s._raidQuestions[plan.kind]
    -- A warning budgets an entire loadout. With a live giant and no
    -- weapon, go straight to an accessible weapon instead of oscillating
    -- between the fire and an arbitrary point on the storage perimeter.
    if not plan.warning then
        if q.rally then return false end
        local raid=require("wicker_raid")
        local gear=require("wicker_village_gear")
        local function accessible(item)
            local source=item.components.inventoryitem.owner or item
            local to=source:GetPosition()
            return raid.AllowsApproach(plan,actor:GetPosition(),to)
                and require("wicker_dark").CanReachWithLight(actor,to)
        end
        -- Seconds in the yard now are worth more than blows short out there.
        local function spare()
            return plan.boss:GetPosition():Dist(plan.home)>45 and Response.SPARE or nil
        end
        local function needed()
            return current(s,plan) and detached() and not Response.Armed(h,plan.boss,spare())
        end
        -- A lance with 53 blows and four worn swords lay in one yard, enough
        -- between them and none alone. She left with nothing, stood 40 out
        -- until it was among the iceboxes, and died of it (SV1).
        local function near(item)
            return item:GetPosition():Dist(plan.home)<=range and accessible(item)
        end
        local function usable(h,item)
            local ii=item.components.inventoryitem
            if ii.GetGrandOwner and ii:GetGrandOwner()==actor then return end
            local score=accessible(item) and raidWeapon(h,item,plan.boss,nil,near)
            if score then return score end
        end
        h:scan(plan.home)
        plan.recoverHeat=true
        local room=needed() and Response.ArmsRoom(h,plan.home,plan.boss,needed)
        local acted=room and room() or gear.RaidStock(h,needed,usable,true)
        if acted then q.recoverHeat=true return acted end
        plan.recoverHeat=q.recoverHeat
        if weapon(h,plan.boss) then
            -- The hand slot is needed for the weapon. A lamp at the
            -- hearth cannot cover a watch at an unknown destination.
            local survival=require("wicker_survival")
            local function ready()
                return actor:GetPosition():Dist(plan.home)<=range and Response.SupplyWindow(h,plan)
                    and not survival.WatchLit(actor)
            end
            if not ready() then return false end
            h:scan(plan.home)
            plan.recoverHeat=true
            local acted=survival.PackFireKit(h,plan.home,ready,function(item)
                return Response.SupplyWindow(h,plan) and accessible(item)
            end)
            if acted then q.recoverHeat=true else plan.recoverHeat=q.recoverHeat end
            return acted
        end
        return false
    end
    local fire=not q.kit and Response.FireAllowed(s)
    if (q.packed and not fire) or not enoughTime() then return false end
    h:scan(plan.home)
    if fire and require("wicker_survival").RaidKit(h,plan,enoughTime) then return true end
    if q.packed then return false end
    local gear=require("wicker_village_gear")
    local impact=plan.kind=="deerclops" and TUNING.DEERCLOPS_DAMAGE*TUNING.DEERCLOPS_DAMAGE_PLAYER_PERCENT
    local function score(h,item) return raidWeapon(h,item,plan.boss,not impact) end
    if gear.RaidStock(h,enoughTime,score,false,impact,nil,plan.home) then return true end
    if plan.kind=="deerclops" then
        local function take(item,count)
            local _,n=actor.components.inventory:Has(item.prefab,1)
            return h:fetch(item.prefab,n+count,enoughTime,function(v) return v==item end)
        end
        local berry
        h:eachStock(function(item,held)
            local c=item.components
            if not h:available(item) or not c.inventoryitem or c.inventoryitem.islockedinslot then return end
            if item.prefab=="wormlight" and not held and edible(h,item) then berry=item end
        end)
        -- Compare the return supply before departure. A lamp with its
        -- last few seconds left cannot cover the next night.
        local survival=require("wicker_survival")
        if survival.RaidShort(actor) then
            if berry and not actor.wormlight and not h:held(berry.prefab) and take(berry,1) then return true end
            if survival.RaidReserve(h,plan,enoughTime) then return true end
        end
        -- Chased off at dusk, she lit her one camp fire 270 from home. It
        -- burned out before dawn with nothing to feed it (E05).
        if require("wicker_cold_season")() and Response.FireAllowed(s) and not actor.components.inventory:Has("log",NIGHT_LOGS)
            and h:fetch("log",NIGHT_LOGS,enoughTime) then return true end
        -- Same edible, expiry and reservation checks as a round trip.
        -- Never wait on cooking or a crafting prompt during the warning.
        local rows={}
        local ration=require("wicker_rations").Plan(h,TUNING.TOTAL_DAY_TIME,{id="home_rations"},rows)
        -- Select once at the stores. The ration planner has already
        -- accounted for freshness, hunger, and the shared stock reserve.
        local best,mind
        for _,r in ipairs(rows) do
            local food=r.item.components.edible
            local gain=food:GetSanity(actor)
            if food.temperaturedelta>=0 and not require("wicker_meals").ForPlayer(actor,r.item)
                and (not best or gain>mind or gain==mind and r.gain>best.gain) then best,mind=r,gain end
        end
        if ration.kind=="fetch" and best then
            q.snack=best.item.prefab
            if take(best.item,best.quantity) then return true end
        end
    end
    q.packed=true
    local raid=s.retreat and s.retreat.raid
    if raid and plan.kind=="deerclops" and require("wicker_cold_season")() then
        raid.noFire=not require("wicker_raid").CanBurn(actor) or nil
    end
    return false
end

-- The quiet period can expire before there is a free action. Reuse
-- the same equipment check on the following retreat home.
function Response.PackWeapon(h,clear,shelter)
    local a=h.actor
    local inv=a.components.inventory
    local hand=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    if not hand or not hand.components.weapon or hand.components.equippable:ShouldPreventUnequipping()
        or require("wicker_sanity").WornRate(a,hand)>=0 then return false end
    local function valid()
        if inv:GetEquippedItem(EQUIPSLOTS.HANDS)~=hand or inv:CanAcceptCount(hand,1)<=0 or not clear() then return false end
        if not shelter then return not pack() end
        local s=TheWorld.components.wicker_survivor
        return shelter.choice=="solo" and current(s,shelter) and not arriving(s)
    end
    return valid() and h:inventoryAction(hand,ACTIONS.UNEQUIP,valid,"STOW_RAID_WEAPON")
end

-- Keep the combat loop off the pantry. During the quiet period after
-- a confirmed kill, put away the draining weapon and use the packed food.
function Response.AfterFight(h,plan)
    local a,s=h.actor,TheWorld.components.wicker_survivor
    if plan.boss or plan.warning or plan.choice~="solo" or not current(s,plan) then return false end
    local q=s._raidQuestions[plan.kind]
    local v=q.foe
    local function clear()
        local target=a.components.combat.target
        return current(s,plan) and q.foe==v and v and v:IsValid() and v.components.health:IsDead()
            and (not target or target==v) and not pack()
    end
    if not clear() then return false end
    if Response.PackWeapon(h,clear) then return true end
    local item=q.snack and h:held(q.snack)
    if not item then return false end
    local function valid()
        local meals=require("wicker_meals")
        return clear() and h:held(q.snack)==item and edible(h,item) and meals.SanityFood(a,item)
            and not meals.ForPlayer(a,item) and not meals.PromisedToFridge(a,item.prefab) and (not meals.IsReady(a,item) or h:reserved("preparedfood")==0)
            and require("wicker_sanity_need").Deficit(a,h)>0
    end
    return valid() and h:inventoryAction(item,ACTIONS.EAT,valid,"RAID_MEAL")
end

function Response.PostLight(h,plan,point,prepare)
    local s=TheWorld.components.wicker_survivor
    if plan.choice=="solo" and current(s,plan) then
        -- A kit may be missing after another fight. Only start a withdrawal
        -- at camp, with time to cross storage and still reach the post.
        local wave=TheWorld.components.hounded
        local function fetchable()
            if not current(s,plan) or not wave or not wave:GetWarning() or wave:GetAttacking() then return false end
            local range=require("wicker_home_range").StorageRadius
            local distance=h.actor:GetPosition():Dist(plan.home)+range*2+plan.home:Dist(point)
            return wave:GetTimeToAttack()*h.actor.components.locomotor:GetRunSpeed()>distance
        end
        -- From the edge of the yard too: she stood there half a minute of the
        -- warning, and the pack came while she was still making the torch (E05).
        local stock=prepare and plan.home
            and h.actor:GetPosition():Dist(plan.home)<=require("wicker_home_range").StorageRadius
        return require("wicker_survival").PostLight(h,point,prepare,stock and fetchable,plan.home,
            function() return current(s,plan) end)
    end
end

-- Meet an approaching wave at the selected shelter, within the native
-- hound acquisition radius. The ordinary group response owns close pursuit.
function Response.Intercept(h,plan,tendOnly)
    local actor=h.actor
    local s=TheWorld.components.wicker_survivor
    local p=actor:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,TUNING.HOUND_TARGET_DIST,{"hound"},{"INLIMBO","pet_hound"})) do
        local function valid()
            return current(s,plan) and v:IsValid() and v.components.combat and v.components.combat.target==actor
                and actor:IsNear(v,TUNING.HOUND_TARGET_DIST)
        end
        if valid() and require("wicker_dark").StrikeAccess(actor,v) then
            return require("wicker_combat_assist").Defend(h,v,valid)
        end
    end
    -- A safe wait at dusk needs a source that survives nightfall.
    if plan.choice=="solo" and current(s,plan) then
        return require("wicker_survival").GuardLight(h,tendOnly)
    end
    return false
end

function Response.Recover(actor,plan,need)
    local boss=plan.boss
    return need and plan.choice=="solo" and not plan.warning and require("wicker_raid").Detached(boss)
        and not actor.components.builder:IsBuildBuffered("campfire")
end

-- Only a confirmed, working outdoor source can end staging. Keep its
-- identity for this event alone, and release it on burnout or removal.
function Response.Site(h,plan)
    local s=TheWorld.components.wicker_survivor
    if plan.kind~="deerclops" or plan.choice~="solo" or not current(s,plan) then return end
    local q=s._raidQuestions[plan.kind]
    local raid=require("wicker_raid")
    local function suitable(v) return raid.LitSite(v) and raid.PostFits(plan,v:GetPosition()) end
    if not suitable(q.site) then
        q.site,q.holding=nil,nil
        local p=h.actor:GetPosition()
        for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,raid.SiteRange(),nil,{"INLIMBO","burnt"},{"campfire","HASHEATER"})) do
            if suitable(v) then
                q.site=v
                if v.prefab=="stafflight" then break end
            end
        end
    end
    plan.site=q.site
    return q.site
end

-- Only the ongoing fight at a confirmed outdoor fire can continue
-- through a weapon break. A new approach still needs its own assessment.
function Response.Holding(a,v)
    local s=TheWorld.components.wicker_survivor
    local q=s and s._raidQuestions and s._raidQuestions.deerclops
    return q and q.holding and q.actor==a and q.foe==v and q.choice=="solo"
        and not (s.playerOrder or s.moveOrder or s.follow or s.standby)
        and v:IsValid() and v.components.combat.target==a and require("wicker_raid").LitSite(q.site)
end

-- One optional pickup on the outward leg. A store, a detour through
-- the attacker or another attempt after interruption is never eligible.
local function onRoute(h,v,q,post,valid)
    if q.pickupChecked then return end
    q.pickupChecked=true
    local a=h.actor
    if lasting(h,v) then return end
    local spare=require("wicker_spare_gear")
    local function usable(i)
        local p=a:GetPosition()
        local to=i:GetPosition()
        if valid() and not a:IsNear(v,TUNING.DEERCLOPS_AOE_RANGE)
            and to:Dist(post)<p:Dist(post) and to:Dist(v:GetPosition())>=p:Dist(v:GetPosition())
            and p:Dist(to)+to:Dist(post)<=p:Dist(post)+a:GetPhysicsRadius(0) then
            return raidWeapon(h,i,v)
        end
    end
    local item=spare.Find(h,usable)
    return item and spare.Work(h,item,function() return usable(item) end,"PICK_UP_COMBAT_GEAR")
end

-- One incoming giant, one outward leg. The native retarget check can
-- switch from a structure before a swing lands. Never set the foe's target.
-- Armed and warm, she left a Deerclops in the yard and went to pick grass, and
-- nothing said why the draw was refused (SV1). One line per change of reason.
-- Two reasons in turn filled the log: each kind is said once in ten seconds.
local declined={}
local function noDraw(v,why)
    local kind=why:gsub("[%d.%-]+","")
    if GetTime()>=(declined[kind] or 0) then
        declined[kind]=GetTime()+10
        print(string.format("[Wickerbot] RAID_DRAW none boss=%s why=%s",tostring(v and v.prefab),why))
    end
end
Response.POUND_REACH=7.5
Response.DRAW_LEAD=4 -- seconds of its walk she aims ahead
function Response.Draw(h,plan)
    local lead=0
    local s=TheWorld.components.wicker_survivor
    local a,v=h.actor,plan.boss
    -- A Bearger among the chests is drawn off the same way: left to eat, it
    -- broke one and struck seven more while she tried for a banana (SV1).
    if plan.kind~="deerclops" and plan.kind~="bearger" or plan.choice~="solo" or not plan.home or not v
        or not current(s,plan) or not v:IsValid() or v.components.health:IsDead() then return end
    -- Left more than 64 behind it stands still with the ground under it. A
    -- Bearger stood so by the yard all day while she waited 100 off, and at dusk
    -- she walked home for the light and fought it among the pots (SV1). By day
    -- she goes back for it.
    local dormant=v:IsAsleep()
    if dormant and (not TheWorld.state.isday or weapon(h,v)==nil) then return end
    local q=s._raidQuestions[plan.kind]
    if q.foe~=v then return end
    local raid=require("wicker_raid")
    local here,there=a:GetPosition(),v:GetPosition()
    local range=require("wicker_home_range")
    local outside=raid.Outside(plan,there)
    local following=v.components.combat.target==a
    local function threatensHome()
        return range.Contains(plan.home,v:GetPosition(),range.StorageRadius+TUNING.DEERCLOPS_AOE_RANGE)
    end
    -- It comes for the buildings sooner or later. Met on arrival it died in
    -- the last light. Left alone until it reached them, the same fight ran
    -- into the night and the cold, and she died there or barely lived (E05).
    local function meetEarly()
        local t=a.components.temperature
        local night=require("wicker_survival").NightWindow()
        -- The last minutes of dusk are fought under the night's terms. Under
        -- neither, she stood 33 from it at 41 degrees until dark, armed, and
        -- it had four boxes and the cook pots by morning (SV1).
        if TheWorld.state.isnight or night<100 then
            -- From a post 89 out, called only when it was in range of the
            -- chests, she came as they broke (SV1). With a lamp for the walk
            -- and the fight she sets out while it is still on its way in.
            -- With her fire burning, the light is for the walk there and back.
            -- Asked for a minute of torch, she sat by the fire for that minute
            -- while it broke through the wall 41 off, and went only once the
            -- drying racks were falling (SV1).
            local need=Response.Site(h,plan) and here:Dist(there)/3+15 or 60
            local light=require("wicker_light_budget").LightSupply(a) or math.huge
            -- One that lands beside her post is met there, her camp fire burning.
            -- Left to stroll off, the Bearger was among the iceboxes a minute
            -- later, with a hound pack between her and any way to lead it out.
            local near=there:Dist(plan.home)<=60 and here:Dist(there)<=90 or here:Dist(there)<=45 and here:Dist(plan.home)>60
            if near and light<need then noDraw(v,string.format("night light %.0f of %.0f",light,need)) end
            return near and weapon(h,v)~=nil and (not t or t:GetCurrent()>=30) and light>=need
        end
        if weapon(h,v)==nil then return false end
        -- It ambles at half her pace. From her post 130 out she let it go until
        -- it was 80 from her, and caught it beside the machine and three chests:
        -- the pound that answers the first blow broke them all (SV1).
        if there:Dist(plan.home)<=130 and here:Dist(there)<=150 and (not t or t:GetCurrent()>=15) then return true end
        -- One she has already wounded comes back at dusk, and the fight runs
        -- into the dark. She stood by warm and whole all day while it fought the
        -- beefalo 124 off, and was dead that night (E05).
        local hp,mine=v.components.health,a.components.health
        return night>=150 and hp.currenthealth<(hp.maxhealth or hp.currenthealth)-100 and there:Dist(plan.home)<=150
            and (not t or t:GetCurrent()>=30) and mine.currenthealth>=.75*(mine.maxhealth or mine.currenthealth)
    end
    -- Its swing comes before any choice of ground, on every leg of the chase.
    if following and require("wicker_combat_duel").Guard(h,v) then return true end
    -- Nor bare and two blows from death: she walked up to turn it from the
    -- chests with 82 health, and its beam took 75 (E05).
    local fight=require("wicker_combat_response")
    if not following and (fight.NightBreak(v,h.actor) or fight.BareBreak(h.actor,v)) then return noDraw(v,"night or bare") end
    if not q.rally and not (following and raid.LitSite(q.site)) and not threatensHome() and not meetEarly() then
        return noDraw(v,string.format("not at the home: %d0 from it, %d0 from her",math.floor(there:Dist(plan.home)/10+.5),math.floor(here:Dist(there)/10+.5)))
    end
    local function besieging()
        local target=v.components.combat.target
        if not target or target:HasTag("structure") or target:HasTag("wall") then return true end
        -- The same area attack can wreck the base while aimed at a local
        -- animal. Stop intercepting when it leaves or a player takes over.
        return target~=a and not target.userid and not target:HasTag("player")
            and target.components and target.components.health and threatensHome()
    end
    if not following and (not besieging() or require("wicker_combat_targets").AtFloor(a.components.health)) then return noDraw(v,"not besieging or too hurt") end
    local site=Response.Site(h,plan)
    local radius=raid.SiteRange()
    if site then
        q.rally,q.firePoint=site:GetPosition(),nil
    elseif not q.rally or not raid.PostFits(plan,q.rally) then
        q.routeChecked,q.firePoint=nil,nil
        -- By night, torch in hand, the player's tooth traps are the best ground.
        local traps=TheWorld.state.isnight and require("wicker_combat_duel").TrapField
        local field=traps and traps(v,plan.home,75)
        if field and raid.PostFits(plan,field) then
            q.rally=field
        elseif raid.PostFits(plan,here) and here:Dist(plan.home)>there:Dist(plan.home) then
            q.rally=here
        else
            local away=there-plan.home
            if there:Dist(plan.home)<=v:GetPhysicsRadius(0) then away=here-plan.home end
            local dir,distance=away:GetNormalizedAndLength()
            if distance<=v:GetPhysicsRadius(0) then return noDraw(v,"no rally direction") end
            q.rally=plan.home+dir*math.max(range.StorageRadius+TUNING.DEERCLOPS_AOE_RANGE+radius,raid.StagingDistance(plan.center or plan.home))
        end
    end
    if following and not site and not q.routeChecked then
        q.routeChecked=true
        local stop,fire=require("wicker_survival").FireApproach(a,plan,here,q.rally)
        if stop then q.rally,q.firePoint=stop,fire end
    end
    local post=q.rally
    local duel=require("wicker_combat_duel")
    local profiles=require("wicker_combat_profiles")
    local profile=v.sg and profiles.Get(v)
    local function incoming()
        return profile and profiles.Danger(v,profile) and not profiles.Recovering(v,profile)
    end
    local danger=incoming()
    -- Guard also installs the native newstate reflex. Waiting until the
    -- swing is visible leaves the builder at the fire for the first hit.
    if not following and duel.Guard(h,v) then return true end
    -- Too hurt to fight at the post: leading it back there undid every leg
    -- of the retreat, and she froze to death going to and fro at 8 from it.
    -- The retreat outruns it, then warms and feeds her.
    if following and require("wicker_combat_targets").AtFloor(a.components.health) then return end
    if not following and danger and a:IsNear(v,TUNING.DEERCLOPS_AOE_RANGE) then
        return false,"waiting outside the opening swing",FRAMES,"combat_cooldown"
    end
    local atFire=here:Dist(post)<=radius
    local gap=here:Dist(there)
    local nearby=here:Dist(post)<=TUNING.DEERCLOPS_AOE_RANGE
    if following and nearby then
        -- Stop the outward walk while we can still deploy. A step
        -- interrupted by a dodge may end just beyond the light radius.
        if not site and not danger and raid.PostFits(plan,here) and (outside or here:Dist(post)<=a:GetPhysicsRadius(0)) then
            -- SGwilson.dolongaction takes one second. Use a real
            -- recovery interval when the attacker has already closed.
            local combat=v.components.combat
            if (gap>TUNING.DEERCLOPS_AOE_RANGE or combat:GetCooldown()>1+FRAMES)
                and require("wicker_survival").StageFire(h,plan,true,q.firePoint) then return true end
        end
        if site and outside and gap<=TUNING.DEERCLOPS_AOE_RANGE then q.holding=true end
    end
    -- The laser destroys the campfire. With nothing left to build another and
    -- daylight to see by, the empty post is no reason to stop: she led the
    -- giant round it for 160 s at full health until she froze.
    local function openGround()
        if site or not outside or not raid.Outside(plan,here) then return false end
        local builder,recipe=a.components.builder,GetValidRecipe("campfire")
        if builder:IsBuildBuffered("campfire") or recipe and builder:KnowsRecipe(recipe) and builder:HasIngredients(recipe) then return false end
        return TheWorld.state.isday or TheWorld.state.isdusk and require("wicker_survival").NightWindow()>5
    end
    -- She had gone 45 out to meet it. Led back all that way to her campfire at
    -- 44 degrees, she was struck on every leg and landed one blow in two
    -- minutes (SV1). Clear of the buildings, warm and able to see, she fights
    -- where they met; the fire is for when she is cold or blind.
    local function metAfield()
        if nearby or not outside or not raid.Outside(plan,here) then return false end
        local t=a.components.temperature
        if t and t:GetCurrent()<25 then return false end
        return not TheWorld.state.isnight or (Response.Glow(a) or 0)>0
            or require("wicker_dark").WornLightSeconds(a,EQUIPSLOTS.HANDS)>5 or require("wicker_dark").LitHere(a)
    end
    if following and metAfield() and a:IsNear(v,require("wicker_pursuit").range) then
        local acted,why,delay,signal=Response.Engage(h,plan)
        if acted or signal then return acted,why,delay,signal end
    end
    -- The rally is geometry. Losing the actual fire removes the gear
    -- exception and heat, but never calls for running through the giant.
    if following and outside and a:IsNear(v,require("wicker_pursuit").range)
        and (atFire or nearby and Response.Holding(a,v) or openGround()) then
        local acted,why,delay,signal=Response.Engage(h,plan)
        if acted or signal then return acted,why,delay,signal end
        if site and not require("wicker_combat_targets").AtFloor(a.components.health) then
            return false,why or "guarding the outdoor fire",FRAMES,"combat_cooldown"
        end
        return
    end
    -- A harvesting route would reject its destination because it is
    -- occupied by the very enemy we intend to intercept.
    local field=require("wicker_field_safety")
    -- For the two seconds of the blow the hand stays with the weapon.
    local striking=a._wickerArming and GetTime()-a._wickerArming<2
    -- The Deerclops lights its own last steps, the Bearger does not. Torch
    -- down nine paces from it, she found those steps too dark, lit up and
    -- began again, seven times over, while it ate the kitchen (SV1).
    local lastSteps=striking and not following and gap<=Response.DRAW_REACH+3
    local function clear(point)
        -- Dusk is light enough to walk in. With her crown in the pack it counted
        -- as dark, and she watched the Bearger eat its way through the kitchen
        -- from 85 off (SV1).
        local walk=here:Dist(point)/a.components.locomotor:GetRunSpeed()
        local night=TheWorld.state.isnight or not TheWorld.state.isday
            and require("wicker_survival").NightWindow()<=walk+TUNING.DEERCLOPS_ATTACK_PERIOD
        if night and lastSteps then night=false end
        if night then
            local dark=require("wicker_dark")
            night=not dark.BrightNightForecast() and
                math.max(dark.WornLightSeconds(a),Response.Glow(a) or 0)<=walk+TUNING.DEERCLOPS_ATTACK_PERIOD
        end
        return field.InterceptLeg(a,here,point,night,v)
    end
    local point,act
    local function valid()
        return current(s,plan) and q.foe==v and v:IsValid() and not v.components.health:IsDead()
            and (following and v.components.combat.target==a or not following and besieging())
            and (not site or raid.LitSite(site))
    end
    -- Why the chase stays among the buildings: a laser took a toolshed 16 from
    -- the hearth and nothing said what had kept her there (SV1, day 446).
    local function noLead(why)
        if here:Dist(plan.home)<range.StorageRadius+Response.BEAM_SPARE and GetTime()>=(h.leadSaid or 0) then
            h.leadSaid=GetTime()+3
            print(string.format("[Wickerbot] LEAD none why=%s at=%.0f,%.0f foe=%.0f,%.0f post=%.0f,%.0f",why,here.x,here.z,there.x,there.z,post.x,post.z))
        end
    end
    if following then
        -- Stay in reach of the chase. A retreat must not skim the hearth
        -- or run through the giant to get to the other side.
        local leash=32 -- brains/deerclopsbrain.lua CHASE_DIST
        -- Never stand idle within its reach: she waited 2.5 s at 2.4 from it
        -- after a strike, and the laser that followed cannot be left from there.
        -- The duel keeps her clearance there, or trades blows in a corner.
        local function trade()
            if danger or not profile or gap>profiles.ThreatRadius(a,v,profile)+.4 then return end
            local acted,why,delay,signal=Response.Engage(h,plan)
            if acted or signal then return true,acted,why,delay,signal end
            if duel.Space(h,v) then return true,true end
        end
        local function waitForOpening()
            local traded,acted,why,delay,signal=trade()
            if traded then return acted,why,delay,signal end
            return false,"leading Deerclops to the outdoor post",FRAMES,"combat_cooldown"
        end
        if not atFire and not danger and gap>TUNING.DEERCLOPS_AOE_RANGE and onRoute(h,v,q,post,valid) then return true end
        if not danger and duel.BreakOut(h,v,clear) then return true end
        if gap>leash or danger and nearby or site and atFire and outside then return waitForOpening() end
        -- A straight return after a dodge can cut through the pursuer.
        -- Take a single tangent on the side nearer the fire and recheck
        -- the next leg against the attacker's new position.
        local function flank()
            if atFire or danger or gap<=v:GetPhysicsRadius(0) or not outside then return end
            local ux,uz=(here.x-there.x)/gap,(here.z-there.z)/gap
            local side=math.min(1,radius/gap)
            local inward=math.sqrt(1-side*side)
            local best
            for _,sign in ipairs({1,-1}) do
                local dx,dz=-inward*ux-sign*side*uz,-inward*uz+sign*side*ux
                local pt=Vector3(here.x+radius*dx,0,here.z+radius*dz)
                local mid=Vector3((here.x+pt.x)/2,0,(here.z+pt.z)/2)
                if (not best or pt:DistSq(post)<best:DistSq(post)) and not range.InExtension(mid,false,radius/2)
                    and raid.SegmentGap(here,pt,plan.home)>=math.max(range.StorageRadius,
                        math.min(here:Dist(plan.home)-.5,range.StorageRadius+Response.BEAM_SPARE)) and clear(pt) then best=pt end
            end
            return best
        end
        local function crosses(pt) return raid.SegmentGap(here,pt,plan.home)<math.min(here:Dist(plan.home),range.StorageRadius)-.5 end
        point=post
        -- Struck on the west edge of the yard, the Bearger was led to a post in
        -- the north, through the chests (SV1). With no fire lit there, the way
        -- out is the one that leads straight off from where she stands.
        if not site and crosses(post) and here:Dist(plan.home)>1 then
            local out=(here-plan.home):GetNormalized()
            local far=raid.StagingDistance(plan.center or plan.home)
            for _,turn in ipairs({0,.5,-.5,1,-1}) do
                local c,n=math.cos(turn),math.sin(turn)
                local pt=plan.home+Vector3(out.x*c-out.z*n,0,out.x*n+out.z*c)*far
                if not crosses(pt) and raid.SegmentGap(here,pt,there)>=math.min(gap,radius) and raid.PostFits(plan,pt) then
                    q.rally,q.firePoint,q.routeChecked=pt,nil,nil
                    post,point=pt,pt
                    break
                end
            end
        end
        if raid.SegmentGap(here,point,there)<math.min(gap,radius) then point=flank() end
        if not point or here:Dist(point)<=a:GetPhysicsRadius(0) then
            local traded,acted,why,delay,signal=trade()
            if traded then return acted,why,delay,signal end
            if nearby and raid.Outside(plan,here) then return waitForOpening() end
            noLead("the giant is in the way")
            return
        end
        if raid.SegmentGap(here,point,plan.home)<math.min(here:Dist(plan.home),range.StorageRadius) then noLead("through the yard") return end
        if point==post and not clear(point) then
            local leg=here+(post-here):GetNormalized()*math.min(here:Dist(post),radius)
            if not clear(leg) then noLead("leg not clear") return end
            point=leg
        end
        act=BufferedAction(a,nil,ACTIONS.WALKTO,nil,point)
        act.wickerStep="LEAD_DEERCLOPS"
        act.validfn=function()
            return valid() and a:IsNear(v,leash) and not (incoming()
                and a:IsNear(v,profiles.ThreatRadius(a,v,profile)))
        end
    else
        if TheWorld.state.isnight and not striking and Response.Glow(a)==nil and require("wicker_survival").TravelLight(h) then return true end
        -- The centre can be blocked while the near side is in reach.
        -- Check where the native ATTACK actually stops. If the line fails,
        -- try a short flank without backing out of contact toward the post.
        local combat=a.components.combat
        local body=v:GetPhysicsRadius(0)
        local reach=combat and combat.CalcAttackRangeSq and math.sqrt(combat:CalcAttackRangeSq(v)) or 0
        local offset=math.max(0,math.min(gap,reach-.25))
        local side=(here-there):GetNormalized()
        local contact=offset>0 and there+side*offset or there
        if not clear(contact) then
            if gap<=body then return end
            local edge=there+side*math.min(radius+body,gap)
            if here:Dist(edge)>a:GetPhysicsRadius(0) and clear(edge) then
                point=edge
            elseif offset>body and gap<=radius+body+Response.DRAW_REACH then
                for _,degrees in ipairs({30,-30,60,-60}) do
                    local r=math.rad(degrees)
                    local dx,dz=offset*math.cos(r),offset*math.sin(r)
                    local flank=Vector3(there.x+side.x*dx-side.z*dz,0,there.z+side.z*dx+side.x*dz)
                    if here:Dist(flank)>a:GetPhysicsRadius(0) and clear(flank) then point=flank;break end
                end
            end
            if not point then
                local path=field.FieldRoute(a,here,edge,TheWorld.state.isnight and unlitTrip(a))
                point=path and path[1]
                if not point or not clear(point) then
                    local near={}
                    for _,e in ipairs(TheSim:FindEntities(there.x,0,there.z,24,nil,{"INLIMBO","FX"},{"hostile","fire","tentacle","lava"})) do near[#near+1]=e.prefab end
                    return noDraw(v,string.format("no safe way from %.0f,%.0f to %.0f,%.0f path=%s near=%s",here.x,here.z,there.x,there.z,
                        path and #path or "none",table.concat(near,",")))
                end
            end
        end
        -- Any blow draws it off. Struck with the torch she had made for the
        -- evening, it walked through winter's yard in flames (SV1).
        local bag=a.components.inventory
        local hand=not point and bag and bag.GetEquippedItem and bag:GetEquippedItem(EQUIPSLOTS.HANDS)
        -- She changed the torch for a pickaxe 45 off, stood in the dark, took it
        -- back, and did so for half a minute while the chests went (SV1). The
        -- torch lights the walk; the hand changes within reach of the blow.
        if hand and hand.components.lighter and gap>Response.DRAW_REACH+1 and lightInHand(a) then
            -- Aimed at where it stood, each leg was cancelled once it had walked
            -- on. From 25 behind she caught it at the mushroom planters (SV1).
            local walk=v.components.locomotor
            if walk and walk.WantsToMoveForward and walk:WantsToMoveForward() and v.Transform and v.Transform.GetRotation then
                local turn=v.Transform:GetRotation()*DEGREES
                lead=math.min(Response.DRAW_LEAD,gap/math.max(1,a.components.locomotor:GetRunSpeed()))*walk:GetWalkSpeed()
                local ahead=there+Vector3(math.cos(turn),0,-math.sin(turn))*lead
                local side=here-ahead
                local near=side:LengthSq()>1 and ahead+side:GetNormalized()*Response.DRAW_REACH
                if near and clear(near) then point,hand=near,nil else lead=0 end
            end
            local near=there+(here-there):GetNormalized()*Response.DRAW_REACH
            if not point and clear(near) then point,hand=near,nil end
        end
        if hand and hand.components.lighter then
            local other=bag:FindItems(function(i)
                local eq=i.components.equippable
                return i.components.weapon and not i.components.lighter and eq and eq.equipslot==EQUIPSLOTS.HANDS and not eq:IsRestricted(a) or false
            end)[1]
            if not other and lightInHand(a) then return end
            act=BufferedAction(a,nil,other and ACTIONS.EQUIP or ACTIONS.UNEQUIP,other or hand)
            act.wickerStep="DRAW_ARM"
            a._wickerArming=GetTime()
            h.submit(act)
            return true
        end
        -- The Bearger answers the first blow with a pound that breaks all within
        -- 6. Idling by a building it is given a few seconds to step clear; on
        -- its way to a chest or a pot it is struck at once.
        if plan.kind=="bearger" and not point and gap>13 then
            local near=there+(here-there):GetNormalized()*11
            if clear(near) then point=near end
        end
        if plan.kind=="bearger" and not point and gap<=12 and not v.bufferedaction
            and raid.BuildingGap(there,plan.home)<=Response.POUND_REACH
            and not (v.components.timer and v.components.timer:TimerExists("GroundPound")) then
            local now=GetTime()
            if not q.holdUntil or now>q.holdUntil+20 then q.holdUntil=now+8 end
            if now<q.holdUntil then return false,"waiting for the giant to step clear of the buildings",.25,"combat_cooldown" end
        end
        act=point and BufferedAction(a,nil,ACTIONS.WALKTO,nil,point) or BufferedAction(a,v,ACTIONS.ATTACK)
        act.wickerStep="DRAW_DEERCLOPS"
        act.validfn=function()
            return valid() and not require("wicker_combat_targets").AtFloor(a.components.health)
                and not (incoming() and a:IsNear(v,profiles.ThreatRadius(a,v,profile)))
                and v:GetPosition():Dist(there)<radius+lead
        end
    end
    act.wickerDuelTarget=v
    h.submit(act)
    return true
end

-- Whether she can bring down a Deerclops that leaves her alone before the
-- cold brings her down. It fought a beefalo 40 off; she walked over at 25
-- degrees with a spear and no armor, struck first, and froze after a fifth of
-- its health (SV1). Measured there: a spear takes 10 a second, a dark sword
-- 22, and she loses a degree every five seconds.
-- Eighty blows in 180 s since, four fights (day 303).
Response.HIT_RATE,Response.CHILL_RATE,Response.FIGHT_COLD=.38,.2,10
function Response.Winnable(a,v,item,lit)
    local c=a.components
    local hp,t=v.components.health,c.temperature
    if c.health:GetPercent()<.7 then return false,"hurt" end
    local suit=c.inventory:GetEquippedItem(EQUIPSLOTS.BODY)
    if not (suit and suit.components.armor) then
        suit=c.inventory:FindItem(function(i)
            local eq=i.components.equippable
            return i.components.armor and eq and eq.equipslot==EQUIPSLOTS.BODY and not eq:IsRestricted(a) or false
        end)
    end
    if not suit then return false,"no armor" end
    if lit or not t or not require("wicker_cold_season")() then return true end
    local damage=item and item.components.weapon and item.components.weapon.damage
    if type(damage)~="number" then return false,"no weapon" end
    local need=hp.currenthealth/(damage*Response.HIT_RATE)
    local have=(t:GetCurrent()-Response.FIGHT_COLD)/Response.CHILL_RATE
    return have>=need,string.format("needs %.0f s, warm for %.0f",need,have)
end

-- Close the distance to a known raid target before asking the local
-- duel for a strike. Its melee check only sees a clear, awake enemy.
local function approach(h,v,plan,valid)
    local a=h.actor
    local field=require("wicker_field_safety")
    if require("wicker_combat_targets").AtFloor(a.components.health) or not weapon(h,v)
        or require("wicker_combat_response").NightBreak(v,h.actor) then return false end
    local here,there=a:GetPosition(),v:GetPosition()
    local radius=require("wicker_pursuit").range
    if v.prefab=="deerclops" and v.components.combat.target~=a then
        local pick=weapon(h,v)
        local fit,why=Response.Winnable(a,v,pick and pick.weapon,require("wicker_raid").LitSite(plan.site))
        if not fit then
            local kind=why:match("^needs") and "too cold" or why
            if h.raidDeclined~=kind then
                h.raidDeclined=kind
                print("[Wickerbot] RAID_APPROACH none boss=deerclops why="..why)
            end
            return false
        end
        h.raidDeclined=nil
    end
    -- WALKTO can finish short of its destination. Aim inside duel range.
    local dest=there+(here-there):GetNormalized()*(radius-a:GetPhysicsRadius(0)-v:GetPhysicsRadius(0))
    local outside=require("wicker_raid").Outside
    local dark=TheWorld.state.isnight and unlitTrip(a)
    local function covered(point)
        local left=Response.Glow(a)
        return left and left>a:GetPosition():Dist(point)/a.components.locomotor:GetRunSpeed()+TUNING.DEERCLOPS_ATTACK_PERIOD
            or require("wicker_dark").CanReachWithLight(a,point)
    end
    local point=dest
    if not field.SafeLeg(a,here,dest,dark) then
        local path=field.FieldRoute(a,here,dest,dark)
        point=path and path[1]
    end
    if not point or not outside(plan,point) or not covered(point) then return false end
    -- Only an optional chase may wait. Never delay a dodge or a draw
    -- away from the home. Account for losing the post's warmth en route.
    if plan.home and v.prefab=="deerclops" and v.components.combat.target~=a
        and point:Dist(plan.home)>24 and require("wicker_cold_season")() then
        local speed=math.max(1,a.components.locomotor:GetRunSpeed())
        local out=math.ceil(here:Dist(point)/speed)
        local t=a.components.temperature
        local rate=TUNING.SEG_TIME/(TUNING.SEG_TIME+t:GetInsulation())
        local back=require("wicker_wetcold").BackSeconds(a,point,plan.home,speed,out)
        if t:GetCurrent()-rate*out<math.max(8,3+rate*back) then return false end
    end
    local act=BufferedAction(a,nil,ACTIONS.WALKTO,nil,point)
    act.wickerStep="APPROACH_RAIDER"
    act.wickerDuelTarget=v
    act.validfn=function()
        return valid() and not a:IsNear(v,radius) and v:GetPosition():Dist(there)<radius and covered(point)
    end
    h.submit(act)
    return true
end

function Response.Engage(h,plan)
    local v=plan.boss
    local s=TheWorld.components.wicker_survivor
    local function valid()
        return current(s,plan) and v and v:IsValid() and v.prefab==plan.kind
            and not v.components.health:IsDead() and require("wicker_raid").Outside(plan,v:GetPosition())
    end
    if plan.choice~="solo" or not valid() then return false end
    if v:IsAsleep() and h.actor:IsNear(v,PLAYER_CAMERA_SEE_DISTANCE) then
        return false,"waiting for the raider to wake",1,"retreat"
    end
    if not h.actor:IsNear(v,require("wicker_pursuit").range) then
        -- A giant already running at her can close the gap itself.
        -- Don't run away from a live hearth to meet it halfway.
        local raid=require("wicker_raid")
        if v.components.combat.target==h.actor and raid.LitSite(plan.site)
            and h.actor:IsNear(plan.site,raid.SiteRange()) and v.sg and v.sg:HasStateTag("moving") then
            return false,"waiting at the lit post for the approaching giant",1,"retreat"
        end
        return approach(h,v,plan,valid)
    end
    local acted,why,delay,signal=require("wicker_combat_assist").Defend(h,v,valid)
    if not acted and not signal and v.components.combat.target==h.actor then require("wicker_combat_duel").Watch(h,v) end
    return acted,why,delay,signal
end

function Response.Register(env)
    local screens={}
    env.AddClientModRPCHandler(namespace,"prompt",function(id,kind,open)
        local function close()
            local screen=screens[id]
            if screen then screens[id]=nil; screen:Close() end
        end
        if not open then close(); return end
        if screens[id] then return end
        local zh=require("languages/loc").GetLocaleCode():sub(1,2)=="zh"
        local name=kind=="hound" and (zh and "猎犬" or "Hounds") or STRINGS.NAMES[string.upper(kind)] or kind
        local title=zh and (name.."来袭") or ("Incoming "..name)
        local body=zh and "我该怎么做？\n我可以到家外准备战场，跟你一起打，或留在家里干活。"
            or "Should I prepare a fight outside the base, join you, or stay home and keep working?"
        local labels=zh and {"主动应战","跟随玩家应战","继续处理家务"} or {"Fight solo","Fight with me","Keep working"}
        local buttons={}
        for i,text in ipairs(labels) do
            buttons[i]={text=text,cb=function()
                if not screens[id] then return end
                close()
                env.SendModRPCToServer(env.GetModRPC(namespace,"reply"),id,i)
            end}
        end
        screens[id]=require("screens/redux/popupdialog")(title,body,buttons,225,"medium","dark_wide")
        TheFrontEnd:PushScreen(screens[id])
    end)
    env.AddModRPCHandler(namespace,"reply",function(p,id,index)
        Response.Reply(TheWorld.components.wicker_survivor,p,id,index)
    end)
    Response.Send=function(p,id,kind,open)
        env.SendModRPCToClient(env.GetClientModRPC(namespace,"prompt"),p.userid,id,kind,open)
    end
end
return Response
