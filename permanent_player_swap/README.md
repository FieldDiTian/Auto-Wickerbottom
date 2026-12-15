# 永久换人 / Permanent Player Swap

在同一个世界里交换两名玩家的角色。换完就可以各走各的，一人下洞、退出或重连，另一人仍控制换来的角色。若想换回来，双方再确认一次。世界回滚到交换前的存档时，角色也会回到当时的状态。

Swap two survivors in the current world. Each player can travel to another shard, leave or reconnect independently. To trade back, both players must agree again. Rolling back the world to an earlier save also restores the roles from that save.

## 洞穴和多人 / Caves and groups

- 两人都在地表或都在洞穴时才能发起换人。一个在地表、一个在洞穴时，先到同一层再互相确认。交换完成后可以分开行动。
- 四人局里，A 和 B、C 和 D 可以各自互换。每人同时只能参与一组邀请。换完后，A 也可以再跟 C 换。一次只交换两人，发起邀请有 3 秒冷却。

- Both players must be on the same shard when swapping. Meet on the surface or in the caves, confirm the swap, then travel independently.
- A and B can swap while C and D arrange a separate swap. Each player can have one pending invitation. Afterward A can trade with C. Swaps are pairwise, with a three-second cooldown for sending invitations.

## 安装与使用 / Setup and controls

1. 把整个 `permanent_player_swap` 文件夹放进各自的 `mods` 目录。主机开启模组。专服在地表和洞穴的 `modoverrides.lua` 返回表里分别加入 `permanent_player_swap = { enabled = true },`。所有客户端安装同一版本。无需老奶奶模组或指南。
2. 两人都在地表或都在洞穴时，按住 **Tab**，在**对方**那一行的「更多操作」菜单里选 **永久换人**，确认。「查看玩家」打开个人资料和技能树。自己的菜单里不会显示换人选项。也可在聊天框输入 `/swapbody 2`，把 2 换成目标玩家当前的列表编号，核对窗口里的人名。
3. 对方在 30 秒内对你执行相同操作并确认。任一方可用 `/swapcancel` 取消邀请。超时、下线或换分片会取消未完成的邀请。
4. 双方须存活、已加载完毕、在陆地上、未骑乘、未变身。先放下重物和鼠标上的物品，等当前动作结束。手里装备的工具可以保留。受限角色要求接手的玩家已拥有该角色。

1. Install the entire `permanent_player_swap` folder under `mods` on the host and every client. Use matching versions. Enable the mod on the host. For a dedicated server, add `permanent_player_swap = { enabled = true },` inside the returned table of both shards’ `modoverrides.lua`. No robot or Guide is required.
2. Both be on the surface or both in the caves. Hold **Tab**, open More Actions on **the other player's row**, choose **Permanent swap**, and confirm. View Player opens the profile and skill tree. Your own row has no swap action. Alternatively type `/swapbody 2` with their current player-list number. Check the name in the dialog.
3. The other player must select you and confirm within 30 seconds. Either player can cancel with `/swapcancel`. Pending invitations expire on disconnect or migration.
4. Be alive, fully loaded, idle, on land, unmounted and untransformed. Put down heavy loads and cursor items. Equipped tools can stay in hand. Each player must own any restricted survivor they receive.

## 什么跟着角色走 / What follows the survivor

- 位置、角色数值、随身物品、装备、背包内容、已学配方、未放置建筑和当前技能选择随角色走。威尔逊做好的灭火器只能由换人后的威尔逊放下。薇洛不会因此学会该配方。
- 账号、权限、已探索地图、服装所有权、账号技能经验与选角预设留给原玩家。已投入的技能保存在当前世界，接手者不会获得另一个账号的经验。新技能仍按原版经验规则解锁。
- 上下洞穴仍遵守原版迁移规则。原版不允许带走的物品不会因此变得可以携带。

- Position, survivor stats, carried items, equipment, backpack contents, learned recipes, buffered buildings and active skills move with the survivor. Only Wilson can place Wilson’s prebuilt Ice Flingomatic. Willow does not learn its recipe from the exchange.
- Account identity, permissions, explored maps, cosmetic ownership, profile XP and lobby presets remain personal. Equipped skills persist in this world. New skills still require normal progression.
- Normal travel restrictions and item drops still apply.

## 实现与验证 / Implementation and testing

服务端核对双向邀请和两具原角色实体，再调用游戏的无缝换角接口。两个新实体都到达后，分别载入对方角色的独立记录，移动原物品，同步技能并保存原账号下的新角色。未使用原版重新选角时继承配方的路径。成功后没有跨分片的绑定表，也没有登出换回逻辑。

The server matches reciprocal requests to two live entities. It stages both native replacements, loads a separate character record into each, moves live inventory items and saves under the original user IDs. The stock reroll recipe merge is skipped. No persistent pairing or disconnect reversal is needed.

本机离线测试用两个独立世界分别验证地表和洞穴的真实客户端。每个世界只有一个真实客户端，其余玩家由脚本驱动。尚未验证两个独立 Steam 账号同服、所有角色的专属随从或其他模组的自定义存档字段。正式使用前建议保留世界备份。

The local offline tests ran two clients in separate worlds, one real client per world with scripted DST peers. Two independent accounts on the same server, all character-specific companions and other mods’ custom save fields remain unverified. Keep a world backup before first use.
