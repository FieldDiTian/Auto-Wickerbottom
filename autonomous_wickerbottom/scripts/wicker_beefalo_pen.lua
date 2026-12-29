local Pen={}
local sides={{1,0},{-1,0},{0,1},{0,-1}}
local function key(x,z)return x..","..z end
local function cell(p)return key(math.floor(p.x),math.floor(p.z)) end
local function unsafe(cow)
    return cow:HasTag("scarytoprey") or cow.GetIsInMood and cow:GetIsInMood()
        or cow.components.combat and cow.components.combat.target~=nil
end
Pen.UnsafeCow=unsafe

-- Stock fence posts occupy the centres of one-unit cells. Flood only the
-- observed interior around the target, treating open gates as boundaries too.
-- An open pasture, a lone gate or an incomplete fence has no entry protocol.
local function boundary(nearby,target,needCow,allWalls)
    local posts,cows={},{}
    local loX,hiX,loZ,hiZ
    for _,v in ipairs(nearby) do
        if v:IsValid() then
            local post=v.prefab=="fence" or v.prefab=="fence_gate"
            local solid=allWalls and (v:HasTag("wall") or v:HasTag("structure") and v.Physics and v:GetPhysicsRadius(0)>0)
            if (post or solid) and not (v.components.health and v.components.health:IsDead()) then
                local pos=v:GetPosition()
                local i,j=math.floor(pos.x),math.floor(pos.z)
                posts[key(i,j)]=v
                loX,hiX=math.min(loX or i,i),math.max(hiX or i,i)
                loZ,hiZ=math.min(loZ or j,j),math.max(hiZ or j,j)
            elseif v.prefab=="beefalo" then cows[#cows+1]=v end
        end
    end
    if not next(posts) or needCow and #cows==0 then return end
    local p=target:GetPosition()
    local x,z=math.floor(p.x),math.floor(p.z)
    if x<=loX or x>=hiX or z<=loZ or z>=hiZ then return end
    local inside={[key(x,z)]=true}
    if posts[key(x,z)] then return end
    local queue,gates={{x,z}},{}
    local n=1
    while queue[n] do
        local q=queue[n]
        for _,d in ipairs(sides) do
            local i,j=q[1]+d[1],q[2]+d[2]
            local k=key(i,j)
            local post=posts[k]
            if post then
                if post.prefab=="fence_gate" and post._isopen then
                    local outside=key(i+d[1],j+d[2])
                    if not posts[outside] then gates[post]={dir=d,outside=outside} end
                end
            elseif not inside[k] then
                if i<=loX or i>=hiX or j<=loZ or j>=hiZ then return end
                inside[k]=true
                queue[#queue+1]={i,j}
            end
        end
        n=n+1
    end
    return inside,gates,cows
end

-- Count a gate as a boundary even when someone left it open.
function Pen.Enclosed(target,walls)
    return boundary(walls,target,false,true)~=nil
end

function Pen.Find(h,target,evacuation)
    local inside,gates,cows=boundary(h.nearby or {},target,not evacuation,false)
    if not inside then return end
    local residents={}
    for _,cow in ipairs(cows) do if inside[cell(cow:GetPosition())] then residents[#residents+1]=cow end end
    if not evacuation and #residents==0 then return end
    local best,score
    local options={}
    for gate,edge in pairs(gates) do
        if not inside[edge.outside] and (not gate._isunlocked or gate._isunlocked:value()) then
            local g=gate:GetPosition()
            local dir=Vector3(edge.dir[1],0,edge.dir[2])
            local exit=g+dir*2
            local entry=g-dir*1.35
            if TheWorld.Map:IsPassableAtPoint(exit:Get()) and TheWorld.Map:IsPassableAtPoint(entry:Get())
                and not require("wicker_land_navigation").NearHole(TheWorld.Map,exit) and not require("wicker_land_navigation").NearHole(TheWorld.Map,entry)
                and (not evacuation or evacuation(gate,entry,exit)) then
                local value=h.actor:GetPosition():Dist(exit)+(gate._isopen:value() and 0 or 10)
                options[#options+1]={kind="gate",entity=gate,point=exit,action="WALKTO",penalty=gate._isopen:value() and 0 or 10,
                    pen={gate=gate,inside=inside,cows=residents,entry=entry,exit=exit}}
                if not score or value<score or value==score and gate.GUID<best.gate.GUID then
                    score=value
                    best={gate=gate,inside=inside,cows=residents,entry=entry,exit=exit}
                end
            end
        end
    end
    if not evacuation and #options>1 and h.context and h.context.world then
        local row=require("robot/methods").Select(h,h.context,"pen_access",options,nil,false)
        best=row and row.pen
    end
    return best,best==nil
end

function Pen.Inside(h,pen)
    return Pen.Contains(pen,h.actor)
end

function Pen.Contains(pen,entity) return pen.inside[cell(entity:GetPosition())]==true end

function Pen.Safe(h,pen)
    if not pen.gate:IsValid() then return false end
    for _,v in ipairs(h.nearby or {}) do
        if v.prefab=="beefalo" and v:IsValid() and unsafe(v) and
            (pen.inside[cell(v:GetPosition())] or v:GetPosition():DistSq(pen.gate:GetPosition())<7^2) then return false end
    end
    return true
end

local function open(h,pen,valid,label)
    local gate=pen.gate
    return h:action(gate,ACTIONS.ACTIVATE,nil,function()
        return gate:IsValid() and not gate._isopen:value() and (not gate._isunlocked or gate._isunlocked:value()) and valid()
    end,function()
        if not gate:IsValid() or not gate._isopen:value() then return false end
        h.openGate,h.exitPoint=gate,pen.exit
        TheWorld.components.wicker_hearth:SetPen(gate,pen.exit)
        return true
    end,label or "OPEN_BEEFALO_PEN")
end

function Pen.OpenExit(h,pen,valid)
    return open(h,pen,valid,"OPEN_RAID_EXIT")
end

-- true = a native action was submitted, false = blocked, nil = already inside.
function Pen.Enter(h,pen,needed)
    if not pen then return end
    local function valid()return needed() and Pen.Safe(h,pen) end
    if not valid() then return false end
    if Pen.Inside(h,pen) then return end
    local g=pen.gate
    if not g._isopen:value() then
        if h.openGate and h.openGate~=g then return false end
        if h.actor:GetPosition():DistSq(pen.exit)>1.2^2 then return h:walkOut(g,pen.exit,valid) end
        return open(h,pen,valid)
    end
    return h:walkOut(g,pen.entry,function()return valid() and g._isopen:value() end)
end

-- A player-opened gate has no close receipt. Leave through it without toggling.
function Pen.Leave(h,pen)
    local g=pen.gate
    if not g:IsValid() then return false end
    if not g._isopen:value() then
        if not Pen.Inside(h,pen) then return false end
        return open(h,pen,function()return Pen.Inside(h,pen) end)
    end
    if h.actor:GetPosition():DistSq(pen.exit)>1.2^2 then
        return h:walkOut(g,pen.exit,function()return g:IsValid() and g._isopen:value() end)
    end
    return false
end

return Pen
