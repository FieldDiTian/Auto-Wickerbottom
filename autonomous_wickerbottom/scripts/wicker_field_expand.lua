-- Opening new farm tiles at home (E05). The survival trials found a home
-- without farmland lived on foraging alone: by the old design she only
-- worked fields a player had left her. Here she makes her own with a
-- Garden Digamajig (farm_plow_item), one tile at a time, until the home has
-- the tiles robot/field_site wants. The tilling, sowing and care rounds in
-- wicker_farm then pick the new soil up like any other field.
--
-- Observation (Observe) writes owner.fieldExpansion; robot/goals and
-- wicker_stock read its raw targets as the `field` source while a plow
-- still has to be made; the plow_field worker (Work) fetches or crafts the
-- plow and deploys it on the chosen tile (DEPLOY_TILEARRIVE).
local Site=require("robot/field_site")
local Expand={}
local PLOW="farm_plow_item"
Expand.PLOW=PLOW

local function owner() return TheWorld and TheWorld.components and TheWorld.components.wicker_survivor end

local IGNORE={"NOBLOCK","locomotor","NOCLICK","FX","DECOR","INLIMBO"}
local function blocks(ent)
    for _,tag in ipairs(IGNORE) do if ent:HasTag(tag) then return false end end
    return true
end

-- A live tile reader for robot/field_site.
function Expand.Reader()
    local map=TheWorld.Map
    local Keep=require("wicker_keepout")
    return function(x,z)
        local tile=map:GetTile(x,z)
        if not tile or tile==WORLD_TILES.INVALID then return nil end
        local cx,_,cz=map:GetTileCenterPoint(x,z)
        if not cx then return nil end
        local t={farm=tile==WORLD_TILES.FARMING_SOIL,plantable=map:CanPlantAtPoint(cx,0,cz),
            protected=Keep.Contains(Vector3(cx,0,cz))}
        for _,ent in ipairs(map:GetEntitiesOnTileAtPoint(cx,0,cz)) do
            if ent:HasTag("structure") then t.structure=true end
            if blocks(ent) then t.occupied=true end
        end
        return t
    end
end

-- The plow she can use: held, in a store, or one she can craft now.
local function plowSource(h)
    local inv=h.actor.components.inventory
    local held=inv:FindItem(function(v) return v.prefab==PLOW and v.components.finiteuses and v.components.finiteuses:GetUses()>0 end)
    if held then return "held",held end
    local stored
    h:eachStock(function(item,carried)
        if not stored and not carried and item.prefab==PLOW then stored=item end
    end)
    if stored then return "store",stored end
    -- A plow that finished drilling folds up on the tile it opened: pick
    -- it up again (it has uses left).
    local home=h.context and h.context.home or TheWorld.components.wicker_hearth:GetHome()
    if home then
        for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,40,{"_inventoryitem"},{"INLIMBO"})) do
            if v.prefab==PLOW and v.components.inventoryitem.canbepickedup and h:available(v) then return "ground",v end
        end
    end
    if require("wicker_knowledge").Plan(h,PLOW) then return "craft" end
    return "missing"
end

local function season() return TheWorld.state.season end

-- Why she is not opening a field now, or nil when she should.
function Expand.Blocked(h,s,home)
    if not home then return "no home" end
    if require("wicker_settle").Pioneering(home) then return "no base yet: settling first" end
    if season()=="winter" then return "winter: nothing would grow" end
    if s.playerOrder or s.moveOrder then return "a Guide order comes first" end
    if s.foodUrgent then return "hungry: food first" end
    if TheWorld.components.wicker_hearth and TheWorld.components.wicker_hearth.noFieldExpansion then
        return "the Guide holder turned field opening off"
    end
end

-- Observation: the next tile to open, or nil. Also records the material
-- gap on the survivor component while no plow is to hand.
-- Observation scans tiles or cells: reuse the result for PERIOD seconds
-- while the plan's target still holds.
Expand.PERIOD=5
local observe
function Expand.Observe(h,s)
    local now=GetTime and GetTime() or 0
    local c=h.expandCache
    local blocked=Expand.Blocked(h,s,s.home)
    if c and now>=c.at and now-c.at<Expand.PERIOD and c.home==s.home and c.blocked==blocked
        and (blocked or c.version==s.stockVersion) then return c.plan,c.why end
    local plan,why=observe(h,s)
    h.expandCache={at=now,home=s.home,plan=plan,why=why,blocked=blocked,version=s.stockVersion}
    local said=plan and ("plow "..tostring(plan.source)) or tostring(why)
    if said~=h.expandSaid then
        h.expandSaid=said
        print("[Wickerbot] FIELD_EXPAND "..said)
    end
    return plan,why
end
-- Drop the cached observation (after work changed the ground).
function Expand.Forget(h) h.expandCache=nil end
observe=function(h,s)
    local o=owner()
    local home=s.home
    local blocked=Expand.Blocked(h,s,home)
    if blocked then
        if o then o.fieldExpansion=nil end
        return nil,blocked
    end
    -- Offline brain tests run with a partial map: no field opening there.
    local map=TheWorld.Map
    local Range=require("wicker_home_range")
    if not (map and map.GetTile and map.GetTileCoordsAtPoint and map.GetTileCenterPoint and map.CanPlantAtPoint
        and map.GetEntitiesOnTileAtPoint and Range.FieldTiles) then
        if o then o.fieldExpansion=nil end
        return nil,"no map"
    end
    local have=#Range.FieldTiles(home)
    local want=Site.Wanted(1)
    if have>=want then
        if o then o.fieldExpansion=nil end
        return nil,"enough farm tiles ("..have.."/"..want..")"
    end
    local hx,hz=map:GetTileCoordsAtPoint(home.x,0,home.z)
    local site,why=Site.Pick(Expand.Reader(),{x=hx,z=hz})
    if not site then
        if o then o.fieldExpansion={have=have,want=want,blocked=why} end
        return nil,"no tile can be opened"
    end
    local source,item=plowSource(h)
    local cx,_,cz=map:GetTileCenterPoint(site.x,site.z)
    local plan={kind="plow",home=home,tile=site,point=Vector3(cx,0,cz),source=source,item=item,have=have,want=want}
    if o then
        o.fieldExpansion={have=have,want=want,source=source,
            targets=source=="missing" and Site.RAW or nil}
    end
    if source=="missing" then return nil,"gathering materials for a Garden Digamajig" end
    return plan
end

-- The field source's raw count for a prefab, or nil (wicker_stock).
function Expand.Target(prefab)
    local o=owner()
    local e=o and o.fieldExpansion
    return e and e.targets and e.targets[prefab] or nil
end

-- The deployed plow drills on animation events (prefabs/farm_plow). She
-- is a player without a client, so nothing near her keeps entities awake;
-- once asleep, SetCanSleep(false) does not wake them. Hold the plow awake
-- from the tick it spawns until it has folded up again and can be picked
-- up, then let both sleep as usual.
function Expand.KeepAwake(p)
    local found=false
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,1.5)) do
        if v.prefab=="farm_plow" then found=true end
        if v.prefab=="farm_plow" and not v._wickerAwake then
            v._wickerAwake=true
            v.entity:SetCanSleep(false)
            v:ListenForEvent("finishplowing",function()
                local x,_,z=v.Transform:GetWorldPosition()
                for _,item in ipairs(TheSim:FindEntities(x,0,z,1.5)) do
                    if item.prefab==PLOW then
                        item.entity:SetCanSleep(false)
                        item:DoTaskInTime(3,function() item.entity:SetCanSleep(true) end)
                    end
                end
            end)
        end
    end
    return found
end

-- Worker: fetch or craft the plow, then deploy it on the tile centre.
function Expand.Work(h,plan)
    Expand.Forget(h)
    local map=TheWorld.Map
    local p=plan.point
    local function stillOpen()
        local home=TheWorld.components.wicker_hearth:GetHome()
        if not home or home:DistSq(plan.home)>1 or Expand.Blocked(h,h.context or {},home) then return false end
        local read=Expand.Reader()
        local x,z=plan.tile.x,plan.tile.z
        local tile=read(x,z)
        if not tile or tile.farm or not tile.plantable or tile.protected or tile.occupied then return false end
        for dx=-1,1 do for dz=-1,1 do
            local near=read(x+dx,z+dz)
            if near and near.structure then return false end
        end end
        return true
    end
    local source,item=plowSource(h)
    if source=="missing" then return false,"no Garden Digamajig and none can be crafted" end
    if source=="craft" then return require("wicker_knowledge").Craft(h,PLOW,false,stillOpen) end
    if source=="ground" then return h:pickup(item,stillOpen,nil,"PICK_UP_PLOW") end
    if source=="store" then
        return h:fetch(PLOW,1,stillOpen,function(v) return v==item end)
    end
    -- The plow carries the tile_deploy tag: the native action is
    -- DEPLOY_TILEARRIVE (componentactions deployable), which walks onto the
    -- tile before deploying.
    local ok=h:point(p,item,ACTIONS.DEPLOY_TILEARRIVE,stillOpen,function()
        local drilling=Expand.KeepAwake(p)
        return drilling or map:GetTileAtPoint(p.x,0,p.z)==WORLD_TILES.FARMING_SOIL
    end,"PLOW_FIELD")
    if not ok then
        local picker=h.actor.components.playeractionpicker
        local names={}
        for _,act in ipairs(picker and picker:GetPointActions(p,item,true) or {}) do names[#names+1]=act.action.id end
        print(string.format("[Wickerbot] PLOW_FIELD refused at %.0f,%.0f open=%s deploy=%s actions=%s",p.x,p.z,
            tostring(stillOpen()),tostring(item.components.deployable:CanDeploy(p,nil,h.actor)),table.concat(names,",")))
    end
    return ok
end

return Expand
