-- Fighting beside the Guide holder (follow and stand-by). The player leads
-- the fight; she joins in on the creature fighting them, or the one they
-- are fighting, but only within a leash of her post: on stand-by she keeps
-- to the spot the player picked (outside the lavae's reach at a walled
-- dragonfly arena), following she stays with the player. The stance still
-- decides whether she takes a fight (hold ground stands; survival first
-- leaves what she can outrun).
local Stance=require("wicker_combat_stance")
local Assist={}
local LEASH=12
-- A boss fight the player is in moves about: a crystal warg kited by its
-- player ran 13-22 from her post, and on a leash of 12 plus its reach she
-- stood at the post through most of it (9-24 swings a fight). Such a boss
-- is joined within 25 of the post; anything else keeps the leash.
local BOSS_LEASH=25
local HOLD=2        -- seconds a chosen foe stays an enemy without a new look
local omit={"INLIMBO","FX","NOCLICK","playerghost","player","wall","structure"}

function Assist.Player(userid)
    for _,p in ipairs(AllPlayers or {}) do
        if p.userid==userid then return p end
    end
end

function Assist.Usable(p)
    return p~=nil and p:IsValid() and not p:HasTag("playerghost") and not p:IsInLimbo()
        and p.components.health~=nil and not p.components.health:IsDead()
end

-- The creature to fight next to player, within leash of anchor: a boss
-- first, then the one the player is hitting, then the nearest of those on
-- the player or on her. A boss counts out to the leash plus its attack
-- range (an armored deerclops strikes from 13), and to BOSS_LEASH while
-- the player is in the fight with it.
function Assist.Foe(actor,player,anchor,leash)
    if not Assist.Usable(player) then return nil end
    local Combat=require("wicker_combat")
    local mine=player.components.combat and player.components.combat.target
    local best,score
    leash=leash or LEASH
    for _,v in ipairs(TheSim:FindEntities(anchor.x,0,anchor.z,math.max(leash+14,BOSS_LEASH),{"_combat","_health"},omit)) do
        local c=v.components.combat
        local epic=v:HasTag("epic")
        local reach=leash+(epic and math.min(14,c.attackrange or 0) or 0)
        if epic and (c.target==player or v==mine) then reach=math.max(reach,BOSS_LEASH) end
        if v:GetDistanceSqToPoint(anchor:Get())<=reach*reach
            and (c.target==player or v==mine or c.target==actor) and Combat.Huntable(actor,v) then
            local s=(v:HasTag("epic") and 100 or 0)+(v==mine and 10 or 0)-v:GetDistanceSqToPoint(anchor:Get())/100
            if not score or s>score then best,score=v,s end
        end
    end
    return best
end

-- One step of the fight beside player. Returns as Combat.Work does; false
-- with no reason when there is nothing to join.
function Assist.Work(h,player,anchor,leash)
    local foe=Assist.Foe(h.actor,player,anchor,leash)
    if not foe then return false end
    Stance.Assist(foe,HOLD)
    local Combat=require("wicker_combat")
    local acted,why,delay,signal=Combat.Work(h,foe)
    if acted then return true end
    -- A real refusal, not a wait inside the fight.
    if why and not signal and (h.assistSaid~=why or GetTime()-(h.assistAt or 0)>10) then
        h.assistSaid,h.assistAt=why,GetTime()
        print(string.format("[Wickerbot] ASSIST %s declined: %s",foe.prefab,tostring(why)))
    end
    if signal then return false,why,delay,signal end
    -- A creature without a fight profile of its own (a pigman, a merm):
    -- the stock attack, as a hunt opens. A profiled one that the duel
    -- declined stays declined: the stance said no.
    if require("wicker_combat_duel").Profile(foe) or require("wicker_combat_timing").Kind(foe) then return false end
    local opened=Combat.HuntOpen(h,foe,function() return Stance.Assisted(foe) end)
    if opened then return true end
    return false
end

return Assist
