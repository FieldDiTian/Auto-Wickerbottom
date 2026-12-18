"""Build a static source index. No Lua is executed, and no test is marked passed."""
from pathlib import Path
import subprocess
import re

ROOT = Path(__file__).resolve().parents[1]
MOD = "autonomous_wickerbottom"
REPORT = ROOT / "docs/reports/decision_ownership_040.md"
BASE = "2cea625"
# Each key refers to a manual row in document order or a Guide operation.
# A module may support other rows as well. This is the primary review path.
GROUPS = {
    "01": "brain activity robot/kernel robot/governor robot/observation robot/perception robot/planning observe_spread",
    "02": "robot/vitals robot/homeostasis survival survival_policy emergency_observation amulet",
    "03": "driver native_actions robot/actuator robot/effects approach item_use",
    "04": "components/papyrus components/paper_decoration prefabs/singularity summoning shadow_ritual",
    "05": "components/shard_travel components/guide_registry",
    "06": "command_area player_orders order_queue guide_inventory quill_ui quill_target quill_dialogs quill_dismiss guide_animation",
    "07": "components/hearth home_layout home_range",
    "08": "camp_stock stock keepout",
    "09": "command_landwork landwork_loot",
    "10": "knowledge materials material_index craft_permission",
    "11": "timber yields",
    "12": "farm farm_water field_moisture field_trip command_field",
    "13": "farm_nutrients command_fertilize",
    "14": "garden crop_group",
    "15": "components/harvest_drop crop_pick giant_harvest",
    "16": "pig_village pig_claims pig_presence pig_field pig_bait pig_cargo pasture pasture_safety werepig_hunt command_manure command_chores",
    "17": "books book_lending book_shelf book_order book_catalog book_craft",
    "18": "book_growth book_harvest silviculture_sites silviculture_targets",
    "19": "sanity sanity_need roasting",
    "20": "components/beefalo_training beefalo_training beefalo_home beefalo_pen beefalo_feed beefalo_care",
    "21": "watertree",
    "22": "combat_gear village_gear",
    "23": "combat combat_duel combat_group combat_movement combat_profiles combat_response combat_targets combat_timing pursuit",
    "24": "brightshade brightshade_access pond_threat field_safety combat_brightshade",
    "25": "combat_assist command_hunt raid retreat",
    "26": "season_gear gear_repair gear_claims spare_gear walking_cane worn_out",
    "27": "dark light_budget light_control light_fuel light_gear fire_fuel equipped_light",
    "28": "climate rain wetcold summer flingomatic",
    "29": "meals medicine food_policy home_food foraging",
    "30": "recipe_oracle ingredient_price ingredients cook_solver dish_pins dish_favorites command_recipes screens/order_cookbook",
    "31": "components/pot_receipt cooking cook_job kitchen command_cook partial_pot provisions rations order_delivery",
    "32": "food_storage food_transfer saltbox perish",
    "33": "dragonpie pie_batch",
    "34": "stone_fruit stone_pantry",
    "35": "bird_harvest drying fauna_claims crystal_ice shore_fishing",
    "36": "trade trade_routes trade_search",
    "37": "housework resources ground_storage inventory storage stolen buzzard_guard command_collect",
    "38": "backpack pack widgets/pack_panel",
    "39": "robot/arbitration decision",
    "40": "robot/tasks worker_dispatch control_swap",
    "41": "robot/task_inputs task_state components/survivor move_state",
    "42": "ghost ghost_search recovery",
    "43": "components/test_site performance recorder debug_log feedback test_dusk test_home test_home_forage test_rain test_observer test_scenarios test_werepig",
    "44": "modmain modinfo autopause update_notice",
    "45": "components/experience robot/learning",
    "46": "land_navigation long_route work_travel route_hazards survey_routes",
    "47": "history",
    "Q014": "surface_bulbs bulb_expedition",
    "Q025": "map_pick boat_trip",
}
# The choices that must be examined after task arbitration. Mandatory
# constraints stay with the relevant observer or native component.
DECISIONS = [
    "任务来源、优先级和继续条件", "原版体征与危险反射", "动作执行、装备分流与回执",
    "召唤条件、纸书与唯一实体", "分片归属、移交与丢失补偿", "持有人、权限、撤回与排队",
    "火堆锚点和位置记忆", "库存、用途预留及禁区", "区域、目标、工具和返仓",
    "配方、替代工具、原料分解和许可", "烧树、斧头与树桩收尾", "清杂、取种、锄播、补水路线",
    "地块缺口、肥料剂量与野外目标", "普通与巨型方案、种类比例、照料和余季", "收获、破巨型和拾取",
    "固定最近活猪，比较批量、携带、支付与回程", "书、施法位置、借阅、还书与修复", "覆盖、延迟生效及实收",
    "食物、烤制与装备冲突", "牛只、目标、刷毛、喂食、骑乘与关门", "浇灌或采摘与耗材",
    "备战装备、槽位与补给", "敌群识别，近战时机走即时控制", "岸线、威胁与攻击窗口",
    "指令选敌，遭遇和撤退走即时控制", "修理对象、工具和装备来源", "照明手段、热源与燃料",
    "避雨、保温、降温与灭火器目标", "可食成品、换蛋、配料、炉具和治疗", "原版竞争产品、指定食材、成本与分锅",
    "跨锅取料、装锅、残锅归还与结单", "保鲜目标、容器和有效期", "各锅的保鲜时限、开果缺口与配料",
    "整批上限、落地堆、取料与随机产出", "设施、捕获物、鱼群、冰矿和装备", "换物、路线、付款与实收",
    "现场物品、存放目标与被盗标记", "直接背包操作，暂停与释放", "仲裁优先级与来源复核",
    "工人派发与抢占", "中断保存、醒来与恢复", "原版死亡流程、救援与复活反射",
    "隔离与诊断工具，不提交常规技能", "注册和客户端辅助", "动作回执对应学习样本",
    "区域风险、可达性与行程成本", "条件化历史收益估计",
]


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT)


def build():
    records = {}
    for key, names in GROUPS.items():
        for name in names.split():
            if name in records:
                raise ValueError(name)
            records[name] = key
    source = REPORT.with_name("requirements_matrix.md").read_text().splitlines()
    manual = [line.split("|")[1:-1] for line in source if re.match(r"^\|[1-9] ", line)]
    guide = [line.split("|")[1:-1] for line in source if re.match(r"^\|Q\d{3}\|", line)]
    if len(manual) != len(DECISIONS) or len(guide) != 125:
        raise ValueError("Review mapping after baseline change")
    result = ["# 0.3.28 → 0.4.0 决策归属 / Decision ownership", "",
              "基线为 `2cea625`。本表仅记录源码检查。方法、权限、素材、旧入口和针对性用例见[逐项矩阵](requirements_matrix.md)。本轮结果见[同任务复核](methods_040.md)。",
              "This source index does not certify execution. A worker must recheck its subject and native receipt after interruption. UI events, direct orders and emergency controllers keep their native paths.", "",
              "## 手册和补充 / Manual", "",
              "|编号|功能|复核决策或职责|正式路径|回执和恢复|", "|---|---|---|---|---|"]
    for i, (row, choice) in enumerate(zip(manual, DECISIONS), 1):
        result.append(f"|{i:02}|{row[0]}|{choice}|{row[3]}|{row[4]}|")
    result += ["", "## 附魔书 / Guide", "",
               "H、G 和各入口缩写沿用矩阵。操作先检查权限及参数。排队任务由 Tasks.Authority 重新核对订单身份，撤销后不得恢复。施法还要复核原书、点位与余次，等待世界效果再结算。", "",
               "|编号|操作|权限和参数|正式路径|回执或失效条件|", "|---|---|---|---|---|"]
    for row in guide:
        result.append(f"|{row[0]}|{row[1]}|{row[2]}|{row[6]}|{row[5]}|")
    result += ["", "## 旧版逐文件清单 / Baseline files", "",
               "编号指向上表的主要职责。相同与变更按文件内容计算。辅助模块可以保留，实际决策权按上面的调用链判断。", "",
               "|基线路径|主项|与基线比较|", "|---|---|---|"]
    assets = lua = 0
    for entry in git("ls-tree", "-r", BASE, MOD).decode().splitlines():
        meta, path = entry.split("\t", 1)
        relative = path.removeprefix(MOD + "/")
        digest = git("hash-object", "--no-filters", path).decode().strip()
        status = "相同" if digest == meta.split()[-1] else "变更"
        if path.endswith(".lua"):
            key = relative.removeprefix("scripts/").removesuffix(".lua").replace("wicker_", "")
            row = records.pop(key)
            lua += 1
        else:
            assets += 1
            row = "04" if "summoning" in path else "06"
        result.append(f"|[{relative}](../../{path})|{row}|{status}|")
    if records or (lua, assets) != (220, 12):
        raise ValueError((records, lua, assets))
    return "\n".join(result) + "\n"


if __name__ == "__main__":
    REPORT.write_text(build())
    print(REPORT)
