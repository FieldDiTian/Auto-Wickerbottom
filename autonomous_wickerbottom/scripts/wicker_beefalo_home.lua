local Pen=require("wicker_beefalo_pen")
local Storage=require("wicker_inventory")
local Home={}

function Home.Goal(cow)
    local plan=cow.components.wicker_beefalo_training
    return plan and plan.goal
end

-- A bell kept by a different player, including one left on the ground,
-- remains their bond. No binding, unbinding or unseating as part of care.
function Home.Trainee(actor,cow,assign)
    local c=cow:IsValid() and cow.components
    local d=c and c.domesticatable
    if not d or d:IsDomesticated() or (d:GetDomestication()<=0 and not assign and not Home.Goal(cow)) or not c.health or c.health:IsDead()
        or not c.rideable or c.rideable:IsBeingRidden() or Pen.UnsafeCow(cow) then return false end
    local leader=c.follower and c.follower.leader
    return not leader or leader==actor or cow.GetBeefBellOwner and cow:GetBeefBellOwner()==actor
end

local function home(h) return h.currentHome and h.currentHome() or h.materialHome end

function Home.AtHome(h,cow)
    local at=home(h)
    if not at or cow:GetPosition():DistSq(at)>Storage.RADIUS^2 then return false end
    if cow.GetBeefBellOwner and cow:GetBeefBellOwner()==h.actor then return true end
    for _,v in ipairs(h.nearby) do
        if v.prefab=="saltlick" and v:IsValid() and cow:IsNear(v,TUNING.SALTLICK_CHECK_DIST) then return true end
    end
    local pen,blocked=Pen.Find(h,cow)
    return pen~=nil or blocked==true
end

function Home.Resident(h,cow,assign)
    if not Home.Trainee(h.actor,cow,assign) then return false end
    local at=home(h)
    return Home.Goal(cow) and at and cow:GetPosition():DistSq(at)<=Storage.RADIUS^2 or Home.AtHome(h,cow)
end

return Home
