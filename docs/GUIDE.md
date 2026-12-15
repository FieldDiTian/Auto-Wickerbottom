# 维克巴顿指南 / Wickerbottom Guide

[文档目录 / Docs](README.md) · [安装与召唤 / Quick start](../README.md) · [行为说明 / Behavior](BEHAVIOR.md)

[轮盘 / Wheel](#controls) · [排队与撤单 / Queue](#queue) · [做饭 / Cooking](#cooking) · [农田 / Farming](#farm) · [背包 / Inventory](#inventory) · [遣散 / Dismissal](#dismiss)

<a id="controls"></a>
## 轮盘和选区 / Wheel controls

[主轮盘 / Main wheel](../release/gallery/01-command-wheel.jpg) · [农务 / Farming](../release/gallery/02-farm-work.jpg) · [区域工具 / Tools](../release/gallery/03-area-tools.jpg) · [指令管理 / Orders](../release/gallery/04-order-management.jpg) · [做饭 / Cooking](../release/gallery/05-cooking-menu.jpg)

**在物品栏右键维克巴顿指南**打开指令轮盘。书封和内页会在约 0.6 秒内展开，关轮盘时从当前页合上。选好读书或农田指令后，像麦斯威尔召唤暗影仆从一样，把地面指示圈移到想让奶奶工作的地方。鼠标左键确认，右键取消。手柄沿用游戏的瞄准、确认和取消操作。火龙果展开锄地、浇水、播种和照料；斧头展开开采、砍伐和挖掘。这些区域指令和采收均默认半径四块地皮。房主可以在模组设置里分别调整，指令虚线跟随实际工作半径。读书时以玩家标记处为站位，虚线按所选魔法书绘制。应用园艺学、应用园艺学精编和应用造林学的半径均为 30 个世界单位（7.5 块地皮）。

Right-click the Guide in your inventory to open the wheel. Its cover and pages unfold over 0.6 seconds. Closing the wheel reverses the motion from the current page. Book and field orders use Maxwell’s Shadow Servant ground targeting. Move the marker, then left-click to confirm or right-click to cancel. Controllers use the game's aim, confirm, and cancel controls. The dragon fruit opens tilling, watering, sowing and tending. The axe opens mining, chopping and digging. All seven tasks and harvesting default to a four-turf radius. Each outline follows the host’s setting for that order. Read orders use the selected book’s effect around the marked reading spot. Both Horticulture books and Applied Silviculture reach 30 world units (7.5 turf tiles).

<a id="queue"></a>
## 查看进度、撤单与换人 / Progress, cancellation and handover

在「查看或撤回指令」里看当前进度、排队数量和身体状况。开启学习并积累足够记录后，还会显示预计耗时。地表和洞穴共用一本指南。

Open **View or cancel order** to check progress, queued orders and vitals. Estimates appear once learning is enabled and enough data is available. Both shards share one Guide.

| 操作 / Action | 结果 / What happens |
| --- | --- |
| 连续下单 / Queue more work | 一项执行中，最多六项候补，先来先做。已确认进度随世界保存。One active order and up to six more in order. Confirmed progress is saved with the world. |
| 撤回 / Cancel | 第一次结束当前任务，收尾时再撤回一次会取消最后加入的候补。Cancel once to end the current order. While she wraps up, cancel again to withdraw the newest queued order. |
| 交给另一位玩家 / Hand over the Guide | 新持书人下单后，奶奶给当前任务收尾，清空前一位的候补，再按顺序做新单。The new holder’s first order clears the old waiting list. She wraps up the current job before starting the new queue. |

如果奶奶拒绝指令、遇到阻碍或等待超时，发令玩家会在聊天栏看到原因。自主家务失败时，同一分片的玩家可以看到提示。相同原因的连续重试在一分钟内只提醒一次，日志会保留任务记录。查日志时可搜索 `[Wickerbot] FEEDBACK` 和 `[Wickerbot] READ_ORDER`。

The issuer gets a chat explanation when a Guide order is refused, blocked, or times out. Players on Granny's shard see failed autonomous chores. Repeated attempts for the same reason share a chat notice for one minute. The log retains task events. Search for `[Wickerbot] FEEDBACK` and `[Wickerbot] READ_ORDER`.

奶奶头顶会常驻显示当前任务、动作和目标。指南指令优先于家务和一般的生存需求，但遇到起火、黑暗或可能致命的冷热和围攻时，她会先脱险，再接着执行指令。饥饿低于 12% 或生命低于 40% 时，有合适的食物或治疗办法也会先自救。用「强制移动」把她带到远处的书架或农田旁，到达后，以终点为中心、半径四块地皮的区域就会加入家园，读档后仍然有效。

Her overhead label shows her current task, action and target. Guide orders come before chores and ordinary survival needs. Fire, darkness, dangerous cold or heat, or a pursuer closing in pause the order until she is safe, then she resumes it. Below 12% hunger or 40% health, she can pause for a suitable meal or treatment. To include a distant Bookcase or field, use **Force move**. When she arrives, the four-turf radius around the destination becomes part of her home and persists across saves.

「走到指定地点」和「到指定地点下线」会让活着的奶奶优先前往目标，途中遇险也会继续走。

While she is alive, **Move to point** and **Log out at a spot** take priority even during danger.

[报告异常 / Report an issue](../README.md#feedback) · [哪些情况会暂停指令 / When an order pauses](ROBOT_LOGIC.md#safety)

<a id="orders"></a>
## 各项工作何时完成 / When each job is done

| 菜单 / Menu | 用法 / How it works | 何时完成 / When the order finishes |
| --- | --- | --- |
| 农务和采收 / Farm work and harvest | 选一片田锄地、浇水、照料或采收。播种只需标记田地，她先用背包里的种子，不够再取家里的。 / Mark a field to till, water, tend or harvest. To sow, mark the plot: she plants seeds from her own pack first, then seeds from home. | 锄完圈内可用耕点、浇足缺水地块、逐株照料或采完本轮作物。播种以种子用完或田地种满结算，剩下的种子放回冰箱。 / All usable sites are tilled, dry crop tiles watered, or eligible plants tended or harvested. Sowing ends when the seeds run out or the plot is full; leftover seeds go back to the Ice Box. |
| 斧头 / Tools | 选开采、砍伐或挖掘，再圈出要处理的地方。砍完树她会捡木头、铲树桩。 / Mark an area to mine, chop or dig. After felling trees she gathers the logs and digs up the stumps. | 砍伐要收木头、清树桩。开采和挖掘要处理完圈内对应目标并收取本次掉落物。 / Chopping includes logs and stumps. Mining and digging include all eligible marked targets and their collectible drops. |
| 做饭 / Cooking | 「自定义食谱」打开食谱书，保存两份带序号、可用箭头调整先后的菜单：「玩家的菜单」是要她做给大家的菜，「奶奶的菜单」是她饿了吃或做的菜。点星标收藏常做的菜，点已选菜旁的锅可指定最多四样食材。「按玩家的菜单做饭」下令开工。 / **Custom recipes** opens the cookbook and saves two numbered menus you reorder with arrows: the **Player’s menu** for dishes she cooks for everyone, and **Wickerbottom’s menu** for her own meals. A star keeps a recipe handy, and the pot button beside a chosen dish pins up to four ingredients. **Cook the player’s menu** starts the order. | 先留出她自己两顿饭，再用多余食材按菜单轮流做，每锅用最便宜、且不超过成品价值两倍的四样食材，做好的菜放进冰箱。 / She keeps two of her own meals back, then cooks the spare ingredients down the menu in turns. Each pot uses the cheapest four ingredients worth no more than twice the dish, and finished dishes go to the Ice Box. |
| 魔法书 / Spellbooks | 点书本，从轮盘选书和朗读的位置。她先查背包和书架，已有的书会等它恢复到两次耐久再读。找不到书时才考虑申请制作。读完归架，至少留一次耐久。站在她身旁的玩家不需要科技站，也能制作全部魔法书和书架。 / Choose a book and where she should stand. She checks her pack and home bookcases first. She waits for a copy to recharge to two uses and only considers crafting if the title is missing. She returns the book after reading and keeps one use in reserve. Players standing near her can craft every spellbook and the Bookcase without any station. | 在标记处完成朗读，核对用掉的耐久，归还从书架借的书。 / She reads at the mark, checks the spent charge and returns the borrowed copy. |
| 粪肥和荧光果 / Manure and light bulbs | 可以去草原捡便便、把便宜的素食交给她去喂疯猪，或指定一片地施肥（农田补养分，野外救活枯萎或采尽的草、树苗、浆果丛和石果丛等）。补荧光果时输入想新存进冰箱的数量。 / Send her to collect manure on the savanna, give her cheap plant food to feed a werepig, or mark an area to fertilize (crops on farm soil, or withered and picked-out grass, saplings, berry and stone fruit bushes elsewhere). For light bulbs, enter how many new bulbs you want delivered to the Ice Box. | 农田施肥看圈内作物下一阶段的养分缺口，野外施肥以圈内不再有枯萎或贫瘠植株为准，没有肥料时直接说明。草原采粪以带回并入库为准，猪村换肥要结清交付的饲料和返程收获，荧光果按新增入冰箱的数量计。 / Farm fertilizing ends when the next growth stage is covered; wild fertilizing ends when no withered or barren plant remains in range, or reports that no fertilizer is available. Pasture manure is stored, pig-village trips account for the supplied bait and returned manure, and bulb orders count new fridge deliveries. |
| 驯牛 / Beefalo | 给家里的牛选战牛、行牛、宠物牛或普通牛。 / Set the home beefalo’s tendency to Ornery, Rider, Pudgy or Default. | 牛身上记下所选驯养方向后，后续训练随日常照料继续。 / The tendency is recorded on the home beefalo for ongoing training. |
| 战斗 / Combat | 「做好战斗准备」让她备齐武器和护具。三种战斗姿态：「坚守阵地」遇敌就地迎战，血量低于两成才撤；「标准」打得过就打；「优先存活」能跑掉的战斗一律撤离、每口都躲。「讨伐目标」标记一只敌对生物，她去把它打死。 / **Prepare for combat** has her get her weapon and armor ready. Three stances: **Hold ground** stands and fights and leaves only below 20% health; **Balanced** fights what she can beat; **Survival first** leaves every fight she can outrun and dodges every bite. **Hunt a target** marks a hostile creature for her to kill. | 战备要实际穿好护具、装备武器。姿态立即生效并随存档保存，在「查看当前指令」里显示。讨伐以目标死亡结算，目标走远丢失时报告。 / Preparation finishes with the weapon and armor equipped. A stance applies at once, is saved with the world and shows in the order status. A hunt ends when the target dies, or reports when the target is lost. |

<a id="actions"></a>
## 逐项操作 / Actions by menu

### 位置、队伍和收纳 / Movement, players and storage

| 指令 / Order | 玩家操作 / Player input |
|---|---|
| 待机 / Stand by | 在「查看或撤回指令」点帐篷，再选地点（屏幕上任意位置都行，你不用先走过去）。她走到标记处原地等候，不做家务；持书人的指令和保命的事（逃离危险、吃饭、夜间照明）照常处理，做完走回待机点。待机时同一个按钮变成「解除待机」，点一下她就恢复日常。读档后待机点保留。Under View or cancel order, choose the Tent and mark a spot anywhere on screen; you don't need to walk closer first. She walks there and waits, doing no chores; Guide orders and survival (escaping danger, eating, night light) still run, and she walks back afterwards. While she stands by, the same button reads End stand-by and returns her to her routine. The post survives a reload. |
| 跟随 / Follow | 在「查看或撤回指令」点火把，她就跟着你走（离你超过 6 格就跟上），不做家务。你在打的怪、或在打你的怪，她都会一起打：boss 优先，坚守阵地时站着打。打龙蝇的用法：先让她「做好战斗准备」（武器、护甲，再带一把排箫或一本睡前故事），跟随她去龙蝇刷新点，在你选好的安全位置（比如墙外、岩浆虫够不到的地方）对她施「待机」，再切「坚守阵地」。之后龙蝇冲你来时她留在待机点 12 格内帮你打；冲你的普攻她不用躲，只躲砸地火圈；龙蝇暴怒时她吹排箫或读书让它冷静。月后 boss（装甲熊獾、晶体巨鹿、晶体座狼）同样这样打，给她亮茄装备效果最好：靠近首领时她先穿好护甲，躲开它的范围招；晶体巨鹿平时她不进冷冻圈，你引完两次冰矛后它一着火就虚弱 6 秒，她身上有火魔杖或火把也会帮着点，虚弱时她上去输出。跟随时同一个按钮变成「停止跟随」；跟随和待机同一时间只开一种。Under View or cancel order, choose the Torch and she walks with you (catching up past 6), doing no chores. She joins in on whatever you are fighting or whatever fights you, a boss first; on Hold ground she stands and hits. For a Dragonfly: have her Prepare for combat (weapon, armor, plus a pan flute or Sleepytime Stories), let her follow you to its spawn, put her on Stand by at a safe spot you choose (outside the walls, out of the lavae's reach), and pick Hold ground. When it comes for you she helps from within 12 of the post, ignores swings aimed at you, dodges the pound rings, and calms it when it enrages. The moon-mutated bosses (armored bearger, crystal deerclops, crystal warg) work the same way, best with brightshade gear: near one she puts her armor on first and keeps out of its area attacks. She stays out of a crystal deerclops's freezing ring; once you have baited both ice lances it staggers for 6 s when set alight, she lights it too if she carries a fire staff or a torch, and she strikes while it is staggered. While she follows, the same button reads Stop following; follow and stand-by are one or the other. |
| 在地图上选目的地 / Pick a destination on the map | 在「查看或撤回指令」点指南针，打开地图后左键点目的地（拖动可平移，Esc 取消），距离不限。「走到指定地点」同样不再要求你先走近。目的地隔海、陆路走不到时，她自己带桨（家里取，或用一根木头做），用岸边够得着的船或放下背包、家里的船套件，上船起锚，朝对岸划船并修正漂移，靠岸后跳下走完剩下的路。Under View or cancel order, choose the compass, then left-click the destination on the map (drag to pan, Esc to cancel). Any distance works, and Move to point no longer makes you walk closer first. When the mark is across the sea with no land route, she brings an oar (from home, or made from a log), uses a boat she can hop onto or launches a boat kit from her pack or home, raises the anchor, rows toward the far shore correcting for drift, and hops off to walk the rest. |
| 交换控制权 / Swap control | 在「查看或撤回指令」点暗影秘典。你换到奶奶的身体里，站在她的位置，带着她身上和背包里的东西、她的生命、饥饿、理智、体温、潮湿和跟随者；机器人接管你当天的角色，留在你原来的位置，带着你的物品（保持原来的格子）、状态、配方知识、技能树、宠物和增益继续做家务、听指南指令。两边都会出现暗影仆从的召唤特效。指南始终留在你手上，物品栏满了就掉在你脚边。你已经做好但还没放下的建筑（比如配方栏里待放置的箱子）跟着你走，机器人不会多出一份；她自己做好没放的火坑等留在机器人那边。你正搬着的重物（搬家箱、雕像等）也留在你身上，她那边同一格的装备归机器人。同一个按钮变成「换回控制权」，只有发起交换的玩家能换回。交换期间不能让她下线或遣散她，她也不去洞穴。你在交换状态下下线或走进洞穴时，奶奶立刻回到机器人手里，你的角色和物品存在你的存档里，下次进入游戏会自动换回。鬼魂状态不能交换。Under View or cancel order, choose the Codex Umbra. You move into Wickerbottom's body where she stands, with her worn and carried items, health, hunger, sanity, temperature, wetness and followers. The robot takes over the character you're playing today at your spot, with your items in the same slots, your stats, known recipes, skill tree, pets and buffs, and keeps doing chores and following Guide orders. A shadow servant burst marks both spots. The Guide stays with you and drops at your feet if your inventory is full. Structures you've crafted but not placed yet (a chest waiting in the crafting menu) stay with you, and the robot gets no copy; ones she crafted and hasn't placed stay with the robot. Anything heavy you are hauling (a moving box, a statue) stays with you too, and her gear for that slot goes to the robot. The same button then reads Swap back, and only the player who swapped can use it. While swapped she can't be logged out or dismissed and doesn't go into the caves. Logging out or entering the caves while swapped gives Wickerbottom straight back to the robot; your character and items stay in your save, and you're switched back on your next join. Ghosts can't swap. |
| 维护区域 / Home spot | 在「查看或撤回指令」点家园标牌，再选地点（屏幕上任意位置）。标记周围一格地皮也算家：那里的箱子、作物、掉落物和家务都照常处理。紧挨着这一格的作物和农田也算在内。标记会一直保留：奶奶下线、被遣散后在附近重新召唤，或者读档，都不会丢。在已标记的范围里再标一次就取消。Under View or cancel order, choose the Home Sign and mark a spot anywhere on screen. One turf around the mark counts as home: its chests, crops, drops and chores are looked after like the rest of the base. The mark stays through her logging out, a dismissal and a new summon nearby, and a reload. Crops and farm turf right next to the marked turf count too. Marking inside it again clears it. |
| 收纳整理 / Collect and put away | 在「查看或撤回指令」点背包，再选地点。她捡起标记周围一格地皮里的物品：背包直接背上（已经背着一个时换上新的，再把旧包里的东西挪过来）；其他装备和衣物放到家里地上已有装备的旁边；其余物品放进家里的箱子，箱子放不下的也放到那堆装备旁边。不可替代的物品和已布置的陷阱留在原地。她不会再自己去捡地上的背包，要她背哪个就用这个指令指给她。Under View or cancel order, choose the Backpack and mark a spot. She picks up everything within one turf of the mark: a backpack is worn (with one already on, she swaps and moves her things into the new one); other equipment and clothing goes next to the gear already lying on the home ground; everything else goes into home chests, and what no chest can take goes next to that gear. Irreplaceable items and set traps stay where they are. She no longer picks up backpacks from the ground on her own; point at one with this order to have her wear it. |
| 避开区域 / Keep-out spot | 在「查看或撤回指令」点犬牙陷阱，再选地点。标记周围一格地皮以后不进去：寻路绕开，里面的活不做；她已经站在里面时只往外走。冰眼结晶器脚下的冰圈（会把体温压到 -2 度并让人困倦）自动按同样规则避开。持书人用「走到指定地点」或「待机」点进这些范围时照样过去。在已标记的范围里再标一次就取消。Under View or cancel order, choose the Tooth Trap and mark a spot. She stays out of one turf around the mark: routes go around it and work inside it is skipped; if she is already inside she only walks out. The freezing ring at an Ice Crystaleyezer's foot (it drops body temperature to -2 and makes her groggy) is kept out of the same way. A Move to point or Stand by mark inside one still takes her there. Marking inside it again clears it. |
| 到指定地点下线 / Log out at a spot | 点草席，再选地点。她走到标记处才下线，身上的物品掉在那里；途中可以用红叉撤回。Choose the Straw Roll and mark a spot. She walks there before logging out, so her belongings drop at that spot; the red X cancels it on the way. |

### 农务和采集 / Farming and gathering

| 指令 / Order | 玩家操作 / Player input |
|---|---|
| 施肥 / Fertilize | 选中心，半径四块地皮。下令时按标记处决定模式，状态里会写明：标在农田土上，或离标记最近的是农田作物，就是**农田**模式，她检查圈内作物下一生长阶段缺哪种养分，用家里能补上缺口的肥料；否则是**野外植株**模式，她用原版施肥动作救活圈内枯萎或贫瘠（采尽）的草、树苗、浆果丛、香蕉丛、石果丛、猴尾草等，只处理原版允许施肥的植株。肥料从背包或家里箱子取，先用腐烂物、臭蛋，再用便便、鸟粪、堆肥和便便桶，不动家里预留的数量，也不用催长剂。她先算出整片区域一共要多少份，一趟取够，再连续施完，不会每施一份就回家取一次。圈内没有需要施肥的植株，或有植株缺肥却没有可用肥料时，她会说明并结束指令。Mark a four-turf radius. The mark decides the mode when you issue the order, and the status names it. On farm soil, or when the nearest candidate is a farm crop, it is **Farm soil**: she supplies the nutrients the growing crops need for their next stage. Otherwise it is **Wild plants**: she uses the vanilla Fertilize action on withered or barren (picked-out) grass, saplings, berry, banana and stone fruit bushes, monkey tails and any other plant the game accepts. She takes fertilizer from her pack or home chests, cheapest first (rot, rotten eggs, then manure, guano, compost and the bucket-o-poop), never below the household reserve and never tree growth formula. She works out how much the whole area needs, carries it in one trip and fertilizes everything in a row instead of going home for each dose. She reports and ends the order when nothing in range needs fertilizer, or when plants need it and no fertilizer is available. |
| 照料、浇水、采收 / Tend, water, harvest | 选对应功能，再标出这一片作物的中心。Mark the center of the batch. |
| 播种 / Sow | 标出种植区即可。她先种自己背包里的种子（想种什么，就用物品面板把那种种子放进她的背包），不够再从家里取，按季节挑合适的作物。田种满或种子用完就结束，剩下的种子放回冰箱。Mark the plot. She plants the seeds in her own pack first (put the kind you want there through her inventory panel), then fetches seeds from home, best crop for the season first. The order ends when the plot is full or the seeds run out, and leftover seeds go back to the Ice Box. |
| 锄这片田 / Till this area | 选中地面，奶奶用锄头在圈内可耕的空处开穴。Mark an area to till empty planting spots on farm soil. |
| 砍这片树 / Chop trees here | 标记树群，奶奶用斧头砍圈内的树。Mark a stand of trees to chop within the circle. |
| 开采、挖掘 / Mine, dig | 选区域，默认半径四块地皮。镐子用于矿物和地上未开采的石果，铲子用于树桩、农田杂物和可移植的野生资源。奶奶会收取产物，并保留家园种植区。Mark an area for mining or digging. She collects the resulting drops and leaves established garden plants in place. |

### 补给、读书和照料 / Supplies, reading and care

| 指令 / Order | 玩家操作 / Player input |
|---|---|
| 补充荧光果 / Restock light bulbs | 输入要**新存进冰箱**的数量（1–999）。Enter the number of additional bulbs to deliver. |
| 去猪村换便便 / Make manure | 站到奶奶身旁，从物品栏或背包选一叠素食和交付数量。Choose the actual stack and quantity to hand over beside her. |
| 去草原捡便便 / Collect pasture manure | 她去草原或野牛群附近捡便便，带回家存进箱子。She gathers droppings near a wild herd or on the savanna and stores them at home. |
| 定点读书 / Read a book | 点书本，选一本，再选奶奶的站位。她用身上或书架里的书，留一次耐久，读完归架。都没有能读的书时，她先从家里的箱子和冰箱取材料做一本：需要时先做莎草纸或羽毛笔，走到对应的科技站制作；升级版的书先从书架取下最旧的那本原书。新书读完同样放上书架。材料或科技站不够时，她说明缺什么并等待，超过指令的耐心时限就放弃。Open the book icon, choose a cover, then mark where she should stand. She reads an available copy, keeps a charge in reserve and returns it to a bookcase. If no copy is ready, she first makes one from home chests and Ice Boxes: papyrus or a feather pencil first if needed, then the right station; an upgraded book takes the most worn base copy off the bookcase. The new copy is shelved after the read. If materials or a station are missing, she says what is short and waits until the order's patience runs out. |
| 战斗 / Combat | 轮盘上的长矛打开战斗菜单。「做好战斗准备」：她备齐武器和护具。「坚守阵地」「标准」「优先存活」是战斗姿态，点一下立即生效，当前姿态在菜单里标「（当前）」，也显示在「查看当前指令和进度」里，随存档保存。坚守阵地：遇敌就地迎战，开打前不因估算打不过而撤，血量低于两成才撤。标准：打得过就打，低于三成半撤。优先存活：能跑掉的战斗一律撤离，不硬吃小伤害（每口都躲），低于六成撤。「讨伐目标」：在屏幕上标记，她取标记 5 格内最近的敌对生物，换上最合适的护甲和武器，走过去先出手，之后按对决或群战的打法打到它死；讨伐目标时，不论姿态，血量低于三成才撤。不攻击玩家、同伴、驯化中的牛（有驯化度、在训、有人骑、有鞍或有牛铃）和受保护的猪；还没有打法的首领会被拒绝。野牛照打：牛群旁边开打前，她先把这头牛引到远离牛群的地方，免得一刀叫来整群。龙蝇暴怒时她吹排箫或读睡前故事让它睡着，它一睡就冷静下来；两样都没带就不跟暴怒的龙蝇硬拼。 The spear on the wheel opens the combat menu. **Prepare for combat** gets her weapon and armor ready. **Hold ground**, **Balanced** and **Survival first** are stances: one click applies it, the menu marks the current one, the order status shows it, and it is saved with the world. Hold ground: she fights where she is, does not back out of a fight the estimate calls lost, and leaves only below 20% health. Balanced: she fights what she can beat and leaves below 35%. Survival first: she leaves every fight she can outrun, takes no cheap bites, and leaves below 60%. **Hunt a target**: mark a spot on screen; she takes the nearest hostile creature within 5 of the mark, puts on the best armor and weapon for it, walks in and strikes first, then fights it to the end with the duel or group tactics. A hunted creature is fought down to 30% of her health whatever the stance. Players, companions, beefalo being tamed (any domestication, on a training plan, ridden, saddled or belled) and protected pigs are never targets, and a boss without a playbook is refused. Wild beefalo are fair game: beside a herd she first leads the angry one away so a hit does not call the rest. An enraged Dragonfly gets the pan flute or Sleepytime Stories: asleep, it calms down; without either she does not fight it enraged. |
| 照料皮弗娄牛 / Train a Beefalo | 选战牛、行牛、宠物牛或普通牛。选择会随家中这头牛存档，奶奶继续接其他指令，并在日常照料时按目标训练。Choose Ornery, Rider, Pudgy or Default. The preference is saved on the home animal and guides ongoing care while other orders remain available. |
| 做饭 / Cooking | 二级菜单有两项。「自定义食谱」打开食谱书：顶部书签选分类，左侧边选「奶奶的菜单」或「玩家的菜单」，点左页的菜加入右页清单。清单带序号，用每行的箭头往前排，用 × 移除，「保存」保存改过的菜单。「按玩家的菜单做饭」下令开工：她先留出自己两顿饭的食材，再把多余的食材按玩家的菜单轮流做，每轮每道菜各占一个空锅，排在前面的菜先拿有争议的食材，直到多余食材做不出单上的菜。每锅选总价最低、且不超过成品价值两倍的四样食材，一趟取齐（先取最旧的，同样新鲜时先用身上的，再取盐盒、冰箱），做好的菜放进冰箱。The submenu has two entries. Custom recipes opens the cookbook: browse with the top tabs, choose Her menu or Player’s menu on the left edge and select dishes to add them to the numbered list on the right. Each row has an arrow to move it up and a × to remove it; Save stores the menus that changed. Cook the player’s menu starts the order: she keeps back two of her own meals, then cooks the spare ingredients down the player’s menu in passes, one pot per dish per pass, higher dishes taking contested ingredients first, until the spare stock makes nothing more on the list. Each pot uses the cheapest four ingredients that make the dish and cost no more than twice its worth, gathered in one trip (oldest first, then her pack, the salt box and the ice box); dishes go to the ice box. |

<a id="cooking"></a>
## 食谱、配料和制作许可 / Recipes, ingredients and crafting permissions

打开食谱时默认编辑「玩家的菜单」，两份菜单都按保存时的顺序显示。「奶奶的菜单」带有她的头像，是她需要进食时按顺序吃或做的菜。切换左侧书签会保留当前食谱分类和两份清单，同一道菜可以加入两边。再点左页已勾选的菜，或点右页的 ×，即可移除；点菜名本身不会移除。「保存」只在有改动时可点；有未保存的改动时，右页底部会写明哪份没保存，点「合上」或书外的暗处会先提醒一次，按钮变成「放弃」，再点才放弃修改。另一位玩家同时改了奶奶的菜单时，保存会合并双方的增删并请你核对。清空奶奶的菜单并保存，即可恢复自由选餐：她挑能补上所缺属性的最便宜的菜。

The book opens on the Player’s menu; both menus show in their saved order. The portrait tab sets the meals Wickerbottom eats or cooks, in order, when she needs one. Switch lists without losing your filter or selections. A dish can belong to both lists. Select a checked dish on the left or its × on the right to remove it; selecting the name does nothing. Save is enabled only when something changed. With unsaved edits the right page names the unsaved list, and closing asks once: the button turns into Discard. If another player saved her menu meanwhile, both sets of additions and removals are merged for you to review. The bookmarks are All, Favorites, Hunger, Health and Sanity; the three stat bookmarks start at 60 hunger, 20 health and 15 sanity and sort by that stat. With a controller, A removes the focused row, Y moves it up and X opens its ingredients.

顶部书签依次为「全部」「收藏」「饱食」「回血」「理智」。三项回复分类分别从每份 60 饱食、20 生命、15 理智起算，按该项从高到低排列，可以重叠。点料理角上的星标即可收藏，收藏在本机按玩家保存，浏览时优先显示。

右页每道菜旁有锅形按钮，可以指定下锅食材（最多四样）。四样全指定时，界面预览这锅会做出什么，做不出所选菜就不能点「完成」，也不能切换清单或保存，直到换掉一样；只指定几样时，这几样必须下锅，其余由她用家里的食材补齐。家里缺指定食材时，指令状态会写明缺什么、差多少，补齐后接着做。The pot button beside each dish on the right pins up to four ingredients. With all four pinned, the picker previews the result and refuses a set that would not make the dish; switching lists and saving wait until it is fixed. With fewer, the pinned ones always go in and she fills the rest from home stock. If a pinned ingredient is short, the order status names it and the count, and she cooks once it arrives. Clearing her menu and saving lets her pick the cheapest dish that covers what she is short of.

The five top tabs filter recipes. The hunger, health and sanity categories begin at 60, 20 and 15 per serving and can overlap. Click the active filter again to see all recipes. Stars are saved per player on this device and sort favorite dishes first.

做饭和烤食物不用聊天审批。按玩家菜单做饭时，奶奶会遵守菜品顺序、指定配料和食材预留。她会在同一次开箱时取齐能带走的配料，先把这一轮能开的锅都开起来，再集中收菜、放进冰箱。

Cooking and roasting need no chat approval. When you order a meal, Granny follows the menu order, pinned ingredients and stock reserves. She takes the ingredients she can carry in one visit to each box and starts all the pots in the round before collecting the dishes together for the fridge.

奶奶制作物品或预制营火前会在聊天栏询问。同一分片的玩家在公共聊天里单独发一个数字，第一个有效回复生效。按成品分别记录，`1` 永久允许，`2` 只允许做一次，`3` 禁止。60 秒没人回复就放弃这次制作，等下一个游戏日或新指令再问。同一存档会保留永久允许和禁止的选择。

Granny asks in chat before crafting items or preparing a fire kit. The first public reply from a player on her shard counts. Send `1` to always allow that item, `2` to allow it once or `3` to block it. After 60 seconds without a reply she skips it until the next game day or a new order. Permanent choices are saved per product.

<a id="reading"></a>
## 定点读书 / Reading at a marked spot

定点读书时，奶奶会算上这本书实际消耗的理智，并留出原版恢复清醒所需的理智。理智不足时，她会在聊天栏告诉发令玩家当前值和所需值，结束这条指令，继续下一条。她不会为了读书先去开冰箱或盐盒。读完归架即可结束指令，作物生长效果在后台核对。

For a marked read, Granny accounts for the actual sanity cost and leaves enough sanity to stay above the game's recovery threshold. If she falls short, she tells the issuer her current and required sanity in chat and moves on to the next order. She skips food runs for reading. Once the book is back on the shelf, she checks delayed growth in the background.

<a id="farm"></a>
## 采收、浇水和远处的田 / Harvest, water and distant fields

熟了的作物只在相邻作物 90 秒内也会熟、且赶得及在烂掉之前时才等它们一起收；后种的或被友好果蝇落下的邻株不会拖住采收。指定采收时，她也按同样的规则等选区里的作物。每株巨大作物都先采、再锤开、捡完掉落物才继续。她饿的时候会先收自家熟了的作物，再出门觅食。家里已有的肥料和浇水、照料一样及时施，要去远处取肥料的才排到最后。作物种子留着补种，只有快饿死时才会吃。她会根据所在位置和工作路线的实测亮度使用照明，装备栏有空时也会拾取并穿上附近的背包，家里地上有格子更多的背包时会换上，再把旧背包里的东西挪过来。

A ripe crop waits for its neighbours only when they ripen within 90 seconds and before it would rot; a later sowing, or one the Friendly Fruit Fly left behind, doesn't hold the harvest. Marked harvests follow the same rule. She picks each giant, hammers it open and gathers its drops before picking the next. When hungry, she picks her own ripe crops before going out to forage. She spreads fertilizer already at home as promptly as watering and tending; fetching it from farther away comes last. She keeps crop seed for replanting and eats it only when starving. She checks light at her position and along work routes, and picks up a nearby backpack when its equipment slot is free. She swaps to a roomier backpack left on the ground at home and moves her things over from the old one.

以前走过的远处地点仍可用于农田、书架和温泉。日常采摘草、树枝和浆果以家附近 28 个地图单位为主，外圈移植的植株最多到 40 个单位。想让她照看更远的植株，可以用家园标牌明确标记。

Old travel destinations can still provide fields, shelves and springs. Routine grass, twig and berry harvesting stays within 28 world units of home, or 40 for transplanted rows. Use a home marker to include more distant plants.

如果温泉中心靠近亮茄，奶奶会检查另一侧的岸边。她只在能安全站稳、原版动作允许装水时取水，装满后带着水壶回田。没有安全路线时，她会等路况变化或另找水源。

If a Brightshade covers the center of a spring, she checks the opposite bank. She fills the can only with safe footing and an available native fill action, then takes it back to the field. If the route is unsafe she waits or looks for another source.

<a id="inventory"></a>
## 背包、照明和收纳 / Inventory, lighting and storage

想看她身上带了什么，走到她身边右键点她，会弹出和原版箱子一样的物品面板：中间是她的 15 格物品栏，左边是她正在用的武器、护甲和帽子（可以取下，或拿着同部位的装备点一下替换；背包取下时直接背到你身上），右边是她背着的背包。左键把物品拿到鼠标上，鼠标上有东西时左键放进、叠加或交换；按住 Shift 再左键，整组直接放进你的物品栏。走开或再右键她一次就会关上。有人打开物品栏时奶奶会停下，最后一位查看者关掉面板或离线后才继续。她的饥饿和生命照常变化。

To see what she carries, stand beside her and right-click her. A panel like a vanilla chest opens: her 15 inventory slots in the middle, the weapon, armor and hat she is using on the left (take them, or click with gear for that slot to swap it in; her backpack goes straight on your back), and her backpack on the right. Click to pick an item up onto your cursor; click with an item on your cursor to place, stack or swap it. Shift+click moves a stack straight into your own inventory. Walk away or right-click her again to close it. She stops while anyone is looking and resumes when the last viewer closes the panel or disconnects. Hunger and health still change normally.

天亮后，奶奶确认火光以外也足够亮就收起火把。只剩两格时她会优先整理，合并材料，把适合保鲜的食材放进盐盒或冰箱，把闲置的书放回书架。荧光果指令会先腾位置，按实际放进冰箱的数量算进度。

Once the ground beyond her torch is bright enough after dawn, she puts it away. With two slots left she prioritizes sorting, merging materials, preserving food in the salt box or fridge, and shelving idle books. For a bulb order she makes room first and counts only bulbs delivered to the fridge.

用指南标记收纳范围后，奶奶会复查标记区，背包满了就分趟搬。可堆叠物品优先放入已有同物品最大一堆、还能装得下的箱子。食材继续优先保鲜。单件装备先找地上同名的物品，再找同类堆。提灯会关着放进箱子，没地方放就留在包里。

For a Guide collection order, she checks the area again and makes extra trips as needed. Stackable items go to the available chest with the largest matching stack. Food still gets cold storage priority. For individual pieces of equipment, she looks for an identical item on the ground first, then a pile of the same type. Lanterns stay off in a chest or in her pack.

<a id="dismiss"></a>
## 遣散和重新召唤 / Dismissal and resummoning

**遣散奶奶**时，走到她身旁，左键从物品栏拿起指南到鼠标上，按住强制攻击键（默认 Ctrl），右键点击奶奶。手柄玩家在物品栏选中指南，对身旁的奶奶使用物品。手里的工具或光源可以继续使用。奶奶会消散，物品和装备落在原地，掉落的背包保留里面的物资。之后可以用另一张纸重新召唤。

To dismiss her, stand near Wickerbottom, left-click the Guide in your inventory to pick it up on the cursor, then hold Force Attack (Ctrl by default) and right-click her. On controller, select the Guide in your inventory and use it on her. Your equipped item stays in hand. She disappears in shadow and drops her inventory and equipment. A dropped backpack keeps its contents. Use another sheet to summon her again.

如果奶奶意外消失，负责保存她的分片确认角色和存档记录都已丢失后，可以在地面或洞穴再用一张维克巴顿奇点。奶奶变成幽灵、正常下线或正在穿越洞穴入口时，原角色继续占用召唤名额。如果她最后在洞穴，需等洞穴重新连接并确认。

If Wickerbottom disappears, use a new Singularity on the surface or in the caves once her owning shard confirms that both the character and her saved record are gone. A ghost, an offline character with a saved record, or a character in transit still occupies the slot. If the caves last owned her, they must reconnect to confirm the loss.

遣散后重新召唤的奶奶会从头查看周围的工作，旧指令已清空。重新读档或让同一位奶奶再次上线，会保留家园原点、指令和已确认的进度。

A new resident starts with an empty queue and checks what needs doing nearby. Reloading the world or logging the same resident back in preserves her home, orders and confirmed progress.
