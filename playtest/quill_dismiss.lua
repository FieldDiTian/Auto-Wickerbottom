package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function noop() end
local function entity(prefab,x,tags)
    local v={prefab=prefab,x=x or 0,tags=tags or {},components={},replica={}}
    function v:IsValid() return not self.gone end
    function v:HasTag(tag) return self.tags[tag] end
    function v:IsNear(other,range) return math.abs(self.x-other.x)<range end
    v.Transform={GetWorldPosition=function() return v.x,0,0 end}
    return v
end
local issuer=entity("wilson",0,{player=true})
local actor=entity("wickerbottom",2,{player=true,wicker_autonomous_survivor=true})
local ordinary=entity("wickerbottom",1,{player=true})
local guide=entity("wicker_command_quill")
guide._wickerGuideActive=true
local ownedBy=issuer
guide.components.inventoryitem={GetGrandOwner=function()return ownedBy end}
guide.replica.inventoryitem={IsGrandOwner=function(_,v)return v==ownedBy end}
local source="pocket"
local function inventory(where)
    return {GetItemSlot=function(_,v)return v==guide and source==where and 1 or nil end}
end
local inv,bag=inventory("pocket"),inventory("backpack")
inv.GetOverflowContainer=function()return bag end
issuer.components.inventory,issuer.HUD,issuer.userid=inv,{},"KU_issuer"
TheWorld={ismastersim=true,components={wicker_survivor={actor=actor}}}
local force=false
local cursor
function inv:GetActiveItem()return cursor end
issuer.replica.inventory=inv
CONTROL_FORCE_ATTACK=1
issuer.components.playercontroller={IsControlPressed=function(_,c)return c==CONTROL_FORCE_ATTACK and force end}
CanEntitySeeTarget=function(_,v)return not v.hidden end
IsEntityDeadOrGhost=function(v)return v:HasTag("playerghost") or v.dead end
package.loaded["languages/loc"]={GetLocaleCode=function()return "en" end}
local action,use,states=nil,nil,{}
ActionHandler=function(a,state)assert(a==action and state=="give");return a end
require("wicker_quill_dismiss").Register({
    AddAction=function(id,name,fn)
        assert(id=="WICKER_DISMISS" and name=="Dismiss Wickerbottom")
        action={id=id,code=42,mod_name="wicker",fn=fn};return action
    end,
    AddComponentAction=function(kind,component,fn)assert(kind=="USEITEM" and component=="spellbook");use=fn end,
    AddStategraphActionHandler=function(sg,a)assert(a==action);states[sg]=true end,
})
assert(states.wilson and states.wilson_client)
local function pick(item,resident,right)
    local acts={}
    use(item,issuer,resident,acts,right)
    if acts[1] then return {action=acts[1],doer=issuer,invobject=item,target=resident} end
end
local function execute(a)return a and a.action.fn(a) end
-- A normal click, ordinary weapon, or another Wickerbottom cannot dismiss.
local axe=entity("axe")
cursor=guide;source="cursor"
assert(not pick(guide,actor,true))
force=true
assert(not pick(guide,actor,false) and not pick(axe,actor,true) and not pick(guide,ordinary,true))
local selected=assert(pick(guide,actor,true))
cursor=axe;assert(not pick(guide,actor,true))
cursor=nil;source="pocket";force=false
assert(pick(guide,actor,true),"controller's use-item-on-scene selects the pocket item without a cursor")
local drops,rituals,success={},0,0
local cargo={active=entity("twigs"),itemslots={[2]=entity("wicker_summoning_papyrus")},equipslots={body=entity("backpack")}}
cargo.active.count=40
local stack,paper,bagItem=cargo.active,cargo.itemslots[2],cargo.equipslots.body
bagItem.inside=entity("seeds")
function cargo:GetActiveItem()return self.active end
actor.components.inventory=cargo
local travel={Dismiss=function(self,target,drop)
    assert(target==actor and not self.dismissing)
    self.dismissing=true
    local ok=drop(actor)
    self.dismissing=nil
    if ok then actor.gone=true;success=success+1 end
    return ok
end}
TheWorld.components.wicker_shard_travel=travel
for _,v in ipairs({stack,paper,bagItem}) do v.components.inventoryitem={owner=actor} end
function cargo:DropItem(v,all,scatter)
    assert(all and scatter and not drops[v]);drops[v]=true;v.components.inventoryitem.owner=nil
    if v==self.active then self.active=nil end
    for _,t in ipairs({self.itemslots,self.equipslots}) do for k,item in pairs(t) do if item==v then t[k]=nil end end end
    if v==paper and not travel.dismissing then rituals=rituals+1 end
end
source="chest";assert(not execute(selected))
source="pocket";ownedBy=ordinary;assert(not execute(selected));ownedBy=issuer
issuer.dead=true;assert(not execute(selected));issuer.dead=nil
issuer.tags.playerghost=true;assert(not execute(selected));issuer.tags.playerghost=nil
issuer.userid="";assert(not execute(selected));issuer.userid="KU_issuer"
actor.hidden=true;assert(not execute(selected));actor.hidden=nil
actor.x=12;assert(not execute(selected) and not pick(guide,actor,true));actor.x=2
TheWorld.components.wicker_survivor.actor=ordinary;assert(not execute(selected))
TheWorld.components.wicker_survivor.actor=actor
paper.components.inventoryitem.islockedinslot=true
source="backpack";assert(not execute(selected) and not next(drops))
paper.components.inventoryitem.islockedinslot=false
actor.tags.playerghost=true
cursor=guide;source="cursor";force=true
assert(execute(pick(guide,actor,true)) and not execute(selected))
assert(success==1 and actor.gone and drops[stack] and stack.count==40 and drops[bagItem] and drops[paper])
assert(not drops[bagItem.inside] and rituals==0 and cursor==guide)
print("PASS native Guide use-on-resident action, force modifier on cursor, controller pocket use, nearby singleton and exact drops")
