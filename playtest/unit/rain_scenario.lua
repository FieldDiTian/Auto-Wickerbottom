-- Passively feed the scenario observer the same events a native run emits.
-- A bright world alone, a lamp in the bag, or a brief flash cannot pass.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local test=require("wicker_test_rain")
local now=0
function GetTime() return now end
local function yes() return true end
local function no() return false end
local function setup(eye)
    local slots={}
    local inv={GetEquippedItem=function(_,s) return slots[s] end}
    local a={components={inventory=inv,health={IsDead=no},moisture={GetWaterproofness=function() return 1 end}},
        LightWatcher={GetLightValue=function() return .5 end},HasTag=no,IsInLight=yes}
    local function item(name,slot)
        local v={prefab=name,GUID=slot=="hat" and 14 or 15,IsValid=yes,components={}}
        v.components.equippable={equipslot=slot,IsEquipped=function() return slots[slot]==v end}
        return v
    end
    local cover=item(eye and "eyebrellahat" or "umbrella",eye and "hat" or "hand")
    local lamp=item(eye and "lantern" or "minerhat",eye and "hand" or "hat")
    cover.components.waterproofer={GetEffectiveness=function() return .9 end}
    lamp.components.fueled={IsEmpty=no}
    lamp._light={IsValid=yes,IsAsleep=no,Light={IsEnabled=yes,GetRadius=function() return 2 end},entity={GetParent=function() return a end}}
    local r={start=now,actor=a,cover=cover.prefab,lamp=lamp.prefab,samples={[cover.prefab]=cover,[lamp.prefab]=lamp}}
    TheWorld={state={isday=true,israining=true},PushEvent=function(self,event,phase)
        assert(event=="ms_setphase" and phase=="night"); self.state.isday,self.state.isnight=false,true
    end}
    local function poll(dt)
        now=now+dt
        test.Observe(r,function() end,function(_,verdict) r.result=verdict end)
    end
    return r,slots,cover,lamp,poll
end
for _,eye in ipairs({false,true}) do
    local r,slots,cover,lamp,poll=setup(eye)
    slots[cover.components.equippable.equipslot]=cover; poll(1); assert(not r.night)
    r.choseCover=true; poll(.25); assert(r.night)
    slots[lamp.components.equippable.equipslot]=lamp; r.choseLamp=true
    lamp._light.IsAsleep=yes; poll(4); assert(not r.litSince and not r.result)
    lamp._light.IsAsleep=no; poll(.25); poll(2.75); assert(not r.result)
    slots[cover.components.equippable.equipslot]=nil; poll(.25); assert(not r.litSince)
    slots[cover.components.equippable.equipslot]=cover; poll(.25); poll(3); assert(r.result=="PASS")
end
local r,slots,cover,lamp,poll=setup(false)
slots[cover.components.equippable.equipslot]=cover; r.choseCover=true; poll(.25)
r.torchChoices=1; poll(.25); assert(r.result=="FAIL")
print("PASS daytime umbrella, nighttime minerhat, eyebrella and lantern, native light and torch rejection")
