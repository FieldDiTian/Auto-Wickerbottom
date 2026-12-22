# 知识覆盖 / Causal coverage

按需求分组，计数为可查询分支，实测范围见[本轮复验](acceptance_040.md)。当前安装的 scripts.zip 与本地解包的 evergreens、deciduoustrees、birdcage、farm_plants 和 cooking 五份脚本逐字节一致。参考本机手册百科 side_play_w_bird、side_daily_w_birdcage、side_ref_perogies。仅发布独立规则与索引。

|需求|来源及覆盖|核验、失效与缺口|
|---|---|---|
|烧焦与树桩|causes.Apply，四类树，烧焦木炭、普通木头、怪物桦树活木|状态切换后重读 workable。冲突最低数量置零。掉落和实际拾取分开|
|作物|普通、巨大、腐烂、巨大腐烂四种情况|按 plant_def 和标签重读。种子数与巨大腐烂掉落不作确定承诺，归属由 giant_harvest 确认|
|鸟笼|普通、变异、裂隙、空笼四种状态|仅普通鸟且接受该肉时可计划换蛋。臭蛋不能算蛋，裂隙物品仅潜在，空笼未知|
|采收与制作|yields.Describe 从 pickable、harvestable、dryer、stewer、workable、lootdropper 读取。knowledge.Recipes 从已加载配方读取|非标准回调与随机掉落不保证产量。工人复查工具、原料、许可、实际容器|
|烹饪|recipe_oracle.Outcomes 按当前锅与四料的最高优先级及权重，knowledge.Cook 记录竞争|只查配方判定，不执行 CalculateRecipe。Invalidate 可按锅、材料或交集失效。未知模组回调需额外核实|
|温度和两条主线|rule.Examples 与 guide_index，见 guide_index.md 的分组数量|仅索引，布局和专属交互在 G01 后处理|

### 0.4.0 发布后源码复核 / Source review

- 重新读取三份手册，保留备选材料和引用。换蛋仍限允许消耗的怪物肉，手册中的小肉等不自动得到权限。原版 trader、鸟种、预留和实际掉落分别核实。
- 同一对象进入烧焦、树桩或特殊作物状态时，旧静态声明失效。仅对应的确定产物恢复最低数量。其余保持未知，不能计入库存。
- 每个游戏时刻首次查询比较原料标签，每种锅首次查询比较候选对象、判定函数、名称、优先级和权重。材料变化只清除含该材料的组合，竞争变化只清除对应锅。无法探测同一函数闭包内部的隐式变化。此类扩展需要显式 Invalidate。M01 复验原版配方与实付。cook_solver.lua 验证标签变化、增加竞争配方与替换判定函数后的局部失效。

The importer retains alternative inputs. Live eligibility, state changes and observed yields constrain planning. Cache invalidation is scoped to ingredients or cookers. Hidden closure changes require explicit invalidation. The live meal run checked recipe selection and payment. The Lua tests also change ingredient tags, cooker recipes and test functions.
