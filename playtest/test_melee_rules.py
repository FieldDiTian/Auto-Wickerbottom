"""Audit prepared melee runs separately from the historical clears."""
import json
from pathlib import Path
import re
import subprocess
import sys
import unittest
from unittest.mock import patch

import boss_suite
from melee_audit import audit
from boss_report import season_matrix, summarize

ROOT = Path(__file__).resolve().parent
ARCHIVE = ROOT.parent / "docs/reports/boss-melee-20261217"


class MeleeRules(unittest.TestCase):
    def test_reject_ranged_overrides_even_with_the_final_boss(self):
        for args in (["--darts", "1"], ["--bombs", "1"], ["--food", "mitegland=1"],
                     ["--kit", "bomb_lunarplant"], ["--worn", "blowdart_pipe"],
                     ["--kit", "gunpowder"], ["--kit", "voidcloth_boomerang"],
                     ["--kit", "staff_tornado"], ["--kit", "houndstooth_blowpipe"]):
            with self.subTest(args=args):
                run = subprocess.run([sys.executable, str(ROOT/"champion_world.py"), "--dry-run",
                                      "--boss", "abomination", *args], capture_output=True, text=True)
                self.assertEqual(run.returncode, 2)
                self.assertRegex(run.stderr, "excluded combat supplies|blow darts are disabled")

    def test_queen_stance_and_reserve(self):
        pipe, boom = "houndstooth_blowpipe", "voidcloth_boomerang"
        cfg = dict(boss="charlie_boss", scene="winter", shadowChain=True, pipeTeeth=11,
                   kit=[pipe, boom], members=["charlie_boss", "shrouden"])
        result = dict(boss=cfg["boss"], scene=cfg["scene"], kit=",".join(cfg["kit"]), books="", worn="",
                      pipe_shots="1", pipe_hits="1", boomerang_shots="1",
                      darts="0", dart_shots="0", bombs="0", bomb_shots="0", staff_shots="0")
        row = dict(settings=cfg, result=result)
        events = [f"QUEEN_ATTACK 1 {boom} vine 9 1", "BOOM_HIT 1 charlie_boss 25 9000 2",
                  f"QUEEN_ATTACK 1 {pipe} vine 8 3", "PIPE_TARGET 1 charlie_boss 3",
                  "PIPE_HIT 1 charlie_boss 55 8945 4", "QUEEN_ATTACK 1 sword_lunarplant reflect 2 5",
                  f"WEAPONS {pipe}:1,{boom}:1,sword_lunarplant:1",
                  "TRIAL " + " ".join(f"{k}={v}" for k, v in result.items())]
        raw = "".join(f"[Champion] {line}\n" for line in events)
        self.assertEqual(audit(row,raw)[boom],1)
        for bad in (raw.replace("vine","reflect",1), raw.replace("vine","switch"),
                    raw.replace("reflect","vine"), raw.replace("vine 9","vine 4"),
                    raw.replace("BOOM_HIT 1","BOOM_HIT 2"),raw.replace("PIPE_TARGET 1","PIPE_TARGET 3"),
                    raw.replace("BOOM_HIT 1 charlie_boss","BOOM_HIT 1 shrouden")):
            with self.assertRaises(ValueError):
                audit(row,bad)
        cfg["pipeTeeth"] = 10
        with self.assertRaises(ValueError):
            audit(row,raw)

    def test_queen_trials_match_stance_and_shot_evidence(self):
        root = ARCHIVE.parent / "boss-queen-modes-20261217"
        raw = (root / "trials.txt").read_text()
        modes = set()
        for line in (root / "receipts.jsonl").read_text().splitlines():
            row = json.loads(line)
            block = raw.split("## " + row["log"].split("#")[1] + "\n")[1].split("## ")[0]
            self.assertEqual(audit(row, block), row["weapons"])
            self.assertEqual(next(summarize([row]))["outcomes"], {row["audit"]: 1})
            if row["settings"]["scene"] == "winter":
                self.assertNotIn("voidcloth_boomerang",row["settings"]["kit"])
                self.assertEqual(row["result"]["pipe_hits"],"10")
                self.assertEqual(row["settings"]["pipeTeeth"] - int(row["result"]["pipe_shots"]),10)
                modes.add("fallback")
            elif "[Champion] BOOM_HIT " in block:
                sequence = re.findall(r"QUEEN_ATTACK \S+ \S+ (\w+)",block)
                transitions = [s for i,s in enumerate(sequence) if not i or s!=sequence[i-1]]
                self.assertEqual(transitions[:4],["opening","vine","reflect","vine"])
                self.assertIn("DUEL patch charlie_boss voidcloth_boomerang",block)
                self.assertEqual(block.count("[Champion] BOOM_HIT "),431)
                self.assertEqual(row["result"]["boomerang_shots"],"431")
                self.assertEqual(row["result"]["queen_down"],"true")
                self.assertEqual(row["result"]["successor"],"true")
                self.assertEqual(row["audit"],"dead")
                before, after = block.split("[Champion] SUCCESSOR ")
                self.assertNotIn("PIPE_TARGET",before)
                self.assertEqual(after.count("PIPE_HIT "),20)
                modes.add("switch")
        self.assertEqual(modes,{"switch","fallback"})

    def test_automatic_runs_leave_cap_practice_alone(self):
        cases = [dict(boss=k, settings={}) for k in ("toadstool", "toadstool_dark", "warg")]
        with patch.object(boss_suite, "plan", return_value=cases), patch.object(boss_suite, "run") as run, \
                patch.object(sys, "argv", ["boss_suite.py", "--results", "unused.jsonl"]), patch("builtins.print"):
            boss_suite.main()
        run.assert_called_once()
        self.assertEqual([x["boss"] for x in run.call_args.args[0] if "skip" not in x], ["warg"])

    def test_weapon_events_must_match_receipt_and_kit(self):
        row = next(r for r in map(json.loads, (ARCHIVE/"receipts.jsonl").read_text().splitlines())
                   if r["log"].endswith("#melee_17"))
        raw = (ARCHIVE/"trials.txt").read_text().split("## melee_17\n")[1].split("## ")[0]
        self.assertIsNone(audit(row, raw, previous=True))
        with self.assertRaisesRegex(ValueError, "WEAPONS"):
            audit(row, raw)
        tally = "[Champion] WEAPONS houndstooth_blowpipe:10,sword_lunarplant:174\n"
        sample = tally + raw
        self.assertEqual(audit(row, sample)["houndstooth_blowpipe"], 10)
        for invalid in (re.sub(r"(PIPE_TARGET \S+ )shrouden", r"\1charlie_boss", sample, count=1),
                        sample.replace("houndstooth_blowpipe:10", "houndstooth_blowpipe:11"),
                        sample.replace("sword_lunarplant:174", "blowdart_pipe:174"),
                        sample.replace("sword_lunarplant:174", "gunpowder:1"),
                        sample + tally, sample + "[Champion] FORBIDDEN dart\n",
                        re.sub(r"PIPE_HIT \S+", "PIPE_HIT 123", sample, count=1)):
            with self.assertRaises(ValueError):
                audit(row, invalid)
        with self.assertRaisesRegex(ValueError, "excluded combat supplies"):
            audit(dict(row, settings={**row["settings"], "food":{"mitegland":1}}), sample)
        with self.assertRaisesRegex(ValueError, "TRIAL"):
            audit(dict(row, result={**row["result"],"outcome":"win"}), sample)

    def test_followup_worlds(self):
        rows, seeds = [], set()
        for name, size in (("turns", 4), ("field", 14)):
            raw = (ARCHIVE/name/"trials.txt").read_text()
            batch = list(map(json.loads, (ARCHIVE/name/"receipts.jsonl").read_text().splitlines()))
            self.assertEqual(len(batch), size)
            for row in batch:
                seed = row["seed"]
                self.assertNotIn(seed, seeds)
                seeds.add(seed)
                block = raw.split("## "+row["log"].split("#")[1]+"\n", 1)[1].split("## ", 1)[0]
                self.assertIn("using seed: "+seed, block)
                self.assertIn("Source "+row["revision"], block)
                self.assertIs(row["changed_during_trial"], False)
                self.assertEqual(audit(row, block, previous=name == "turns"), row["weapons"])
                self.assertEqual(next(summarize([row]))["outcomes"], {row["audit"]: 1})
                cfg, result = row["settings"], row["result"]
                if cfg["boss"] == "daywalker2" and row["audit"] == "win":
                    self.assertEqual(row["weapons"], {"hambat":213})
                    self.assertEqual(result["scrap_surrender"], "true")
                    self.assertEqual(result["scrap_owned"], "true")
                    if cfg.get("postChampion"):
                        self.assertTrue(cfg["rifts"])
                        self.assertEqual(result["scrap_shots"], "19")
                        self.assertEqual(result["staff_shots"], "0")
                    else:
                        self.assertFalse(cfg["rifts"])
                        self.assertEqual(result["scrap_shots"], "0")
                        rows.append(row)
                elif cfg["boss"] == "mutatedwarg" and row["audit"] == "win":
                    self.assertEqual((result["mutant_hits"], result["mutant_other"]), ("53","0"))
                    if cfg["scene"] == "night":
                        self.assertRegex(block, r"action=DUEL_VARG_MEAL .*\n\[Champion\] TEMP_MEAL dragonpie .*\n.*action=DUEL_HEAL .*target=dragonpie")
                elif cfg["boss"] == "wagboss_robot":
                    self.assertEqual(result["war_trades"], "7")
                    for field in ("war_lever","war_kill","war_successor"):
                        self.assertEqual(result[field], "false" if row["audit"] == "withdrawn" else "true")
        group, = season_matrix(rows)
        self.assertTrue(group["distinct_tracked_worlds"])
        self.assertEqual(group["missing"], [])
        for cell in group["seasons"].values():
            self.assertEqual(cell["outcomes"], {"win": 1})

    def test_current_coverage_and_field_receipts(self):
        from melee_progress import LIVE, MODE_CONTROLS, current_records, records, render
        current = list(current_records())
        self.assertEqual((LIVE / "coverage.md").read_text(), "\n".join(render(current, current=True))+"\n")
        self.assertFalse(MODE_CONTROLS.intersection(str(r["seed"]) for r in current))
        self.assertTrue(all("voidcloth_boomerang" in r["settings"]["kit"]
                            for r in current if r["settings"]["boss"]=="charlie_boss"))
        for name, folder in (("leif","treeguard"),("leif_sparse","sparse")):
            field = list(records(LIVE / folder))
            self.assertEqual({r["settings"]["scene"] for r in field},
                             {"winter","spring","summer","autumn","mixed"})
            self.assertEqual(len({r["revision"] for r in field}),1)
            self.assertEqual(len({r["seed"] for r in field}),5)
            for row in field:
                cfg, x = row["settings"], row["result"]
                self.assertEqual(cfg["boss"], name)
                self.assertEqual(row["audit"], "win")
                self.assertEqual((x["surface_full"],x["surface_fatal"],x["surface_other"]),("true","true","0"))
                self.assertEqual(x["surface_hits"],"45")
                self.assertEqual(set(row["weapons"]),{"hambat","nightsword"})
                if cfg["scene"]=="mixed":
                    self.assertTrue(cfg["rocks"] and cfg["rain"] and cfg["adds"])
                    self.assertEqual((x["phase_start"],x["phase_end"],x["precipitation"],x["adds"]),
                                     ("dusk","night","true","true"))
                    self.assertEqual(x["lost_by"],"hound/attack:2")
                else:
                    self.assertEqual(x["season"],cfg["scene"])
                    self.assertEqual(x["lost_by"],"")
        runs=list(records(LIVE / "shrouden"))
        self.assertEqual(len(runs),4)
        for row in runs:
            self.assertEqual(row["settings"]["boss"],"abomination")
            self.assertEqual(row["result"]["pipe_hits"],"10")
            self.assertEqual(row["audit"],"dead")
        raw=(LIVE / "shrouden" / "trials.txt").read_text()
        self.assertIn("action=DUEL_HAND_ESCAPE",raw)
        self.assertIn("action=DUEL_PUNCH_BLINK",raw)
        self.assertIn("BLINK skipped landing",raw)
        night, = records(LIVE / "night")
        cfg, result = night["settings"], night["result"]
        self.assertEqual((cfg["kit"]+cfg["worn"]).count("orangestaff"),4)
        self.assertEqual((result["pipe_shots"],result["pipe_hits"]),("10","10"))
        self.assertEqual((night["audit"],result["eye_final"],result["own_stomps"]),("dead","false","0"))
        self.assertIn("BLINK skipped staff", (LIVE / "night" / "trials.txt").read_text())
        winter, = records(LIVE / "punch")
        self.assertEqual(winter["settings"]["kit"], cfg["kit"])
        self.assertEqual((winter["result"]["pipe_hits"],winter["audit"]),("10","dead"))
        punch = (LIVE / "punch" / "trials.txt").read_text()
        self.assertTrue(any(re.search(r"boss=shrouden/attack_pst/d=[56]\.\d/hp=\d+ .*act=DUEL_STRIKE", line)
                            for line in punch.splitlines() if line.startswith("[Champion] POS ")))

    def test_deerclops_food_and_damage_evidence(self):
        from melee_progress import LIVE, records
        cold = {r["settings"]["scene"]:r for r in records(LIVE / "deer")}
        self.assertEqual((cold["dusk"]["audit"],cold["dusk"]["result"]["lost_by"]),("fled","cold:49"))
        self.assertEqual(cold["night"]["result"]["lost_by"],"cold:22")
        fixed = {}
        for folder in ("warming","guard","seasons"):
            raw = (LIVE / folder / "trials.txt").read_text()
            for row in records(LIVE / folder):
                cfg, x = row["settings"], row["result"]
                name = row["log"].split("#")[1]
                block = raw.split("## "+name+"\n")[1].split("## ")[0]
                self.assertTrue(cfg["surfaceProof"])
                self.assertEqual(cfg["boss"],"deerclops")
                self.assertEqual((x["surface_hits"],x["surface_other"],x["surface_fatal"]),("59","0","true"))
                self.assertNotIn("cold:",x["lost_by"])
                self.assertNotRegex(block,r"failed .*action=DUEL_TEMP")
                if cfg["season"] == "winter":
                    self.assertRegex(block,r"\[Champion\] WARMING \S+ true ")
                    self.assertIn("native action completed",block)
                    self.assertIn("action=DUEL_TEMP",block)
                self.assertEqual(row["audit"],"unconfirmed_guard" if cfg.get("adds") else "win")
                fixed[cfg["scene"]] = row
        self.assertEqual(len(fixed),10)
        self.assertEqual(len({row["revision"] for row in fixed.values()}),1)
        retest = {r["settings"]["scene"]:r for r in records(LIVE / "bite")}
        self.assertEqual(set(retest), {"adds","mixed"})
        self.assertEqual(len({r["revision"] for r in retest.values()}),1)
        for run in retest.values():
            self.assertEqual((run["audit"],run["result"]["guard_own"]),("win","true"))
        mixed = retest["mixed"]["result"]
        self.assertTrue(retest["mixed"]["settings"]["rocks"])
        self.assertEqual((mixed["season"],mixed["phase_start"],mixed["phase_end"],mixed["precipitation"],
                          mixed["hp_lost"]),("spring","dusk","night","true","0"))
        external, = records(LIVE / "trace")
        self.assertEqual((external["audit"],external["result"]["surface_other"]),("unverified_surface","1"))
        path = LIVE / "intercept"
        entry = next(records(path))
        self.assertEqual((entry["settings"]["scene"],entry["audit"]),("adds","win"))
        block = (path / "trials.txt").read_text().split("## ")[1]
        for pattern, replacement in ((r"FIELD damage \S+ wickerbottom","FIELD damage 0 hound"),
                                     (r"FIELD death \S+ true","FIELD death 0 true"),
                                     (r"GUARD hound \S+ true","GUARD hound 1 false")):
            with self.assertRaisesRegex(ValueError,"field damage|hound kill"):
                audit(entry, re.sub(pattern,replacement,block,count=1))

    def test_arena_evidence(self):
        from wag_trace import inspect
        from melee_progress import records, render
        rows = list(records(ARCHIVE))
        self.assertEqual((ARCHIVE/"coverage.md").read_text(), "\n".join(render(rows))+"\n")
        self.assertEqual(len(rows), len({r["seed"] for r in rows}))
        raw = (ARCHIVE/"arena"/"trials.txt").read_text()
        sections = {b.splitlines()[0]: b for b in raw.split("## ")[1:]}
        self.assertEqual(len(sections), 8)
        for row in map(json.loads,(ARCHIVE/"arena"/"receipts.jsonl").read_text().splitlines()):
            block = sections.pop(row["log"].split("#")[1])
            cfg, x = row["settings"], row["result"]
            self.assertEqual(set(row["weapons"]), {"sword_lunarplant"})
            if cfg["boss"] == "wagboss_robot":
                self.assertEqual((x["war_kill"],x["war_successor"],x["war_trades"]), ("true","true","7"))
                report = inspect(block.splitlines())
                self.assertGreater(report["rear_strikes"], 0)
                self.assertGreater(report["leap_walks"], 0)
                self.assertEqual(100-report["reserve"]["orangestaff"],
                    sum(report["casts"][k] for k in ("WAG_BLINK","WAG_BREAK_LOCK","WAG_BEAM")))
                if row["seed"] == "1054653429":
                    self.assertEqual(report["cover_walks"], 3)
                    self.assertEqual(report["rear_strikes"], 31)
                    self.assertEqual(inspect([line for line in block.splitlines()
                        if "sheltered by a leg" not in line])["cover_walks"], 0)
                    crossing = block.split("SCION short crossing")[1].split("action=WAG_ESCAPE")[0]
                    self.assertIn("action=WAG_FLANK", crossing)
                    self.assertEqual(crossing.count("SCION_HIT"),3)
                elif row["seed"] == "503129521":
                    self.assertEqual(report["rear_strikes"],33)
            else:
                self.assertEqual(cfg["boss"], "charlie_boss")
                if row["seed"] == "910312359":
                    self.assertEqual(x["commit_end"], "death")
                    self.assertIn("DUEL patch charlie_boss armor_voidcloth 524->830",block)
                    self.assertIn("from=charlie_boss_runner",block)
                    self.assertEqual(len(re.findall("native action completed .*action=DUEL_HEAL .*target=dragonpie", block)),38)
                if cfg["food"].get("jellybean"):
                    self.assertEqual(row["audit"], "dead")
                    self.assertEqual((x["queen_down"],x["successor"],x["phase"]), ("true","true","2"))
                    self.assertEqual((x["carry_pies"],x["carry_charges"]), ("0","35"))
                    self.assertEqual(x["boss_hp"],"13582")
                    self.assertRegex(block,r"\[Champion\] QUEEN \S+ death 1313\.03 ")
                    self.assertRegex(block,r"\[Champion\] SUCCESSOR \S+ 1326\.20 hp=125 ")
                    self.assertEqual(block.count("[Champion] SHADOW_MEAL dragonpie "),38)
                    self.assertIn("commit_end",x)
                    self.assertIn("dealt",x)
                    self.assertIn("lost_by",x)
                    meals = [line.split() for line in block.splitlines() if line.startswith("[Champion] SHADOW_MEAL jellybean")]
                    self.assertEqual(len(meals), cfg["food"]["jellybean"])
                    self.assertTrue(all(float(y[3])-float(z[3])>=120 for z,y in zip(meals,meals[1:])))
                    self.assertTrue(all(line[4]=="true" for line in meals))
        self.assertFalse(sections)

    def test_live_damage_and_targets(self):
        rows = list(map(json.loads, (ARCHIVE/"receipts.jsonl").read_text().splitlines()))
        raw = (ARCHIVE/"trials.txt").read_text()
        self.assertEqual(len(rows), len({r["log"] for r in rows}))
        self.assertEqual({r["settings"]["boss"] for r in rows if r["audit"] != "error"},
                         {"abomination", "mutatedwarg", "charlie_boss", "worm_boss"})
        for row in rows:
            cfg, result = row["settings"], row["result"]
            label = row["log"].split("#")[1]
            block = raw.split("## "+label+"\n", 1)[1].split("## ", 1)[0]
            self.assertIn("Source "+row["revision"], block)
            self.assertEqual(next(summarize([row]))["outcomes"], {row["audit"]: 1})
            if row["audit"] == "error":
                self.assertIn(row["error"], block)
                continue
            self.assertIn("using seed: "+row["seed"], block)
            self.assertFalse(row["changed_during_trial"])
            for key in ("dart_shots", "boomerang_shots", "bomb_shots", "staff_shots"):
                self.assertEqual(result[key], "0")
            self.assertNotIn("gunpowder", str(cfg))
            self.assertNotIn("mitegland", str(cfg))
            self.assertNotIn("bomb_lunarplant", str(cfg))
            self.assertEqual(result["kit"].split(","), cfg["kit"])
            if cfg["boss"] == "worm_boss":
                if label in {"melee_21","melee_32","melee_33","melee_34","melee_35"}:
                    self.assertEqual(row["audit"], "win")
                if row["audit"] == "win":
                    self.assertEqual(result["worm_owned"], "true")
                    self.assertEqual(result["worm_fatal"], "true")
                    self.assertRegex(block, r"\[Champion\] WORM pickup \S+ \S+ chesspiece_wormboss_sketch")
                    self.assertRegex(block, r"\[Champion\] WORM damage \S+ \S+ wickerbottom -[\d.]+ 0\.00")
                self.assertEqual(len(re.findall(r"\[Champion\] WORM damage \S+ \S+ wickerbottom ", block)), int(result["worm_redirects"]))
            launches = re.findall(r"\[Champion\] PIPE_TARGET (\S+) (\S+)", block)
            hits = re.findall(r"\[Champion\] PIPE_HIT (\S+) (\S+) (\S+)", block)
            self.assertEqual(len(launches), int(result["pipe_shots"]))
            self.assertEqual(len(hits), int(result["pipe_hits"]))
            if cfg["boss"] == "abomination":
                self.assertEqual(cfg["pipeTeeth"], 10)
                self.assertEqual(len(launches), 10)
                self.assertEqual(len(set(launches)), 1)
                self.assertEqual(launches[0][1], "shrouden")
                self.assertEqual([(guid, name) for guid, name, dmg in hits if float(dmg)>0], launches)
                after = block.rsplit("[Champion] PIPE_HIT", 1)[1]
                self.assertIn("target=sword_lunarplant", after)
                self.assertIn("action=DUEL_STRIKE", after)
            else:
                self.assertEqual(launches + hits, [])
                self.assertNotIn("houndstooth_blowpipe", cfg["kit"])
            if cfg["boss"] == "mutatedwarg":
                if label in {"melee_18","melee_28","melee_36","melee_37"}:
                    self.assertEqual((row["audit"], result["dealt"]), ("win", "sword_lunarplant:53/3010"))
                if label == "melee_38":
                    self.assertEqual((row["audit"], result["mutant_other"], result["boss_hp"]), ("fled", "5", "131"))
                    self.assertEqual(len(re.findall(r"\[Champion\] MUTANT damage \S+ (?:mutated)?hound ", block)), 5)
                if label == "melee_29":
                    self.assertEqual((row["audit"], result["dealt"]), ("fled", "sword_lunarplant:5/284"))
                    self.assertIn("action=DUEL_VARG_SPACE", block)
                    self.assertIn("action=RETREAT_RAID", block)
                if row["audit"] == "win":
                    self.assertEqual(result["mutant_fatal"], "true")
                    self.assertEqual(result["mutant_other"], "0")
                    self.assertRegex(result["dealt"], r"^sword_lunarplant:\d+/\d+$")
            if label == "melee_26":
                self.assertEqual(block.count("action=DUEL_BURROW_BLINK"), 7)
                self.assertEqual(block.count("action=DUEL_BEAM_BLINK"), 28)
                self.assertEqual(result["last_beam_charges"], "0")
            if label == "melee_27":
                self.assertEqual(block.count("action=DUEL_VINE_BLINK"), 16)
                self.assertEqual(block.count("DUEL patch charlie_boss "), 6)
                self.assertEqual(result["successor"], "false")
