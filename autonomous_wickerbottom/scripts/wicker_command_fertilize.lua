-- The Guide's fertilize order has two modes, chosen from the aim point when
-- the order is issued. Farm soil (or a farm crop nearest the mark) keeps the
-- soil-nutrient worker. Anything else restores withered or barren wild plants
-- (grass, saplings, berry, banana and stone fruit bushes, monkey tails...)
-- with the vanilla FERTILIZE action, exactly where vanilla accepts it.
local Area=require("wicker_command_area")
local Forage=require("wicker_field_safety")
local Fertilize={}

local SKIP={"INLIMBO","FX","fire","burnt"}
local PLANTS={"farm_plant","plant","bush","barren","withered","witherable"}
local NEEDY={"barren","withered"}

-- Cheapest first. Tree growth formula, glommer goop and food bricks have
-- better uses than reviving a tuft of grass, so they are never spent here.
local RANK={}
for i,name in ipairs({"spoiled_food","rottenegg","spoiled_fish_small","spoiled_fish","poop","guano",
    "compost","fertilizer","compostwrap","soil_amender_fermented"}) do RANK[name]=i end
Fertilize.Supplies=RANK

local function farmSoil(x,z)
    return TheWorld.Map:GetTileAtPoint(x,0,z)==WORLD_TILES.FARMING_SOIL
end

-- A wild plant that can exhaust its picks or wither, i.e. one that vanilla
-- FERTILIZE can ever restore.
local function wildPlant(v)
    local p=v.components.pickable
    return p~=nil and not v.plant_def and not v:HasTag("farm_plant")
        and (p.max_cycles~=nil or v.components.witherable~=nil or p:CanBeFertilized())
end

-- The vanilla FERTILIZE pickable branch: no crop or grower takes precedence
-- and Pickable:CanBeFertilized (barren or withered) holds.
function Fertilize.Needs(v)
    if not (v and v:IsValid()) or v:IsInLimbo() or v:HasTag("fire") or v:HasTag("burnt") then return false end
    local c=v.components
    return c.pickable~=nil and c.crop==nil and c.grower==nil and not v:HasTag("farm_plant")
        and c.pickable:CanBeFertilized()==true
end

-- "farm" when the mark is on farm soil or its nearest candidate is a farm
-- crop; "wild" when the nearest candidate is a wild plant or nothing is near.
function Fertilize.Mode(x,z)
    if farmSoil(x,z) then return "farm" end
    local center=Vector3(x,0,z)
    local best,dist
    for _,v in ipairs(TheSim:FindEntities(x,0,z,Area.Radius("fertilize"),nil,SKIP,PLANTS)) do
        local pos=v:GetPosition()
        local farm=v:HasTag("farm_plant") and farmSoil(pos.x,pos.z)
        if farm or wildPlant(v) then
            local d=pos:DistSq(center)
            if not dist or d<dist then best,dist=farm and "farm" or "wild",d end
        end
    end
    return best or "wild"
end

function Fertilize.ModeName(mode)
    return mode=="wild" and "野外植株 / Wild plants" or "农田 / Farm soil"
end

-- Pack or home-storage fertilizer beyond the household reserve.
local function supply(h)
    local counts,best,rank=h:counts(),nil,nil
    h:eachStock(function(item)
        local r=RANK[item.prefab]
        if r and item.components.fertilizer and (not rank or r<rank)
            and (counts[item.prefab] or 0)>h:reserved(item.prefab) then best,rank=item.prefab,r end
    end)
    return best
end
Fertilize.Supply=supply

local function count(n,zh,en)
    return string.format("%s %d 株 / %s %d",zh,n,en,n)
end

function Fertilize.Work(h,s,o)
    local Field=require("wicker_command_field")
    local center=Vector3(o.x,0,o.z)
    local radius=Area.Radius("fertilize")
    local function inside(v) return v:GetPosition():DistSq(center)<=radius^2 end
    local pending,best,dist,shade=0,nil,nil,false
    local choices={}
    for _,v in ipairs(TheSim:FindEntities(o.x,0,o.z,radius,nil,SKIP,NEEDY)) do
        if Fertilize.Needs(v) and inside(v) then
            pending=pending+1
            if h:available(v) and Forage.SafeAt(h.actor,v:GetPosition()) then
                local d=h.actor:GetDistanceSqToInst(v)
                choices[#choices+1]={action="fertilize",entity=v,distance=math.sqrt(d)}
                if not dist or d<dist or d==dist and v.GUID<best.GUID then best,dist=v,d end
            elseif require("wicker_brightshade").Near(v:GetPosition()) then
                shade=true
            end
        end
    end
    local done=o.fertilized or 0
    if pending==0 then
        local walk,why=Field.VisitForInspection(h,center,radius)
        if walk~=nil then return walk,why end
        if done>0 then
            return "done",count(done,"圈内植株已不缺肥，共施肥","Nothing left needs fertilizer; plants fertilized:")
        end
        return "done","圈内没有枯萎或贫瘠、需要施肥的植株 / Nothing in the marked area is withered or barren","skipped"
    end
    local name=supply(h)
    if not name then
        return "failed",string.format("圈内还有 %d 株缺肥，背包和家里都没有可用肥料（已施 %d 株）/ %d plants still need fertilizer, but none is in her pack or home storage (%d fertilized)",
            pending,done,pending,done)
    end
    if not best then
        local why=shade and "缺肥植株旁有未冻住的亮茄 / Active Brightshade near the barren plants"
            or "等待安全通往缺肥植株的路线 / Waiting for safe access to the barren plants"
        return false,why,"home_access"
    end
    if s.world then
        for _,r in ipairs(choices) do r.material=name end
        local selected,status=require("robot/field").Select(h,s,choices,o)
        if not selected then return status=="budget" and "continue" or false,"rechecking fertilizer" end
        best=selected.entity
    end
    local v=best
    local function needed()
        return h.playerOrder==o and not o.cancel and Fertilize.Needs(v) and inside(v) and Forage.SafeAt(h.actor,v:GetPosition())
    end
    local item=h:held(name)
    if not (item and item.components.fertilizer) then
        -- Carry enough for every barren plant in the circle in one trip.
        local counts=h:counts()
        local proto=nil
        h:eachStock(function(v) if not proto and v.prefab==name then proto=v end end)
        local uses=proto and proto.components.finiteuses and math.max(1,math.ceil(proto.components.finiteuses:GetUses())) or 1
        local spare=math.max(1,(counts[name] or 0)-h:reserved(name))
        local want=math.min(spare,math.ceil(pending/uses))
        local _,owned=h.actor.components.inventory:Has(name,1)
        if h:fetch(name,owned+want,function() return needed() and supply(h)==name end) then return true end
        return false,"等待取出肥料 / Waiting to fetch fertilizer"
    end
    local lighting,why=Field.LightAt(h,v:GetPosition())
    if lighting~=nil then return lighting,why end
    if h:action(v,ACTIONS.FERTILIZE,item,function() return needed() and item:IsValid() end,function()
        if not v:IsValid() or Fertilize.Needs(v) then return false end
        o.fertilized=(o.fertilized or 0)+1
        return true
    end,"FERTILIZE_MARKED_PLANT") then return true end
    -- The running game offered no FERTILIZE here; try the other plants first.
    if h.failed then h:failed(v,30) end
    return false,"等待可施肥的植株 / Waiting for a plant that accepts fertilizer"
end

return Fertilize
