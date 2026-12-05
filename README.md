# Autonomous Wickerbottom · 自主维克巴顿

在《饥荒联机版》里召唤一位住在基地的维克巴顿。你来建家，她会用家里的工具、食材和书办事。她饿了要吃饭，天黑要找光，也会受伤、死亡。遇到危险时，她会放下手里的活，先照顾自己。

Autonomous Wickerbottom adds a server-controlled Wickerbottom to *Don’t Starve Together*. Build her a home and give her supplies. She can tend the farm, cook for the team and read the books you leave on her shelves. She uses the game’s health, hunger and sanity systems and can interrupt a job to get out of danger.

## 安装 / Installation

可在 Steam 创意工坊订阅。Subscribe on the [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3850506692).

从发布页下载 `autonomous_wickerbottom-0.3.5.zip`，解压到游戏的 `mods` 目录。装好后应能找到 `mods/autonomous_wickerbottom/modinfo.lua`。[下载模组 / Download the mod](https://github.com/FieldDiTian/autonomous-wickerbottom/releases/latest)

Download the install ZIP from the release page and extract it into the game's `mods` folder. To install from source instead, clone the repository and copy its `autonomous_wickerbottom` folder into `mods`.

```sh
git clone https://github.com/FieldDiTian/autonomous-wickerbottom.git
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

| 菜单 / Menu | 用法 / How it works |
| --- | --- |
| 农务和采收 / Farm work and harvest | 选一片田锄地、浇水、照料或采收。播种时先站在奶奶身边，选种子和数量，再标记田地。 / Mark a field to till, water, tend or harvest. To sow a specific crop, choose a seed stack and quantity beside her, then mark the field. |
| 斧头 / Tools | 选开采、砍伐或挖掘，再圈出要处理的地方。砍完树她会捡木头、铲树桩。 / Mark an area to mine, chop or dig. After felling trees she gathers the logs and digs up the stumps. |
| 做饭 / Cooking | 「当前任务」里每选一道菜就做一锅放进冰箱。「奶奶的菜单」决定她饿了优先给自己做什么。点星标可以收藏常做的菜。 / Each dish in **Current task** requests a batch for the Ice Box. Add dishes to **Wickerbottom’s menu** to set her own meal preferences. Star a recipe to find it again. |
| 读书 / Books | 把书放在家里的书架上，从轮盘选书和朗读的位置。她会留一次使用次数，读完归架恢复耐久。 / Stock a Bookcase, choose a book and mark where she should stand. She keeps one use in reserve and returns the book to recharge. |
| 粪肥和荧光果 / Manure and light bulbs | 可以去草原捡便便、把便宜的素食交给她去喂疯猪，或指定一块田施肥。补荧光果时输入想新存进冰箱的数量。 / Send her to collect manure on the savanna, give her cheap plant food to feed a werepig, or mark crops to fertilize. For light bulbs, enter how many new bulbs you want delivered to the Ice Box. |
| 驯牛和战备 / Beefalo and combat | 给家里的牛选战牛、行牛、宠物牛或普通牛。战备指令让她准备自己的武器和护具。 / Set the home beefalo’s tendency to Ornery, Rider, Pudgy or Default. Choose **Prepare for combat** to have her get her weapon and armor ready. |

一次可以交代一项任务。在「查看或撤回指令」里可以看进度和等待原因，当前持书人可以撤回或接替上一位玩家的指令。地表和洞穴共用一本指南。农务和工具的选区默认半径为四块地皮，房主可以分别调整；读书的虚线按所选书籍绘制。

She takes one player order at a time. Open **View or cancel order** to check progress or see what she’s waiting for. The current holder can cancel or replace the previous holder’s order. The surface and caves share one Guide. Farm and tool orders default to a four-turf radius, adjustable per order in the mod settings. Reading uses the chosen book’s preview.

奶奶开始一件家务后，其他普通家务会等她做完。遇险时她先保命，持书人发令时她优先执行指令。安全且指令结束后，她会回到原来的任务，从上次完成的步骤继续。

Once she starts a chore, other chores wait. She pauses to handle danger or follow the Guide holder’s order. When she is safe and the order is finished, she resumes at the next unfinished step.

要遣散她，走到身边，把指南从物品栏拿到鼠标上，按住强制攻击键（默认 Ctrl）再右键点她。她会留下身上的物品和装备。想再次召唤时，用一张新的奇点。

To dismiss her, stand beside her, pick up the Guide on your cursor, hold Force Attack (Ctrl by default) and right-click her. She drops her inventory and equipment. Another Singularity will summon her again.

## 开源许可 / License

项目原创代码采用 MIT 许可。Original project code is available under the MIT License. [LICENSE](LICENSE) · [美术与游戏素材说明 / Asset notices](ASSET-NOTICES.md)

## 维护者打包 / Building a release

在仓库根目录运行下面两条命令。第一条在同步盘外生成源码、安装包和工坊上传目录，第二条在上传前逐个核对文件。已有工坊记录会沿用原物品 ID，正式条目 3850506692 保持公开。从全新的克隆更新现有物品时，在第一条命令末尾加上 `--published-file-id` 和物品 ID。

Run these commands from the repository root to build outside synced folders and compare the Workshop files with the install ZIP and source. The manifest keeps the recorded Workshop ID and keeps the published item 3850506692 public. When updating an existing item from a fresh clone, append `--published-file-id` and the item ID to the first command.

```sh
python3 tools/prepare_release.py --output-dir "$HOME/Library/Application Support/WickerbottomRelease"
python3 tools/prepare_release.py --output-dir "$HOME/Library/Application Support/WickerbottomRelease" --verify-only
```
