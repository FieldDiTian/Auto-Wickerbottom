local Activity={}
local names={
    collect={"收纳整理","Collect and put away"}, move={"前往指定点","Go to marker"},
    offline={"下线","Log out"}, online={"上线","Log in"}, swap={"交换控制权","Swap control"},
    cancel={"撤回指令","Cancel order"}, player_order={"玩家指令","Guide order"},
    cookbook={"设置食谱","Edit recipes"}, dismiss={"遣散","Dismiss"},
    home_area={"设置维护区域","Set home area"},avoid_area={"设置避开区域","Set keep-out area"},
    end_standby={"解除待机","End stand-by"}, follow={"跟随持书人","Following"}, end_follow={"停止跟随","Stop following"}, tidy_ground={"清理地面","Tidy ground"},
    farm={"照料农田","Farm"}, force_move={"前往指定点","Go to marker"}, standby={"待机","Standing by"}, equip_backpack={"穿上背包","Put on backpack"},
    fertilize_field={"给农田施肥","Fertilize soil"}, fertilize_transplant={"给移植植物施肥","Fertilize transplant"},
    tend={"照料作物","Tend crops"}, harvest={"采收","Harvest"}, water={"浇水","Water crops"},
    plant={"播种","Plant seeds"}, fertilize={"施肥","Fertilize"}, read={"读书","Read book"},
    cook={"烹饪并冷藏","Cook and refrigerate"}, chop={"砍树","Chop trees"}, dig={"挖掘","Dig"},
    mine={"开采","Mine"}, till={"锄地","Till soil"}, battle={"备战","Prepare"},
    manure={"去猪村换肥","Trade for manure"}, pasture_manure={"去草原拾肥","Collect manure"},
    bulbs={"采集荧光果","Gather light bulbs"}, beefalo={"照料皮弗娄牛","Care for beefalo"},
    prepare_survival={"准备生存物资","Prepare supplies"}, self_meal={"准备自己的饭","Prepare a meal"},
    giant_raid={"应对巨兽","Giant raid"}, forage_supplies={"寻找补给","Forage"}, treat_injury={"治疗伤势","Treat injury"},
    emergency_ration={"吃应急口粮","Eat emergency ration"}, recover_sanity={"恢复理智","Recover sanity"},
    retreat_recover={"脱险后返回","Return to safety"}, hound_shelter={"应对猎犬","Hound wave"},
    repair_gear={"修补装备","Repair gear"}, prepare_walking_cane={"准备手杖","Get walking cane"}, season_gear={"换季装备","Seasonal gear"},
    resources={"收集家园物资","Gather home supplies"}, plant_trees={"种树备柴","Plant firewood trees"}, timber_cleanup={"清理林地","Clear grove"},
    read_book={"使用藏书","Use a book"}, harvest_book={"采收书籍催生的作物","Collect book-grown crops"},
    food_storage={"保存食材","Preserve food"}, store={"整理储物","Store supplies"}, return_home={"回家","Return home"},
    gather={"拾取物资","Pick up supplies"}, recover_pot={"取回锅中食材","Recover pot ingredients"},
    burn_corpse={"烧掉巨兽尸体","Burn the giant's corpse"},
    storm_cover={"雷雨时留在避雷针范围内","Stay under the lightning rod"},
    recover_stolen={"捡回被偷的东西","Recover stolen items"},
    hunt={"讨伐","Hunt"}, hold={"坚守阵地","Hold ground"},
    collect_dishes={"收取出锅的菜","Collect finished dishes"}, cook_ahead={"提前做饭","Cook ahead"}, dragonpie={"制作火龙果派","Make dragonpie"},
    feed_beefalo={"喂牛","Feed beefalo"}, care_beefalo={"照料牛","Care for beefalo"}, close_pen={"关畜栏门","Close pen"},
    flingomatic={"维护灭火器","Maintain flingo"}, pack_rations={"准备口粮","Pack rations"},
    bird_trade={"鸟笼换蛋","Trade for eggs"}, gold_trade={"换取金块","Trade for gold"}, scout_pig_king={"寻找猪王","Find Pig King"},
    bulb_expedition={"采荧光果","Collect light bulbs"}, survive_ghost={"寻找复活机会","Seek revival"},
    survive_dark={"寻找照明","Find light"}, survive_fire={"避火","Escape fire"}, survive_hot={"降温","Cool down"},
    survive_cold={"取暖","Warm up"}, survive_pursuit={"应付追击","Deal with an attacker"},
    survive_mutant_bird={"清理变异鸟","Fight mutant bird"}, survive_pest={"顺手清理小怪","Clear a small attacker"},
    survive_pond_animals={"避开池塘生物","Avoid pond animals"}, survive_brightshade={"应对亮茄","Handle Brightshades"}, survive_lureplant={"清除食人花","Clear a lureplant"},
    craft_permission={"等待制作许可","Waiting for crafting permission"}, inspect_pack={"玩家正在查看背包","Inventory open"},
    idle={"查看附近的工作","Looking for work"}, starting={"准备行动","Getting ready"},
}
local function title(id,zh)
    local t=names[id]
    return t and t[zh and 1 or 2] or id:gsub("_"," ")
end

Activity.Title=title

function Activity.Text(wire,zh)
    local job,phase,act,target,guide=wire:match("^([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)$")
    if not job then return "" end
    local parts={(guide=="1" and (zh and "指南 · " or "Guide · ") or "")..title(job,zh)}
    if phase=="ripen" then parts[#parts+1]=zh and "等待作物成熟" or "Waiting for crops to ripen"
    elseif phase=="wait" then parts[#parts+1]=zh and "等待中" or "Waiting"
    elseif phase=="travel" then parts[#parts+1]=zh and "赶路中" or "Walking" end
    if act~="" then
        local verb=STRINGS.ACTIONS[act]
        if type(verb)=="table" then verb=verb.GENERIC end
        local object=target~="" and (STRINGS.NAMES[target:upper()] or target:gsub("_"," ")) or ""
        parts[#parts+1]=(type(verb)=="string" and verb or act:lower())..(object~="" and " "..object or "")
    end
    return table.concat(parts," · ")
end

function Activity.Update(actor,owner)
    local net=actor._wickerActivity
    if not net then return end
    local m=owner.machine
    local current=m and m.current
    local job=current and current.id
    local phase=m and m.phase or ""
    local pending=m and m.pending
    local order=owner.playerOrder
    local guide=false
    if not job then
        if owner.moveOrder then job,phase="force_move","wait"
        elseif not order and owner.standby then job,phase="standby","wait"
        elseif not order and owner.follow then job,phase="follow","wait"
        elseif order then
            job,phase="player_order","wait"
            if order.waitingForRipeness then phase="ripen" end
        elseif m and m.paused and m.paused.survive_mutant_bird and m.paused.survive_mutant_bird.wait then
            job,phase="survive_mutant_bird","wait"
        elseif m and owner.retreat and m:Record("retreat_recover") then
            job,phase="retreat_recover","wait"
        elseif m then
            local held=m:Chore()
            job=held and held.id
            if job then phase="wait"
            elseif actor._wickerWaitingForCrops then job,phase="harvest","ripen" end
        end
    end
    if job=="force_move" or job=="standby" or job=="follow" then guide=true
    elseif job=="player_order" and order then job,guide=order.kind,true end
    if job=="standby" and owner.standby and owner.standby.defend then job="hold" end
    if not current and owner._craftQuestion then job,phase,guide="craft_permission","",false end
    if actor._wickerPackViewers then job,phase,guide,pending="inspect_pack","",false,nil end
    if actor:HasTag("playerghost") then job,guide="survive_ghost",false end
    local wire=table.concat({job or (m and "idle" or "starting"),phase,
        pending and pending.native or "",pending and pending.target or "",guide and "1" or "0"},"|")
    if net:value()~=wire then
        net:set(wire)
        if actor._wickerRefreshActivity then actor._wickerRefreshActivity() end
    end
end

function Activity.Init(actor)
    actor._wickerActivity=net_string(actor.GUID,"wickerbottom.wicker_activity","wicker_activity_dirty")
    if TheNet:IsDedicated() then return end
    local zh=require("languages/loc").GetLocaleCode():sub(1,2)=="zh"
    local label
    local function refresh()
        local wire=actor._wickerActivity:value()
        if wire=="" then return end
        if not label then
            label=CreateEntity()
            label.entity:AddTransform()
            label.entity:AddLabel()
            label.entity:SetParent(actor.entity)
            label:AddTag("CLASSIFIED")
            label.persists=false
            label.Label:SetFont(TALKINGFONT)
            label.Label:SetFontSize(23)
            label.Label:SetWorldOffset(0,3.1,0)
            label.Label:SetColour(1,.94,.74)
            label.Label:Enable(true)
        end
        label.Label:SetText(Activity.Text(wire,zh))
    end
    actor._wickerRefreshActivity=refresh
    actor:ListenForEvent("wicker_activity_dirty",refresh)
    actor:DoTaskInTime(0,refresh)
    actor:ListenForEvent("onremove",function() if label and label:IsValid() then label:Remove() end end)
end
return Activity
