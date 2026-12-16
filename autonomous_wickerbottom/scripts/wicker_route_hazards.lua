-- Native pathfinding sees the posts, but the live beam between them has
-- collisions disabled. Read actual links so unconnected posts leave a gap.
local Shade=require("wicker_brightshade")
local Hazard={}
Hazard.Revision=Shade.Revision
local revision
local posts=setmetatable({},{__mode="k"})
local zones,stamp,mark={},nil,nil

function Hazard.Register(post)
    post("fence_electric",function(v)
        if TheWorld.ismastersim then
            posts[v]=true
            v:ListenForEvent("onremove",function() posts[v]=nil;stamp=nil end)
        end
    end)
end

local function add(x,z,r,reason,bankRadius,contactRadius)
    -- As with a keep-out mark, an explicit move into this one zone takes
    -- precedence. A move across it still has to go around.
    if mark and mark.x and (mark.x-x)^2+(mark.z-z)^2<=r*r then return end
    zones[#zones+1]={x=x,z=z,rr=r*r,bank=bankRadius and bankRadius^2,
        contact=contactRadius and contactRadius^2,reason=reason}
end

local function plant(v,r)
    local p=v:GetPosition()
    add(p.x,p.z,r,"brightshade",Shade.Radius(v,true),Shade.Radius(v,"contact"))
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
                        add(a.x+(b.x-a.x)*i/n,a.z+(b.z-a.z)*i/n,1.25,"electric fence")
                    end
                end
            end
        end
    end
end

function Hazard.At(x,z,atBank,fightingShade)
    refresh()
    for _,v in ipairs(zones) do
        local rr=atBank=="contact" and v.contact or atBank and v.bank or v.rr
        if (x-v.x)^2+(z-v.z)^2<=rr and not (fightingShade and v.reason=="brightshade") then return v.reason end
    end
end

function Hazard.Crossing(x,z,u,w,atBank,fightingShade)
    refresh()
    if #zones==0 then return end
    local dx,dz=u-x,w-z
    local len=math.max(.001,dx*dx+dz*dz)
    for _,v in ipairs(zones) do
        local ox,oz=v.x-x,v.z-z
        local rr=atBank and v.bank or v.rr
        -- A new vine can appear under her feet. Allow escape from its
        -- radius while still checking every other hazard on the way out.
        if ox*ox+oz*oz>rr and not (fightingShade and v.reason=="brightshade") then
            local t=math.max(0,math.min(1,(ox*dx+oz*dz)/len))
            if (ox-t*dx)^2+(oz-t*dz)^2<=rr then return v.reason end
        end
    end
end

return Hazard
