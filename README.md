# Autonomous Wickerbottom · 自主维克巴顿

在《饥荒联机版》里召唤一位住在基地的维克巴顿。你来建家，她会用家里的工具、食材和书办事。她饿了要吃饭，天黑要找光，也会受伤、死亡。遇到危险时，她会放下手里的活，先照顾自己。

Autonomous Wickerbottom adds a server-controlled Wickerbottom to *Don’t Starve Together*. Build her a home and give her supplies. She can tend the farm, cook for the team and read the books you leave on her shelves. She uses the game’s health, hunger and sanity systems and can interrupt a job to get out of danger.

## 安装 / Installation

可在 Steam 创意工坊订阅。Subscribe on the [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3850506692).

从发布页下载 `autonomous_wickerbottom-0.3.21.zip`，解压到游戏的 `mods` 目录。装好后应能找到 `mods/autonomous_wickerbottom/modinfo.lua`。[下载模组 / Download the mod](https://github.com/FieldDiTian/Auto-Wickerbottom/releases/latest)

Download the install ZIP from the release page and extract it into the game's `mods` folder. To install from source instead, clone the repository and copy its `autonomous_wickerbottom` folder into `mods`.

```sh
git clone https://github.com/FieldDiTian/Auto-Wickerbottom.git
```

房主在世界的「模组」页启用 **Autonomous Wickerbottom**。房主和每位玩家都需要安装同一版本。专用服也要安装；有洞穴的世界，在地表和洞穴分别启用。

Enable **Autonomous Wickerbottom** in the world's Mods tab. The host and everyone joining need the same version. On a dedicated server, install it on the server too. If the world has caves, enable it on both shards. [Klei’s mod setup guide](https://support.klei.com/hc/en-us/articles/360029556512-How-do-I-download-mods-for-Don-t-Starve-Together-Steam)

专用服手动安装时，把下面这项加入 `Master/modoverrides.lua` 的 `return { ... }` 表。有洞穴时，在 `Caves/modoverrides.lua` 也加入同一项。

For a manual dedicated server install, add this entry inside the existing `return { ... }` table in `Master/modoverrides.lua` and, if running caves, in `Caves/modoverrides.lua`.

```lua
["autonomous_wickerbottom"] = { enabled = true },
```

## 第一次召唤 / Your first summon

1. 选好基地位置，把奶奶要用的箱子、锅、冰箱和书架摆在附近。
2. 到**灵子分解器**旁边，在魔法制作栏分别制作下面两件物品。
3. 在基地中心释放**维克巴顿奇点**。实际释放点就是家的原点。把奇点丢在地上，纸烧尽后奶奶现身。地表和洞穴共用一位奶奶。
4. 在物品栏**右键维克巴顿指南**。例如，点火龙果，选「给这片作物浇水」，把虚线圈移到田里，左键确认。右键取消选点。指南可以一直放在包里。

| 物品 / Item | 材料（各 1 个） / Ingredients (one each) |
| --- | --- |
| 维克巴顿奇点 / Wickerbottom Singularity | 噩梦燃料、莎草纸、告密的心 / Nightmare Fuel, Papyrus, Telltale Heart |
| 维克巴顿指南 / Wickerbottom Guide | 噩梦燃料、莎草纸、羽毛笔 / Nightmare Fuel, Papyrus, Feather Pencil |

1. Choose a place for her home. Arrange the chests, Crock Pots, Ice Boxes and Bookcase you want her to use.
2. Prototype the **Wickerbottom Singularity** and **Wickerbottom Guide** at a **Prestihatitator** using the recipes above.
3. Release the Singularity at the centre of the base. The release point sets her home origin. Drop it on the ground and the paper burns away and Wickerbottom appears. The surface and caves share one resident.
4. **Right-click the Guide in your inventory.** To water a field, for example, choose the dragon fruit, then **Water these crops**. Move the dotted ring over the farm and left-click to confirm or right-click to cancel. Controllers use the game’s usual ground-targeting controls.

旧存档若已有奶奶但缺少释放坐标，在想建家的位置再释放一张奇点即可为她定家。下线再上线会保留原点。

If an older save already has a resident but lacks her release coordinates, release one more Singularity to set her home. Her home persists across logout and login.

## 指南里有什么 / Using the Guide

| 菜单 / Menu | 用法 / How it works | 何时完成 / When the order finishes |
| --- | --- | --- |
| 农务和采收 / Farm work and harvest | 选一片田锄地、浇水、照料或采收。播种只需标记田地，她先用背包里的种子，不够再取家里的。 / Mark a field to till, water, tend or harvest. To sow, mark the plot: she plants seeds from her own pack first, then seeds from home. | 锄完圈内可用耕点、浇足缺水地块、逐株照料或采完本轮作物。播种以种子用完或田地种满结算，剩下的种子放回冰箱。 / All usable sites are tilled, dry crop tiles watered, or eligible plants tended or harvested. Sowing ends when the seeds run out or the plot is full; leftover seeds go back to the Ice Box. |
| 斧头 / Tools | 选开采、砍伐或挖掘，再圈出要处理的地方。砍完树她会捡木头、铲树桩。 / Mark an area to mine, chop or dig. After felling trees she gathers the logs and digs up the stumps. | 砍伐要收木头、清树桩。开采和挖掘要处理完圈内对应目标并收取本次掉落物。 / Chopping includes logs and stumps. Mining and digging include all eligible marked targets and their collectible drops. |
| 做饭 / Cooking | 「自定义食谱」打开食谱书，保存两份带序号、可用箭头调整先后的菜单：「玩家的菜单」是要她做给大家的菜，「奶奶的菜单」是她饿了吃或做的菜。点星标收藏常做的菜，点已选菜旁的锅可指定最多四样食材。「按玩家的菜单做饭」下令开工。 / **Custom recipes** opens the cookbook and saves two numbered menus you reorder with arrows: the **Player’s menu** for dishes she cooks for everyone, and **Wickerbottom’s menu** for her own meals. A star keeps a recipe handy, and the pot button beside a chosen dish pins up to four ingredients. **Cook the player’s menu** starts the order. | 先留出她自己两顿饭，再用多余食材按菜单轮流做，每锅用最便宜、且不超过成品价值两倍的四样食材，做好的菜放进冰箱。 / She keeps two of her own meals back, then cooks the spare ingredients down the menu in turns. Each pot uses the cheapest four ingredients worth no more than twice the dish, and finished dishes go to the Ice Box. |
| 魔法书 / Spellbooks | 点书本，从轮盘选书和朗读的位置。她先查背包和书架，已有的书会等它恢复到两次耐久再读。找不到书时才考虑申请制作。读完归架，至少留一次耐久。站在她身旁的玩家不需要科技站，也能制作全部魔法书和书架。 / Choose a book and where she should stand. She checks her pack and home bookcases first. She waits for a copy to recharge to two uses and only considers crafting if the title is missing. She returns the book after reading and keeps one use in reserve. Players standing near her can craft every spellbook and the Bookcase without any station. | 在标记处完成朗读，核对用掉的耐久，归还从书架借的书。 / She reads at the mark, checks the spent charge and returns the borrowed copy. |
| 粪肥和荧光果 / Manure and light bulbs | 可以去草原捡便便、把便宜的素食交给她去喂疯猪，或指定一片地施肥（农田补养分，野外救活枯萎或采尽的草、树苗、浆果丛和石果丛等）。补荧光果时输入想新存进冰箱的数量。 / Send her to collect manure on the savanna, give her cheap plant food to feed a werepig, or mark an area to fertilize (crops on farm soil, or withered and picked-out grass, saplings, berry and stone fruit bushes elsewhere). For light bulbs, enter how many new bulbs you want delivered to the Ice Box. | 农田施肥看圈内作物下一阶段的养分缺口，野外施肥以圈内不再有枯萎或贫瘠植株为准，没有肥料时直接说明。草原采粪以带回并入库为准，猪村换肥要结清交付的饲料和返程收获，荧光果按新增入冰箱的数量计。 / Farm fertilizing ends when the next growth stage is covered; wild fertilizing ends when no withered or barren plant remains in range, or reports that no fertilizer is available. Pasture manure is stored, pig-village trips account for the supplied bait and returned manure, and bulb orders count new fridge deliveries. |
| 驯牛 / Beefalo | 给家里的牛选战牛、行牛、宠物牛或普通牛。 / Set the home beefalo’s tendency to Ornery, Rider, Pudgy or Default. | 牛身上记下所选驯养方向后，后续训练随日常照料继续。 / The tendency is recorded on the home beefalo for ongoing training. |
| 战斗 / Combat | 「做好战斗准备」让她备齐武器和护具。三种战斗姿态：「坚守阵地」遇敌就地迎战，血量低于两成才撤；「标准」打得过就打；「优先存活」能跑掉的战斗一律撤离、每口都躲。「讨伐目标」标记一只敌对生物，她去把它打死。 / **Prepare for combat** has her get her weapon and armor ready. Three stances: **Hold ground** stands and fights and leaves only below 20% health; **Balanced** fights what she can beat; **Survival first** leaves every fight she can outrun and dodges every bite. **Hunt a target** marks a hostile creature for her to kill. | 战备要实际穿好护具、装备武器。姿态立即生效并随存档保存，在「查看当前指令」里显示。讨伐以目标死亡结算，目标走远丢失时报告。 / Preparation finishes with the weapon and armor equipped. A stance applies at once, is saved with the world and shows in the order status. A hunt ends when the target dies, or reports when the target is lost. |

她一次做一项任务，同一位持书人还能再排六项，按先后顺序执行。在「查看或撤回指令」里可以看进度、排队数量和她的身体状况。学习开启并积累数据后，还能看到预计耗时。第一次撤回结束当前任务，收尾时再撤回一次会取消最新排队的那项。换人下令时，她先给当前任务收尾，清空前一位的候补任务。新持书人的指令按顺序排队。地表和洞穴共用一本指南。农务和工具的选区默认半径为四块地皮，房主可以分别调整；读书的虚线按所选书籍绘制。 「待机」让她走到标记处原地等候：只做持书人的指令和保命的事，做完回到待机点；待机时同一个按钮变成「解除待机」。「下线」也要选地点，她走过去再下线，身上的物品掉在那里。走动、待机和下线的地点不限距离；点指南针还能直接在地图上选目的地。目的地隔海时，她会自己带桨、放船或用岸边的船划过去。点暗影秘典可以交换控制权：你操控奶奶，机器人操控你当天的角色，物品和状态都跟着身体走，指南留在你手上；再点一次换回，下线或进洞穴时自动换回。家园标牌把标记周围一格地皮也当作家来维护，犬牙陷阱让她以后干活和走路都避开标记周围一格；再标一次取消。冰眼结晶器脚下的冰圈她会自动绕开。「走到指定地点」优先于一切生存和避险反应。

She works on one order at a time. The same holder can queue six more. Open **View or cancel order** to check progress, queued orders and her vitals. Estimates appear once learning is enabled and enough data is available. The first cancel ends the current order; cancelling again while she wraps up withdraws the newest queued one. When a new holder gives an order, she wraps up the current one and clears the previous holder’s waiting list. The new orders run in sequence. The surface and caves share one Guide. Farm and tool orders default to a four-turf radius, adjustable per order in the mod settings. Reading uses the chosen book’s preview. **Stand by** sends her to a marked spot to wait: she only leaves for Guide orders and survival, then walks back; while she stands by, the same button reads **End stand-by**. **Log out** also takes a spot: she walks there before logging out, and her belongings drop there. Move, stand-by and log-out spots can be any distance away, and the compass lets you pick a destination on the map. When the destination is across the sea, she brings an oar and rows over in a boat from the shore or one she launches from a kit. The Codex Umbra swaps control: you play Wickerbottom and the robot plays the character you're using today. Items and stats stay with each body, and the Guide stays with you. Press it again to swap back; logging out or entering the caves swaps back automatically. The Home Sign makes one turf around a mark part of home, and the Tooth Trap keeps her out of one turf around a mark for work and walking; marking again clears either. She walks around the freezing ring at an Ice Crystaleyezer's foot on her own. Move to point outranks every survival and danger response.

定点读书时，奶奶会算上这本书实际消耗的理智，并留出原版恢复清醒所需的理智。理智不足时，她会在聊天栏告诉发令玩家当前值和所需值，结束这条指令，继续下一条。她不会为了读书先去开冰箱或盐盒。读完归架即可结束指令，作物生长效果在后台核对。

如果奶奶拒绝指令、遇到阻碍或等待超时，发令玩家会在聊天栏看到原因。自主家务失败时，同一分片的玩家可以看到提示。相同原因的连续重试在一分钟内只提醒一次，日志会保留任务记录。查日志时可搜索 `[Wickerbot] FEEDBACK` 和 `[Wickerbot] READ_ORDER`。

For a marked read, Granny accounts for the actual sanity cost and leaves enough sanity to stay above the game's recovery threshold. If she falls short, she tells the issuer her current and required sanity in chat and moves on to the next order. She skips food runs for reading. Once the book is back on the shelf, she checks delayed growth in the background.

The issuer gets a chat explanation when a Guide order is refused, blocked, or times out. Players on Granny's shard see failed autonomous chores. Repeated attempts for the same reason share a chat notice for one minute. The log retains task events. Search for `[Wickerbot] FEEDBACK` and `[Wickerbot] READ_ORDER`.

奶奶头顶会常驻显示当前任务、动作和目标。指南指令优先于家务和一般的生存需求，但遇到起火、黑暗或可能致命的冷热和围攻时，她会先脱险，再接着执行指令。饥饿低于 12% 或生命低于 40% 时，有合适的食物或治疗办法也会先自救。用「强制移动」把她带到远处的书架或农田旁，到达后，以终点为中心、半径四块地皮的区域就会加入家园，读档后仍然有效。

Her overhead label shows her current task, action and target. Guide orders come before chores and ordinary survival needs. Fire, darkness, dangerous cold or heat, or being cornered at low health pause the order until she is safe, then she resumes it. Below 12% hunger or 40% health, she can pause for a suitable meal or treatment. To include a distant Bookcase or field, use **Force move**. When she arrives, the four-turf radius around the destination becomes part of her home and persists across saves.

熟了的作物只在相邻作物 90 秒内也会熟、且赶得及在烂掉之前时才等它们一起收；后种的或被友好果蝇落下的邻株不会拖住采收。指定采收时，她也按同样的规则等选区里的作物。每株巨大作物都先采、再锤开、捡完掉落物才继续。她饿的时候会先收自家熟了的作物，再出门觅食。家里已有的肥料和浇水、照料一样及时施，要去远处取肥料的才排到最后。作物种子留着补种，只有快饿死时才会吃。她会根据所在位置和工作路线的实测亮度使用照明，装备栏有空时也会拾取并穿上附近的背包，家里地上有格子更多的背包时会换上，再把旧背包里的东西挪过来。

A ripe crop waits for its neighbours only when they ripen within 90 seconds and before it would rot; a later sowing, or one the Friendly Fruit Fly left behind, doesn't hold the harvest. Marked harvests follow the same rule. She picks each giant, hammers it open and gathers its drops before picking the next. When hungry, she picks her own ripe crops before going out to forage. She spreads fertilizer already at home as promptly as watering and tending; fetching it from farther away comes last. She keeps crop seed for replanting and eats it only when starving. She checks light at her position and along work routes, and picks up a nearby backpack when its equipment slot is free. She swaps to a roomier backpack left on the ground at home and moves her things over from the old one.

想看她身上带了什么，走到她身边右键点她，会弹出和原版箱子一样的物品面板：中间是她的 15 格物品栏，左边是她正在用的武器、护甲和帽子（可以取下，或拿着同部位的装备点一下替换；背包取下时直接背到你身上），右边是她背着的背包。左键把物品拿到鼠标上，鼠标上有东西时左键放进、叠加或交换；按住 Shift 再左键，整组直接放进你的物品栏。走开或再右键她一次就会关上。有人打开物品栏时奶奶会停下，最后一位查看者关掉面板或离线后才继续。她的饥饿和生命照常变化。

天亮后，奶奶确认火光以外也足够亮就收起火把。只剩两格时她会优先整理，合并材料，把适合保鲜的食材放进盐盒或冰箱，把闲置的书放回书架。荧光果指令会先腾位置，按实际放进冰箱的数量算进度。

以前走过的远处地点仍可用于农田、书架和温泉。日常采摘草、树枝和浆果以家附近 28 个地图单位为主，外圈移植的植株最多到 40 个单位。想让她照看更远的植株，可以用家园标牌明确标记。

如果温泉中心靠近亮茄，奶奶会检查另一侧的岸边。她只在能安全站稳、原版动作允许装水时取水，装满后带着水壶回田。没有安全路线时，她会等路况变化或另找水源。

Once the ground beyond her torch is bright enough after dawn, she puts it away. With two slots left she prioritizes sorting, merging materials, preserving food in the salt box or fridge, and shelving idle books. For a bulb order she makes room first and counts only bulbs delivered to the fridge.

Old travel destinations can still provide fields, shelves and springs. Routine grass, twig and berry harvesting stays within 28 world units of home, or 40 for transplanted rows. Use a home marker to include more distant plants.

If a Brightshade covers the center of a spring, she checks the opposite bank. She fills the can only with safe footing and an available native fill action, then takes it back to the field. If the route is unsafe she waits or looks for another source.

做饭和烤食物不用聊天审批。按玩家菜单做饭时，奶奶会遵守菜品顺序、指定配料和食材预留。她会在同一次开箱时取齐能带走的配料，先把这一轮能开的锅都开起来，再集中收菜、放进冰箱。

奶奶制作物品或预制营火前会在聊天栏询问。同一分片的玩家在公共聊天里单独发一个数字，第一个有效回复生效。按成品分别记录，`1` 永久允许，`2` 只允许做一次，`3` 禁止。60 秒没人回复就放弃这次制作，等下一个游戏日或新指令再问。同一存档会保留永久允许和禁止的选择。

用指南标记收纳范围后，奶奶会复查标记区，背包满了就分趟搬。可堆叠物品优先放入已有同物品最大一堆、还能装得下的箱子。食材继续优先保鲜。单件装备先找地上同名的物品，再找同类堆。提灯会关着放进箱子，没地方放就留在包里。

要遣散她，走到身边，把指南从物品栏拿到鼠标上，按住强制攻击键（默认 Ctrl）再右键点她。她会留下身上的物品和装备。想再次召唤时，用一张新的奇点。新召唤的奶奶会重新看周围有什么活要做，之前的指令已清空。重新载入同一个世界时，原来的奶奶会记得你的指令和已完成的步骤。

To see what she carries, stand beside her and right-click her. A panel like a vanilla chest opens: her 15 inventory slots in the middle, the weapon, armor and hat she is using on the left (take them, or click with gear for that slot to swap it in; her backpack goes straight on your back), and her backpack on the right. Click to pick an item up onto your cursor; click with an item on your cursor to place, stack or swap it. Shift+click moves a stack straight into your own inventory. Walk away or right-click her again to close it. She stops while anyone is looking and resumes when the last viewer closes the panel or disconnects. Hunger and health still change normally.

Cooking and roasting need no chat approval. When you order a meal, Granny follows the menu order, pinned ingredients and stock reserves. She takes the ingredients she can carry in one visit to each box and starts all the pots in the round before collecting the dishes together for the fridge.

Granny asks in chat before crafting items or preparing a fire kit. The first public reply from a player on her shard counts. Send `1` to always allow that item, `2` to allow it once or `3` to block it. After 60 seconds without a reply she skips it until the next game day or a new order. Permanent choices are saved per product.

For a Guide collection order, she checks the area again and makes extra trips as needed. Stackable items go to the available chest with the largest matching stack. Food still gets cold storage priority. For individual pieces of equipment, she looks for an identical item on the ground first, then a pile of the same type. Lanterns stay off in a chest or in her pack.

To dismiss her, stand beside her, pick up the Guide on your cursor, hold Force Attack (Ctrl by default) and right-click her. She drops her inventory and equipment. Another Singularity summons her with a fresh work list and no previous orders. Reloading the same resident preserves your orders and confirmed progress.

如果奶奶意外消失，负责保存她的分片确认角色和存档记录都已丢失后，可以在地面或洞穴再用一张维克巴顿奇点。奶奶变成幽灵、正常下线或正在穿越洞穴入口时，原角色继续占用召唤名额。如果她最后在洞穴，需等洞穴重新连接并确认。

If Wickerbottom disappears, use a new Singularity on the surface or in the caves once her owning shard confirms that both the character and her saved record are gone. A ghost, an offline character with a saved record, or a character in transit still occupies the slot. If the caves last owned her, they must reconnect to confirm the loss.

## 报告奶奶的异常 / Report an issue

发现奶奶的行为不对时，持书人打开指南，在「查看或撤回指令」中点一次「报告异常」。系统消息会显示编号，请保留这个编号。她会继续原来的任务。日志保存在奶奶所在分片的服务器上，不会自动上传。关闭「机器人调试日志」也会关闭此功能。

Open the Guide, choose **View or cancel order**, then click **Report issue** once. Keep the ID in the system message. Wickerbottom continues her current task. Reports stay on the server shard that owns her. Turning off **Bot debug log** disables recording and reports.

[查看现场记录和并行复测方法 / Inspect the trace and run parallel tests](playtest/README.md#decision-trace)

## 架构 / Architecture

[从决策到原版动作的 12 张逻辑图 / 12 diagrams from decisions to actions](docs/ROBOT_LOGIC.md) · [架构复测 / Verification](docs/ARCHITECTURE_AUDIT.md)

她每类家务和生存行为的细节见 [docs/BEHAVIOR.md](docs/BEHAVIOR.md)。机器人分层、指令仲裁、任务状态和性能说明见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

See [docs/BEHAVIOR.md](docs/BEHAVIOR.md) for how she handles each chore and survival need, and [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the layers, arbitration order, task state and performance notes.

## 项目结构 / Project layout

| 位置 / Path | 内容 / Contents |
|---|---|
| `autonomous_wickerbottom/` | 模组本体：`modmain.lua`、`scripts/`（决策、家务、指令、界面）、`scripts/robot/`（机器人内核）、`scripts/widgets/`（物品面板）、美术和动画。The mod itself: decisions, chores, orders, UI, the robot kernel, art and animation. |
| `docs/` | [行为说明 / Behaviour](docs/BEHAVIOR.md)、[架构说明 / Architecture](docs/ARCHITECTURE.md) 和 [生存试验报告 / Survival trials](docs/SURVIVAL_TRIALS.md)。 |
| `playtest/unit/` | 离线 Lua 单元测试，不需要启动游戏。Offline Lua unit tests; no game process needed. |
| `playtest/*_world.py` | 用专用服务器跑的场景测试。Scenario tests on a dedicated server. |
| `playtest/train.py`、`trial_report.py` | 后台训练和生存试验。所有测试的用法见 [playtest/README.md](playtest/README.md)。Headless training and survival trials; see the testing guide for every kind of test. |
| `playtest/fixtures/`、`playtest/training/` | 测试场景脚本和训练观测脚本。Scenario fixtures and the training observer. |
| `tools/` | 打包发布。Release packaging. |
| `release/` | 创意工坊说明和配图。Workshop text and gallery. |
| `training/`、`evidence/`、`dist/`、`generated_images/` | 本机生成的数据，不进 git。Local generated data, not in git. |

## 开源许可 / License

项目原创代码采用 MIT 许可。Original project code is available under the MIT License. [LICENSE](LICENSE) · [美术与游戏素材说明 / Asset notices](ASSET-NOTICES.md)

## 维护者打包 / Building a release

在仓库根目录运行下面两条命令。第一条在同步盘外生成源码、安装包和工坊上传目录，第二条在上传前逐个核对文件。已有工坊记录会沿用原物品 ID，正式条目 3850506692 保持公开。从全新的克隆更新现有物品时，在第一条命令末尾加上 `--published-file-id` 和物品 ID。

Run these commands from the repository root to build outside synced folders and compare the Workshop files with the install ZIP and source. The manifest keeps the recorded Workshop ID and keeps the published item 3850506692 public. When updating an existing item from a fresh clone, append `--published-file-id` and the item ID to the first command.

```sh
python3 tools/prepare_release.py --output-dir "$HOME/Library/Application Support/WickerbottomRelease"
python3 tools/prepare_release.py --output-dir "$HOME/Library/Application Support/WickerbottomRelease" --verify-only
```
