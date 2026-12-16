# 知识覆盖 / Causal coverage

按需求分组，计数为可查询分支，实测范围见[迁移报告](migration_040.md)。当前安装的 scripts.zip 与本地解包的 evergreens、deciduoustrees、birdcage、farm_plants 和 cooking 五份脚本逐字节一致。参考本机手册百科 side_play_w_bird、side_daily_w_birdcage、side_ref_perogies。仅发布独立规则与索引。

|需求|来源及覆盖|核验、失效与缺口|
|---|---|---|
|烧焦与树桩|causes.Apply，四类树，烧焦木炭、普通木头、怪物桦树活木|状态切换后重读 workable。冲突最低数量置零。掉落和实际拾取分开|
|作物|普通、巨大、腐烂、巨大腐烂四种情况|按 plant_def 和标签重读。种子数与巨大腐烂掉落不作确定承诺，归属由 giant_harvest 确认|
|鸟笼|普通、变异、裂隙、空笼四种状态|仅普通鸟且接受该肉时可计划换蛋。臭蛋不能算蛋，裂隙物品仅潜在，空笼未知|
|采收与制作|yields.Describe 从 pickable、harvestable、dryer、stewer、workable、lootdropper 读取。knowledge.Recipes 从已加载配方读取|非标准回调与随机掉落不保证产量。工人复查工具、原料、许可、实际容器|
|烹饪|recipe_oracle.Outcomes 按当前锅与四料的最高优先级及权重，knowledge.Cook 记录竞争|只查配方判定，不执行 CalculateRecipe。Invalidate 可按锅、材料或交集失效。未知模组回调需额外核实|
|温度和两条主线|rule.Examples 与 guide_index，见 guide_index.md 的分组数量|仅索引，布局和专属交互在 G01 后处理|
