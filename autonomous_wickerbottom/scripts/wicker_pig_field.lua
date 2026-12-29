-- Only the last monster meat can transform a pig. Earlier gifts are ordinary
-- recruitment. The vanilla follower AI chooses how to follow its own leader.
local Field={}
local HOME_CLEARANCE=44
local DROP_RADIUS=6
local others={"player","structure","companion","beefalo","pig"}
local omit={"INLIMBO","playerghost"}

function Field.WithdrawRange()
    return SpringCombatMod(TUNING.PIG_TARGET_DIST)+2
end

-- A native trader can accept food even when its eating AI is asleep.
function Field.Active(pig)
    local sleeper=pig.components.sleeper
    return not pig:IsAsleep() and not (sleeper and sleeper:IsAsleep())
end

function Field.Leader(pig)
    return pig.components.follower and pig.components.follower:GetLeader()
end

-- Apply the same native, unpenalized threshold at home and at the pig.
Field.MinHealth=.75
function Field.NeedsHealth(h)
    local hp=h.actor.components.health
    return hp and hp:GetPercent()<Field.MinHealth
end

function Field.Unavailable(h,s,pig)
    if not pig:IsValid() or not pig.components.werebeast or pig.components.health:IsDead() or
        pig:HasAnyTag("guard","shadowthrall_parasite_hosted") or pig.franken then return "pig unavailable" end
    if s.hounds or not TheWorld.state.isday then return "daylight or hound conditions changed" end
    if Field.NeedsHealth(h) then return "actor needs health" end
    if pig.components.combat.target then return "pig engaged in combat" end
    local leader=Field.Leader(pig)
    if leader and leader~=h.actor then return "pig follows another player" end
end

local function neighbours(h,pig,pos,radius)
    local found={}
    for _,v in ipairs(TheSim:FindEntities(pos.x,0,pos.z,radius,nil,omit,others)) do
        if v~=pig and v~=h.actor then found[#found+1]=v end
    end
    return found
end

function Field.ClearExit(h,pig,point)
    local start=pig:GetPosition()
    local midway=Vector3((start.x+point.x)/2,0,(start.z+point.z)/2)
    local range=SpringCombatMod(TUNING.PIG_TARGET_DIST)
    return #neighbours(h,pig,midway,range)==0 and #neighbours(h,pig,point,range)==0
end

function Field.Unsafe(h,s,pig,retreatPoint,beforeBait)
    local p=pig:GetPosition()
    -- Leave room for the follower to turn back towards the first drop.
    -- Once bait is on the ground, keep using the actual 44-unit boundary.
    local clearance=HOME_CLEARANCE+(beforeBait and DROP_RADIUS or 0)
    if p:DistSq(s.home)<clearance^2 then return "pig too close to home" end
    local othersNear=neighbours(h,pig,p,SpringCombatMod(TUNING.PIG_TARGET_DIST)+6)
    if othersNear[1] then return "near "..othersNear[1].prefab end
    if not retreatPoint(h,pig) then return "no clear escape route" end
end

function Field.DropPoint(h,pig,t)
    local pos,here=pig:GetPosition(),h.actor:GetPosition()
    local point
    if t and t.feedPoint then point=Vector3(t.feedPoint.x,0,t.feedPoint.z)
    else
        local delta=here-pos
        if delta:LengthSq()<.01 then delta=Vector3(1,0,0) end
        point=pos+delta:GetNormalized()*math.min(DROP_RADIUS,math.sqrt(delta:LengthSq()))
    end
    if pos:DistSq(point)>9^2 or not TheWorld.Map:IsPassableAtPoint(point:Get()) or require("wicker_land_navigation").NearHole(TheWorld.Map,point)
        or not TheWorld.Pathfinder:IsClear(here.x,0,here.z,point.x,0,point.z,{ignorewalls=false}) then return end
    return point
end

function Field.Rejoin(h,s,pig,t,nearDanger)
    if not t.feedPoint or Field.Leader(pig)~=h.actor then return end
    local point=Vector3(t.feedPoint.x,0,t.feedPoint.z)
    if pig:GetPosition():DistSq(point)<=8^2 or nearDanger(point,h.actor) or point:DistSq(s.home)<HOME_CLEARANCE^2
        or not TheWorld.Map:IsPassableAtPoint(point:Get()) or require("wicker_land_navigation").NearHole(TheWorld.Map,point) then return end
    local here=h.actor:GetPosition()
    if here:DistSq(point)>3^2 and TheWorld.Pathfinder:IsClear(here.x,0,here.z,point.x,0,point.z,{ignorewalls=false}) then return point end
end

function Field.Next(h,s,pig,nearDanger,village)
    local pos,here=pig:GetPosition(),h.actor:GetPosition()
    local range=SpringCombatMod(TUNING.PIG_TARGET_DIST)+6
    local blockers=neighbours(h,pig,pos,range+19)
    local function clearance(p)
        local d=math.sqrt(p:DistSq(s.home))-HOME_CLEARANCE
        for _,v in ipairs(blockers) do d=math.min(d,math.sqrt(p:DistSq(v:GetPosition()))-range) end
        return d
    end
    -- Step far enough that the stock follower starts moving (PIG_FOLLOW_DIST),
    -- yet close enough to see the animal and reassess its actual position.
    local best,score=nil,clearance(pos)
    local heading=math.atan2(pos.z-s.home.z,pos.x-s.home.x)
    for _,length in ipairs({15,10,7}) do
      for i=0,15 do
        local a=heading+i*math.pi/8
        local q=Vector3(pos.x+length*math.cos(a),0,pos.z+length*math.sin(a))
        if here:DistSq(q)>3^2 and q:DistSq(village or s.home)<=(village and 64^2 or 96^2) and
            TheWorld.Map:IsPassableAtPoint(q:Get()) and not require("wicker_land_navigation").NearHole(TheWorld.Map,q) and
            TheWorld.Pathfinder:IsClear(here.x,0,here.z,q.x,0,q.z,{ignorewalls=false}) and
            TheWorld.Pathfinder:IsClear(pos.x,0,pos.z,q.x,0,q.z,{ignorewalls=false}) then
            local margin=clearance(q)
            if margin>score+.01 and not nearDanger(q,h.actor)
                and require("wicker_land_navigation").Leg(h.actor,here,q)
                and (not village or require("wicker_survey_routes").LocalRoute(h,q)) then best,score=q,margin end
        end
      end
      if best then break end
    end
    return best
end

return Field
