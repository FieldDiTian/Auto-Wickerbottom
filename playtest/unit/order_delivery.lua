package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Delivery=require("wicker_order_delivery")
local order={kind="pasture_manure",id=8,pastureDue=4}
local state={playerOrder=order}
TheWorld={components={wicker_survivor=state}}
local h={playerOrder=order}
local function begin() return Delivery.Begin(h,{prefab="poop"},{prefab="treasurechest"},9) end
local n,claim=begin()
assert(n==4 and claim==order)
Delivery.Confirm(h,claim,0)
assert(order.pastureDue==4 and not order.pastureStored)
Delivery.Confirm(h,claim,2)
assert(order.pastureDue==2 and order.pastureStored==2)
order.cancel=true
assert(begin()==0)
Delivery.Confirm(h,claim,1)
order.cancel=nil
state.playerOrder={kind="pasture_manure",id=9,pastureDue=3}
Delivery.Confirm(h,claim,2)
assert(begin()==0 and order.pastureDue==2 and state.playerOrder.pastureDue==3)
local bait={kind="manure",id=10,material="petals",remaining=5}
Delivery.SpendBait(bait,9,"petals",2)
Delivery.SpendBait(bait,10,"foliage",1)
assert(bait.remaining==5)
Delivery.SpendBait(bait,10,"petals",2)
assert(bait.remaining==3)
print("PASS confirmed Guide receipts belong to one live order")
