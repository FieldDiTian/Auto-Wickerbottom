"""Exercise the real argument parser without launching game worlds."""
from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import subprocess
import tempfile
import unittest

from boss_report import summarize
from champion_world import parse_receipt
from boss_coverage import ARCHIVE, report, coverage
from boss_cases import CASES, SCENES
from boss_suite import command, plan, run
from boss_packing import DOCS, packed, render


class BossSuiteTests(unittest.TestCase):
    def test_tribute_uses_a_summer_spawner(self):
        for key,scene in (("antlion","summer"),("antlion","night"),("antlion","winter"),
                          ("antlion","mixed"),("warg","summer")):
            cmd = command(key,[scene],10)+["--antlion-tribute","--dry-run"]
            result = subprocess.run(cmd,capture_output=True,text=True)
            if key=="antlion" and scene in {"summer","night"}:
                cfg=json.loads(result.stdout)
                self.assertTrue(cfg["hunt"] and cfg["antTribute"] and cfg["surfaceProof"])
                self.assertEqual((cfg["season"],cfg["kit"].count("heatrock"),cfg["worn"]),
                                 ("summer",2,["deserthat"]))
            else:
                self.assertEqual(result.returncode,2)
                self.assertIn("--antlion-tribute requires",result.stderr)

    def test_tribute_does_not_duplicate_stones_or_leak_night_food(self):
        args=command("antlion",["night","summer"],10)+["--antlion-tribute","--dry-run"]
        night,day=map(json.loads,subprocess.check_output(args,text=True).splitlines())
        for settings in (night,day):
            self.assertEqual(settings["kit"].count("heatrock"),2)
            self.assertEqual(settings["food"]["frozenbananadaiquiri"],4)
        self.assertEqual(night["food"]["wormlight"],4)
        self.assertNotIn("wormlight",day["food"])

    def test_crop_is_lordfruitfly_only(self):
        for key in ("lordfruitfly","warg"):
            cmd = command(key,["mixed"],10)+["--crop-spawn","--dry-run"]
            result = subprocess.run(cmd,capture_output=True,text=True)
            if key=="lordfruitfly":
                cfg = json.loads(result.stdout)
                self.assertTrue(cfg["cropSpawn"] and cfg["surfaceProof"])
            else:
                self.assertEqual(result.returncode,2)
                self.assertIn("--crop-spawn requires",result.stderr)

    def test_nest_is_spring_only(self):
        for key,scene in [("moose","winter"), ("warg","spring"), ("moose","mixed")]:
            cmd = command(key,[scene],10)+["--moose-nest","--dry-run"]
            result = subprocess.run(cmd,capture_output=True,text=True)
            if key=="moose" and scene=="mixed":
                cfg=json.loads(result.stdout)
                self.assertTrue(cfg["mooseNest"] and cfg["surfaceProof"])
                self.assertEqual((cfg["season"],cfg["nestCalls"]),("spring",5))
            else:
                self.assertEqual(result.returncode,2)
                self.assertIn("--moose-nest requires",result.stderr)

    def test_field_season(self):
        for season in ("winter", "summer", "spring", "autumn"):
            cmd = command("bearger", ["night","dusk","rocks","adds"], 10)
            cfgs = list(map(json.loads, subprocess.check_output(
                cmd + ["--field-season", season, "--dry-run"], text=True).splitlines()))
            self.assertEqual([c["scene"] for c in cfgs], ["night","dusk","rocks","adds"])
            for cfg in cfgs:
                self.assertEqual(cfg["fieldSeason"],season)
                for key, value in {**SCENES[season], **SCENES[cfg["scene"]]}.items():
                    self.assertEqual(cfg[key],value)
                self.assertTrue(cfg["surfaceProof"])
                self.assertIn("minerhat",cfg["kit"])
        for boss, scene in (("moose","night"), ("bearger","mixed"), ("spiderqueen","summer"), ("abomination","night")):
            cmd = command(boss, [scene], 10) + ["--field-season","winter","--dry-run"]
            ret = subprocess.run(cmd, text=True, capture_output=True)
            self.assertEqual(ret.returncode,2)
            self.assertRegex(ret.stderr, "Moose/Goose leaves|--field-season requires")

    def test_matrix(self):
        matrix = {(r["boss"], r["scene"]): r for r in plan(CASES, list(SCENES), 1)}
        self.assertEqual(len(matrix), len(CASES) * len(SCENES))
        for (key, scene), row in matrix.items():
            if "skip" in row:
                if key == "moose":
                    self.assertIn(scene, ("summer", "autumn", "winter"))
                else:
                    self.assertIn(scene, ("dusk", "mixed"))
                self.assertNotIn("settings", row)
                continue
            cfg = row["settings"]
            self.assertEqual((cfg["boss"], cfg["scene"], cfg["timescale"]), (key, scene, 1))
            self.assertNotIn(cfg["arena"], ("cave_proxy", "ice_proxy", "ocean"))
            self.assertTrue(cfg["kit"])
            self.assertNotIn("replay", cfg)
            self.assertEqual(cfg["startStage"], 1)
        def sample(key):
            return matrix[key, "baseline"]["settings"]
        self.assertEqual(sample("champion")["arena"], "moon_device")
        self.assertIn("orangestaff", sample("champion")["kit"])
        self.assertEqual(sample("crabking")["arena"], "reef")
        self.assertTrue(sample("malbatross")["leak"])
        self.assertTrue(sample("sharkboi")["iceTrade"])
        self.assertTrue(sample("charlie_boss")["shadowChain"])
        self.assertTrue(sample("wagboss_robot")["wagBuild"])
        self.assertTrue(sample("wagboss_robot")["wagChain"])
        for scene in SCENES:
            case = matrix["wagboss_robot", scene]
            kit = case["settings"]["kit"]
            self.assertEqual(kit.count("cane"),1)
            climate = "frozenbananadaiquiri" if scene=="summer" else "firenettles_dried"
            self.assertEqual(kit.count("orangestaff"),5)
            self.assertEqual(case["settings"]["food"][climate],10)
            self.assertNotIn("darts",case["settings"])
            self.assertEqual(kit.count("sword_lunarplant"),3)
            self.assertNotIn("bundlewrap",kit)
            if scene=="mixed":
                self.assertEqual(case["settings"]["wagGuard"],"scion")
            elif scene=="adds":
                self.assertNotIn("wagGuard",case["settings"])
            self.assertEqual(case["settings"]["food"]["wormlight"], 8)
            self.assertEqual(case["settings"]["food"]["lunarplant_kit"], 20)
            self.assertEqual(case["settings"]["food"]["dragonpie"], 40)
            self.assertEqual(case["settings"]["food"]["vegstinger"], 40)
            self.assertIn("krampus_sack", case["settings"]["worn"])
            self.assertIn("lunarplanthat", case["settings"]["worn"])
            self.assertNotIn("wagWrap",case["settings"])
        for case in matrix.values():
            cfg=case.get("settings",{})
            self.assertNotIn("bombs",cfg)
            self.assertNotIn("darts", cfg)
            if cfg.get("pipeTeeth") or "houndstooth_blowpipe" in cfg.get("kit",[]):
                queen = cfg["boss"] == "charlie_boss"
                self.assertEqual(cfg["pipeTeeth"],20 if queen else 10)
                self.assertEqual(cfg["kit"].count("houndstooth_blowpipe"),1)
                self.assertIn(cfg["boss"],{"abomination","charlie_boss"})
                self.assertEqual(cfg["members"],["charlie_boss","shrouden"] if queen else ["shrouden"])
                self.assertEqual(cfg["kit"].count("voidcloth_boomerang"),int(queen))
            self.assertNotIn("blowdart",str(cfg))
            for name in ("gunpowder","mitegland","bomb_lunarplant","firegland","boomerang","firestaff","icestaff","staff_lunarplant","staff_tornado","slingshot"):
                supplies = [*cfg.get("kit", []), *cfg.get("books", []), *cfg.get("worn", []), *cfg.get("food", {})]
                if name=="firestaff" and cfg.get("boss")=="mutateddeerclops":
                    self.assertEqual(supplies.count(name),1)
                    continue
                self.assertNotIn(name, supplies)
                if cfg.get("boss") != "charlie_boss":
                    self.assertNotIn("voidcloth_boomerang", supplies)
        for key in ("leif", "leif_sparse", "lordfruitfly", "antlion", "deerclops", "spiderqueen", "bearger", "moose", "warg"):
            self.assertTrue(sample(key)["surfaceProof"])
            self.assertIn("minerhat", sample(key)["kit"])
            self.assertIn("--field-light", matrix[key, "night"]["flags"])
        for key in ("mutatedbearger", "mutateddeerclops", "mutatedwarg"):
            self.assertTrue(sample(key)["mutantProof"])
            self.assertIn("minerhat", sample(key)["kit"])
            self.assertEqual(matrix[key, "night"]["scope"], "combat")
        for scene in SCENES:
            case = matrix["mutatedwarg", scene]
            self.assertEqual(case["scope"], "combat")
            self.assertEqual(case["settings"]["kit"].count("orangestaff"), 1)
            self.assertNotIn("voidcloth_boomerang",case["settings"]["kit"])
            self.assertEqual(case["settings"]["food"]["firenettles_dried"], 4)
        self.assertNotIn("darts",sample("antlion"))
        self.assertEqual(sample("mutateddeerclops")["food"]["firenettles_dried"], 4)
        self.assertTrue(sample("towers")["vaultKey"])
        self.assertTrue(sample("twins")["terrarium"])
        self.assertTrue(matrix["twins","night"]["settings"]["duskRecall"])
        self.assertTrue(matrix["eyeofterror","mixed"]["settings"]["duskRecall"])
        for key in ("eyeofterror","twins"):
            self.assertTrue(sample(key)["guideBox"] and sample(key)["huntBox"])
            self.assertEqual(sample(key)["kit"].count("nightmarefuel"),int(key=="twins"))
            self.assertEqual(matrix[key,"winter"]["settings"]["food"]["firenettles_dried"],6)
            self.assertEqual(matrix[key,"summer"]["settings"]["food"]["frozenbananadaiquiri"],6)
            self.assertNotIn("firenettles_dried",sample(key)["food"])
        self.assertIn("skip", matrix["fuelweaver", "mixed"])
        self.assertIn("skip", matrix["moose", "winter"])
        self.assertEqual(matrix["moose", "night"]["scope"], "combat")
        for key in ("moose", "spiderqueen", "bearger", "deerclops"):
            self.assertIn("minerhat", sample(key)["kit"])
            self.assertNotIn("lantern", sample(key)["kit"])
        self.assertEqual(sample("deerclops")["food"]["firenettles_dried"], 4)
        self.assertEqual(sample("bearger")["food"]["shroomcake"], 10)
        self.assertEqual(sample("bearger")["food"]["firenettles_dried"], 4)
        self.assertIn("skip", matrix["stalker", "dusk"])
        self.assertEqual(packed(sample("champion"))["moonglass_charged"], 20)
        self.assertEqual(packed(sample("malbatross"))[sample("malbatross")["spinner"]], 1)
        self.assertEqual(packed(sample("abomination"))["houndstooth"],10)
        self.assertEqual(sample("charlie_boss")["food"]["jellybean"],9)
        self.assertEqual(sample("abomination")["food"]["jellybean"],9)
        for key,swords,kits,staves in (("abomination",2,10,4),("charlie_boss",2,20,3)):
            gear=packed(sample(key))
            gear.update(sample(key)["worn"])
            self.assertEqual(gear["armor_voidcloth"], 2)
            self.assertEqual((gear["sword_lunarplant"],gear["voidcloth_kit"],gear["orangestaff"]),
                             (swords,kits,staves))
        self.assertEqual((DOCS/"reports/boss_packing.md").read_text(), "\n".join(render(matrix.values()))+"\n")

    def test_seasonal_archive(self):
        records = [json.loads(line) for line in (ARCHIVE/"seasonal.jsonl").read_text().splitlines()]
        for row in records:
            with self.subTest(trial=row["log"]):
                self.assertEqual(next(summarize([row]))["outcomes"], {row["audit"]: 1})
        for boss in ("moose", "deerclops", "bearger", "spiderqueen"):
            guard = next(r for r in records if r["settings"]["boss"] == "moose"
                         and r["settings"].get("adds") and r["audit"] == "win")
            tampered = dict(guard, settings={**guard["settings"], "boss": boss},
                            result={**guard["result"], "boss": boss, "guard_own": "false"})
            self.assertEqual(next(summarize([tampered]))["outcomes"], {"unconfirmed_guard": 1})
        bear = next(r for r in records if r["settings"].get("bearCakes")
                    and r["settings"]["scene"] == "winter" and r["audit"] == "win")
        self.assertGreater(int(bear["result"]["bear_yawns"]), 0)
        for key, value in (("bear_cakes", "0"), ("bear_missed", "true"), ("bear_sleep", "true")):
            bad = dict(bear, result={**bear["result"], key: value})
            self.assertEqual(next(summarize([bad]))["outcomes"], {"unguarded_yawn": 1})

    def test_mutant_proof(self):
        rows = [json.loads(line) for line in (ARCHIVE / "mutants.jsonl").read_text().splitlines()]
        for row in rows:
            self.assertEqual(next(summarize([row]))["outcomes"], {row["audit"]: 1})
        # Historical trials did not require per-hit attribution.
        old = next(r for r in rows if not r["settings"].get("mutantProof") and r["audit"] == "win")
        strict = dict(old, settings={**old["settings"], "mutantProof": True})
        self.assertEqual(next(summarize([strict]))["outcomes"], {"unverified_mutant": 1})
        good = dict(old["result"], mutant_full="true", mutant_fatal="true", mutant_hits="42", mutant_other="0")
        self.assertEqual(next(summarize([dict(strict, result=good)]))["outcomes"], {"win": 1})
        for k, value in (("mutant_full", "false"), ("mutant_hits", "0"), ("mutant_other", "1"), ("mutant_fatal", "false")):
            bad = dict(strict, result={**good, k: value})
            self.assertEqual(next(summarize([bad]))["outcomes"], {"unverified_mutant": 1})

    def test_mutant_damage_sources_match_server_events(self):
        blocks = {b.splitlines()[0]: b.splitlines()[1:]
                  for b in (ARCHIVE / "trials.txt").read_text().split("## ")[1:] if b.startswith("mut_")}
        for row in map(json.loads, (ARCHIVE / "mutants.jsonl").read_text().splitlines()):
            if not row["settings"].get("mutantProof"):
                continue
            ref = row["log"].split("#")[1]
            result = row["result"]
            events = [s.split("MUTANT ")[1].split() for s in blocks[ref] if s.startswith("[Champion] MUTANT ")]
            self.assertEqual(events[0][0], "target")
            target = events[0][1]
            own_fire = False
            direct = burns = outside = 0
            for e in events:
                self.assertEqual(e[1], target)
                if e[0] == "ignite":
                    own_fire = e[2] == "true"
                elif e[0] == "extinguish":
                    own_fire = False
                elif e[0] == "damage":
                    if e[6] != "true":
                        outside += 1
                    elif e[2] == "wickerbottom":
                        direct += 1
                    else:
                        self.assertTrue(own_fire)
                        self.assertEqual(e[2:4], ["nil", "fire"])
                        burns += 1
            self.assertEqual(int(result["mutant_hits"]), direct + burns)
            self.assertEqual(int(result["mutant_other"]), outside)
            self.assertEqual(int(result.get("mutant_burn", 0)), burns)
            if row["audit"] == "win":
                self.assertEqual(outside, 0)
                self.assertEqual(sum(e[:3] == ["death", target, "true"] for e in events), 1)
            if "mutant_glands" in result:
                active = sum(s.startswith("[Champion] TEMP_MEAL mitegland ") and s.endswith(" true")
                             for s in blocks[ref])
                self.assertEqual(active, int(result["mutant_glands"]))

    def test_supply_and_field_receipts(self):
        rows = list(map(json.loads, (ARCHIVE / "supply.jsonl").read_text().splitlines()))
        blocks = {b.splitlines()[0]: b.splitlines()[1:]
                  for b in (ARCHIVE / "trials.txt").read_text().split("## ")[1:]
                  if b.startswith(("field2_", "wag_"))}
        for row in rows:
            name = row["log"].split("#")[1]
            with self.subTest(name=name):
                self.assertFalse(row["changed_during_trial"])
                self.assertEqual(next(summarize([row]))["outcomes"], {row["audit"]: 1})
                result = row["result"]
                receipt, = [s for s in blocks[name] if s.startswith("[Champion] TRIAL ")]
                self.assertEqual(parse_receipt(receipt), result)
                if not row["settings"].get("surfaceProof"):
                    continue
                events = [s.split("FIELD ")[1].split() for s in blocks[name] if s.startswith("[Champion] FIELD ")]
                target, = [e for e in events if e[0] == "target"]
                self.assertEqual(target[2], row["settings"]["boss"])
                self.assertTrue(all(e[1] == target[1] for e in events))
                hits = [e for e in events if e[0] == "damage"]
                own = sum(e[2] == "wickerbottom" and e[5] == "true" for e in hits)
                self.assertEqual(int(result["surface_hits"]), own)
                self.assertEqual(int(result["surface_other"]), len(hits) - own)
                if row["audit"] == "win":
                    self.assertEqual(target[-1], "true")
                    self.assertEqual(sum(e[:3] == ["death", target[1], "true"] for e in events), 1)
                    self.assertEqual(own, len(hits))
                    bad = dict(row, result=dict(result, surface_other="1"))
                    self.assertEqual(next(summarize([bad]))["outcomes"], {"unverified_surface": 1})

    def test_attempts_and_wins_are_separate(self):
        outcomes, _, attempts = coverage(ARCHIVE)
        for key, (total, wins) in outcomes.items():
            self.assertEqual(sum(attempts[key].values()), total)
            self.assertFalse(wins - attempts[key])
        self.assertGreater(attempts["wagboss_robot"]["night"], 0)
        self.assertGreater(attempts["wagboss_robot"]["spring"], outcomes["wagboss_robot"][1]["spring"])

    def test_coverage_matches_the_published_receipts(self):
        text = io.StringIO()
        with redirect_stdout(text):
            report()
        self.assertEqual((ARCHIVE / "coverage.md").read_text(), text.getvalue())

    def test_refuses_to_overwrite_or_merge(self):
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / "receipts.jsonl"
            target.write_text("test")
            with self.assertRaises(FileExistsError):
                run([], 1, target)
            self.assertEqual(target.read_text(), "test")
