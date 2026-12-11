-- Pick a destination on the stock map. A left click (not a drag) or the
-- controller's confirm button (at the map centre) returns that world point;
-- the map's own Cancel and Map keys close it without a choice.
local Pick={}
local zh=LOC.GetLocaleCode():sub(1,2)=="zh"

function Pick.Open(player,onPick)
    if not player or not player.HUD then return end
    local MapScreen=require("screens/mapscreen")
    local Text=require("widgets/text")
    local screen=MapScreen(player)
    local native=screen.OnControl
    local pressed
    function screen:OnControl(control,down)
        if control==CONTROL_ACCEPT then
            local x,y=TheSim:GetPosition()
            if down then
                pressed={x=x,y=y}
            elseif pressed then
                local moved=math.abs(x-pressed.x)+math.abs(y-pressed.y)
                pressed=nil
                if moved<=12 or TheInput:ControllerAttached() then
                    local wx,_,wz=self:GetWorldPositionAtCursor()
                    TheFrontEnd:PopScreen(self)
                    onPick(wx,wz)
                end
            end
            return true
        end
        return native(self,control,down)
    end
    local hint=screen:AddChild(Text(CHATFONT_OUTLINE,30,zh and "点选奶奶要去的地点（拖动可移动地图，Esc 取消）"
        or "Click where Wickerbottom should go (drag to pan, Esc to cancel)"))
    hint:SetVAnchor(ANCHOR_TOP)
    hint:SetHAnchor(ANCHOR_MIDDLE)
    hint:SetPosition(0,-70)
    hint:SetClickable(false)
    TheFrontEnd:PushScreen(screen)
    return screen
end
return Pick
