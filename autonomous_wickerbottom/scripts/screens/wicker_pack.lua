local Screen=require("widgets/screen")
local Widget=require("widgets/widget")
local Text=require("widgets/text")
local Image=require("widgets/image")
local ImageButton=require("widgets/imagebutton")
local Templates=require("widgets/redux/templates")
local zh=LOC.GetLocaleCode():sub(1,2)=="zh"
local function tr(c,e) return zh and c or e end
local function label(parent,x,y,size,str)
    local text=parent:AddChild(Text(UIFONT,size,str,UICOLOURS.GOLD))
    text:SetPosition(x,y)
    text:SetClickable(false)
    return text
end

local Pack=Class(Screen,function(self,ticket,onClose,transfer)
    Screen._ctor(self,"WickerPack")
    self.ticket,self.onClose,self.transfer=ticket,onClose,transfer
    self.page={1,1}
    self.root=self:AddChild(Templates.ScreenRoot("pack"))
    self.panel=self.root:AddChild(Templates.CurlyWindow(860,500,tr("维克巴顿的背包","Wickerbottom’s inventory"),
        {{text=STRINGS.UI.HELP.CLOSE,cb=function() self:Close() end}}))
    self.content=self.panel:AddChild(Widget("slots"))
    self.default_focus=self.panel
end)

local function tile(parent,x,y,item,hint,onClick)
    local b=parent:AddChild(ImageButton("images/hud.xml","inv_slot.tex"))
    b:ForceImageSize(52,52)
    b:SetPosition(x,y)
    if item then
        local tex=item[4]
        local atlas=GetInventoryItemAtlas(tex,true)
        if not atlas then tex=item[2]..".tex";atlas=GetInventoryItemAtlas(tex,true) end
        if atlas then
            local icon=b:AddChild(Image(atlas,tex))
            icon:ScaleToSize(44,44)
            icon:SetClickable(false)
        else
            label(b,0,0,16,(STRINGS.NAMES[item[2]:upper()] or item[2]):sub(1,8))
        end
        if item[3]>1 then label(b,12,-13,19,tostring(item[3])) end
        b:SetHoverText(hint.." · "..(STRINGS.NAMES[item[2]:upper()] or item[2]))
        if onClick then b:SetOnClick(onClick) end
    else
        b:SetHoverText(hint)
    end
end

function Pack:Refresh(data)
    self.data=data
    self.content:KillAllChildren()
    local root=self.content
    for side=1,2 do
        local x=side==1 and -201 or 201
        local slots={}
        for bag,rows in ipairs(data[side]) do
            for index,item in ipairs(rows) do
                slots[#slots+1]={bag=bag,index=index,item=item}
            end
        end
        local pages=math.max(1,math.ceil(#slots/18))
        self.page[side]=math.min(pages,self.page[side])
        label(root,x,139,25,side==1 and tr("奶奶 · 点击取出","Wickerbottom · click to take") or tr("你 · 点击存入","Your items · click to give"))
        for i=1,18 do
            local row=slots[(self.page[side]-1)*18+i]
            if row then
                local hint=(row.bag==1 and tr("物品栏","Inventory") or tr("背包","Backpack")).." "..row.index
                tile(root,x-145+58*((i-1)%6),83-58*math.floor((i-1)/6),row.item,hint,function()
                    if row.item then self.transfer(side,row.bag,row.index,row.item[1]) end
                end)
            end
        end
        if pages>1 then
            local button=root:AddChild(Templates.StandardButton(function()
                self.page[side]=self.page[side]%pages+1
                self:Refresh(self.data)
            end,self.page[side].." / "..pages,{95,34}))
            button:SetPosition(x,-84)
        end
    end
    label(root,-214,-142,23,tr("奶奶的装备与手上物品","Equipment and cursor"))
    local k=0
    for _,row in ipairs(data[3]) do
        tile(root,-52+k*56,-142,row[2],tr("已装备","Equipped"))
        k=k+1
    end
    if data[4] then tile(root,-52+k*56,-142,data[4],tr("鼠标上的物品","Cursor item")) end
end

function Pack:Close()
    if self.onClose then local cb=self.onClose;self.onClose=nil;cb() end
    TheFrontEnd:PopScreen(self)
end
function Pack:OnControl(control,down)
    if Pack._base.OnControl(self,control,down) then return true end
    if not down and (control==CONTROL_CANCEL or control==CONTROL_PAUSE) then self:Close();return true end
end
return Pack
