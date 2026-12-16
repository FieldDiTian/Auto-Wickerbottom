-- Exercise the live map input wrapper with a stand-in for the map renderer.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
LOC={GetLocaleCode=function() return "en" end}
CONTROL_ACCEPT,CONTROL_CANCEL=1,2
local x,y,controller,active,native,n=0,0,false,nil,0,0
TheSim={GetPosition=function() return x,y end}
TheInput={ControllerAttached=function() return controller end}
TheFrontEnd={PushScreen=function(_,s) active=s end,PopScreen=function(_,s) assert(s==active);active=nil end}
package.loaded["widgets/text"]=function() return setmetatable({},{__index=function()return function()end end}) end
package.loaded["screens/mapscreen"]=function()
    return {
        AddChild=function(_,child) return child end,
        GetWorldPositionAtCursor=function()return 13,0,17 end,
        OnControl=function(s,k,down)
            native=native+1
            if k==CONTROL_CANCEL and not down then TheFrontEnd:PopScreen(s) end
            return true
        end,
    }
end
local function open()
    return require("wicker_map_pick").Open({HUD={}},function(u,v)
        assert(not active and u==13 and v==17)
        n=n+1
    end)
end
local function gesture(s,dx)
    assert(s:OnControl(CONTROL_ACCEPT,true))
    x=x+dx
    assert(s:OnControl(CONTROL_ACCEPT,false))
end
local a=open()
gesture(a,13)
assert(n==0 and a==active)
a:OnControl(CONTROL_CANCEL,false)
assert(n==0 and not active and native==1)
gesture(open(),12)
controller=true
gesture(open(),80)
assert(n==2)
print("PASS map pan, native cancellation, pointer and controller picks")
