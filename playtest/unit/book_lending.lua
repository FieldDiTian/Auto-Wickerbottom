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
print("PASS book lending: nearby players borrow bookcraft, return it on leaving, real Wickerbottom keeps hers")
