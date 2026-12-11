-- The dropped Guide uses the vanilla books bank, size and float, with the
-- baked shadow in its own books01 frame instead of a spawned shadow plume.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
package.loaded["wicker_summoning"]={BURN_SECONDS=3}
package.loaded["wicker_guide_animation"]={atlas="images/inventoryimages/wicker_command_book.xml"}
package.loaded["wicker_quill_ui"]={Configure=function() end}

local assets,spawned,floats={}, {}, {}
function Asset(kind,path) assets[#assets+1]=kind..":"..path return path end
function Prefab(name,fn,_,deps) return {name=name,fn=fn,deps=deps or {}} end
TUNING={SMALL_FUEL=1}

local function entity()
    local inst={components={},tasks={},events={}}
    local anim={}
    inst.AnimState={
        SetBank=function(_,v) anim.bank=v end,
        SetBuild=function(_,v) anim.build=v end,
        PlayAnimation=function(_,v) anim.anim=v end,
    }
    inst.anim=anim
    inst.entity={AddTransform=function() end,AddAnimState=function() end,AddNetwork=function() end,
        SetPristine=function() end,SetParent=function() end}
    function inst:AddComponent(name)
        local c={SetOnTakenFn=function() end}
        if name=="inventoryitem" then c.ChangeImageName=function() end end
        self.components[name]=c
        return c
    end
    function inst:ListenForEvent(event,fn) self.events[event]=fn end
    function inst:DoTaskInTime(_,fn) self.tasks[#self.tasks+1]=fn end
    function inst:IsInLimbo() return false end
    inst.tags={}
    function inst:AddTag(tag) self.tags[tag]=true end
    function inst:HasTag(tag) return self.tags[tag]==true end
    return inst
end
function CreateEntity() return entity() end
function MakeInventoryPhysics() end
function MakeInventoryFloatable(inst,size,offset,scale,swap_bank,float_index,swap_data)
    floats[inst]={size=size,offset=offset,scale=scale,swap_bank=swap_bank,float_index=float_index,swap_data=swap_data}
end
function SpawnPrefab(name)
    spawned[#spawned+1]=name
    local fx=entity()
    fx.Transform={SetScale=function() end}
    fx.Follower={FollowSymbol=function() end}
    function fx:IsValid() return true end
    return fx
end
TheWorld={ismastersim=true,components={wicker_guide_registry={
    NewKey=function() return 1 end,Built=function() end,Removed=function() end,Track=function() end}}}

local prefabs={dofile("autonomous_wickerbottom/scripts/prefabs/wicker_singularity.lua")}
local byName={}
for _,p in ipairs(prefabs) do byName[p.name]=p end

local function has(list,value)
    for _,v in ipairs(list) do if v==value then return true end end
end
assert(has(assets,"ANIM:anim/books.zip") and has(assets,"ANIM:anim/wicker_command_book.zip"))

local guide=byName.wicker_command_quill.fn()
assert(guide:HasTag("bookcabinet_item"),"the stock bookcase accepts the Guide")
assert(guide.anim.bank=="books" and guide.anim.build=="wicker_command_book" and guide.anim.anim=="book_brimstone")
local float=floats[guide]
-- Same call as prefabs/books.lua: MakeInventoryFloatable(inst, "med", nil, 0.75, nil, nil, swap_data)
assert(float.size=="med" and float.offset==nil and float.scale==.75 and float.swap_bank==nil and float.float_index==nil)
assert(float.swap_data.bank=="books" and float.swap_data.anim=="book_brimstone")
for _,task in ipairs(guide.tasks) do task(guide) end
if guide.events.exitlimbo then guide.events.exitlimbo(guide) end
assert(not has(spawned,"tophat_shadow_fx"),"the Guide's shadow is baked into its book frame")
assert(not has(byName.wicker_command_quill.deps,"tophat_shadow_fx"))

local paper=byName.wicker_summoning_papyrus.fn()
assert(paper.anim.bank=="wicker_summoning_papyrus" and paper.anim.anim=="idle")
for _,task in ipairs(paper.tasks) do task(paper) end
assert(has(spawned,"tophat_shadow_fx"),"the summoning paper keeps its shadow plume")
print("guide ground ok")
