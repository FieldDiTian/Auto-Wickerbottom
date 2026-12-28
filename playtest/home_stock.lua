-- One save's home: goods on hand and which plants stand ripe.
-- lua5.1 playtest/home_stock.lua SAVE X Z
local file=assert(io.open(arg[1],"rb"))
local source=file:read("*a")
file:close()
local data=assert(loadstring((source:gsub("%z","").."\n")))()
local hx,hz=tonumber(arg[2]),tonumber(arg[3])
local REACH=60
local function near(e) return type(e)=="table" and e.x and (e.x-hx)^2+(e.z-hz)^2<=REACH^2 end
local NOT_FOOD={spoiled_food=true,petals=true,petals_evil=true,foliage=true,moon_tree_blossom=true,glommerfuel=true,fireflies=true,lightbulb=true}
local goods={}
local function count(name,d)
    local n=d and d.stackable and d.stackable.stack or 1
    goods[name]=(goods[name] or 0)+n
    if name=="rock_avocado_fruit" or d and d.perishable and not NOT_FOOD[name] and not name:find("hat$") and not name:find("armor") then
        goods.food=(goods.food or 0)+n
    end
end
local LOOSE={cutgrass=true,twigs=true,log=true,rock_avocado_fruit=true}
for name,list in pairs(data.ents) do
    for _,e in pairs(list) do
        if near(e) then
            local d=e.data
            if LOOSE[name] or d and d.perishable and d.stackable then count(name,d) end
            local box=d and (d.container or d.inventory)
            for _,item in pairs(box and box.items or {}) do if item.prefab then count(item.prefab,item.data) end end
            local p=d and d.pickable
            if p and (p.transplanted or name:find("^farm_plant") or name=="rock_avocado_bush" or name=="bananabush") then
                local ripe=not p.picked and p.caninteractwith and p.cycles_left~=0
                print("plant",name:find("^farm_plant") and "farm" or name,string.format("%.1f,%.1f",e.x,e.z),ripe and "ripe" or p.cycles_left==0 and "barren" or "growing")
            end
        end
    end
end
for _,name in ipairs({"cutgrass","twigs","log","rock_avocado_fruit","food"}) do print("goods",name,goods[name] or 0) end
