-- Guide entries are hints only. Production choices are resolved on the shard.
local K={}
function K.Guide(id)
    local row=require("robot/guide_index")[id]
    if row then return {id=id,category=row[1],kind=row[2],parent=row[3],inputs=row[4],outputs=row[5]} end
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

function K.Cook(cooker,names)
    local oracle=require("wicker_recipe_oracle")
    local results=oracle.Outcomes(cooker,names)
    local weight=0
    for _,r in ipairs(results) do weight=weight+(r.weight or 1) end
    local rows={}
    for _,r in ipairs(results) do
        rows[#rows+1]={product=r.name,priority=r.priority or 0,seconds=(r.cooktime or 1)*TUNING.BASE_COOK_TIME,
            probability=weight>0 and (r.weight or 1)/weight or nil,health=r.health,hunger=r.hunger,sanity=r.sanity}
    end
    return rows
end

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
