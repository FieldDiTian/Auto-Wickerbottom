-- Re-run the native SG hit and the brain's scheduled repeat in a tiny field.
local native=arg[1] or os.getenv("DST_SCRIPTS")
if not native then print("SKIP work cadence (set DST_SCRIPTS)");return end
local function section(path,pattern)
    local f=assert(io.open(native.."/"..path..".lua","rb"))
    local src=f:read("*a"):gsub("\r\n","\n");f:close()
    return assert(src:match(pattern),pattern)
end
local function yes()return true end
local function no()return false end
local function noop()end
for _,case in ipairs({"repeat","cancel","broken","moved"}) do
    local f=assert(loadfile("playtest/unit/brain_meal_recovery.lua"))("fixture")
    local brain,actor=f.brain,f.actor
    local game=TheWorld.components.wicker_survivor
    TILE_SCALE=4
    EQUIPSLOTS={HANDS="hands",HEAD="head",BODY="body"}
    ACTIONS.MINE={id="MINE"}
    AllRecipes={}
    GetValidRecipe=function(name) return AllRecipes[name] end
    STRINGS={NAMES={}}
    TheWorld.ismastersim=true
    TheWorld.Map.IsAboveGroundAtPoint=yes
    CanEntitySeeTarget=yes
    ShouldItemMimicBeRevealedFor=no
    -- Use game BufferedAction callbacks/validation and the actual MINE.fn.
    dofile(native.."/bufferedaction.lua")
    assert(loadstring(section("actions","(local function DoToolWork.-)ACTIONS%.CHOP%.fn")..
        section("actions","(ACTIONS%.MINE%.fn = function.-\nend)").."\n"..
        section("actions","(ACTIONS%.MINE%.validfn = function.-\nend)")))()
    local EntityScript={}
    setfenv(assert(loadstring(section("entityscript","(function EntityScript:PerformBufferedAction%(%).-\nend)"))),
        setmetatable({EntityScript=EntityScript},{__index=_G}))()
    actor.PerformBufferedAction=EntityScript.PerformBufferedAction
    actor.GetBufferedAction=function(a)return a.bufferedaction end
    actor.ClearBufferedAction=function(a)a.bufferedaction=nil end
    actor.FacePoint=noop
    function actor:PushEvent(event,data)
        if type(self[event])=="function" then self[event](self,data) end
    end
    local now,hitTime=0,7*FRAMES
    local timers={}
    GetTime=function() return now end
    function actor:DoTaskInTime(delay,fn)
        local t={at=now+delay,fn=fn,Cancel=function(task)task.cancel=true end}
        timers[#timers+1]=t
        return t
    end
    local ore={prefab="rock1",GUID=500,IsValid=yes,HasOneOfTags=no,GetPosition=function(o)return o.pos end}
    ore.HasTag=function(_,tag)return tag=="MINE_workable" end
    ore.pos=Vector3(1,0,0)
    ore.Transform={GetWorldPosition=function()return ore.pos:Get() end}
    local work={left=6,GetWorkAction=function()return ACTIONS.MINE end,CanBeWorked=yes,
        GetWorkLeft=function(w)return w.left end,ShouldRecoil=function(_,_,_,n)return false,n end,
        WorkedBy_Internal=function(w,a,n)w.lastworker=a;w.left=w.left-n end}
    ore.components={workable=work}
    local hand={prefab="pickaxe",GUID=501,valid=true,IsValid=function(v)return v.valid end,HasTag=no,OnUsedAsItem=noop,
        replica={inventoryitem={IsHeldBy=yes}},components={equippable={equipslot="hands",IsRestricted=no},
        inventoryitem={owner=actor,GetGrandOwner=function()return actor end},
        tool={CanDoAction=function(_,a)return a==ACTIONS.MINE end,GetEffectiveness=function()return 1 end}}}
    local inv=actor.components.inventory
    inv.equipslots.hands=hand
    inv.GetEquippedItem=function(_,slot)return inv.equipslots[slot] end
    actor.components.playeractionpicker.GetEquippedItemActions=function(_,target,item)
        if target==ore and item==hand then return {BufferedAction(actor,ore,ACTIONS.MINE,hand)} end
        return {}
    end
    local stockSearch=TheSim.FindEntities
    function TheSim:FindEntities(x,y,z,r,tags,...)
        if tags and tags[1]=="MINE_workable" then
            return ore.pos:DistSq(Vector3(x,y,z))<=r*r and {ore} or {}
        end
        return stockSearch(self,x,y,z,r,tags,...)
    end
    actor.components.hunger.current=99
    actor.components.locomotor.arrive_dist=2
    actor.sg={currentstate={name="idle"},statemem={},HasStateTag=no,GetTimeInState=function(s)return now-s.enter end}
    actor.components.playercontroller.DoAction=function(_,action)
        assert(not actor.bufferedaction and action:IsValid(),"cannot accept a second or invalid native action")
        actor.bufferedaction=action
        if action.action==ACTIONS.MINE then
            actor.sg.currentstate={name="mine"}
            actor.sg.statemem={action=action}
            actor.sg.enter=now
        end
    end
    game.playerOrder={id=1,kind="mine",x=1,z=0,user="issuer"}
    brain:Tick()
    assert(actor.bufferedaction and actor.bufferedaction.action==ACTIONS.MINE,case.." missing first swing")
    -- This is the actual stategraph strike, after the stock onenter has bound its action.
    local strike=assert(loadstring("return "..section("stategraphs/SGwilson",'name = "mine",.-TimeEvent%(7 %* FRAMES, (function%(inst%).-\n            end)')))()
    setfenv(strike,setmetatable({PlayMiningFX=noop},{__index=_G}))
    now=hitTime;strike(actor)
    assert(work.left==5 and not actor.bufferedaction)
    local swing=assert(brain.swing,"expected continuation after a settled hit")
    local timer
    for _,t in ipairs(timers) do if t.at==swing.at then timer=t end end
    assert(timer and math.abs(timer.at-14*FRAMES)<.0001)
    if case=="cancel" then
        game.playerOrder.cancel=true
        actor:PushEvent("wicker_order_changed")
    elseif case=="broken" then
        hand.valid=false
        inv.equipslots.hands=nil
    elseif case=="moved" then
        ore.pos=Vector3(40,0,0)
    end
    now=timer.at;timer.fn()
    if case=="repeat" then
        local a=assert(actor.bufferedaction)
        assert(a~=swing.action and a.options.do_not_locomote and a.options.no_predict_fastforward)
        now=now+hitTime;strike(actor)
        assert(work.left==4,"eligible repeat should spend exactly one hit")
    else
        assert(not actor.bufferedaction or actor.bufferedaction.action~=ACTIONS.MINE,case.." buffered an invalid follow-up")
        timer.fn()
        assert(work.left==5,case.." allowed an extra hit on a stale continuation")
    end
end
print("PASS SG mining hit, 14-frame continuation, Guide cancellation, broken tool and target leaving the marked area")
