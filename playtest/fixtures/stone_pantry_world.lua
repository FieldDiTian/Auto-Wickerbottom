-- Execute once in the isolated pig_village_world session, after the pig trip.
-- PIGCASE is set only by that fixture. The observer never issues bot actions.
local f=assert(PIGCASE,"isolated pig village fixture required")
assert(f.verified,"wait for the pig-village observer to verify its salt-box stock")
local a,hearth,home,chest=f.a,f.h,f.home,f.chest
local st=f.o.pigVillage
assert(a:IsValid() and not a:HasTag("playerghost") and not st.trip and st.last and st.last.brought>0)
assert(not rawget(_G,"STONE_PANTRY_QA"),"stone pantry fixture already running")
local raw="rock_avocado_fruit_ripe"
local salt=assert(TheSim:FindEntities(home.x,0,home.z,18,{"saltbox"})[1],"fixture salt box missing")
local c=salt.components.container
local function totals()
    local total=0
    for i=1,c:GetNumSlots() do
        local v=c:GetItemInSlot(i)
        if v and v.prefab==raw and v.components.perishable:IsFresh() then total=total+v.components.stackable:StackSize() end
    end
    return total
end
local before=totals()
assert(before>0 and before<=60,"expected first scenario's protected salt stock")
local shelf=SpawnPrefab("treasurechest")
shelf.Transform:SetPosition(f.site:Get())
local n=before
for i=1,c:GetNumSlots() do
    local v=c:GetItemInSlot(i)
    if n>0 and v and v.prefab==raw and v.components.perishable:IsFresh() then
        local portion=v.components.stackable:Get(math.min(n,v.components.stackable:StackSize()))
        if portion.components.inventoryitem.owner==salt then c:RemoveItem(portion,true) end
        n=n-portion.components.stackable:StackSize()
        assert(shelf.components.container:GiveItem(portion))
    end
end
assert(totals()==0)
-- Release the first scenario's explicit override and exercise the default target.
hearth.targets[raw]=nil
hearth:SetTarget("poop",0)
local goal=40
local nativeStack=TUNING.STACK_SIZE_SMALLITEM
local source=chest.components.container
local chestInput,groundInput=0,0
local actorPoint=a:GetPosition()
if actorPoint:DistSq(home)>8^2 then actorPoint=home+Vector3(0,0,3) end -- First scenario's departure point.
for i=1,math.ceil(100/nativeStack) do
    local n=math.min(nativeStack,100-(i-1)*nativeStack)
    local v=assert(SpawnPrefab("rock_avocado_fruit"))
    v.components.stackable:SetStackSize(n)
    if source:CanAcceptCount(v,n)>=n then
        local _,before=source:Has(v.prefab,1)
        assert(source:GiveItem(v,nil,nil,false),"fixture chest rejected stone fruit")
        local _,after=source:Has("rock_avocado_fruit",1)
        assert(after-before==n,"fixture shell transfer incomplete")
        chestInput=chestInput+n
    else
        assert(actorPoint:DistSq(home)<=8^2 and TheWorld.Map:IsPassableAtPoint(actorPoint:Get())
            and not TheWorld.Map:IsPointNearHole(actorPoint),"safe returned position required for overflow")
        v.Transform:SetPosition(actorPoint:Get())
        groundInput=groundInput+n
    end
end
print("[StonePantryQA] SHELL_SUPPLY",chestInput,groundInput)
-- A plain pick has 33 native uses. Supply one pick and enough ordinary
-- ingredients for the bot to craft replacements while working the 100 shells.
local starter=f.give("pickaxe",1)
assert(starter.components.finiteuses:GetUses()>0)
local recipe=assert(GetValidRecipe("pickaxe"))
local replacements=math.ceil(100/starter.components.finiteuses:GetUses())
for _,ing in ipairs(recipe.ingredients) do
    local v=assert(SpawnPrefab(ing.type))
    local needed=replacements*math.max(1,RoundBiasedUp(ing.amount*a.components.builder.ingredientmod))
    assert(v.components.stackable and needed<=v.components.stackable.maxsize)
    v.components.stackable:SetStackSize(needed)
    v.Transform:SetPosition(actorPoint:Get())
    local at="ground"
    if source:CanAcceptCount(v,needed)>=needed then
        local _,before=source:Has(ing.type,1)
        assert(source:GiveItem(v,nil,nil,false))
        local _,after=source:Has(ing.type,1)
        assert(after-before==needed)
        at="treasurechest"
    end
    print("[StonePantryQA] TOOL_MATERIAL",ing.type,needed,at)
end
f.give("meat_dried",8)
local q={hits=0,opened=0,salted=0,deposits=0,largest=0,initial=totals(),prev=totals()}
rawset(_G,"STONE_PANTRY_QA",q)
a:ListenForEvent("working",function(_,d)
    if q.done or not d or not d.target or d.target.prefab~="rock_avocado_fruit" then return end
    local v=d.target
    local n=v.components.stackable:StackSize()
    q.hits=q.hits+1
    a:DoTaskInTime(0,function()
        local used=n-(v:IsValid() and v.components.stackable:StackSize() or 0)
        if used>0 then q.opened=q.opened+used end
        print("[StonePantryQA] MINE",n,used,q.opened)
    end)
end)
q.watch=TheWorld:DoPeriodicTask(.4,function()
    local current=totals()
    if current~=q.prev then
        local gained=math.max(0,current-q.prev)
        q.salted=q.salted+gained
        if gained>0 then q.deposits=q.deposits+1;q.largest=math.max(q.largest,gained) end
        print("[StonePantryQA] SALT",q.prev,current,q.salted)
    end
    q.prev=current
    local j=f.o.stonePantry
    if current>=goal and q.opened>0 and q.largest>=math.min(goal,nativeStack) and j and j.produced>0 then
        print("[StonePantryQA] PASS",q.initial,current,q.hits,q.opened,j.produced,j.rocks,j.sprouts,q.largest,q.deposits)
        q.done=true
        q.watch:Cancel()
    end
end)
print("[StonePantryQA] START",q.initial,goal,salt.GUID)
