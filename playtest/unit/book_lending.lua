-- Players near Wickerbottom borrow her bookbuilder tag and return it on leaving.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function entity(x,tags)
    local e={x=x,tags=tags or {},events={},components={health={IsDead=function() return false end}}}
    function e:IsValid() return true end
    function e:HasTag(t) return self.tags[t]==true end
    function e:AddTag(t) self.tags[t]=true end
    function e:RemoveTag(t) self.tags[t]=nil end
    function e:GetDistanceSqToInst(o) return (self.x-o.x)^2 end
    function e:PushEvent(name) self.events[name]=(self.events[name] or 0)+1 end
    return e
end
local function netbool() local n={v=false}; function n:set(v) self.v=v end; function n:value() return self.v end; return n end
local actor=entity(0,{bookbuilder=true})
local guest=entity(5); guest._wickerBookcraftNet=netbool()
local wicker=entity(3,{bookbuilder=true}) -- a real Wickerbottom player
AllPlayers={actor,guest,wicker}
local world={components={wicker_survivor={actor=actor}}}
local recipes={bookstation={name="bookstation",builder_tag="bookbuilder",placer="bookstation_placer",
    ingredients={{type="livinglog",amount=2},{type="papyrus",amount=4}}},
    book_sleep={name="book_sleep",builder_tag="bookbuilder",ingredients={}},axe={name="axe",ingredients={}}}
function GetValidRecipe(n) return recipes[n] end
function RoundBiasedUp(v) return math.floor(v+.5) end
local spawned={}
function SpawnPrefab(p)
    local it={prefab=p,Transform={SetPosition=function(self,x,y,z) end}}
    it.components={stackable={maxsize=40,size=1,SetStackSize=function(self,n) self.size=n end}}
    spawned[#spawned+1]=it
    return it
end
local Lending=require("wicker_book_lending")

Lending.Update(world)
assert(guest:HasTag("bookbuilder") and guest._wickerBookcraftNet:value(),"a nearby player borrows bookcraft")
assert(guest.events.refreshcrafting==1,"the crafting menu refreshes once")
assert(actor:HasTag("bookbuilder") and not actor._wickerBorrowedBookcraft,"the bot keeps her own tag")

-- Slack past the grant radius keeps the tag; past it the tag goes back.
guest.x=9; Lending.Update(world)
assert(guest:HasTag("bookbuilder") and guest.events.refreshcrafting==1)
guest.x=11; Lending.Update(world)
assert(not guest:HasTag("bookbuilder") and not guest._wickerBookcraftNet:value() and guest.events.refreshcrafting==2)
guest.x=9; Lending.Update(world)
assert(not guest:HasTag("bookbuilder"),"re-entry needs the grant radius")

-- A real Wickerbottom never loses her tag, near or far.
wicker.x=50; Lending.Update(world)
assert(wicker:HasTag("bookbuilder") and not wicker._wickerBorrowedBookcraft)

-- Ghosts, a dead bot or no bot on this shard return borrowed tags.
guest.x=2; Lending.Update(world); assert(guest:HasTag("bookbuilder"))
guest.tags.playerghost=true; Lending.Update(world); assert(not guest:HasTag("bookbuilder"))
guest.tags.playerghost=nil; Lending.Update(world); assert(guest:HasTag("bookbuilder"))
actor.components.health.IsDead=function() return true end
Lending.Update(world); assert(not guest:HasTag("bookbuilder"))
actor.components.health.IsDead=function() return false end
world.components.wicker_survivor.actor=nil
Lending.Update(world); assert(not guest:HasTag("bookbuilder") and wicker:HasTag("bookbuilder"))

-- Borrowers know every book recipe without a station; stock rules otherwise.
local Builder={KnowsRecipe=function(self,r) return "stock" end}
local Replica={KnowsRecipe=function(self,r) return "stock" end}
Lending.PatchBuilders(Builder,Replica); Lending.PatchBuilders(Builder,Replica)
world.components.wicker_survivor.actor=actor
guest.x=2; guest.tags.playerghost=nil; Lending.Update(world)
local server=setmetatable({inst=guest},{__index=Builder})
assert(server:KnowsRecipe("book_sleep")==true and server:KnowsRecipe(recipes.bookstation)==true)
assert(server:KnowsRecipe("axe")=="stock","other recipes keep the stock tech rules")
assert(setmetatable({inst=wicker},{__index=Builder}):KnowsRecipe("book_sleep")=="stock","a real Wickerbottom keeps stock rules")
local client=setmetatable({inst=guest},{__index=Replica})
guest.components.builder=nil
assert(client:KnowsRecipe("book_sleep")==true,"a remote client's menu follows the netvar")
guest._wickerBookcraftNet:set(false)
assert(client:KnowsRecipe("book_sleep")=="stock")
guest._wickerBookcraftNet:set(true)

-- A bookcase paid for near her stays placeable after walking away.
local buffered={bookstation=true}
guest.components.builder={buffered_builds=buffered,ingredientmod=1,SetBuildBuffered=function(self,n,v) self.buffered_builds[n]=v or nil end}
guest.Transform={GetWorldPosition=function() return guest.x,0,0 end}
guest.x=40; Lending.Update(world)
assert(guest:HasTag("bookbuilder"),"keeps the tag while a paid bookcase waits")
buffered.bookstation=nil; Lending.Update(world)
assert(not guest:HasTag("bookbuilder"),"returns it once placed")

-- A ghost cannot place it: the materials come back instead of vanishing.
guest.x=2; Lending.Update(world); buffered.bookstation=true
guest.tags.playerghost=true; Lending.Update(world)
assert(not guest:HasTag("bookbuilder") and not buffered.bookstation)
local back={}
for _,it in ipairs(spawned) do back[it.prefab]=(back[it.prefab] or 0)+it.components.stackable.size end
assert(back.livinglog==2 and back.papyrus==4,"refunds the paid ingredients")
print("PASS book lending: nearby players borrow bookcraft with no station, keep it for a paid bookcase, real Wickerbottom keeps hers")
