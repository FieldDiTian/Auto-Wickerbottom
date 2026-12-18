-- SGeyeofterror checks a circle in front of the eye during a charge.
-- Compare the player's movement with both moving circles at the same time.
local Dodge={}
local function alive(v)
    return v and v:IsValid() and not v:IsInLimbo() and not v.components.health:IsDead()
end

function Dodge.Read(actor,v)
    if not alive(v) then return end
    local sg=v.sg
    local name=sg.currentstate.name
    local follow=name=="charge_pst" and sg.statemem.mouthcharge
    local pre=name=="charge_pre" or follow
    if not (pre or name=="charge_loop" or name=="mouthcharge_loop" or name=="chomp") then return end
    local t=sg:GetTimeInState()
    local delta=actor:GetPosition()-v:GetPosition()
    if name=="chomp" then
        if t<=25*FRAMES then return {delta=delta,bite=25*FRAMES-t} end
        return
    end
    local mouth=name=="mouthcharge_loop" or pre and sg.mem.transformed
    local data=v._chargedata
    local speed=mouth and data.mouthchargespeed or data.eyechargespeed
    local duration=mouth and data.mouthchargetimeout or data.eyechargetimeout
    local left=duration-(pre and 0 or t)
    if left<=0 then return end
    local angle=v.Transform:GetRotation()*DEGREES
    local dir=Vector3(math.cos(angle),0,-math.sin(angle))
    local windup,track=0,0
    if pre then
        -- charge_pre ends on animover at frame 33. Follow-ups stop
        -- tracking at frame 13 and move at 17, including when both turn.
        windup=math.max(0,(follow and 17 or 33)*FRAMES-t)
        if (sg.statemem.steering or follow) and sg.statemem.target==actor then
            track=math.max(0,(follow and 13 or mouth and 25 or 11)*FRAMES-t)
            if track>0 and delta:LengthSq()>.0001 then dir=delta:GetNormalized() end
        end
    end
    return {delta=delta,dir=dir,speed=speed,windup=windup,track=track,left=left,
        mouth=mouth,follow=follow}
end

function Dodge.Threat(r)
    if not r then return false end
    if r.bite then return r.delta:LengthSq()<5.6^2 end
    local d=r.delta
    local along=d:Dot(r.dir)
    local lateral=math.abs(d.x*r.dir.z-d.z*r.dir.x)
    -- Include the first collision check when the eye is already on top
    -- of her, and the reach of the last check at the end of the dash.
    return along>=-.9 and along<=r.left*r.speed+3.85 and lateral<=2.6
end

-- Distance to the closest simultaneous positions during a linear leg.
local function closest(x,z,dx,dz,duration)
    local sq=dx*dx+dz*dz
    local t=sq>.0001 and math.min(duration,math.max(0,-(x*dx+z*dz)/sq)) or 0
    x,z=x+t*dx,z+t*dz
    return x*x+z*z
end

-- If the player reaches the destination first she stops there. A dash
-- that would hit her after she stops is still a collision.
function Dodge.Gap(r,velocity,travel)
    if not r then return math.huge end
    local d=r.delta
    local vx,vz=velocity.x,velocity.z
    if r.bite then
        local elapsed=math.min(travel,r.bite)
        local x,z=d.x+vx*elapsed,d.z+vz*elapsed
        return math.sqrt(x*x+z*z)-1.25
    end
    local ux,uz=r.dir.x,r.dir.z
    if r.track>0 then
        local lock=math.min(travel,r.track)
        local x,z=d.x+vx*lock,d.z+vz*lock
        local mag=math.sqrt(x*x+z*z)
        if mag>.01 then ux,uz=x/mag,z/mag end
    end
    local start=math.min(travel,r.windup)
    local x,z=d.x+vx*start-ux*1.25,d.z+vz*start-uz*1.25
    local ax,az=-ux*r.speed,-uz*r.speed
    local moving=math.min(r.left,travel-start)
    local gap=closest(x,z,ax+vx,az+vz,moving)
    if moving<r.left then
        gap=math.min(gap,closest(x+(ax+vx)*moving,z+(az+vz)*moving,ax,az,r.left-moving))
    end
    return math.sqrt(gap)
end

function Dodge.Point(actor,pair,a,b,speed,clear,now)
    local here=actor:GetPosition()
    local best,direction,score,margin
    local last=pair.dodgeUntil and pair.dodgeUntil>now and pair.direction
    -- Longer steps let her keep moving through a whole burst. Shorter
    -- alternatives matter beside the shore or a rock.
    for _,distance in ipairs({8,5,2.5}) do
        for i=0,15 do
            local angle=i*math.pi/8
            local dir=Vector3(math.cos(angle),0,math.sin(angle))
            local goal=here+dir*distance
            local velocity=dir*speed
            local ga,gb=Dodge.Gap(a,velocity,distance/speed),Dodge.Gap(b,velocity,distance/speed)
            local gap=math.min(ga,gb)
            local value=math.min(gap,4.2)*6+math.min(ga,4)+math.min(gb,4)
                -.08*goal:Dist(pair.origin)+.08*distance+(last and last:Dot(dir)*.75 or 0)
            if (not score or value>score) and clear(actor,here,goal) then
                best,direction,score,margin=goal,dir,value,gap
            end
        end
        if margin and margin>=3 then break end
    end
    if best then pair.direction,pair.dodgeUntil=direction,now+.85 end
    return best,margin
end
return Dodge
