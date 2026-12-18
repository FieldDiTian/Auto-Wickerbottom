# 双子魔眼天亮撤离练习 / Twins at dawn

2026-12-18 · [自然天亮对照](../boss-live-20261217/field.md#天亮撤离--withdrawal-at-dawn) · [打法](../../BOSS_COMBAT.md#双子魔眼--twins-of-terror)

本专项用一条附魔书指令启动原盒子。夹具会在 16 单位内一只双子瞄准奶奶时改变一次时钟。普通冲锋在起手时切到白天，变形连冲在两段之间切到白天。生命、位置、锁定、攻击和离场都由原版处理。若直到结束都没出现相应的原版起手，记为未触发。练习结束时限和杀敌无关，不纳入常规覆盖。

- [普通冲锋](normal/trials.txt)种子 13270151。第 23.40 秒一号起手，第 23.43 秒切到白天。二号先飞走，奶奶停止攻击并提交一次侧移。一号在第 24.50 秒冲出，没有撞中。管理器第 29.93 秒确认两只眼离场。第 90 秒等待黄昏时达到练习时限。
- [变形连冲](burst/trials.txt)种子 49561147。第 386.40 秒切到白天。停止接战时一号正在冲锋，接下来又冲了一段。奶奶提交三次侧移，两段均未受到冲锋伤害，未再打中双子。第 406.47 秒确认离场，之后仍被雏眼攻击。第 460 秒达到时限。

The drill advances the clock on a native windup. Check for an actual dash after withdrawal, a sidestep decision, no further hits on either Twin and no charge impact. A timeout alone proves none of these. These trials are excluded from normal coverage.

## 复现 / Reproduction

```sh
python3 playtest/champion_world.py --boss twins --hunt-box --scene baseline --night-segs 12 --dawn-charge normal --limit 90 --trace --timescale 10 --insert -1
python3 playtest/champion_world.py --boss twins --hunt-box --scene baseline --night-segs 14 --dawn-charge burst --limit 460 --trace --timescale 10 --insert -1
```
