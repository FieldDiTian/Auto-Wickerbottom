# 0.4.0 规划边界 / Planning boundary

基线 2cea625。下表是所有者与允许的写入。新搜索只给出下一步和成本，不能调用 RPC、修改角色、替代工人的订单回执或直接消费物品。

|入口|拥有的数据与责任|失败、中断或回退|
|---|---|---|
|quill_ui → player_orders → order_queue|持书、地点、数量、配料校验，唯一订单号、进度和六项候补，survivor 保存|先处理当前收尾和新持书人，旧档 nextOrder 还原成队首，撤回后丢弃旧提案|
|brain.Step → robot/kernel.Sense → arbitration.Resolve|危险、生命和命令权限，快速路径与完整扫描共用|鬼魂按原版处理，活着的强制移动/下线沿用特例，猎杀中被追击交给战斗控制器。避险保留订单|
|robot/observation.Build → 世界快照|场景、库存实测和可达性，紧急分支跳过昂贵扫描|未观察不是零库存，地点记忆不得作为可交付物|
|robot/planning.Rank → decision.Rank → robot/tasks.Bind|已有技能、任务约束、对象绑定和排序|耗时、风险仅在可行方案内比较，不更改权限或安全等级|
|HTN → 局部 GOAP|继承来源、余量和预留。搜索独立副本，选择可交给现有工人的第一步|无解等待或换合法方法，信息不足复查，预算用尽保留前沿，目标、库存、实体、权限改变丢弃。不得因超时绕开指令|
|robot/actuator.UpdateStep → planning.Sequence|先结算上个动作再协调任务。按任务回执和当前绑定判断，Machine.Reconcile 保留中断点|取消和插单只在安全点切换。阻塞仅允许既有 home_access 白天六单位单步例外及已准入的保命/备料|
|task_state.Consider / Begin → worker_dispatch.Run|唯一执行入口。订单由 Orders.Work 持有至 done/failed，直接控制和反射不做长搜索|工人无动作时允许下一合法候选；制作审批 park，等待信号或冷却。不得第二个执行器并发提交|
|robot/actuator.Submit / CommitTransfer → task_state.Confirm|每次只允许一个 flight/token。原版动作回调和实际变化区分步骤与任务，已经打开的容器检查转移结果|迟到 token 忽略，已完成不重复扣料，实体消失、工具失效、重载后重新观察。旧工人是动作实现，不允许搜索失败时放开旧自主循环|
|survivor.Record → experience, robot/learning|确认后记录时间、失败和风险；本地世界持久化|关闭时沿用基准代价，干预、撤单、重启和中断不混进成功耗时|

## 时钟与限额 / Budgets

使用模拟秒 GetTime，读档不继承旧墙钟。governor 空闲间隔从 1 秒增长至 8 秒，事件和重试可提前唤醒。原版步超时为 max(25, 2×距离+15) 秒，连续 12 秒无进展重算。制作许可等 60 秒墙钟。等待期间，避险保持原有事件唤醒，生存准备每 4 秒复核，临夜每秒复核。普通订单累计等候 120 秒，每次最多计 5 秒，远征和战斗沿用专用时钟。搜索按每次决策的状态扩展和候选检查次数分片，限制总状态数，待续搜索唤醒下一轮。搜索期间仍检查危险和新命令，不让模拟暂停在同步循环里。状态改变或回执到达只从实测状态再规划。
