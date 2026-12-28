local Autonomy=require("wicker_autonomy")
-- Guide entries are hints only. Production choices are resolved on the shard.
local K={}
function K.Guide(id)
    local row=Autonomy.index and Autonomy.index[id]
    if row then return {id=id,category=row[1],kind=row[2],parent=row[3],inputs=row[4],outputs=row[5],links=row[6] or {}} end
end

-- Hints are a ranking input after policy, access and trader checks.
-- Only one household trade uses handbook order. Preserve its tie break
-- without loading the entire mission index (checked against it offline).
local birdRank={monstermeat=1,smallmeat=2,meat=3,drumstick=4,froglegs=5}
function K.InputRank(id,name)
    if not Autonomy.index and id=="side_play_bird_egg" then return birdRank[name] or math.huge end
    local guide=K.Guide(id)
    for _,input in ipairs(guide and guide.inputs or {}) do
        for rank,entry in ipairs(input[4] or {input}) do
            if entry[1]==name and entry[2] and not entry[3] then return rank end
        end
    end
    return math.huge
end

function K.Recipes(product)
    local options={}
    for _,r in ipairs(require("wicker_knowledge").Recipes(product)) do
        local materials={}
        for _,i in ipairs(r.ingredients or {}) do
            materials[i.type]=(materials[i.type] or 0)+i.amount
        end
        options[#options+1]={id=r.name,product=r.product,quantity=r.numtogive or 1,
            materials=materials,technology=r.level,placement=r.placer~=nil,
            character=r.character_ingredients,alternatives=r.tech_ingredients}
    end
    return options
end

-- Never treat a reference to a building or fuel as a tool. The work
-- action determines the allowed family, the server determines the bill.
local leads={side_ref_axe="axe",guide_w_0e89b26bd8be="shovel"}
function K.WoodTool(h,kind,observed)
    local expected=kind=="DIG" and "shovel" or "axe"
    local guide=K.Guide("side_daily_w_log")
    local hint
    for _,id in ipairs(guide and guide.links or {}) do
        if leads[id]==expected then hint=leads[id];break end
    end
    local name=observed or hint or expected
    local knowledge=require("wicker_knowledge")
    local step=knowledge.Plan(h,name)
    if not step or not step.recipe then return end
    local product=step.recipe.product
    if product~=name and product~=knowledge.Golden[name] then return end
    for _,recipe in ipairs(K.Recipes(product)) do
        if recipe.id==step.recipe.name and not recipe.placement then
            local bill={}
            for item,n in pairs(recipe.materials) do
                bill[item]=math.max(1,RoundBiasedUp(n*h.actor.components.builder.ingredientmod))
            end
            return product,bill,step
        end
    end
end

K.Cook=require("wicker_recipe_oracle").Predicted

function K.Observe(v)
    local rows=require("wicker_yields").Describe(v)
    for _,row in ipairs(rows) do
        row.source=row.source or "component"
        row.certainty=row.certainty or (row.conditional and "possible" or "certain")
        row.location=row.location or ((row.action=="PICK" or row.action=="HARVEST") and "bag" or "ground")
    end
    return rows
end

-- Query current legal inputs only at execution time, never from a search node.
function K.Actions(actor,item,target,point)
    return require("wicker_knowledge").Actions(actor,item,target,point)
end
return K
