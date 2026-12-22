-- Base-site survey for the opening (E05). Pure: no world access, so the
-- tally, the score and the save format are tested offline.
--
-- A player on a new world spends the first days walking the land, notes
-- where the food, materials, herds and dangers are, and only then settles
-- (guides: wiki "Surviving the first month", "Surviving in a New Server").
-- She does the same: while scouting, every look around adds to a per-cell
-- tally (the cells of robot/explored, 32 units). A cell keeps, per feature,
-- the most it has been seen holding in one look, so walking past twice
-- never counts the same bush twice.
--
-- The score of a candidate site follows what the guides weigh:
--   near (within NEAR): berries, carrots, rabbit holes, ponds, grass,
--     saplings, trees and boulders: food first, then materials;
--   around (within FAR): a beefalo herd, pig houses, the Pig King, more
--     ponds and boulders: a short walk, not on the doorstep;
--   dangers: spider dens, tallbird nests, hound mounds, killer-bee hives,
--     merm houses, tentacles and walrus camps cost heavily when close;
--     pig houses right beside the fire cost (werepigs at full moon);
--   reach: a little for every unit away from where she arrived, so a tie
--     goes to the more central, better-known site.
local Explored=require("robot/explored")
local Survey={}
Survey.VERSION=1

-- Prefab -> feature.
Survey.KIND={
    berrybush="berries",berrybush2="berries",berrybush_juicy="berries",
    carrot_planted="carrot",rabbithole="rabbit",pond="pond",
    grass="grass",sapling="sapling",
    evergreen="tree",evergreen_sparse="tree",deciduoustree="tree",twiggytree="tree",
    rock1="boulder",rock2="gold",rock_flintless="boulder",
    beefalo="beefalo",pighouse="pighouse",pigking="pigking",
    spiderden="spiders",spiderden_2="spiders",spiderden_3="spiders",
    tallbirdnest="tallbird",houndmound="hounds",wasphive="killerbees",
    mermhouse="merms",tentacle="tentacle",walrus_camp="walrus",
    cave_entrance="sinkhole",beehive="bees",
}
-- Each look counts at most this many of a feature per cell.
Survey.CAP={berries=10,carrot=8,rabbit=4,pond=2,grass=12,sapling=12,tree=20,boulder=6,gold=3,flint=6,
    beefalo=12,pighouse=6,pigking=1,spiders=3,tallbird=2,hounds=1,killerbees=1,merms=4,
    tentacle=4,walrus=1,sinkhole=1,bees=2}

Survey.NEAR=40
Survey.FAR=90
-- {near weight, far weight, cap}. Dangers: {radius, penalty each}.
Survey.GOOD={
    berries={3,0,8},carrot={1.5,0,6},rabbit={2,.5,4},pond={4,2,2},
    -- The first base takes about 25 rocks and a gold nugget (fire pit 12,
    -- science machine 4 and gold, crock pot 9 as cut stone): stone within a
    -- short walk matters almost as much as food (trial 2026-12-17: a site
    -- with two boulders stalled the fire pit for days).
    grass={2,0,10},sapling={2,0,10},tree={.8,0,15},boulder={3,1.5,8},gold={4,3,3},
    beefalo={0,.8,10},pighouse={0,2,4},pigking={0,10,1},bees={0,2,2},
}
Survey.BAD={
    spiders={30,25},tallbird={30,20},hounds={40,30},killerbees={30,30},
    merms={35,20},tentacle={25,20},walrus={50,25},sinkhole={18,10},
    pighouse={12,6},bees={10,8},
}
Survey.REACH=40 -- one point of score per this many units from arrival
-- A site needs some food within NEAR (berries, carrots, rabbit holes,
-- ponds): a base on bare ground is a guess, not a choice.
Survey.MIN_FOOD=4
-- While she can still scout (strict), a site whose dangers cost more than
-- this is no candidate at all (trial 2026-12-17 chose a base beside
-- tentacles, -40, because it alone had both food and stone).
Survey.MAX_DANGER=30
-- Strict choice also wants stone within FAR (boulders and gold veins):
-- the base cannot be built without it. Scouting goes on for a site that
-- has both, until the opening's last scouting day.
Survey.MIN_STONE=4

-- The first base, in the guides' order (fire pit, science machine, chest,
-- crock pot, drying rack), with each structure's place around the fire pit.
Survey.BUILD={
    {name="firepit",dx=0,dz=0},
    {name="researchlab",dx=6,dz=0},
    {name="treasurechest",dx=-4,dz=3},
    {name="cookpot",dx=0,dz=-5},
    {name="meatrack",dx=-5,dz=-4},
}

function Survey.New() return {version=Survey.VERSION,cells={}} end

function Survey.Load(data)
    if type(data)~="table" or data.version~=Survey.VERSION or type(data.cells)~="table" then return Survey.New() end
    local s=Survey.New()
    for k,c in pairs(data.cells) do
        if type(k)=="string" and Explored.Unkey(k) and type(c)=="table" then
            local copy={}
            for kind,n in pairs(c) do
                if Survey.CAP[kind] and type(n)=="number" then copy[kind]=math.min(n,Survey.CAP[kind]) end
            end
            s.cells[k]=copy
        end
    end
    return s
end

-- One look: entities as {prefab=,x=,z=}. Returns how many features rose.
-- here={x,z}: standing within CLOSE of a cell's centre she sees nearly all
-- of it, so that cell takes this look's counts as they are now (a mined-out
-- boulder field or a picked carrot patch drops); other cells keep the most
-- they were seen holding.
Survey.CLOSE=10
function Survey.Look(s,seen,here)
    local counts={}
    for _,e in ipairs(seen) do
        local kind=Survey.KIND[e.prefab]
        if kind then
            local k=Explored.Key(Explored.Cell(e.x,e.z))
            local c=counts[k] or {}
            counts[k]=c
            c[kind]=(c[kind] or 0)+1
            if e.flint then c.flint=(c.flint or 0)+1 end
        end
    end
    local rose=0
    if here then
        local r=math.ceil(Survey.CLOSE/Explored.CELL)
        local ox,oz=Explored.Cell(here.x,here.z)
        for cx=ox-r,ox+r do for cz=oz-r,oz+r do
            local px,pz=Explored.Centre(cx,cz)
            if (px-here.x)^2+(pz-here.z)^2<=Survey.CLOSE^2 then
                local k=Explored.Key(cx,cz)
                local now={}
                for kind,n in pairs(counts[k] or {}) do now[kind]=math.min(n,Survey.CAP[kind]) end
                s.cells[k]=now
                counts[k]=nil
            end
        end end
    end
    for k,c in pairs(counts) do
        local cell=s.cells[k] or {}
        s.cells[k]=cell
        for kind,n in pairs(c) do
            n=math.min(n,Survey.CAP[kind])
            if n>(cell[kind] or 0) then cell[kind]=n;rose=rose+1 end
        end
    end
    return rose
end

-- Score of a site at (x,z), its parts by feature, and the food near it.
function Survey.Score(s,x,z,spawn)
    local near,far,parts={},{},{}
    local bad=0
    for k,c in pairs(s.cells) do
        local px,pz=Explored.Centre(Explored.Unkey(k))
        local d=math.sqrt((px-x)^2+(pz-z)^2)
        for kind,n in pairs(c) do
            if d<=Survey.NEAR then near[kind]=(near[kind] or 0)+n end
            if d<=Survey.FAR then far[kind]=(far[kind] or 0)+n end
            local b=Survey.BAD[kind]
            -- A cell is 32 wide: measure a danger from its nearest edge.
            if b and d-16<=b[1] then
                local p=b[2]*n
                bad=bad+p
                parts[kind]=(parts[kind] or 0)-p
            end
        end
    end
    local score=-bad
    for kind,w in pairs(Survey.GOOD) do
        local n=math.min(near[kind] or 0,w[3])
        local m=math.max(0,(far[kind] or 0)-(near[kind] or 0))
        local g=w[1]*n+w[2]*math.min(m,w[3])
        if g~=0 then parts[kind]=(parts[kind] or 0)+g;score=score+g end
    end
    if spawn then
        local r=math.sqrt((spawn.x-x)^2+(spawn.z-z)^2)/Survey.REACH
        parts.reach=-r
        score=score-r
    end
    local food=math.min(near.berries or 0,8)+math.min(near.carrot or 0,6)+(near.rabbit or 0)+(near.pond or 0)
    local stone=(far.boulder or 0)+(far.gold or 0)
    return score,parts,food,stone,bad
end

-- The best site among the cells she has seen. opts.land(x,z) says whether a
-- cell centre is open land (the world glue refines the exact point);
-- opts.seen(k) whether the cell itself was seen. Returns {x,z,score,parts}
-- or nil and why.
function Survey.Best(s,opts)
    local best
    local candidates=0
    for k in pairs(opts.cells or s.cells) do
        local cx,cz=Explored.Unkey(k)
        local x,z=Explored.Centre(cx,cz)
        if (not opts.seen or opts.seen(k)) and (not opts.land or opts.land(x,z)) then
            candidates=candidates+1
            local score,parts,food,stone,bad=Survey.Score(s,x,z,opts.spawn)
            if food>=Survey.MIN_FOOD and (not opts.strict or stone>=Survey.MIN_STONE and bad<=Survey.MAX_DANGER)
                and (not best or score>best.score) then
                best={x=x,z=z,cx=cx,cz=cz,score=score,parts=parts,food=food,stone=stone}
            end
        end
    end
    if best then return best end
    return nil,candidates==0 and "no open land seen yet" or opts.strict and "no seen site has both food and stone nearby" or "no seen site has food nearby"
end

-- "berries+24.0 pond+8.0 spiders-25.0 ..." for the log, largest first.
function Survey.Describe(parts)
    local rows={}
    for kind,v in pairs(parts or {}) do rows[#rows+1]={kind,v} end
    table.sort(rows,function(a,b)
        if math.abs(a[2])~=math.abs(b[2]) then return math.abs(a[2])>math.abs(b[2]) end
        return a[1]<b[1]
    end)
    local out={}
    for i=1,math.min(8,#rows) do out[i]=string.format("%s%+.1f",rows[i][1],rows[i][2]) end
    return table.concat(out," ")
end

return Survey
