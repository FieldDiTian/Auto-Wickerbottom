# 她会做什么 / How She Behaves

[文档目录 / Docs](README.md) · [安装与召唤 / Quick start](../README.md) · [轮盘和所有指令 / Guide controls](GUIDE.md) · [决策规则 / Architecture](ARCHITECTURE.md) · [测试 / Tests](../playtest/README.md)

[召唤 / Summon](#summoning) · [书架与农田 / Books and crops](#crops) · [装备 / Gear](#gear) · [避险 / Safety](#safety) · [外出 / Trips](#trips) · [家务 / Chores](#chores) · [验证范围 / Scope](#scope)

<a id="summoning"></a>
## 召唤与家园 / Summoning and home

把奇点丢在地上、添进石头火堆、投入龙鳞火炉焚烧，或拿它右键装饰建筑，都可以召唤奶奶。地表和洞穴合计最多一名机器人。在地上召唤时，纸会逐渐烧黑、缩小，约 3.4 秒后燃尽。奶奶随后用麦斯威尔暗影仆从的动画和音效现身。已有奶奶时，丢在地上的纸可以捡回来。主动投入火中的纸会照常烧掉。

Drop the Singularity, feed it to a fire pit, incinerate it in a scaled furnace, or adorn a structure with it to summon Wickerbottom. The surface and caves share one bot. A dropped sheet chars and shrinks over 3.4 seconds. Wickerbottom then appears with Maxwell’s shadow-servant animation and sound. If she already exists, you can pick the dropped sheet back up. Fire still consumes any paper you burn.

奇点的释放位置决定家园原点。配方和第一次召唤见[快速入门](../README.md#summon)。[指令手册](GUIDE.md)按轮盘菜单列出操作、完成条件和撤回方式。

The Singularity’s release point sets the home origin. See [Quick start](../README.md#summon) for recipes and the [Guide](GUIDE.md) for orders and cancellation.

在没有基地的空地上召唤（20 格内少于两件火坑、科学机器、锅、箱子之类的基地建筑）时，她像玩家一样开局：先探图几天，黄昏在哪里就在哪里扎营，记下各处的食物、材料、石头和危险；然后选一处食物和石头都近、危险远的地方搬过去，自己建火坑、科学机器、木箱、烹饪锅和晾肉架，每件建筑都先请求许可。路上会先捡燧石、树枝和草，做出斧头和镐子。在玩家家里召唤时不会这样做。

Released on open ground (fewer than two base structures within 20 units), she opens the game like a player. She scouts for a few days and camps wherever dusk finds her, noting food, materials, stone and dangers. Then she moves to a site with food and stone close and danger far, and builds a fire pit, science machine, chest, crock pot and drying rack, asking permission for each. On the way she picks up flint, twigs and grass for an axe and a pickaxe. A summon into a player's base does none of this.

<a id="crops"></a>
## 书架和农田收获 / Bookshelf and harvest

玩家在基地书架上放书。站在奶奶两块地皮内的玩家借用她的制书本领，不需要任何科技站就能制作全部魔法书和书架；走出两块半地皮后收回。已经付过材料、还没放下的书架会保留放置权限，走远也能放；玩家变成鬼魂时材料退回原地。Players within two turf tiles of her borrow her bookcraft and can craft every spellbook and the Bookcase without any station, until they move beyond two and a half tiles. A Bookcase already paid for stays placeable after walking away; if the player becomes a ghost, the materials drop back at their feet. 老奶奶根据资源缺口选书，读后归架恢复耐久。理智吃紧时可以吃回理智料理、采绿蘑菇烤熟或戴高礼帽。照明和防雨优先占用装备栏。种田先种满：每批仍是一到两种作物，种子够时能种的位置都种上，剩下的空位先用普通种子补，再用家里其他种子补（补位作物不算入一到两种的搭配）；作物生长期间空出来的位置，离开田地前也会补种。新建的隔离测试家园在科技区备有三本种植用书。

Wickerbottom borrows player-supplied books and returns them to recharge. She crafts needed items from carried and shared supplies. Farm planning covers one or two crops per batch and fills every free position first: the plan that plants the most sites wins, random seeds and then any other seed in stock take what the crop mix leaves (filler does not count toward the mix), a giant plan never leaves a site bare, and positions that open while a batch grows are replanted before she leaves the bed. Harvested produce goes to salt storage and seeds to the fridge. Available dragonfruit and cracked stone fruit supply dragonpies for the shared fridge.

运行 `python3 -B playtest/harvest_library_world.py` 可在一个隔离世界里观察读书归架、自然回耐久、收火龙果、开石果、做派、分类入库、采烤绿蘑菇，以及取蜘蛛丝制作高礼帽。The fixture supplies the book, whole stone fruit and equipment. Wickerbottom carries out each chore through the normal scheduler. 同局记录 / Server log

原版专服同局记录了五株植物受《应用造林学》影响、书架给原书回耐久，以及一份火龙果派入冰箱。烤绿蘑菇恢复了 15 点理智，她随后取了六个蜘蛛丝制作并戴上高礼帽。A separate offline regression uses the installed crock pot recipes to cook taffy when a planned reading needs more sanity. [回理智料理 / Sanity cooking test](../playtest/unit/sanity_crockpot.lua)

《应用造林学》按原版半径 30 选站位。隔离服里只缺一根树枝，奶奶移到树苗和草丛之间，一次催熟了 1 株树苗和 5 丛草。All six plants advanced after one reading, including the grass already stocked at home. Run `python3 -B playtest/harvest_library_world.py --silviculture` to reproduce the test. 原版专服记录 / Server log

造林读书和砍树后会清理落木、挖树桩，再捡起挖出的木头。隔离专服记录了同一局的读书、还书、伐木、铲桩和拾取。死亡后她回到火堆旁停留，直到附近出现可作祟的试金石。The same run recorded 19 logs in her pack, a stationary ghost beside the hearth, and a native Touch Stone revival. 实测记录 / Server log

<a id="gear"></a>
## 装备与战斗 / Equipment and combat

队友可以直接把装备递给奶奶。随身已有可用的武器和护甲时，备战直接完成。She skips preparation when she already carries a usable weapon and armor. 备战时，她先用身上和背包里的合用装备，再看附近可安全拾取的闲置装备、家里未预留的备品，最后才制作。走去捡装备、取箱或准备制作时收到替代品，她会重新选择。夜里换装会留住必需的照明。In two private-server trials, Wilson gave her a spear. Even when she had already started walking to pick up a tentacle spike, she equipped the gifted spear and left the spike on the ground. 原版赠装记录 / Equipment handoff log

池塘有青蛙或蚊子时，她先找安全岸边和及时可用的其他水源。确实要清场时，她会观察敌人的攻击动作，闪避后用手里的武器反击。原版专服里，一只青蛙打断取水，她用长矛三击将其击杀，回到同一个池塘打水，再浇原来的地块。She resumed the interrupted irrigation job and had 39 of 40 uses left after watering. 取水与浇地记录 / Irrigation log

单挑时她按每种怪物的实测节奏打：看攻击前摇闪避，走不及时换步行手杖，在后摇里出手；麋鹿鹅缴械前先收起武器。两只以上同时上来时由群战逻辑接手：同时躲开几个前摇，只在每个前摇都还来得及出一刀再走开时才出手，先打最快能打死的；血量降至 20% 时撤退。青蛙雨里不打青蛙（打一只会叫来五只），绕开走，被打掉的东西雨后捡回。付过饵的疯猪继续按刷粪任务的节奏处理。In a duel she follows each creature's measured rhythm: she steps out of the windup, takes the Walking Cane when walking would be too slow, and strikes in the recovery; she puts her weapon away before a Moose/Goose disarm. Two or more at once go to the group logic: it clears several windups at once, swings only when every windup still leaves time for the swing and the step out, and goes for whatever dies fastest. She withdraws at 20% health. In a frog rain she does not fight the frogs (one hit calls five more); she walks around them and picks up what they knocked loose afterwards. Private-server trials (spear, log suit, football helmet, cane): three hounds killed in 17–21 s for about 21 health; six spiders in 10 s; five killer bees in 8 s; twelve forced frog rains of 12–35 frogs with no damage taken. Details: docs/COMBAT_DESIGN.md.

在项目目录运行 `python3 playtest/gear_stow_world.py --gift` 可复现队友赠装，`python3 playtest/combat_world.py` 可复现遭遇战，`python3 playtest/combat_duel_world.py --cases hound --count 3` 可复现群战（`--fixture frog_rain.lua` 青蛙雨，`--fixture hunt.lua` 讨伐，`--fixture combat_policy.lua` 验证清场），`python3 playtest/pond_night_world.py --case clear` 可复现打蛙后恢复浇水。Each command starts its own disposable offline server.

### 随身装备 / What she carries

奶奶自己记一本用具账：每完成一步原版动作，就把这一步用到的物品（动作里的物品，或干活时手上的工具）记为"正在用"。同一件东西在几次不同的家务里都用过，就算常用品，留在身上；两天不用会慢慢淡出。其余工具和衣帽在整理时送回家，工具放进已有工具的箱子，衣帽放进已有衣帽的箱子，收成优先放进已有同种物品的箱子。武器和全身护甲始终留一件。离家在外时她不往回送。

身上戴着的东西只在当下有用时才留着：沙暴或月亮风暴里戴护目镜，冷时穿保暖衣物，热时戴降温帽或在雨里撑伞，理智偏低时戴加理智的帽子。白天收起提灯和矿工帽。别的帽子和衣服一律摘下放回背包。家里金块超过 40 个且能制作时，斧头、镐、铲子、锄头和草叉都改做金制的。挑工具时，在随身的工具中优先用亮茄、铥矿这一档，其次金制，最后燧石。

可以用针线包补的衣物、雨伞、眼球伞和暖石，耐久低于 3% 时她会立即卸下，补好前不再穿戴或加热。不能缝补的装备和工具照常用到坏，再做一件。

她下线后，跟她有关的计算和扫描全部停止，只保留让她能重新上线的跨分片通信；上线后一切照常。While she is offline nothing of hers is computed or scanned; only the shard messages that let her come back online keep running.

She keeps a ledger of the tools and gear each finished step used. Items used across several chores stay in her pack; the rest go home to a chest holding the same kind. Worn items stay on only while they help right now. Basic tools are made in gold when home holds more than 40 nuggets, and the best tool she carries is used first. Sewable clothing, umbrellas and thermal stones below 3% come off and stay off until mended.

### 缝补与赶路 / Repairs and travel

奶奶会检查穿戴物、物品栏和背包里的衣物与暖石。默认在穿或应季衣物剩 30% 耐久时安排缝补，非当季备用衣物剩 15% 时安排，暖石按原版耐用次数提前两次安排。暖石冷热由温度组件决定，缝补看它的耐久。她先用随身针线包或胶带，再找附近闲置工具或基地库存。缺工具时，按当前原版配方和现有材料制作。She records a repair after the item's durability rises and the sewing tool spends one use.

空手或当前手持物可以收起时，她默认用步行手杖。需要手持照明、撑伞、战斗或用工具时让出手位。隔离服中，她持杖以原版 1.25 倍移速赶路，换斧连续砍十下放倒桦树，又换回同一根杖返程。同一局也完成了暖石、雨伞、眼球伞和松软背心的四次修补。Run `python3 playtest/repair_cane_world.py` to exercise native sewing, cane travel and switching to and from an axe in one private world. 原版动作与存档记录 / Server and save evidence

<a id="safety"></a>
## 袭击、天气与日常照料 / Raids, weather and care

| 情况 / Situation | 她会怎么做 / Behaviour |
|---|---|
| 首领靠近基地 | 听到巨鹿或熊獾的本地预警就中断家务。撤离时考虑附近建筑、队友、牛群和地陷。她会在外面等到巨兽和返程路线都安全。Local warnings and nearby destructive giants interrupt chores. She moves away from camp and checks the route before returning. |
| 夜里饿了 | 先吃随身口粮。需要从冰箱取食时检查整段路的光照，有随身灯就先装备。专用服零客户端时，附近点燃的石头火堆也能用原版火光照亮她。She checks the route from the fire to the food store. A separate zero-client trial recorded 101 consecutive lit samples at a burning firepit. 隔离服记录 / Evidence |
| 作物缺水 | 优先用池塘给水壶打水。草地池塘通常在黄昏或夜间更安全，沼泽池塘通常在白天更安全。她会比较两种池塘的实际刷怪时间、两岸路线、往返照明和作物本阶段剩余时间。可以换塘、换岸、稍等，或在来不及时用队伍预留之外的冰。打水后检查壶里水量，浇地后检查实际湿度。She compares the round trip with the crop’s deadline and verifies both the refill and the watering. |
| 路上遇到蛙蚊 | 任何时段、做任何家务时，青蛙或蚊子靠近都能触发撤离。她会找能通行、有足够照明、能和近身动物都拉开距离的路。蚊子能飞过围栏。脱险后重新查看农田，跳过队友已经处理的作物。She avoids live frogs and mosquitoes on any errand and resumes from the field’s actual state. |
| 夏季与冬季 | 出门前按往返时间、气温、衣物剩余耐久和暖石状态估算体温。需要时换装、冷藏暖石或去可用的冷热源旁调温，再评估行程。在外面冻着时，20 秒跑得到的地方有龙鳞火炉就走回火炉取暖，不再花木头和草就地生营火；巨鹿或熊獾袭击期间她要远离基地，这时才在外面生火。She budgets insulation for the round trip and rechecks conditions before departure. When she gets cold away from camp and a Scaled Furnace is within a 20-second run, she walks back to it instead of building a campfire; during a Deerclops or Bearger raid she stays away from camp and lights a fire where she is. |
| 家牛驯化 | 饥饿时喂蒸树枝，原版当天还能获得刷毛收益时用牛刷。牛有食物消化时已经在涨驯化度。符合骑乘条件时也可短骑，收回自己打开的门。完全驯服后停止照料。Steamed Twigs, brushing and short rides use the native beefalo components. A salt lick helps preserve progress. |

服务器日志中的 `INCIDENT` 记录原版提供的死亡原因和伤害来源，也记录观察到的家园建筑被破坏或烧毁。最近 32 条随世界存档保存。The last 32 incident records are saved with the world.

在本地 0.4.0 中，健康的奶奶遇到远处的普通追兵，会把它的位置计入路线成本，继续做你交代的事。对方逼近、开始出招或刚刚打中她时，奶奶会暂停普通指令，交给战斗系统处理。被青蛙围住时，她会找能脱身的空隙。遇到多名追兵时，她会先检查岸边有没有路能继续走。脱险后，采荧光果或换肥的指令还在，却没有正在进行的行程时，她会先回营地准备。

In the local 0.4.0 build, a healthy Wickerbottom factors ordinary distant pursuers into route cost and keeps working. Combat takes over when a pursuer closes in, starts its attack or hits her. She looks for a gap between frogs and checks for a way past the shore when several enemies chase her. After escaping, she heads back to camp to prepare if a bulb or manure order is pending and no trip is underway.

<a id="trips"></a>
## 荧光果、换肥和石果 / Light Bulbs, manure and stone fruit

**采荧光果 / Light Bulbs**　出发前，她会检查到黄昏还剩多久、返程的灯够不够用、路上有没有吃的。洞口隔着水湾时会找陆路绕行。回到地表后，白天光照足够就收起灯具。

Before setting out, she checks daylight until dusk, light for the return and food for the trip. She looks for a land route around bays and stows her lamp when daylight is sufficient.

**换肥 / Manure**　她在家园原点周围 120 个世界单位内找离家最近、可用的活跃猪人。家门口的猪人也能选。生命低于原始上限的 75% 时，她会先找药。如果复活惩罚让生命上限低于这条线，指南会提示需要强心针。附近的猪人都在休眠时，指南会显示等待原因。

She looks for the nearest eligible active pig within 120 world units of home. She seeks treatment before a manure order if her health is below 75% of her base maximum. The Guide explains when a resurrection penalty calls for a Booster Shot or when all nearby pigs are inactive.

以下是自主家务的备货规则。持书人指定的荧光果数量按新增入库量计算，换肥指令按玩家交付的素食执行。

The table describes automatic restocking. Guide orders count newly stored bulbs and use the food handed over for manure.

| 家务 / Chore | 决策与原版动作 / Behaviour |
|---|---|
| 去洞穴补灯果 | 家里有冰箱时，背包加基地的默认目标是 80 枚。缺一组才专程出发。空库且背包、冰箱和灯具都能支持两组时采 80 枚；缺一组或只装得下一组时采 40 枚。她先备口粮和返程照明，经原版洞口进出，回家把照明备用以外的果子存进冰箱。遇险、可采的花不足或返程补给吃紧时提前带回已有收获。The default stock target is 80 bulbs. A dedicated trip aims for 40 or 80. Set the stock target on the surface server with `TheWorld.components.wicker_hearth:SetTarget("lightbulb", n)`. |
| 同一分片有大片荧光花 | 如果在地表发现成片的成熟荧光花，她可直接在当地连续采一至两组，再回家冷藏。途中吃饭或避险后重新查看哪些花还能采。她只把自己采下并实际进包的数量记作收获。She can fill the same order from an observed flower patch on the surface. [离线回归 / Regression](../playtest/unit/light_fuel.lua) |
| 找猪人换肥 | 专程带四块怪物肉和 40 或 80 份廉价素饵。可混用花瓣、临坏的荧光果和石果肉；取料时扣除照明、口粮和队伍预留，按离开冷藏后的保鲜期选料。凑不够 40 份就先做别的。她把猪引到空地，投足这批饵后再给会触发变身的最后一块肉。疯猪开始吃饵产粪后，利用进食空当打一击、退开，等下一次机会。地上还有本趟可吃的饵时，留住最后一击。安全击杀后回收粪肥和实际战利品。A normal werepig drops two regular meat and one pigskin. Wickerbottom takes the meat to cold storage and the skin to the household stores. |
| 开石果和盐盒备货 | 默认盐盒目标为 40 份可用果肉，剩 20 份或更少时开一批：一次开家里现有整果（扣除别处预留的）的一半，最多 40 个，再加上已经预留给做饭填充和疯猪换便便的果肉数。这批开完才停，盐盒没空位时提前收尾。连续用镐开、捡起果肉，攒够一组再送盐盒。开果、捡果肉、摘熟石果丛和入盐盒算同一项家务：一颗开完不会被其他日常活儿插队，整批做完才换事；遇险或饿了先处理，脱险后接着开。整果用完而这批还缺时，顺手摘家里熟了的石果丛再开。若盐盒已有库存，按剩余缺口和可用空位合并为一趟。果肉、石头和芽各自记账。新果肉优先保留给厨房，赶得及用的临坏果肉可作猪饵。A batch opens half of the whole fruit at home, at most 40 plus the flesh already set aside for meals and werepig trades, and stops early only when the salt boxes are full. Opening, collecting, picking ripe home bushes and salting form one chore that only danger or a personal need interrupts. Set the salt-box target on the server with `TheWorld.components.wicker_hearth:SetTarget("rock_avocado_fruit_ripe", n)`. |

洞穴往返需要地表和洞穴同时启用本模组，并有连通的原版入口。离开分片时把角色、装备、背包和行程写入存档，再通过游戏的分片事务队列交给另一端。到达端写完存档才确认收件。普通玩家仍由原版处理跨服。Both shards share one travelling character record. The surface and cave processes assign their own local entity IDs.

双击「启动测试」会一起启动地表和洞穴。用 `./启动测试.command --from-save 旧测试目录` 会从已有隔离存档复制新世界。旧单分片存档会接入新洞穴，已有双分片的存档会保留原洞穴。玩家下单后，奶奶可以利用发令人地图上已探索到的洞口。如需等待，可以在指南的指令状态里看到原因。The interactive launcher connects both shards and can copy a previous test save. The Guide reports when cave access, fridge space, travel supplies or daylight are holding up a bulb delivery.

运行 `python3 playtest/bulb_shards_world.py --order` 会从空库存下单 40 枚，记录实际采摘、折返和冰箱中新增的一组。隔离双分片专服实测采了 42 枚，40 枚入冰箱，2 枚随身留作灯具燃料。The native test uses a stocked expedition kit and a ripe cave flower patch. 玩家指令实测 / Order receipts

在项目目录运行 `python3 playtest/bulb_shards_world.py` 可一键启动隔离双分片。脚本覆盖空库出发及队友取走一组后的补货，从原版采摘事件记录入包数量，并读取返程后冰箱里的实际库存。It also checks that only one shard owns the character and the same marked inventory item and pickaxe survive each crossing. [双分片场景 / Test harness](../playtest/bulb_shards_world.py)

隔离专服实测中，她从零采了 80 枚，回家后冰箱两格分别为 40 和 38，随身留 2。另一趟从家中冷藏 38、随身 2 出发，实采 40 枚。洞穴岩沿也有单独记录：原版寻路从岩沿找不到起点时，她自行走回脚下有地块的位置。These results come from native server-side harvest, movement and inventory records with no client connected. 整组采集与入库记录 / Batch results

<a id="chores"></a>
## 家务与喂牛 / Housework and feeding

### 任务顺序与中断 / Priorities and interruptions

- 一次做完一件事：开始一件事后的 60 秒里，这件事在每一步之间都优先，采摘、存放、施肥、为下一趟打包都等它做完；60 秒后，很长的农活之间才会让成熟作物和新鲜收成插进来，免得烂掉。走在路上时，只有饥饿、受伤、理智、天黑缺光、寒热、风暴戴护目镜和更高优先级的危险能打断她；存放收成、施肥、给田里补步骤、为下一趟打包食物或木头，都等当前这一步做完再说。修补衣物的计划在离家 28–40 格之间不再来回切换。One job at a time: for 60 seconds after she takes up a task it keeps its turn at every step, and picking, storing, fertilizing and packing wait; after that, a long field round lets ripe crops and the fresh harvest in between steps. On the way to a task only hunger, injury, sanity, missing light, heat or cold, storm goggles and higher dangers cut in. Storing, fertilizing, field steps and packing for the next trip wait for the current step. The repair plan keeps its choice between 28 and 40 units from home.
- 等待中或失败后延期的家务不再占住她：其他活照常进行，到重试时间再回来。A chore that is waiting or deferred after a failure no longer holds her; other work goes on until its retry is due.
- 一次干完原则（贪心）：任何家务做完一步后，同类活的下一个目标在附近（约 16 格内）就接着做，做完附近的再去别处；在家做完一件事时，同等优先级的其他家务先做完再出门。生存需求、危险和持书人的指令仍然优先。One-trip rule (greedy): after any chore finishes a step, the same kind of work within about 16 units comes next, before she walks off to something else. Back home after a finished step, other home chores of the same priority are done before she leaves. Survival needs, danger and the Guide's orders still come first.
- 「走到指定地点」优先于一切生存和避险反应：途中着火、天黑、过冷过热或被追都不会暂停，到达后再处理。Move to point outranks every survival and danger response: fire, darkness, cold, heat or a chase no longer pause the walk; she deals with them on arrival.

### 箱子、背包与装备 / Storage and gear

- 开一次箱子把该放进这个箱子的东西都放进去；拿配方材料时，同一个箱子里的其他材料也一起拿（缝纫包的蛛丝、狗牙）。原计划要放的东西临时被留下时，这次开箱照样放其他东西，不会白开。随身口粮按背包里的实际情况算，离家远近、时间、饥饿都不会让它变来变去，所以不会再出现走到盐盒前又不放的情况。One opening puts away everything that belongs in that store, and a recipe fetch takes the other ingredients from the same chest. If the planned item is now kept, the visit still stores the rest. Carried rations come from one steady calculation, so she no longer opens the salt box and leaves.
- 整理背包：一堆东西里超出留用量的部分也会放回（留 4 根树枝、4 份草做火把，其余放回），多余的装备只留一件。种子只在种地时随身。背包里有 3 格以上可整理，或空格不到 3 格时，整理排在日常农活前面。食物仍按盐盒 > 冰箱存放。Tidying puts away the part of a stack beyond what she keeps, and spare copies of gear. Seeds stay on her only during a farm chore. A cluttered pack is tidied before routine work. Food still goes to the salt box before the ice box.
- 背包：家附近 36 格、外出时身边 24 格内的背包会去穿上；身体栏被保暖或防雨衣物占着时不换。捡起来进了口袋的背包下一步会穿上。Backpacks within 36 units of home, or 24 around her, are worn unless the body slot holds needed warmth or rain cover. A pack picked up into a pocket is put on next.
- 新增低优先级杂物整理：家里地上的草、树枝、芦苇、木头、石头、燧石会被捡起来放回箱子。New lowest-priority chore: loose grass, twigs, reeds, logs, rocks and flint on the home ground go back into the chests.
- 她不会自己穿戴或使用任何护符（包括魔光护符），护符只由玩家决定。She never puts on or uses any amulet herself, the magiluminescence included; amulets are the player's call.
- 右键她打开的面板里，手持、身体、头部三格也能取下（Shift 直接放进你的物品栏），把对应部位的装备拿在鼠标上点一下即可替换。背包不能拿在鼠标上，取下时直接背到你身上，你原来的背包掉在脚边。In her inventory panel the hand, body and head slots can be taken (Shift-click sends to your inventory), and clicking with gear for that slot swaps it in. A backpack can't go on the cursor, so taking hers puts it on your back and your own backpack drops at your feet.
- 地上（家里 36 格内）有格子更多的背包时她会换上，再把旧背包里的东西挪过来。She swaps to a roomier backpack left on the ground at home and moves her things from the old one.

### 耕种、补水与采收 / Crops, water and harvest

- 采收：熟了的作物只在相邻作物 90 秒内也会熟、且赶在它烂掉之前时才等；后种的、被友好果蝇或夜里落下的邻株不再拖住整片采收。家门外 40 格内的香蕉丛和石果丛会主动采收；这些果丛和家里的浆果丛枯萎后，她会取肥料施肥。Ripe crops wait only for neighbours that ripen within 90 seconds and before the crop would rot; a neighbour sown later, or left behind by the Friendly Fruit Fly or the dark, no longer holds the harvest. Banana and stone fruit bushes up to 40 units from home are picked on her own, and barren bushes there and at home get fertilizer.
- 浇水壶没水时，能走到的池塘总是优先：一趟就把壶打满。冰只在冬天用（池塘结冰或岸边不安全时），而且一次取够、连续加到壶满或备用冰用完再去浇，不再一块冰跑一趟。When the watering can is empty, a reachable pond always comes first and fills it in one trip. Ice is used only in winter (frozen or unsafe ponds), fetched in one go and poured in until the can is full or the spare ice runs out, instead of one trip per piece.
- 当前这块田卡住（等水、等雨、等材料或队友占着作物）时，她不再干等：家里其他地方熟了的作物照收，其他家务照做，等条件恢复再回到这块田。While the current field is blocked (waiting for water, rain, supplies, or a teammate holding a plant) she no longer stands by: ripe crops elsewhere at home get picked and other chores go on, and she returns to the field when it can continue.
- 家里熟了的草、树苗、香蕉丛、石果丛和浆果丛，不管库存多少都会去收（只要家里箱子还放得下）；它们在田间日常步骤之间进行，只有田里马上到期的生长阶段先做，做饭等用到食物的家务不会被打断。收完后枯萎或贫瘠的植株同样插在田间步骤之间施肥。Ripe grass, saplings and banana, stone fruit and berry bushes at home are picked whatever the stock, as long as a home chest has room. This happens between routine field steps; only a growth stage about to pass on the field goes first, and cooking or other food chores are never interrupted. Plants left barren or withered after picking get fertilizer the same way.
- 一轮采收（田里和家里）结束后，收成在田间步骤之间带回家：新鲜食物进盐盒或冰箱，其他先叠到同种物品的现有堆上，再放进装同种物品最多、其次同类物品最多的箱子。带去播种的种子不算收成。普通箱子里放着的生食材也会更早转进盐盒或冰箱。After a picking round (field and home) the harvest goes home between field steps: fresh food into the salt box or fridge, everything else onto an existing stack of the same item first, then into the chest holding the most of that item, then the most of its category. Seeds carried for sowing are not part of the harvest. Raw food left in ordinary chests is moved to cold storage sooner.
- 采收一口气做完：背包满了只要还能叠同种作物就接着收，下一株挑最近的；装不下新作物时先把收成卸回家，种子和工具留在身上。Picking clears a patch in one sweep: a full pack keeps picking while the crop still stacks, nearest plant next. When nothing more fits she unloads the harvest itself, never her sowing seeds or tools.
- 采收前顺手带上肥料或腐烂物；植株一枯萎或变贫瘠就当场施肥，再把收成带回家，肥料不会被当成收成放回去。Before picking she brings fertilizer for plants this round leaves barren, feeds them on the spot, then carries the harvest home. The fertilizer stays with her until they are fed.
- 冬天可以在温泉（月岛温泉、珍珠搬家后的温泉）给水壶灌水。家附近 48 格内有温泉，或玩家把温泉加为工作地块，冬天才继续浇水；否则冬天放弃浇水。工作地块里的温泉不论多远都算，只要能走过去；她按真实路线长度规划来回，只能坐船到的温泉不用。In winter she fills the watering can at hot springs (Lunar Island springs and Pearl's spring after she moves). Winter watering goes on only when a spring lies within 48 units of home or inside a work plot the player added; otherwise she skips watering in winter. A spring in a work plot counts at any distance she can walk, planned with the real route length; springs reachable only by boat are not used.
- 家里有友好果蝇时，她不再照料作物，只浇水、施肥、播种、耕地和收获。With a Friendly Fruit Fly at home she leaves tending to it and only waters, fertilizes, sows, tills and harvests.
- 播种一趟取够所有空田要用的种子；施肥按整片区域的缺量一趟取够。Sowing takes the seeds for every empty bed in one trip; fertilizing carries what the whole area needs in one trip.

### 天气、光源与基地 / Weather, light and camp

- 沙尘暴和月亮风暴：身上有护目镜类头盔（沙漠护目镜、星象护目镜、亮茄头盔等带 goggles 标签的）就立刻戴上，风暴期间不摘；在家附近会去箱子里拿，或者在能做时做一副。Sandstorms and moon storms: she puts on any goggles she carries at once and keeps them on, fetches them from home stores nearby, or crafts a pair when she can.
- 她不再自己建永久建筑：家附近没有火坑时不再建石头火坑或吸热火坑，夏天不再建雪球发射器（已有的照样加燃料、打开）；配方栏里预先做好的建筑只会放营火和吸热营火。She no longer builds permanent structures on her own: no stone or endothermic fire pit when home has none, and no Flingomatic in summer (she still fuels and switches on existing ones). Of pre-crafted structures waiting in the crafting menu, she only places campfires and endothermic fires.
- 家里有龙鳞火炉时，冬天取暖走去火炉，不再另生营火（巨兽来袭撤离时除外）。With a Scaled Furnace at home she warms up there instead of building a campfire, except when fleeing a raid.
- 月圆夜的虚影无害，她不再躲避。Full-moon gestalts are harmless and she no longer flees them.
- 唤星法杖的矮星不会召唤在家园范围内，周围 8 格内也不能有可燃物或建筑。She never calls a dwarf star inside the base, nor within 8 units of anything flammable or a structure.
- 家附近出现成群的致命亮茄时，奶奶同时看几条藤的前摇，清掉能安全接近的本体后捡外壳。她保留冰眼结晶器旁、围栏内、避开区域内，以及冻结、解冻中或只差一发冰杖就会冻结的亮茄。With suitable gear she clears accessible Brightshades around home and gathers the husks. She spares plants near Ice Crystaleyezers, inside enclosures or keep-out marks, and those frozen, thawing or one shot from freezing.

### 行走、砍树与猪人 / Routes, forestry and pigs

- 区域砍树按工具一次做完：出发前带上铲子（家里没有就先取燧石做一把），先砍完圈内所有树（拿着斧头顺路捡木头），最后一次性挖完树桩；到树桩时手里没铲子会先去拿，不会原地干等。An area chop packs the shovel first (crafting one from home flint if needed), fells every tree (picking up logs on the way) and then digs all stumps in one pass. Reaching the stumps without a shovel, she gets one instead of waiting.
- 远距离寻路改用她自己的 A*，做法参照 Auto Walking 模组的默认寻路器：4 格网格、二叉堆、优先走路面、避开水、墙、蜘蛛网和禁入区，计算分摊到多帧，最多 15000 个节点；自己找不到时才用游戏自带寻路。地图标记移动和日常家务都用它：附近找不到路时会沿陆路绕过河湾，陆地不通时只有地图标记移动会划船。Long walks use her own A*, modelled on the Auto Walking mod's default pathfinder: a 4-unit grid, a binary heap, roads preferred, water, walls, spider creep and keep-out ground avoided, the work spread over frames up to 15000 nodes, and the game's own search only as a fallback. Map-mark moves and regular chores both use it, so she walks around rivers and bays; only map-mark moves row when the land does not connect.
- 修复：锄地后走路时手杖检查读取不存在的目标导致服务器报错退出。Fixed a server crash when the walking-cane check ran after hoe tilling.
- 修复猪人卡在原地：唤醒附近沉睡猪人时不再把猪临时挂到奶奶身上，只用原版的禁止休眠开关。Fixed pigmen stuck in place: nearby sleeping pigs are woken with the stock sleep switch only, never by re-parenting them.

### 读书、烹饪与角色切换 / Books, cooking and control

- 读完书没有可归还的书架空位（包括待机点看不到家里书架时），读书指令直接完成，书由她带着。指南可以放进书架。When no bookcase slot can take the book back (including from a distant stand-by post) the reading order finishes and she keeps the book. The Guide fits in a bookcase.
- 烹饪不再使用学习统计（取餐延迟、队友需求、食材偏好等），一律按原版烹饪时间。Cooking no longer uses learned statistics; timings are the game's own cook times.
- 交换控制权：换回时你的角色技能树完整保留（按技能名逐项还原，不再受原版换人只认同一角色的限制）；修复第一次交换时客户端在原版听觉组件里报错闪退。Swap control: swapping back keeps your character's whole skill tree (restored skill by skill, since the stock swap only keeps a tree for the same character); fixed the first swap crashing the client in the stock hearing component.

### 日志与计算频率 / Logging and scheduling

- 调试日志：模组设置“机器人调试日志”默认开启，最近 3000 条机器人记录随存档写到 `<存档>/Master/save/wickerbot_debug.txt`（洞穴在 `Caves/save/`），每分钟和每次存档更新。记录里有她选择任务时考虑过的前几项（DECIDE）、打断原因、开箱后没放东西的原因（STORE_SKIP / CONTAINER_IDLE），以及存档时的状态快照。Debug log: on by default. The latest 3000 bot lines go to `<cluster>/Master/save/wickerbot_debug.txt` (`Caves/save/` underground), refreshed every minute and on save, with task choices, interrupts, wasted container visits and a state snapshot.
- 性能：库存清单只在箱子或背包变化时重建，并按物品建索引；地上肥料扫描结果短时复用。资源、农田和食物储存三项耗时扫描轮流刷新，每次大脑运算只刷新最旧的一项，其余沿用最多 3 秒前的结果；正在做的家务所用的扫描每次都重新计算，目标已消失或被别人拿走时也会重新计算。危险、战斗、饥饿和玩家指令每次都检查。每块农田能否耕地的答案保留到田里有变化或 3 秒后。Performance: the stock list is rebuilt only when a container or her pack changes and is indexed by item; the ground-fertilizer survey is reused briefly. The three costly scans (resources, farm, food storage) take turns: each brain pass refreshes only the oldest, and the others reuse results up to 3 seconds old. The scan behind the chore under way always runs fresh, and so does one whose target vanished or was taken. Danger, combat, hunger and player orders are checked on every pass. Each farm tile's till answers are kept until something on the tile changes, or for 3 seconds.

### 家园范围和喂牛 / Home range and feeding

普通模式以奇点释放位置为家园原点，读档时恢复该坐标。隔离模式直接使用测试家园。她会与当前生长阶段需要照料的作物交谈，采六种资源和成熟的普通农作物，捡起掉落的可入库材料，保留口粮，并把多余收成送到能收下它们的冰箱、盐盒或木箱。基础采集范围为原点周围 28 个世界单位。

一轮采收结束后（附近没有成熟作物、掉落物或同类采集活），她会把背包里的收成带回家：农作物、种子和其他易腐食材仍按盐盒、冰箱的规则存放，草、树枝、整颗石果和其他材料放进木箱。收成占满四格或背包只剩两格时，她先回家卸货再接着采；站在储物处时会一次卸完。存放时先叠到同种物品的现有堆上，再放进已经装着同类物品（种子、食物、装备、矿石、燃料、其他材料）的箱子，最后才用空箱。家里没有收成要放时，她会在家园范围内顺手整理背包，把普通可堆叠物品和家里已有同款的物品放回箱子；工具、身上装备、照明、书、口粮、出行物资和不可替代物品留在身上。After a harvest round she carries the haul home: crops, seeds and other perishables follow the salt box and fridge rules, while grass, twigs, whole stone fruit and other materials go to chests. A haul of four slots, or a pack with two free slots left, sends her home before she picks more, and once at the stores she unloads it all. Each item first joins an existing stack, then a chest already holding its category, then free space. With no haul to carry, she tidies ordinary stackables and copies of stored items into the home chests while inside the home range, and keeps tools, worn gear, lights, books, rations, trip supplies and irreplaceable items. [背包回家卸货回归 / Haul regression](../playtest/unit/pack_haul.lua)

家牛的常规喂食线是 20% 饱食度。培养宠物牛倾向时，奶奶在饱食度降到 55% 时就准备蒸树枝，让牛在半饱以上消化。她先找背包、储藏设施、地面和锅里的蒸树枝（`beefalofeed`）。没有成品就从库存取树枝或就近采树苗。她把 4 根树枝放进空锅，只在当前加载的食谱都指向蒸树枝时开锅，等做熟后收取并用原版给予动作喂牛。已有人在使用的锅和装有其他食材的锅留给队友。牛在途中吃饱或完成驯服，就取消针对它的喂食。当前隔离家园使用原版伤害和死亡规则。

进围栏拾粪时，她使用和喂牛相同的开门、进圈、出圈流程。已在隔离服观察到她捡到一份牛粪并关回自己打开的门。晾肉架会预留做饭和出行用的食材，再按剩余需求挂肉、鱼或海带，默认目标为两份干粮。The bot closes the gates she opens and uses surplus ingredients for the drying racks. 同局牛圈记录 · [晾肉架回归](../playtest/unit/drying_rack.lua)

In normal play, the saved Singularity release point anchors home chores. Wickerbottom tends plants that need attention at their current growth stage, harvests the six resource crops and ripe regular vegetables around it and stores surplus. The usual feeding threshold is 20% hunger. When training for Pudgy, she tops up with Steamed Twigs at 55% so the animal spends time digesting above half hunger. When needed, she gathers four twigs, uses a free crock pot, and gives the cooked dish to the animal. She leaves fully domesticated beefalo alone. The isolated server has completed a full feeding cycle, including a restart while the pot was cooking.

### 指令选区和原版动作 / Target areas and native actions

轮盘与服务器共用 `wicker_command_area` 的选区。原版 `CASTAOE` 发送主轮盘槽位，服务器同时核对二级选项和地面坐标。农务主项 `farm_menu` 接受 `till/plant/water/tend`，斧头主项 `axe_menu` 接受 `mine/chop/dig`，`manure_menu` 的选点指令是 `fertilize`。其余粪肥指令是 `manure`（交付素食）和 `pasture_manure`（直接出发）。`read` 接受具体书籍 prefab 与站位，`books` 返回书目、对应范围和有可用耐久的书。驯牛使用 `beefalo` 和 `tendency`（`ornery/rider/pudgy/default`）。

The server validates each targeted wheel choice against its root spell and ground position. A read order carries the chosen book prefab. A training order carries the desired native tendency.

烹饪按 Auto Cooking 的顺序逐格移料，再调用原版锅的烹饪动作；农田照料借鉴 ActionQueue RB3 的 `INTERACT_WITH`。动作有效性在行走中也会更新：队友先照料了作物、拿走树枝或接手了锅，机器人就取消这一步并重新选目标。The server adapts Auto Cooking’s slot-by-slot transfers and ActionQueue’s interruptible plant interactions to stock inputs. [Auto Cooking](https://steamcommunity.com/sharedfiles/filedetails/?id=2033458869) · [ActionQueue RB3](https://steamcommunity.com/sharedfiles/filedetails/?id=2873533916)

目标服务器将 Auto Stack and Pick Up 配为地面自动合堆，自动拾取关闭。两堆树枝合并时，老奶奶会重新寻找剩下的物堆，走过去执行原版拾取，再按背包增量结算。Show Me (New) 可供玩家查看牛的状态和土壤养分。默认一键隔离世界只加载本模组。The target server uses ground stacking. The bot walks to the surviving stack and uses the stock pickup action. The default isolated launcher enables only Autonomous Wickerbottom. [Auto Stack and Pick Up](https://steamcommunity.com/sharedfiles/filedetails/?id=1803285852) · [Show Me (New)](https://steamcommunity.com/sharedfiles/filedetails/?id=2287303119)

布局参考了 Klei 论坛玩家 Yifei_ 对厨房、仓储和种植区的分区设计。The zoning draws on Yifei_’s base showcase. [Klei Forums · Some pictures of my base decoration](https://forums.kleientertainment.com/forums/topic/162877-some-pictures-of-my-base-decoration-not-sure-whether-it-will-be-updated/)

<a id="scope"></a>
## 已知范围 / Scope

地表服务器上的薇克巴顿使用原版玩家实体。隔离服曾在零客户端时观察到她进入 `AllPlayers`，Lua 和网络用户 ID 都为空。建家前，她会找口粮和火把材料。长途家务出发前会检查返程所需的饱食和照明，必要时取食物或做适合带出门的饭。猎犬预警时，她会寻找有退路的地点，避开牛和队友。死亡后会作祟半径十块地皮内可用的试金石。附近没有可用试金石时，她回到火堆旁等待队友救援。一次湿冷返程中，她戴上冬帽，逃脱蜘蛛战士并回到家园中心附近，剩余 107.6 生命，随后完成了一株作物的照料。记录保留了此前两次失败，便于重现。长期多人运行仍待观察。隔离服实测记录

The surface server controls a stock player entity with no authenticated user session. Before a base exists, she looks for food and torch materials. Before a longer trip, she budgets food and light for the return. Hound warnings trigger a retreat. As a ghost she haunts a usable Touch Stone within ten turf tiles or returns to the base to wait for a teammate. During a separate wet return she equipped a winter hat, escaped a spider warrior and reached home with 107.6 health and resumed tending crops. Long multiplayer sessions remain unmeasured. Dedicated server observations

零客户端时，原版火把的灯光实体可能休眠。服务器保持机器人装备上的原版灯光实体活动后，实测她在黄昏制作火把、入夜装备、度过完整 60 秒黑夜，期间黑暗持续 0.3 秒，查理攻击 0 次。On the empty dedicated server, her crafted torch lit the area through a full night. 同局日志 / Session log

普通配置会把任务结果和估计随世界存档保存。把模组选项 **World experience** 设为 **Use learned estimates**，决策机就会使用本基地已经记录的厨房耗时、交易往返、农田收成和撤退路线结果。控制台可用 `TheWorld.components.wicker_experience:SetLearning(true)` 切换当前世界。中断的旅程会留下原因，只有可归因的样本用于相应的时间或产量估计。

The default collects observations. Enabling **Use learned estimates** uses that world's measurements in future decisions. The team’s reserves, native action checks and survival rules apply in both modes.

奶奶会把相邻菜畦当作一趟家务来做。每个动作结算后，她再看哪些地块水分不足、哪些作物还需要照料、哪些已经成熟。有可做的农活就留在这片田，缺水就补水，危险解除后按现场情况接着做。普通家务之间的行走时间、距离和立即折返的次数随基地记录，例如从田边走远摘草后马上回来浇水。启用学习后，同等优先级下，经常要折返的活会排后。双击 `启动测试.command` 开的家园默认启用学习。

Wickerbottom checks soil and crops after each action and finishes the bed while work is feasible. For ordinary chores, she records walking time, distance, and whether the next visit took her straight back. The one-click home playtest uses those estimates by default. Refilling a can, following a player order, and escaping danger are excluded from the backtracking penalty.

### 测试设置与参考模组 / Test setup and reference mods

服务器和客户端都需要同一版模组。运行本项目的真人客户端隔离启动器时，启动器会把模组链接到本机游戏的 mods 目录。The server and joining clients need the same mod version. The local playtest launcher links the mod into the installed client.

一键隔离测试期间可在终端输入 `m 喂牛`、`m 遇袭撤退` 等标记，同一局的 `performance.jsonl` 会区分各段。文件记录专用服进程常驻内存、模拟更新之间的实际间隔，以及机器人执行一次决策的耗时。

During a one-click isolated session, enter `m NAME` to label the next scenario. The session’s `performance.jsonl` records dedicated process RSS, wall-clock intervals between simulation updates, and time spent in the bot’s decision ticks.

本机三个参考模组均为客户端模组。Auto Walking（2849308125）的路径跟随和取消逻辑可用于后续设计服务器导航。Auto Cooking（2033458869）的食材选择可用来设计烹饪计划。Geometric Placement（351325790）的网格吸附适合生成放置候选点。服务器仍需通过原版输入和规则执行各自的动作。

The three locally identified references are client-only. Auto Walking (2849308125) offers path following and cancellation ideas. Auto Cooking (2033458869) offers ingredient-selection logic for meal planning. Geometric Placement (351325790) offers grid-snapped placement candidates. Server execution still goes through the corresponding stock inputs and rules.
