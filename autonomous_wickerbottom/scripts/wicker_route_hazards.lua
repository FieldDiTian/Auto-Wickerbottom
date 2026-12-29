-- Native pathfinding sees the posts, but the live beam between them has
-- collisions disabled. Read actual links so unconnected posts leave a gap.
local Shade=require("wicker_brightshade")
local Hazard={LOOKAHEAD=28}
Hazard.Revision=Shade.Revision
local revision
local posts=setmetatable({},{__mode="k"})
local zones,stamp,mark={},nil,nil

-- Quaker places its visible warning after prefab construction. Its FX
-- survives the end of the quake until that particular item hits the ground.
local shadows=setmetatable({},{__mode="k"})
local function supplyTrip()
    local travel=TheWorld.components and TheWorld.components.wicker_shard_travel
    return travel and travel.trip and travel.trip.kind=="bulbs"
end

function Hazard.Shadows()
    if not next(shadows) or not supplyTrip() then return end
    local points={}
    for shadow in pairs(shadows) do
        if shadow:IsValid() then points[#points+1]=shadow:GetPosition() end
    end
    return points
end

-- A gel blob takes 36 frames to come up and then swallows whoever stands
-- within half a pace of its middle: four hits of 40. One rose under her on the
-- way to the stairs, her walk was called off for it, and she stood there until
-- it took her, from 125 health to none (SV1).
local BLOB_CORE=1
local function blobs(actor,radius)
    local found={}
    if not TheWorld.HasTag or not TheWorld:HasTag("cave") or actor:HasTag("nogelblob") or actor:HasTag("playerghost") then return found end
    local p=actor:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,radius,{"blocker","shadow_aligned"},{"INLIMBO"})) do
        if v._suspend_radius and v.entity:IsVisible() and not (v.components.health and v.components.health:IsDead()) then
            found[#found+1]=v:GetPosition()
        end
    end
    return found
end
function Hazard.Underfoot(actor) return #blobs(actor,BLOB_CORE)>0 end

-- Everything one short step has to land clear of.
function Hazard.StepClear(actor)
    local points=Hazard.Shadows() or {}
    for _,q in ipairs(blobs(actor,8)) do points[#points+1]=q end
    return points
end

function Hazard.Debris(actor)
    if Hazard.Underfoot(actor) then return true end
    local points=Hazard.Shadows()
    if not points then return end
    local p=actor:GetPosition()
    for _,q in ipairs(points) do
        if p:DistSq(q)<=(2+actor:GetPhysicsRadius(.5))^2 then return true end
    end
end

function Hazard.Register(post)
    post("warningshadow",function(v)
        if not TheWorld.ismastersim or not TheWorld:HasTag("cave") then return end
        v:DoTaskInTime(0,function()
            if not v:IsValid() then return end
            shadows[v],stamp=true,nil
            v:ListenForEvent("onremove",function() shadows[v],stamp=nil,nil end)
            local owner=TheWorld.components.wicker_survivor
            local actor=owner and owner.actor
            if actor and actor:IsValid() and supplyTrip() and actor:GetPosition():DistSq(v:GetPosition())<8^2 then
                actor:PushEvent("wicker_falling_debris")
            end
        end)
    end)
    post("gelblob",function(v)
        if not TheWorld.ismastersim then return end
        v:ListenForEvent("newstate",function(_,data)
            if not data or data.statename~="spawn" then return end
            local owner=TheWorld.components.wicker_survivor
            local actor=owner and owner.actor
            stamp=nil
            if actor and actor:IsValid() and actor:GetPosition():DistSq(v:GetPosition())<4^2 then
                actor:PushEvent("wicker_falling_debris")
            end
        end)
    end)
    post("fence_electric",function(v)
        if TheWorld.ismastersim then
            posts[v]=true
            v:ListenForEvent("onremove",function() posts[v]=nil;stamp=nil end)
        end
    end)
end

local function add(x,z,r,reason,bankRadius,contactRadius,boxRadius,root)
    -- As with a keep-out mark, an explicit move into this one zone takes
    -- precedence. A move across it still has to go around.
    if mark and mark.x and (mark.x-x)^2+(mark.z-z)^2<=r*r then return end
    zones[#zones+1]={x=x,z=z,rr=r*r,bank=bankRadius and bankRadius^2,
        contact=contactRadius and contactRadius^2,box=boxRadius and boxRadius^2,reason=reason,root=root}
end

local function plant(v,r)
    local p=v:GetPosition()
    add(p.x,p.z,r,"brightshade",Shade.Radius(v,true),Shade.Radius(v,"contact"),Shade.Radius(v,"box"))
end

-- Rooted attacks have a hit radius, not a pursuit corridor. A stationary
-- job also needs to let a current target lock lapse.
function Hazard.EyeRadius(actor,v,working)
    local c=v.components.combat
    if not c or actor.HasTag and (actor:HasTag("plantkin") or actor:HasTag("magicgrowth")) then return end
    local r=TUNING.EYEPLANT_ATTACK_DIST+actor:GetPhysicsRadius(.5)
    return working and c.target==actor and math.max(r,TUNING.EYEPLANT_STOPATTACK_DIST) or r
end

-- A detour can take her outside the local query. Remember only eyes she
-- actually saw, long enough to go round a wall without replanning through
-- the same gate. Dead and hidden eyes cease to block immediately.
local knownEyes=setmetatable({},{__mode="k"})
local observer
local function gardens(a,now)
    if not next(knownEyes) then return end
    -- Save the emergency crossing for actual darkness. Dusk used to open
    -- every garden even while a lit detour was still possible.
    local through=not mark and TheWorld.state and TheWorld.state.isnight and a.components.health
        and a.components.health:GetPercent()>=.4 and require("wicker_dark").Unsafe(a)
    for v,seen in pairs(knownEyes) do
        if now-seen>90 or not v:IsValid() or v:IsInLimbo() or not v.entity:IsVisible()
            or v.components.health and v.components.health:IsDead() then
            knownEyes[v]=nil
        elseif not through then
            local r=Hazard.EyeRadius(a,v)
            if r then
                local q=v:GetPosition()
                add(q.x,q.z,r,"contact hazard",nil,nil,nil,v.minionlord)
            end
        end
    end
end

-- Gel blobs came up all around her at a rift ground. Their rims only slow
-- her; one swallows her within .5 of its middle. Kept off the rims, she
-- stood there two days, until the lamp and her mind were gone (SV1). A walk
-- back that has been held up goes between them.
function Hazard.Press(actor,seconds)
    local untilTime=GetTime()+seconds
    if (actor._wickerPressUntil or 0)<GetTime() then stamp=nil end
    actor._wickerPressUntil=math.max(actor._wickerPressUntil or 0,untilTime)
end
function Hazard.Pressing(actor) return (actor._wickerPressUntil or 0)>GetTime() end

-- What she holds or carries she uses where she stands. No walk, no hazard.
function Hazard.InHand(actor,target)
    local item=target and target.components and target.components.inventoryitem
    return item~=nil and item.GetGrandOwner~=nil and item:GetGrandOwner()==actor
end

-- One geometry snapshot per simulation tick, shared by crop selection, the
-- short tile search and long A*. Never retain it in the saved task state.
local function refresh()
    local now=GetTime and GetTime()
    local owner=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local move=owner and owner.moveOrder
    if now and stamp==now and mark==move and revision==Shade.Revision() then return end
    revision=Shade.Revision()
    stamp,mark,zones=now,move,{}
    Shade.VisitActive(plant)
    local falling=Hazard.Shadows()
    if falling then
        for _,p in ipairs(falling) do add(p.x,p.z,2,"falling debris") end
    end
    -- Touch or rooted attacks can precede aggro. Check visible hazards
    -- once for all candidate segments, including resumed chores.
    local a=owner and owner.actor
    if a and a.HasTag and TheWorld.HasTag and not a:HasTag("playerghost") then
        local p=a:GetPosition()
        local cave=TheWorld:HasTag("cave") and not a:HasTag("nogelblob")
        local tags=cave and {"eyeplant","blocker","canbebottled"} or {"eyeplant"}
        if observer~=a then observer,knownEyes=a,setmetatable({},{__mode="k"}) end
        -- An eye outside the search circle still bites at the far end
        -- of a waypoint. Cover the full leg and its contact margin.
        local sight=cave and 24 or Hazard.LOOKAHEAD+(TUNING.EYEPLANT_STOPATTACK_DIST or 4)
        for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,sight,nil,{"INLIMBO"},tags)) do
            if v.prefab=="eyeplant" then
                knownEyes[v]=now or 0
            elseif cave and v._contact_radius then
                local r=(v._uncontact_radius or v._contact_radius)+a:GetPhysicsRadius(0)
                if Hazard.Pressing(a) then r=v._suspend_radius and math.min(r,BLOB_CORE) or 0 end
                if r>0 and v.entity:IsVisible() and not (v.components.health and v.components.health:IsDead()) then
                    local q=v:GetPosition()
                    add(q.x,q.z,r,"contact hazard")
                end
            end
        end
        gardens(a,now or 0)
    end
    for post in pairs(posts) do
        local c=post:IsValid() and post.components.electricconnector
        if c then
            for other,field in pairs(c.fields) do
                if post.GUID<other.GUID and other:IsValid() and field:IsValid() then
                    local a,b=post:GetPosition(),other:GetPosition()
                    -- Overlapping footprints cover the entire beam, including
                    -- diagonal links, with room for a running player's body.
                    local n=math.max(1,math.ceil(math.sqrt(a:DistSq(b))))
                    for i=0,n do
                        local before=#zones
                        add(a.x+(b.x-a.x)*i/n,a.z+(b.z-a.z)*i/n,1.25,"electric fence")
                        -- A bee box stood against the wire. It smoked for fifty
                        -- seconds, she was refused it nine times, and it burned
                        -- (SV1). What stands there is reached from the clear side;
                        -- the wire itself is never crossed.
                        if #zones>before then zones[#zones].stands=0 end
                    end
                end
            end
        end
    end
end

-- A worker fighting a rooted plant crosses that plant's own radius only.
-- true is the Brightshade fight; a reason names another kind.
local function waived(fight,reason)
    return fight and (fight==true and "brightshade" or fight)==reason
end

-- "box" is where a chest or a loose item itself may stand, not where she
-- stands to reach it. The approach is checked on its own: the near side of
-- the box, on the bank margin. An ice box 12.2 from a Brightshade that
-- strikes within 12 was shut to her, and she starved with 230 seeds in it (E05).
function Hazard.At(x,z,atBank,fightingShade)
    refresh()
    for _,v in ipairs(zones) do
        local rr=(atBank=="contact" and v.contact or atBank=="box" and (v.box or v.stands)) or atBank and v.bank or v.rr
        if (x-v.x)^2+(z-v.z)^2<=rr and not waived(fightingShade,v.reason) then return v.reason,v.root end
    end
end

function Hazard.Crossing(x,z,u,w,atBank,fightingShade)
    refresh()
    if #zones==0 then return end
    local dx,dz=u-x,w-z
    local len=math.max(.001,dx*dx+dz*dz)
    for _,v in ipairs(zones) do
        local ox,oz=v.x-x,v.z-z
        local rr=atBank=="box" and v.box or atBank and v.bank or v.rr
        -- A new vine can appear under her feet. Allow escape from its
        -- radius while still checking every other hazard on the way out.
        local toward=ox*dx+oz*dz
        if ox*ox+oz*oz<=rr then
            -- From inside the contact rim, only move away from the centre.
            if v.reason=="contact hazard" and toward>0 and not waived(fightingShade,v.reason) then return v.reason,v.root end
            -- From a Brightshade's margin, not on through its reach: a walk
            -- to twigs behind the plant started at a chest on its edge.
            if v.reason=="brightshade" and toward>0 and not waived(fightingShade,v.reason) then
                local t=math.min(1,toward/len)
                if (ox-t*dx)^2+(oz-t*dz)^2<(math.sqrt(ox*ox+oz*oz)-.75)^2 then return v.reason,v.root end
            end
        elseif not waived(fightingShade,v.reason) then
            local t=math.max(0,math.min(1,toward/len))
            if (ox-t*dx)^2+(oz-t*dz)^2<=rr then return v.reason,v.root end
        end
    end
end

return Hazard
