-- Ghost inputs use SGwilsonghost. The HAUNT action can succeed on an object
-- without reviving the player, and a source can disappear during the fade.
local Ghost={}
local SEARCH_RADIUS=40 -- Ten turf tiles around the ghost.
local TAGS={"resurrector"}
local OMIT={"INLIMBO","NOCLICK","FX"}
local function now() return GetTime() end

local function memory(actor)
    if actor._wickerRecovery then return actor._wickerRecovery end
    local state={failed={}, revision=0}
    actor._wickerRecovery=state
    actor:ListenForEvent("ms_becameghost",function()
        state.episode=true
        state.failed={}
        state.started=nil
        state.source=nil
        state.cancelled=nil
        state.revision=state.revision+1
    end)
    actor:ListenForEvent("respawnfromghost",function(_,data)
        state.episode=true
        state.started=now()
        state.cancelled=nil
        state.source=data and data.source
        state.revision=state.revision+1
    end)
    actor:ListenForEvent("ms_respawnedfromghost",function()
        state.episode=true
        state.revision=state.revision+1
    end)
    return state
end

function Ghost.Status(actor)
    local state=memory(actor)
    local controller=actor.components.playercontroller
    if actor:HasTag("playerghost") then
        state.episode=true
        -- Stock cancellation of a disappearing rez source re-enables control,
        -- clears rezsource, and can leave the reviving tag on the ghost.
        if actor:HasTag("reviving") and not state.cancelled or state.started then
            if not state.started then state.started=now() end
            if now()-state.started<4 or not controller:IsEnabled() or actor.rezsource or actor.sg:HasStateTag("busy") then
                return "reviving"
            end
            if state.source then state.failed[state.source.GUID]=now()+25 end
            state.source,state.started=nil,nil
            state.cancelled=true
        end
        return "seeking"
    end
    if actor:HasTag("corpse") or actor.components.health:IsDead() then
        state.episode=true
        return "dead"
    end
    if state.episode then
        if actor.sg:HasStateTag("busy") or not controller:IsEnabled() or controller:IsBusy() then return "reviving" end
        return "recovered"
    end
end

local function usable(actor,stone)
    if stone.prefab~="resurrectionstone" or not stone:IsValid() or stone:IsInLimbo()
        or stone:HasOneOfTags("haunted","NOCLICK") or stone._task then return false end
    local haunt=stone.components.hauntable
    return haunt and haunt.hauntvalue==TUNING.HAUNT_INSTANT_REZ and actor:CanUseTouchStone(stone)
        and stone.AnimState:IsCurrentAnimation("idle_activate")
end

local function closestStone(house,state)
    local actor=house.actor
    local x,_,z=actor.Transform:GetWorldPosition()
    local best,distance
    for _,stone in ipairs(TheSim:FindEntities(x,0,z,SEARCH_RADIUS,TAGS,OMIT)) do
        if (state.failed[stone.GUID] or 0)<=now() and house:available(stone) and usable(actor,stone) then
            local d=actor:GetDistanceSqToInst(stone)
            if not best or d<distance or d==distance and stone.GUID<best.GUID then best,distance=stone,d end
        end
    end
    return best
end

local function perform(house,state,v)
    local actor=house.actor
    local picker=actor.components.playeractionpicker
    local action=house.findAction(picker:GetSceneActions(v,false),ACTIONS.HAUNT)
        or house.findAction(picker:GetSceneActions(v,true),ACTIONS.HAUNT)
    local function blocked()
        state.failed[v.GUID]=math.huge -- A failed approach must not repeatedly lure her away from home.
        state.revision=state.revision+1
    end
    if not action then blocked(); return false end
    local nativeValid=action.validfn
    action.validfn=function(a)
        return actor:HasTag("playerghost") and state.started==nil and actor.components.playercontroller:IsEnabled()
            and usable(actor,v) and (not nativeValid or nativeValid(a))
    end
    action:AddFailAction(function() if not action.wickerCancelled then blocked() end end)
    action:AddSuccessAction(function()
        if action.wickerCancelled then return end
        action.wickerEffect=state.started~=nil or not actor:HasTag("playerghost")
        if not action.wickerEffect then blocked() end
    end)
    house.submit(action,blocked)
    return true
end

function Ghost.Signal(actor)
    local state=memory(actor)
    return (Ghost.Status(actor) or "alive").."/"..state.revision
end

function Ghost.Work(house)
    local actor=house.actor
    local state=memory(actor)
    local phase=Ghost.Status(actor)
    if phase=="recovered" then
        state.episode,state.started,state.source,state.cancelled=nil,nil,nil,nil
        state.failed={}
        return "completed","native resurrection finished and living player controls returned"
    end
    if phase=="dead" then return false,"waiting for the native death sequence",1,"ghost_recovery" end
    if phase=="reviving" then return false,"waiting for the native resurrection to settle",1,"ghost_recovery" end
    if phase~="seeking" then return false end
    local stone=closestStone(house,state)
    if stone and perform(house,state,stone) then return true end
    local function found()
        return actor:HasTag("reviving") and not state.cancelled or closestStone(house,state)~=nil
    end
    local acted,reason,delay,signal=require("wicker_bulb_expedition").GhostReturn(house,found)
    if acted~=nil then return acted,reason,delay,signal end
    local hearth=TheWorld.components.wicker_hearth
    local function rescueBase()
        return house.currentHome and house.currentHome() or hearth and (hearth:GetHome() or hearth.lastHome)
    end
    local home=rescueBase()
    if home and actor:GetPosition():DistSq(home)>6^2 then
        local walking=house:homeward(home,function(action)
            action.wickerStep="RETURN_HOME_FOR_RESCUE"
            action.validfn=function()
                local base=rescueBase()
                return base and base:DistSq(home)<1 and Ghost.Status(actor)=="seeking"
                    and actor.components.playercontroller:IsEnabled()
            end
            house.submit(action)
        end)
        if walking then return true end
        return false,"waiting for a route to the rescue point",5,"ghost_recovery"
    end
    return false,home and "waiting at home for a teammate to revive me" or "waiting for rescue until a home is known",5,"ghost_recovery"
end

return Ghost
