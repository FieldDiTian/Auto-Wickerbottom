-- A home with no tree in reach (E05, spring save): the nearest stood 260
-- away, so for forty days she burned grass, twigs and even the pinecones,
-- and froze or starved once the tufts stopped growing. Where the scan of
-- wicker_resources finds too few trees she plants her pinecones just
-- outside the yard, and fells a tree only when it is grown and gives
-- pinecones back.
local Woodlot={}
Woodlot.WANT=45
-- wicker_resources searches 72 from home and never fells within 28 of it.
Woodlot.SEARCH,Woodlot.NEAR,Woodlot.FAR=68,31,42
Woodlot.PERIOD=10
Woodlot.GROWN=3

local TREES={evergreen=true,evergreen_sparse=true,deciduoustree=true,twiggytree=true,pinecone_sapling=true,
    acorn_sapling=true,twiggy_nut_sapling=true}
local OUT={"INLIMBO","burnt","stump"}

local function home(h)
    local hearth=TheWorld and TheWorld.components and TheWorld.components.wicker_hearth
    return h.context and h.context.home or hearth and hearth.GetHome and hearth:GetHome()
end

function Woodlot.Count(p)
    local n=0
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,Woodlot.SEARCH,nil,OUT)) do
        if TREES[v.prefab] then n=n+1 end
    end
    return n
end

-- Trees within reach of home, recounted every PERIOD seconds.
function Woodlot.Trees(h)
    local p=home(h)
    if not p or not (TheSim and TheSim.FindEntities) then return end
    local now=GetTime()
    local c=h.woodlotCount
    if not c or now<c.at or now-c.at>=Woodlot.PERIOD or c.x~=p.x or c.z~=p.z then
        c={at=now,x=p.x,z=p.z,n=Woodlot.Count(p)}
        h.woodlotCount=c
    end
    return c.n
end

-- Pinecones are seed, not fuel, until the lot stands. The caller lets a
-- dying night fire or a freezing body burn them all the same.
function Woodlot.Saving(h)
    local n=Woodlot.Trees(h)
    return n~=nil and n<Woodlot.WANT
end

-- A young tree of a thin lot is left to grow: a short evergreen drops one
-- log and no pinecone. A middling one gives two logs and the pinecone that
-- replaces it: with no log at home, fifteen of them stood by while she burned
-- the last grass and froze (SV1).
Woodlot.LOGS=4
function Woodlot.Growing(h,tree)
    local g=tree.components.growable
    if g==nil or tree.prefab~="evergreen" or not Woodlot.Saving(h) then return false end
    local n=h.counts and h:counts() or {}
    local out=h.counts~=nil and (n.log or 0)+(n.driftwood_log or 0)<Woodlot.LOGS
    return g:GetStage()<(out and Woodlot.GROWN-1 or Woodlot.GROWN)
end

-- Fourteen pinecones lay among the stumps while the lot shrank from 22 to 15:
-- it stands beyond the reach of tidying, and she looked only in the chests (SV1).
local function fallen(h,p)
    local inv=h.actor.components.inventory
    local here=h.actor:GetPosition()
    local best,score
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,Woodlot.FAR+12,{"_inventoryitem"},{"INLIMBO","fire","smolder"})) do
        local ii=v.prefab=="pinecone" and v.components.inventoryitem
        if ii and not ii.owner and ii.canbepickedup and h:available(v) and inv:CanAcceptCount(v,1)>0 then
            local d=here:DistSq(v:GetPosition())
            if (not score or d<score) and require("wicker_field_safety").SafePoint(h.actor,v:GetPosition()) then best,score=v,d end
        end
    end
    return best
end

local function seedling(h,name)
    local held=h.actor.components.inventory:FindItem(function(v) return v.prefab==name end)
    if held then return held,true end
    local stored
    h:eachStock(function(v,carried) if not stored and not carried and v.prefab==name then stored=v end end)
    return stored,false
end
local function cone(h) return seedling(h,"pinecone") end

-- Five stone fruit bushes fed a home of one, and the sprouts of a hundred
-- fruits lay in the chests while the pantry ran out (SV1). When food is not
-- assured for weeks ahead they go into the ground inside the yard's reach.
local SPROUT,SAPLING,BUSH="rock_avocado_fruit_sprout","rock_avocado_fruit_sprout_sapling","rock_avocado_bush"
Woodlot.BUSHES,Woodlot.BED_NEAR,Woodlot.BED_FAR=24,18,30
local function bed(h,p)
    if not (h.strategyAgenda and h.strategyAgenda.lean) then return end
    local item,held=seedling(h,SPROUT)
    if not item then return end
    local n=0
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,48,nil,OUT)) do
        if v.prefab==BUSH or v.prefab==SAPLING then n=n+1 end
    end
    if n<Woodlot.BUSHES then return item,held,n end
end

local function open(p,item)
    local map=TheWorld.Map
    if not map:CanDeployPlantAtPoint(p,item) or require("wicker_keepout").Contains(p)
        or not require("wicker_long_route").Walkable(p.x,p.z) then return false end
    -- Room for the crown, and no yard work or bed swallowed by the lot.
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,4,nil,{"INLIMBO","FX","NOCLICK","DECOR"})) do
        if v:HasTag("structure") or v:HasTag("pickable") or v:HasTag("soil") or v:HasTag("farm_plant") or v.components.fueled then return false end
        if TREES[v.prefab] and v:GetPosition():DistSq(p)<2.5^2 then return false end
    end
    return map:GetTileAtPoint(p.x,0,p.z)~=WORLD_TILES.FARMING_SOIL
end

-- The lot grows outward from the side she is on, so one trip plants many.
local function site(h,p,item,held,near,far)
    local function usable(q)
        return not (h.woodlotBad and h.woodlotBad[math.floor(q.x)..","..math.floor(q.z)])
            and require("wicker_field_safety").SafePoint(h.actor,q) and open(q,item)
    end
    -- The chest is a stop on the way to a plot. Walking to the chest can
    -- make a different, exposed plot closer. Recheck the intended plot first.
    local trip=h.plantingTrip
    if held and trip and trip.name==item.prefab and trip.home:DistSq(p)==0
        and GetTime()<trip.expires and usable(trip.point) then
        local watch=require("wicker_flingomatic").WildfireWatch(h,p)
        if not watch or not watch(trip.point) then return trip.point end
    end
    local here=h.actor:GetPosition()
    local best,score
    for r=near or Woodlot.NEAR,far or Woodlot.FAR,3.5 do
        local steps=math.floor(2*math.pi*r/3.5)
        for i=0,steps-1 do
            local a=i*2*math.pi/steps
            local q=Vector3(p.x+r*math.cos(a),0,p.z+r*math.sin(a))
            local d=here:DistSq(q)
            if (not score or d<score) and usable(q) then best,score=q,d end
        end
    end
    return best
end

function Woodlot.Blocked(h,s)
    if not s.home then return "no home" end
    if require("wicker_settle").Pioneering(s.home) then return "settling first" end
    if not TheWorld.state.isday or s.hounds or s.foodUrgent or s.playerOrder or s.moveOrder then return "not now" end
    local map=TheWorld.Map
    if not (map and map.CanDeployPlantAtPoint and map.GetTileAtPoint) then return "no map" end
end

function Woodlot.Observe(h,s)
    if Woodlot.Blocked(h,s) then return end
    local now=GetTime()
    local c=h.woodlotPlan
    if c and now>=c.at and now-c.at<5 and c.version==s.stockVersion then return c.plan end
    local sprout,inHand,bushes=bed(h,s.home)
    local spot=sprout and site(h,s.home,sprout,inHand,Woodlot.BED_NEAR,Woodlot.BED_FAR)
    if spot then
        local plan={kind="bed",point=spot,item=sprout,held=inHand,have=bushes,want=Woodlot.BUSHES}
        h.woodlotPlan={at=now,plan=plan,version=s.stockVersion}
        return plan
    end
    local n=Woodlot.Trees(h)
    if not n or n>=Woodlot.WANT then return end
    local item,held=cone(h)
    local q=item and site(h,s.home,item,held)
    local plan=q and {kind="woodlot",point=q,item=item,held=held,have=n,want=Woodlot.WANT} or nil
    local loose=not item and fallen(h,s.home)
    if loose then plan={kind="cone",point=loose:GetPosition(),item=loose,held=false,have=n,want=Woodlot.WANT} end
    h.woodlotPlan={at=now,plan=plan,version=s.stockVersion}
    return plan
end

function Woodlot.Work(h,plan)
    h.woodlotPlan=nil
    if plan.kind=="cone" then
        local v=plan.item
        return h:pickup(v,function()
            return Woodlot.Saving(h) and v:IsValid() and not v.components.inventoryitem.owner
        end,nil,"PICK_UP_PINECONE")
    end
    local name,grown=plan.kind=="bed" and SPROUT or "pinecone",plan.kind=="bed" and SAPLING or "pinecone_sapling"
    local item,held=seedling(h,name)
    if not item then return false,"no "..name.." to plant" end
    local function wanted()
        if plan.kind=="bed" then return h.strategyAgenda~=nil and h.strategyAgenda.lean==true end
        return Woodlot.Saving(h)
    end
    h.plantingTrip=nil
    if not held then
        local sent,why,delay,signal=h:fetch(name,math.min(plan.want-plan.have,h:counts()[name] or 1),wanted)
        local base=home(h)
        if sent and base then
            h.plantingTrip={name=name,home=base,point=plan.point,expires=GetTime()+require("wicker_task_state").PATIENCE}
        end
        return sent,why,delay,signal
    end
    local p=plan.point
    local ok=h:point(p,item,ACTIONS.DEPLOY,function() return wanted() and item:IsValid() and open(p,item) end,function()
        h.woodlotCount=nil
        for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,1)) do if v.prefab==grown then return true end end
        return false
    end,plan.kind=="bed" and "PLANT_STONE_FRUIT" or "PLANT_TREE")
    if not ok then
        h.woodlotBad=h.woodlotBad or {}
        h.woodlotBad[math.floor(p.x)..","..math.floor(p.z)]=true
    end
    return ok
end

return Woodlot
