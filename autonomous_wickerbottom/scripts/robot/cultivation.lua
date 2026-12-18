-- The ledger only receives a selected layout. This search consumes
-- uncommitted seeds and free positions, never predicted crop yields.
local HTN=require("robot/htn")
local T=require("robot/transition")
local Rule=require("robot/rule")
local Proposal=require("robot/proposal")
local Cultivation={}
function Cultivation.Fingerprint(context,mode,layout)
    local counts,parts={},{}
    for _,seed in ipairs(layout) do counts[seed]=(counts[seed] or 0)+1 end
    for seed,count in pairs(counts) do parts[#parts+1]=seed.."="..count end
    table.sort(parts)
    return context.."/"..mode.."/"..table.concat(parts,",")
end

local function familyFits(pts,start,count,def)
    for i=start,start+count-1 do
        local family=0
        for j=start,start+count-1 do
            if pts[i]:DistSq(pts[j])<=def.family_check_dist^2 then family=family+1 end
        end
        if family<def.family_min_count then return false end
    end
    return true
end

local function nutrientNet(def,i)
    local used,restore=0,0
    for k,n in ipairs(def.nutrient_consumption) do
        used=used+n
        if def.nutrient_restoration[k] then restore=restore+1 end
    end
    return (def.nutrient_restoration[i] and used/restore or 0)-def.nutrient_consumption[i]
end

local function expectedValue(profile,mode,layout,duration,fertilizer)
    local model=TheWorld.components.wicker_experience
    local function get(metric,default) return model and model:Predict(profile,metric,default) or default end
    local giant=mode=="giant"
    local yield=get("foodPerPlant",giant and 2.75 or 1)
    local fraction=get("giantFraction",giant and 1 or 0)
    local water=get("waterPerPlant",giant and 1 or .5)
    local care=get("tendSecondsPerPlant",giant and 10 or 4)
    local feed=get("fertilizerPerPlant",fertilizer)
    local days=get("elapsedDays",duration/TUNING.TOTAL_DAY_TIME)
    return #layout*(5*yield+fraction-.35*water-.8*feed-care/45)-days
end

local function availableCareTime(house)
    local backlog,deadline=0,math.huge
    local speed=math.max(1,house.actor.components.locomotor:GetRunSpeed())
    local fly=house.flyTends
    for _,v in ipairs(house.nearby) do
        if not fly and v:HasTag("tendable_farmplant") and not v:HasTag("weed") then
            backlog=backlog+2+math.sqrt(house.actor:GetDistanceSqToInst(v))/speed
            local growth=v.components.growable
            if growth and growth.targettime then deadline=math.min(deadline,growth.targettime-GetTime()) end
        end
    end
    return backlog,deadline
end

local function giants(choices,pts,remaining,nutrients,stock,context,house,offer)
    if not stock.can or not (stock.refill or stock.water>0) then return end
    local options={}
    for _,c in ipairs(choices) do
        if not c.def.is_randomseed and c.count>=c.def.family_min_count and c.time<=remaining
            and c.def.good_seasons[TheWorld.state.season] then table.insert(options,c) end
    end
    local backlog,deadline=availableCareTime(house)
    local function evaluate(a,na,b,nb)
        local n=na+nb
        local earliestGermination=math.min(a.def.grow_time.seed[1],b and b.def.grow_time.seed[1] or math.huge)*.5
        -- Allow a trip to the field, then till, sow and visit every new seed.
        if backlog>=deadline or backlog+n*5>=earliestGermination then return end
        if not familyFits(pts,1,na,a.def) or b and not familyFits(pts,na+1,nb,b.def) then return end
        local days=math.max(a.time,b and b.time or 0)
        local drink=-a.def.moisture.drink_rate*na-(b and b.def.moisture.drink_rate*nb or 0)
        if not stock.refill and stock.water<days*(drink+math.abs(TUNING.SOIL_MAX_TEMP_DRY_RATE))*TUNING.FARM_PLANT_DROUGHT_TOLERANCE then return end
        local demand=0
        for i=1,3 do
            local net=na*nutrientNet(a.def,i)+(b and nb*nutrientNet(b.def,i) or 0)
            local peak=na*a.def.nutrient_consumption[i]+(b and nb*b.def.nutrient_consumption[i] or 0)
            local needed=math.max(0,peak+3*math.max(0,-net)-nutrients[i])
            if needed>stock.fert[i] then return end
            demand=demand+needed+math.abs(net)
        end
        -- Allow replenished monocultures, while preferring compatible families
        -- when stocks support the same number of mature crops.
        local layout={}
        for i=1,n do layout[i]=i<=na and a.def.seed or b.def.seed end
        local profile=Cultivation.Fingerprint(context,"giant",layout)
        local score=expectedValue(profile,"giant",layout,days,demand/(8*n))
            +(na*a.score+(b and nb*b.score or 0))/n-demand*.1
        offer("giant",layout,score,n,pts)
    end
    for i,a in ipairs(options) do
        for na=a.def.family_min_count,math.min(#pts,a.count) do
            evaluate(a,na,nil,0)
            for j=i+1,#options do
                local b=options[j]
                for nb=b.def.family_min_count,math.min(#pts-na,b.count) do evaluate(a,na,b,nb) end
            end
        end
    end
end

-- Random seeds have no family or partner, so they never choose the crop
-- mix. They take the positions a one- or two-crop layout leaves empty, and
-- any other seed in stock takes what is still open: a full plot comes first.
-- layout.filler marks those other seeds so they stay outside the mix.
local function fill(layout,room,choices)
    if #layout>=room then return layout end
    local placed={}
    for _,seed in ipairs(layout) do placed[seed]=(placed[seed] or 0)+1 end
    local function add(c,filler)
        for _=1,math.min(room-#layout,c.count-(placed[c.def.seed] or 0)) do
            layout[#layout+1]=c.def.seed
            placed[c.def.seed]=(placed[c.def.seed] or 0)+1
            if filler then layout.filler=layout.filler or {};layout.filler[#layout]=true end
        end
    end
    for _,c in ipairs(choices) do if c.def.is_randomseed then add(c,false) end end
    for _,c in ipairs(choices) do if not c.def.is_randomseed then add(c,true) end end
    return layout
end

-- Compare every feasible monoculture and pair, including their seed ratios.
-- Rooted and previously harvested members of the batch still occupy a place
-- in its crop mix even though their seeds are no longer in inventory.
-- A plot is filled first: the layout planting the most positions wins and
-- the crop score only separates layouts of the same size.
local function ordinaryLayout(context,choices,room,committed,kindsUsed,kindCount,fitsCrops,offer)
    if room<=0 or kindCount>2 then return end
    local function evaluate(a,na,b,nb)
        local n=na+nb
        local layout={}
        for i,seed in ipairs(committed) do layout[i]=seed end
        for i=1,n do layout[#layout+1]=i<=na and a.def.seed or b.def.seed end
        local profile=Cultivation.Fingerprint(context,"ordinary",layout)
        local duration=math.max(a.time,b and b.time or 0)
        local score=expectedValue(profile,"ordinary",layout,duration,0)+(na*a.score+(b and nb*b.score or 0))/n
        local seeds={}
        for i=#committed+1,#layout do seeds[#seeds+1]=layout[i] end
        offer("ordinary",fill(seeds,room,choices),score,n)
    end
    for _,a in ipairs(choices) do
        if fitsCrops(kindsUsed,kindCount,a.def.seed) then evaluate(a,math.min(room,a.count),nil,0) end
    end
    for i,a in ipairs(choices) do
        for j=i+1,#choices do
            local b=choices[j]
            if fitsCrops(kindsUsed,kindCount,a.def.seed,b.def.seed) then
                local n=math.min(room,a.count+b.count)
                for na=math.max(1,n-b.count),math.min(a.count,n-1) do evaluate(a,na,b,n-na) end
            end
        end
    end
end


-- A field can be reviewed during observation (before the complete home
-- census) or while working. Both use the same per-bed stock after claims.
function Cultivation.Layout(h,tile,context,choices,room,committed,used,count,fits,giant)
    if room<=0 or #choices==0 then return {} end
    local s=h.context
    s=Proposal.Scene(h,s)
    local origin=h.origin or {source="local",reason="planting",quantity=room,exit="seeds assigned to vacant sites"}
    local facts={["site:vacancy"]=room}
    for _,c in ipairs(choices) do facts["source:"..c.def.seed]=c.count end
    local candidates,coverage,main={},0,0
    local function offer(mode,seeds,score,primary,points)
        if #seeds==0 or #seeds<coverage then return end
        if #seeds>coverage then candidates,coverage={},#seeds end
        if mode=="ordinary" then
            if primary<main then return end
            if primary>main then candidates,main={},primary end
        end
        local cost=0
        local bill={["site:vacancy"]=#seeds}
        local seen={}
        for _,seed in ipairs(seeds) do
            local k="source:"..seed
            bill[k]=(bill[k] or 0)+1
            if not seen[seed] and not s.world.bag[seed] then cost=cost+1 end
            seen[seed]=true
        end
        candidates[#candidates+1]={layout=seeds,mode=mode,score=score,cost=cost,
            bill=bill,points=points,point=tile}
    end
    ordinaryLayout(context,choices,room,committed,used,count,fits,offer)
    if #candidates==0 then offer("ordinary",fill({},room,choices),0,0) end
    if giant then
        giants(choices,giant.points,giant.remaining,giant.soil,giant.stock,context,h,offer)
    end
    if #candidates==0 then return {} end
    -- Only identical allocations are equivalent. Equal seed names can
    -- represent different ratios, amounts withdrawn and remaining reserves.
    local frontier,peak={},-math.huge
    for _,c in ipairs(candidates) do
        local key=c.mode.."/"..table.concat(c.layout,",")
        if not frontier[key] or frontier[key].score<c.score then frontier[key]=c end
        peak=math.max(peak,c.score)
    end
    local tree=HTN.New(origin,T.Start(facts),{["flag:layout"]=1},s.world.reserved)
    for key,c in pairs(frontier) do
        local id="layout/"..key
        tree:Add(Rule.New(id,c.mode,"ALLOCATE",{seconds=0,penalty=peak-c.score+c.cost*.05,
            consume=c.bill,produce=tree.goal,verify="positions reserved; PLANTSOIL requires actual seedling"}),c)
    end
    tree.cacheKey="layout/"..context.."/"..tile.x.."/"..tile.z
    local c,report=Proposal.Solve(h,s,"layout/"..context,tree)
    if not c then return {},nil,nil,report.status end
    return c.layout,c.mode,c.points,report.status
end
return Cultivation
