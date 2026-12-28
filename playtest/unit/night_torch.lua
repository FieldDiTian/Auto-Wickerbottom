-- Between blows at a giant in the dark she holds a torch; for the blow, the weapon.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
FRAMES=1/30
EQUIPSLOTS={HANDS="hands",BODY="body",HEAD="head"}
ACTIONS={EQUIP={id="EQUIP"},UNEQUIP={id="UNEQUIP"},ATTACK={id="ATTACK"}}
local now=0
function GetTime() return now end
function BufferedAction(_,_,action,item) return {action=action,item=item} end
TheWorld={state={isnight=true}}
local lit=false
package.loaded["wicker_dark"]={LitHere=function() return lit end}
local Movement=require("wicker_combat_movement")
local torch={prefab="torch",components={fueled={currentfuel=75}}}
local sword={prefab="nightsword",components={}}
local held,pack,act,swinging=sword,{torch},nil,false
local actor={components={inventory={GetEquippedItem=function() return held end,
    FindItems=function(_,f) local o={} for _,i in ipairs(pack) do if f(i) then o[#o+1]=i end end return o end}},
    sg={HasStateTag=function(_,t) return swinging and t=="abouttoattack" end},GetBufferedAction=function() return act end,
    PushBufferedAction=function(_,a) pack={held}; held=a.item end}
local epic=true
local boss={HasTag=function(_,t) return epic and t=="epic" end}
local danger=false
local Profiles={Danger=function() return danger end,Recovering=function() return false end}
local run={}
local function tick() Movement.Glow({actor=actor},boss,{},run,Profiles) end
local function rearm() held,pack,run.armed=sword,{torch},nil end
tick(); assert(held==sword,"a moment for the blow")
now=1; act={action=ACTIONS.ATTACK}; danger=true; tick(); assert(held==sword,"not in the middle of it"); act=nil
swinging=true; tick(); assert(held==sword); swinging=false
tick(); assert(held==torch,"the torch for the dodge")
rearm(); danger=false; tick(); now=3; tick(); assert(held==torch,"no longer than a second or so in the dark")
rearm(); lit=true; tick(); now=6; tick(); assert(held==sword,"by a fire she keeps the weapon"); lit=false
epic=false; tick(); now=9; tick(); assert(held==sword,"only for giants"); epic=true
torch.components.fueled.currentfuel=3; assert(not Movement.Torch(actor),"a stub is no light")
torch.components.fueled.currentfuel=75; TheWorld.state.isnight=false; assert(not Movement.Torch(actor),"nor needed by day")
-- With the torch in her hand she was "no weapon" at every look, a sound spear in
-- the pack, and two nights running the Deerclops only chased her (E05).
do
    TheWorld.state.isnight,TheWorld.HasTag=true,function() return false end
    package.loaded["wicker_light_gear"]={Working=function() return true end,IsPrefab=function(n) return n=="torch" end}
    package.loaded["wicker_dark"].Moonlit=function() return false end
    local Gear=require("wicker_combat_gear")
    torch.components.equippable={ShouldPreventUnequipping=function() return false end}
    sword.components.equippable={equipslot="hands",IsRestricted=function() return false end}
    held,pack=torch,{sword}
    assert(Gear.Swappable(actor,sword,boss),"the torch gives way for the blow")
    epic=false; assert(not Gear.Swappable(actor,sword,boss),"but not to a lesser foe"); epic=true
    assert(not Gear.Swappable(actor,sword),"nor to a cane or a tool")
    torch.components.fueled.currentfuel=3; assert(not Gear.Swappable(actor,sword,boss),"nor when it is nearly out")
end
print("PASS torch between blows at night")
