# Autonomous Wickerbottom · 自主维克巴顿

在《饥荒联机版》里召唤一位住在基地的维克巴顿。你来建家，她会用家里的工具、食材和书办事。她饿了要吃饭，天黑要找光，也会受伤、死亡。遇到危险时，她会放下手里的活，先照顾自己。

Autonomous Wickerbottom adds a server-controlled Wickerbottom to *Don’t Starve Together*. Build her a home and give her supplies. She can tend the farm, cook for the team and read the books you leave on her shelves. She uses the game’s health, hunger and sanity systems and can interrupt a job to get out of danger.

[创意工坊 / Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3850506692) · [指令手册 / Guide](docs/GUIDE.md) · [行为说明 / Behavior](docs/BEHAVIOR.md) · [文档目录 / All docs](docs/README.md)

<a id="install"></a>
## 安装 / Installation

在创意工坊订阅，或者把源码中的 `autonomous_wickerbottom` 文件夹复制到游戏的 `mods` 目录。手动安装后检查 `mods/autonomous_wickerbottom/modinfo.lua`，避免多套一层目录。

Subscribe on the Workshop or copy the `autonomous_wickerbottom` folder from this repository into the game’s `mods` directory. For a manual install, check that `mods/autonomous_wickerbottom/modinfo.lua` exists.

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

<a id="summon"></a>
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

<a id="guide"></a>
## 下达指令 / Give an order

在物品栏右键指南，选择工作和目标。点「查看或撤回指令」可以看当前进度、排队数量和奶奶的身体状况。同一位持书人可以再排六项。

Right-click the Guide in your inventory and choose a job and target. Open **View or cancel order** to see progress, the queue and Wickerbottom’s vitals. The same holder can queue six more orders.

[轮盘操作 / Wheel controls](docs/GUIDE.md#controls) · [做饭与选料 / Cooking](docs/GUIDE.md#cooking) · [出门前的准备 / Trip supplies](docs/BEHAVIOR.md#trips) · [撤单和换人 / Cancelling and handover](docs/GUIDE.md#queue)

<a id="feedback"></a>
## 报告奶奶的异常 / Report an issue

发现奶奶的行为不对时，持书人打开指南，在「查看或撤回指令」中点一次「报告异常」。系统消息会显示编号，请保留这个编号。她会继续原来的任务。日志保存在奶奶所在分片的服务器上，不会自动上传。关闭「机器人调试日志」也会关闭此功能。

Open the Guide, choose **View or cancel order**, then click **Report issue** once. Keep the ID in the system message. Wickerbottom continues her current task. Reports stay on the server shard that owns her. Turning off **Bot debug log** disables recording and reports.

[查看现场记录和并行复测方法 / Inspect the trace and run parallel tests](playtest/README.md#decision-trace)

## 开发与测试 / Development

[项目结构 / Project layout](docs/README.md#layout) · [决策图 / Decision diagrams](docs/ROBOT_LOGIC.md) · [运行测试 / Run tests](playtest/README.md) · [打包与校验 / Build and verify](release/README.md)

## 开源许可 / License

项目原创代码采用 MIT 许可。Original project code is available under the MIT License. [LICENSE](LICENSE) · [美术与游戏素材说明 / Asset notices](ASSET-NOTICES.md)
