-- Predictions only. The server owns all motion, hits, steering and pinning.
-- Score where she and each hazard would be at the same time, including
-- the start of the leg. A safe destination alone can lead through a vine.
local Queen={}
local Profiles=require("wicker_combat_profiles")
local rad=math.pi/180
local min,max=math.min,math.max

-- SGcharlie_boss creates each minion with a live hitbox, before the
-- projectile starts moving. Forecast the full band between both possible
-- jump speeds until the actual entity exists. The two side lanes can
-- arrive in either order, and all three share the same victim set.
local function pending(actor,v,list)
    if not v.sg or v.sg.currentstate.name~="attack" then return end
    local mem=v.sg.statemem or {}
    if mem.targets and mem.targets[actor] then return end
    local age=v.sg:GetTimeInState()/FRAMES
    if age>=40 then return end
    local heading=mem.rot or v.Transform:GetRotation()
    local x,z=math.cos(heading*rad),-math.sin(heading*rad)
    local base=v:GetPosition()
    local function lane(first,last,dist,offset,speed)
        if age>=last then return end
        list[#list+1]={x=base.x+dist*x-offset*z,z=base.z+dist*z+offset*x,
            r=2.9,ux=x,uz=z,first=first-age,last=last-age,speed=speed,prefab="queen_cast"}
    end
    lane(33,33,3,0,24)
    if mem.sideoffs then
        lane(40,40,2,-mem.sideoffs,20)
    else
        lane(37,40,2,4,20)
        lane(37,40,2,-4,20)
    end
end

local function movers(actor,p,v,point)
    local here=point or actor:GetPosition()
    local list={}
    pending(actor,v,list)
    -- A vine route must also clear the caster at impact, even if
    -- the six-unit endpoint itself is safely outside the circle.
    local state=v.sg and v.sg.currentstate.name
    if (state=="hit" or state=="vine_counterattack") and Profiles.Move(v,p) then
        local age=Profiles.TimeInState(v)/FRAMES-(state=="hit" and 8 or 0)
        local pt=v:GetPosition()
        local radius=actor.GetPhysicsRadius and actor:GetPhysicsRadius(.5) or .5
        if age<39 then
            list[#list+1]={x=pt.x,z=pt.z,r=6+radius,start=max(0,19-age),stop=39-age,
                prefab="vine_counterattack"}
        end
    end
    for _,o in ipairs(TheSim:FindEntities(here.x,0,here.z,18,nil,{"INLIMBO"})) do
        local r=p.avoid[o.prefab]
        if o.prefab=="charlie_boss_runner" and o.sg and o.sg.currentstate.name=="pounce" and o.Physics then
            -- SGcharlie_boss_runner tracks for six frames. Damage
            -- happens only at f11 (short jump) or f16 (long jump).
            local mem=o.sg.statemem
            local age=o.sg:GetTimeInState()/FRAMES
            local hit=mem.far and 16 or 11
            if age<hit-.01 then
                local pos=o:GetPosition()
                local vx,_,vz=o.Physics:GetVelocity()
                local speed=o.Physics.GetMotorVel and o.Physics:GetMotorVel() or math.sqrt(vx*vx+vz*vz)
                local radius=actor.GetPhysicsRadius and actor:GetPhysicsRadius(.5) or .5
                list[#list+1]={x=pos.x,z=pos.z,heading=o.Transform:GetRotation(),r=.6+radius,
                    land=hit-age,track=mem.target==actor and mem.tracking and 6-age or 0,
                    lead=hit,speed=speed,prefab=o.prefab}
            end
        elseif r and o.Physics then
            local vine=o.prefab=="charlie_boss_vines"
            local age=o._t or 0
            local expires=vine and o._numloops and o._numloops:value()+.3-age or 5
            if expires>0 and not (o._emerged and o._emerged:value()) and not (o._targets and o._targets[actor]) then
                local vx,_,vz=o.Physics:GetVelocity()
                local pos=o:GetPosition()
                local speed=math.sqrt(vx*vx+vz*vz)
                list[#list+1]={x=pos.x,z=pos.z,heading=o.Transform:GetRotation(),r=r,
                    vine=vine,age=age,expires=expires,speed=speed,turn=o.lastdelta or 0,drift=o.deltadir or 0,
                    prefab=o.prefab}
            end
        end
    end
    return list
end

-- charlie_boss_vines detects at 0.3s and turns at most five degrees a
-- frame with acceleration capped at one degree per frame. Treat each vine
-- as able to acquire her, since the live lock can change in three frames.
local function margin(m,here,dx,dz,frames)
    local x,z,angle,turn=m.x,m.z,m.heading,m.turn
    local least=99
    if m.start then
        for i=math.ceil(m.start-.01),min(frames,math.ceil(m.stop)-1) do
            local travel=max(0,i-2)
            local rx,rz=here.x+dx*travel-x,here.z+dz*travel-z
            least=min(least,rx*rx+rz*rz)
        end
        return math.sqrt(least)-m.r
    end
    if m.land then
        if m.land>frames+.01 then return least end
        local dt=m.speed*FRAMES
        for i=1,math.ceil(m.land-.01) do
            if i<=m.track+.01 then
                local ahead=i>2 and i-2+m.lead or 0
                local desired=math.atan2(z-here.z-dz*ahead,here.x+dx*ahead-x)/rad
                angle=angle+max(-6,min(6,(desired-angle+180)%360-180))
            end
            x=x+dt*math.cos(angle*rad)
            z=z-dt*math.sin(angle*rad)
        end
        local travel=max(0,m.land-2)
        local rx,rz=here.x+dx*travel-x,here.z+dz*travel-z
        return math.sqrt(rx*rx+rz*rz)-m.r
    end
    if m.first then
        -- Walk for a short, committed leg. The next decision will use
        -- the updated angle as long as the caster can still turn.
        for i=max(0,math.ceil(m.first-.01)),min(frames,math.ceil(m.last+20)) do
            local travel=max(0,i-2)
            local rx,rz=here.x+dx*travel-x,here.z+dz*travel-z
            local along=rx*m.ux+rz*m.uz
            local across=rx*m.uz-rz*m.ux
            local slow=max(0,min(15,i-m.last-3))*.7*m.speed*FRAMES
            local fast=max(0,min(10,i-m.first-2))*m.speed*FRAMES
            local outside=max(0,slow-along,along-max(slow,fast))
            least=min(least,across*across+outside*outside)
        end
        return math.sqrt(least)-m.r
    end
    for i=0,frames do
        local t=i*FRAMES
        if t>=m.expires then break end
        local travel=max(0,i-2)
        local rx,rz=here.x+dx*travel-x,here.z+dz*travel-z
        local d2=rx*rx+rz*rz
        local age=m.age+t
        if not m.vine or age>=.3 then
            least=min(least,d2)
        end
        local speed=m.speed
        if m.vine then
            local aim=m.drift
            if age>=.3 and d2<36 then
                local diff=(math.atan2(-rz,rx)/rad-angle+180)%360-180
                if math.abs(diff)<90 then aim=max(-5,min(5,diff)) end
            end
            turn=turn+max(-1,min(1,aim-turn))
            angle=angle+turn
            speed=max(6,9-1.5*age)
        end
        x=x+math.cos(angle*rad)*speed*FRAMES
        z=z-math.sin(angle*rad)*speed*FRAMES
    end
    return math.sqrt(least)-m.r
end

local function risk(list,here,dx,dz,frames)
    local worst,source=99
    for _,m in ipairs(list) do
        local d=margin(m,here,dx,dz,frames)
        if d<worst then worst,source=d,m.prefab end
    end
    return worst,source
end

-- Check the stationary windup as well as walking into reach. No path
-- sampling when no summons are nearby.
function Queen.Unsafe(actor,v,p,approach)
    local list=movers(actor,p,v)
    if #list==0 then return false end
    local here=actor:GetPosition()
    local gap,source=risk(list,here,0,0,33)
    if gap<.45 then return true,source,list end
    if approach then
        local delta=v:GetPosition()-here
        local n=delta:Length()
        if n>3 then
            local step=actor.components.locomotor:GetRunSpeed()*FRAMES
            gap,source=risk(list,here,delta.x*step/n,delta.z*step/n,min(21,2+math.ceil((n-2.5)/step)))
            if gap<.25 then return true,source,list end
        end
    end
    return false
end

-- A walking Queen covers 5 units/s. Leave her enough room to approach
-- through the equip and throw animations. Behind a locked cast she stays
-- still, so that opening can be used at shorter range.
function Queen.Spacing(actor,v,p,kit,clear)
    local here,there=actor:GetPosition(),v:GetPosition()
    local away=here-there
    local distance=away:Length()
    local fixed=Profiles.AimedAway(actor,v,p) and Profiles.TimeInState(v)<40*FRAMES
    if distance>=(fixed and 5.8 or 8.6) and distance<=kit.reach then return end
    if distance<.01 then away=Vector3(1,0,0) end
    away=away:GetNormalized()
    for _,angle in ipairs({0,.65,-.65,1.25,-1.25,1.95,-1.95,math.pi}) do
        local x,z=math.cos(angle),math.sin(angle)
        local goal=there+Vector3(away.x*x-away.z*z,0,away.z*x+away.x*z)*9.8
        if clear(actor,here,goal,{{p=there,r=1.2}}) then
            return {stage="space",point=goal,firing=true,cane=kit.cane}
        end
    end
    return {stage="wait",why="no clear Queen firing position",delay=.1}
end

function Queen.Landing(actor,v,p)
    return function(pt)
        -- The far side of the room may be outside the original search.
        return risk(movers(actor,p,v,pt),pt,0,0,29)>.5
    end
end

function Queen.Route(actor,v,p,clear,approach)
    local unsafe,source,list=Queen.Unsafe(actor,v,p,approach)
    if not unsafe then return end
    local here,there=actor:GetPosition(),v:GetPosition()
    local speed=actor.components.locomotor:GetRunSpeed()
    local step=speed*FRAMES
    local options={}
    local state=v.sg.currentstate.name
    local casting=state=="attack"
    local ranged=require("wicker_combat_gear").QueenMode(v)=="vine"
    local counter=state=="vine_counterattack" and v.sg:GetTimeInState()<39*FRAMES
    local angle=casting and -(v.sg.statemem and v.sg.statemem.rot or v.Transform:GetRotation())*rad
    local home
    if v.IsInArena and v:IsInArena() then
        local x,z=TheWorld.Map:GetCharlieBossArenaCenterXZ()
        if x then home=Vector3(x,0,z) end
    end
    for i=0,15 do
        local t=i*math.pi/8
        local dx,dz=math.cos(t),math.sin(t)
        local gap=risk(list,here,dx*step,dz*step,29)
        local pt=here+Vector3(dx,0,dz)*6
        local delta=pt-there
        local distance=delta:Length()
        local score=min(2,gap)*4-math.abs(distance-6)*.16
        local toward=(there.x-here.x)*dx+(there.z-here.z)*dz
        if toward>0 and (here+Vector3(dx,0,dz)*min(toward,6)):Dist(there)<1.6 then score=score-12 end
        if home then score=score-max(0,pt:Dist(home)-10)*.7 end
        if counter and distance<7 then score=score-15 end
        if casting then
            local front=delta.x*math.cos(angle)+delta.z*math.sin(angle)
            local side=math.abs(delta.z*math.cos(angle)-delta.x*math.sin(angle))
            if front>-.9 and side<7.2 then score=score-9 end
            -- A close pass behind the cast is both safe and in sword
            -- range. A distant pass needs lateral speed until f40.
            if here:Dist(there)<5.6 then
                score=score-math.max(0,front+1.6)*1.2-math.abs(distance-(ranged and 8 or 3.3))*.6
            elseif side>7.2 then
                score=score+math.min(2,side-7.2)
            end
        end
        options[#options+1]={point=pt,score=score,gap=gap}
    end
    table.sort(options,function(a,b) return a.score>b.score end)
    local fallback
    for _,opt in ipairs(options) do
        if clear(actor,here,opt.point) then
            if opt.gap>=0 then return opt.point,source end
            fallback=fallback or opt.point
        end
    end
    -- Quicktele needs eight frames before it can move her.
    for _,hazard in ipairs(list) do
        if (hazard.vine or hazard.start) and risk(list,here,0,0,8)>0 then return fallback,source,true end
    end
    return fallback,source
end

return Queen
