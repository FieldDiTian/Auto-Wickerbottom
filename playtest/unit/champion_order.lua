-- Exercise the observer embedded in the console fixture without booting
-- its world or sending a synthetic command to the server.
local file=assert(io.open("playtest/fixtures/champion.lua","r"))
local observer=assert(file:read("*a"):match("(local function observeOrder%(j%).-\nend)"))
file:close()
local observe=assert(loadstring("local a,owner=...\n"..observer.."\nreturn observeOrder"))
local dead=false
local actor={components={health={IsDead=function() return dead end}}}
local previous={reason="victory"}
local owner={lastCommitment=previous}
local sample=observe(actor,owner)
local function trial()
    return {deferredOrder={id=7},deferredID=7,previousRelease=previous}
end
local j=trial()
owner.playerOrder={id=8}
sample(j)
assert(not j.promoted and not j.earlyOrder)
owner.playerOrder=nil
owner.lastCommitment={reason="victory"}
sample(j)
assert(not j.promoted,"an empty queue alone is not evidence")
j.deferredOrder.startedAt=123
sample(j)
assert(j.promoted and not j.earlyOrder,"the deferred order already left the head")
j=trial()
owner.lastCommitment=previous
owner.playerOrder=j.deferredOrder
sample(j)
assert(j.earlyOrder and not j.promoted,"a stale victory cannot release this order")
owner.lastCommitment={reason="victory"}
sample(j)
assert(j.earlyOrder,"later victory cannot erase early promotion")
j=trial()
dead=true
owner.lastCommitment={reason="death"}
owner.playerOrder=j.deferredOrder
sample(j)
assert(not j.promoted and not j.earlyOrder)
