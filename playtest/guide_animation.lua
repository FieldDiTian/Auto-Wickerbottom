-- Native timer ticks are simulated at 30 Hz. Exercise the same entry points
-- as the inventory spell wheel on a real client.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
FRAMES=1/30
local animation=require("wicker_guide_animation")
local tick,scheduled=0,{}
local book={replica={inventoryitem={}}}
function book:DoPeriodicTask(period,fn,delay)
    local function frames(seconds) return math.floor(seconds/FRAMES+.5) end
    local t={due=tick+frames(delay),period=frames(period),run=fn}
    function t:Cancel() self.cancelled=true end
    scheduled[#scheduled+1]=t
    return t
end
local function advance(n)
    for _=1,n do
        tick=tick+1
        for _,t in ipairs(scheduled) do
            if not t.cancelled and t.due==tick then
                t.due=tick+t.period
                t.run()
            end
        end
    end
end
local icon={}
function book.replica.inventoryitem:OverrideImage(name) icon[#icon+1]={at=tick,image=name} end
local function wheel(open) animation.SetIcon(book,open) end
local function expect(frame)
    local image
    if frame==9 then image="wicker_command_book_open"
    elseif frame>0 then image="wicker_guide_turn_"..frame end
    assert(icon[#icon].at==tick and icon[#icon].image==image, "unexpected icon at tick "..tick)
end
wheel(false)
assert(#icon==0 and #scheduled==0)
wheel(true);wheel(true)
assert(#scheduled==1)
advance(1);assert(#icon==0)
advance(1);expect(1)
for frame=2,4 do advance(2);expect(frame) end
wheel(false);wheel(false)
assert(#scheduled==1,"reversing should keep the timer")
advance(1);assert(icon[#icon].image=="wicker_guide_turn_4")
advance(1);expect(3)
for frame=2,0,-1 do advance(2);expect(frame) end
local at=#icon
wheel(false);advance(8);assert(#icon==at)
wheel(true)
for frame=1,9 do advance(2);expect(frame) end
at=#icon
wheel(true);advance(8);assert(#icon==at)
wheel(false)
for frame=8,0,-1 do advance(2);expect(frame) end
print("PASS inventory Guide turn timing, mid-opening reversal and duplicate wheel events")
