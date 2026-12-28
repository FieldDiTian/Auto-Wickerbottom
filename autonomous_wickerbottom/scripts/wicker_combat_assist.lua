-- Fighting beside the Guide holder (follow and stand-by). The player leads
-- the fight; she joins in on the creature fighting them, or the one they
-- are fighting. The leash filters targets relative to the post or player.
-- A defensive tile is handled separately and never borrows player targets.
local Targets=require("wicker_combat_targets")
local Assist={}
local LEASH=12
-- A boss fight the player is in moves about: a crystal warg kited by its
-- player ran 13-22 from her post, and on a leash of 12 plus its reach she
-- stood at the post through most of it (9-24 swings a fight). Such a boss
-- is joined within 25 of the post; anything else keeps the leash.
local BOSS_LEASH=25
local HOLD=2        -- seconds a chosen foe stays an enemy without a new look
local omit={"INLIMBO","FX","NOCLICK","playerghost","player","wall","structure"}

-- Only these local, repeatable attack windows work without owning the
-- encounter. Other documented bosses share the Guide's plain attack.
local modes={}
for _,name in ipairs({"leif","leif_sparse","spiderqueen","lordfruitfly","warg","deerclops",
    "moose","antlion","bearger","mutatedbearger","mutateddeerclops","mutatedwarg"}) do
    modes[name]="duel"
end
for _,name in ipairs({"beequeen","dragonfly","eyeofterror","twinofterror1","twinofterror2",
    "klaus","daywalker","daywalker2","stalker","stalker_forest","toadstool","toadstool_dark",
    "minotaur","stalker_atrium","shadow_knight","shadow_bishop","shadow_rook","crabking",
    "malbatross","sharkboi","vault_pillar_guard","bat_boss","bat_boss_shadow","rocky_boss",
    "rocky_boss_shadow","worm_boss","worm_boss_shadow","wagboss_robot","alterguardian_phase1_lunarrift",
    "alterguardian_phase1","alterguardian_phase2","alterguardian_phase3","alterguardian_phase4_lunarrift",
    "charlie_boss","shrouden"}) do
    modes[name]="generic"
end
function Assist.Mode(v) return modes[v.prefab] end

function Assist.Player(userid)
    for _,p in ipairs(AllPlayers or {}) do
        if p.userid==userid then return p end
    end
end

function Assist.Usable(p)
    return p~=nil and p:IsValid() and not p:HasTag("playerghost") and not p:IsInLimbo()
        and p.components.health~=nil and not p.components.health:IsDead()
end

local function within(v,player,anchor,leash)
    local c=v.components.combat
    local epic=v:HasTag("epic") or modes[v.prefab]~=nil
    local reach=(leash or LEASH)+(epic and math.min(14,c.attackrange or 0) or 0)
    local mine=player.components.combat and player.components.combat.target
    if epic and (c.target==player or v==mine) then reach=math.max(reach,BOSS_LEASH) end
    return v:GetDistanceSqToPoint(anchor:Get())<=reach*reach
end

-- The creature to fight next to player, within leash of anchor: a boss
-- first, then the one the player is hitting, then the nearest of those on
-- the player or on her. A boss counts out to the leash plus its attack
-- range (an armored deerclops strikes from 13), and to BOSS_LEASH while
-- the player is in the fight with it.
function Assist.Foe(actor,player,anchor,leash,escort)
    if not Assist.Usable(player) then return nil end
    local Combat=require("wicker_combat")
    local mine=player.components.combat and player.components.combat.target
    local best,score
    leash=leash or LEASH
    for _,v in ipairs(TheSim:FindEntities(anchor.x,0,anchor.z,math.max(leash+14,BOSS_LEASH),{"_combat","_health"},omit)) do
        local c=v.components.combat
        if (not escort or escort(v)) and within(v,player,anchor,leash)
            and (c.target==player or v==mine or c.target==actor) and Combat.Huntable(actor,v,modes[v.prefab]) then
            local s=((v:HasTag("epic") or modes[v.prefab]) and 100 or 0)+(v==mine and 10 or 0)-v:GetDistanceSqToPoint(anchor:Get())/100
            if not score or s>score then best,score=v,s end
        end
    end
    return best
end

-- One step of the fight beside player. Returns as Combat.Work does; false
-- with no reason when there is nothing to join.
function Assist.Work(h,player,anchor,leash,guard,escort)
    local foe=Assist.Foe(h.actor,player,anchor,leash,escort)
    if not foe then return false end
    local owner=TheWorld.components.wicker_survivor
    local post=owner.standby or owner.follow
    if not escort and (not post or post.defend or post.user~=player.userid) or owner.moveOrder then return false end
    -- Keep the short retarget grace, but never chase after a cancelled
    -- post, a departed holder, a forced move or an enemy beyond the leash.
    local function valid(v)
        if owner.moveOrder or (owner.standby or owner.follow)~=post or not Assist.Usable(player)
            or not v:IsValid() or not v.components.combat then return false end
        return (not escort or escort(v)) and within(v,player,owner.follow==post and player:GetPosition() or anchor,leash)
    end
    local mode=modes[foe.prefab]
    Targets.Assist(foe,HOLD,mode,valid)
    if mode=="duel" and guard and guard(h,foe) then return true end
    local Combat=require("wicker_combat")
    local acted,why,delay,signal=Combat.Work(h,foe)
    if acted then return true end
    -- A real refusal, not a wait inside the fight.
    if why and not signal and (h.assistSaid~=why or GetTime()-(h.assistAt or 0)>10) then
        h.assistSaid,h.assistAt=why,GetTime()
        print(string.format("[Wickerbot] ASSIST %s declined: %s",foe.prefab,tostring(why)))
    end
    return false,why,delay,signal
end

-- Bind only the observed incoming target, never a standing hunt order.
function Assist.Defend(h,v,valid)
    local mode=modes[v.prefab]
    local combat=require("wicker_combat")
    if not valid(v) or not combat.Huntable(h.actor,v,mode) then return false end
    -- The solo defender must first run into melee range. Keep the
    -- event/order predicate live throughout the walk and actual swing.
    local a=h.actor
    local walk=a.components.locomotor and math.sqrt(a:GetDistanceSqToInst(v))/a.components.locomotor:GetRunSpeed() or 0
    Targets.Assist(v,HOLD+walk,mode,valid)
    return combat.Work(h,v)
end

return Assist
