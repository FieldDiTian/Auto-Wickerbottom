# 盒中泰拉短夜复测 / Short first night

[战术与装备](../../BOSS_COMBAT.md#盒中泰拉指令--terrarium-orders) · [标准场](../boss-live-20261217/index.md#单次下单跨夜讨伐--single-order-hunts)

恐怖之眼测试故意把首夜设为 4 段，次夜由原版季节决定。要求单次指令、原盒、同一只恐怖之眼回场，且回场后实际打中。每格链接到对应服务器事件。物资栏为日志确认的使用次数，失血为累计伤害。

| 季节 | 种子 | 版本摘要 | 结果 | 秒 | 逐夜命中 | 干火荨麻叶 | 冰香蕉冻唇蜜 | 体温区间 °C | 温度伤害 | 总失血 |
|---|---|---|---|---:|---|---:|---:|---|---:|---:|
| 冬 | [826055945](frozen/trials.txt) | d3d56c0b | dead | 416 | 77 | 1 | 0 | -4 至 59 | cold:113 | 153 |
| 冬 | [974730168](warm/trials.txt) | 5a02db5e | win | 522 | 62 + 24 | 4 | 0 | -10 至 66 | cold:48 | 84 |
| 冬 | [1084397081](winter/trials.txt) | 90d21ddd | win | 519 | 63 + 23 | 5 | 0 | 2 至 65 | 0 | 64 |
| 春 | [1177290507](spring/trials.txt) | 90d21ddd | win | 549 | 65 + 21 | 0 | 0 | 17 至 34 | 0 | 72 |
| 夏 | [1084728758](summer/trials.txt) | 90d21ddd | win | 530 | 56 + 30 | 0 | 6 | 47 至 69 | 0 | 80 |
| 秋 | [1177100335](autumn/trials.txt) | 90d21ddd | win | 591 | 65 + 21 | 0 | 0 | 22 至 36 | 0 | 44 |

首场只在战斗时会吃干火荨麻叶，等入夜时冻死。第二场在等待、回程和紧急保暖时也能进食。奶奶用完 4 份干火荨麻叶，仍受冻伤 48 点，第二夜击杀。随后按季节各加至 6 份。冬季用了 5 份，夏季 6 份全用完，最高体温 69°C。数量是试验起点，尚未确定安全余量。

The first winter run ended in death from cold. The retry allowed Wickerbottom to eat during the break between fights. The last four runs used the same code with seasonal food. A single run per season cannot establish reliability.

```sh
python3 playtest/champion_world.py --boss eyeofterror --hunt-box --night-segs 4 --return-night --limit 1200 --trace --timescale 10 --insert -1 --scene winter spring summer autumn --results /tmp/terrarium-seasons.jsonl
```

[本目录根部的双子回执](receipts.jsonl)另属早期由夹具重复下单的短测。详见[双子召回](../boss-live-20261217/index.md#盒中泰拉--terrarium)。
