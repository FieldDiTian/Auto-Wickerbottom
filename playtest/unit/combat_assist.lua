-- Fighting beside the Guide holder: which creature she joins in on, and
-- the swings aimed at the player that she need not dodge.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
FRAMES=1/30
local now=0
function GetTime() return now end
EQUIPSLOTS={HANDS="hands"}
local function pos(x,z) return {x=x,z=z,Get=function(p) return p.x,0,p.z end} end
local function mob(name,x,z,target,tags)
    local v={prefab=name,p=pos(x,z),tags=tags or {},components={combat={target=target}}}
    function v:HasTag(t) return self.tags[t]==true end
    function v:GetDistanceSqToPoint(px,_,pz) return (self.p.x-px)^2+(self.p.z-pz)^2 end
    return v
end
local player={userid="KU_1",components={combat={},health={IsDead=function() return false end}}}
function player:IsValid() return true end
function player:HasTag() return false end
function player:IsInLimbo() return false end
AllPlayers={player}
local her={}
local world={}
TheSim={FindEntities=function(_,_,_,r) local out={} for _,v in ipairs(world) do out[#out+1]=v end return out end}
package.loaded.wicker_combat={Huntable=function(_,v) return not v.protected end}
local Assist=require("wicker_combat_assist")
local Stance=require("wicker_combat_stance")
assert(Assist.Player("KU_1")==player and Assist.Player("KU_2")==nil)
local spider=mob("spider",2,0,player)
local idle=mob("spider",1,0,nil)
local df=mob("dragonfly",6,0,player,{epic=true})
world={spider,idle,df}
assert(Assist.Foe(her,player,pos(0,0))==df,"a boss on the player comes first")
world={spider,idle}
assert(Assist.Foe(her,player,pos(0,0))==spider,"an idle creature is left alone")
player.components.combat.target=idle
assert(Assist.Foe(her,player,pos(0,0))==idle,"the one the player hits counts")
player.components.combat.target=nil
local pet=mob("spider",1,0,player); pet.protected=true
world={pet}
assert(Assist.Foe(her,player,pos(0,0))==nil,"never a protected creature")
Stance.Assist(spider,2)
assert(Stance.Assisted(spider)); now=3; assert(not Stance.Assisted(spider),"a joined fight lapses without a new look")

package.loaded.wicker_combat=nil
local Profiles=require("wicker_combat_profiles")
local p=Profiles.Get({prefab="dragonfly"})
local swing={prefab="dragonfly",sg={currentstate={name="attack"},statemem={target=player}},components={combat={target=player}}}
assert(Profiles.AimedAway(her,swing,p),"its swing at the player is not hers to dodge")
swing.sg.statemem.target=her
assert(not Profiles.AimedAway(her,swing,p),"its swing at her is")
swing.sg.currentstate.name="pound"
swing.sg.statemem.target=player
assert(not Profiles.AimedAway(her,swing,p),"the pound rings hit everyone")
assert(not Profiles.OnHer(her,swing,p) and Profiles.OnHer(her,swing,Profiles.Get({prefab="bearger"})),"bearger swipes hit all around")

local Gear=require("wicker_combat_gear")
local staff={prefab="icestaff3",icestaff_coldness=3,components={finiteuses={GetUses=function() return 4 end}}}
function staff:HasTag(t) return t=="icestaff" end
local h={actor={components={inventory={GetEquippedItem=function() return nil end,FindItems=function(_,fn) return fn(staff) and {staff} or {} end}}}}
local s,cold=Gear.IceStaff(h)
assert(s==staff and cold==3,"an upgraded staff adds more coldness a shot")
print("PASS assist target choice, aimed swings and the ice staff")
