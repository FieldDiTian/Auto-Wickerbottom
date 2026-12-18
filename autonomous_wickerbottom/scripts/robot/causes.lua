-- Conditional vanilla products absent from static loot lists. Never invoke
-- lootsetupfn, onfinish, trader callbacks or a random roll to discover them.
local Causes={}
local trees={evergreen=true,evergreen_sparse=true,twiggytree=true,deciduoustree=true}

function Causes.Bird(cage)
    local c=cage.components.occupiable
    local bird=c and c:GetOccupant()
    if not bird then return nil,"unknown" end
    if bird:HasTag("bird_mutant_rift") then
        return "purebrilliance",bird.do_drop_brilliance and "possible" or "unknown","moonglass_charged"
    end
    return bird:HasTag("bird_mutant") and "rottenegg" or "bird_egg","certain","accepted_meat"
end

function Causes.Apply(v,rows)
    local c=v.components
    local function add(action,product,minimum,state,ready,tool,input)
        if not product then return end
        for _,row in ipairs(rows) do
            if row.action==action and row.product==product then
                if row.superseded then
                    row.certainty,row.conditional,row.minimum=state,state~="certain",minimum
                    row.ready,row.tool,row.input=ready==true,tool,input
                    row.source,row.location,row.superseded="vanilla/"..v.prefab,"ground",nil
                elseif row.minimum~=minimum then
                    row.certainty,row.conditional,row.minimum="conflict",true,0
                end
                return
            end
        end
        rows[#rows+1]={action=action,product=product,minimum=minimum,ready=ready==true,tool=tool,
            conditional=state~="certain",certainty=state,source="vanilla/"..v.prefab,input=input,location="ground"}
    end
    local function invalidate(action)
        for _,row in ipairs(rows) do
            if row.action==action then
                row.minimum,row.conditional,row.certainty,row.superseded=0,true,"unknown",true
            end
        end
    end
    if v.prefab=="birdcage" then
        local product,state,input=Causes.Bird(v)
        add("GIVE",product,0,state,false,nil,input)
    elseif trees[v.prefab] and c.workable and v.HasTag then
        local act=c.workable:GetWorkAction()
        if act==ACTIONS.DIG and v:HasTag("stump") then
            invalidate("DIG")
            add("DIG",v.prefab=="deciduoustree" and v.monster and "livinglog" or "log",
                1,"certain",c.workable:CanBeWorked(),"shovel")
        elseif act==ACTIONS.CHOP and v:HasTag("burnt") then
            invalidate("CHOP")
            add("CHOP","charcoal",1,"certain",c.workable:CanBeWorked(),"axe")
        end
    elseif v.plant_def and c.pickable and c.pickable.use_lootdropper_for_product and v:HasTag("farm_plant") then
        invalidate("PICK")
        local def=v.plant_def
        local p=c.pickable
        local ready=p:CanBePicked() and p.caninteractwith and not p.stuck
        if v:HasTag("farm_plant_killjoy") then
            if v.is_oversized then
                for _,name in ipairs(def.loot_oversized_rot or {}) do add("PICK",name,0,"possible",ready) end
            else add("PICK","spoiled_food",1,"certain",ready) end
        elseif v.is_oversized then
            add("PICK",def.product_oversized,1,"certain",ready)
        else
            add("PICK",def.product,1,"certain",ready)
            add("PICK",def.seed,0,"possible",ready)
        end
    end
    return rows
end
return Causes
