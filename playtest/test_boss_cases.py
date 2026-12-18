"""Run from the project root with python3 playtest/test_boss_cases.py."""
import os
from pathlib import Path
import unittest
import json
import subprocess
import sys

from boss_cases import CASES, GROUPS, SCENES, config, verify
from combat_probe_world import lua_value
from champion_world import parse_receipt, code_id
from boss_report import season_matrix, summarize


class BossCases(unittest.TestCase):
    @staticmethod
    def melee_kit(settings):
        stock=dict(settings)
        stock.pop("darts")
        return stock

    def test_shadow_chain_requires_both_bosses_and_native_finale(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--dry-run", "--shadow-chain", "--boss"]
        self.assertNotEqual(subprocess.run(cmd+["abomination"], capture_output=True).returncode, 0)
        settings = json.loads(subprocess.check_output(cmd+["charlie_boss"]))
        self.assertEqual(settings["members"], ["charlie_boss", "shrouden"])
        self.assertEqual(settings["insert"], 60)
        self.assertTrue(settings["checkQueen"] and settings["checkFinale"])
        result = dict(boss="charlie_boss", outcome="win", phase="2", phase_start="night",
                      scene="baseline", season=settings["season"], arena="shadow_arena",
                      required="2", defeated="2", native_room="true", queen_down="true", successor="true",
                      eye_final="true", shadow_event="true", mission_event="true", commit_end="victory",
                      own_stomps="12", stomps="12")
        def score(**changes):
            return next(summarize([dict(settings=settings, result={**result, **changes})]))["outcomes"]
        self.assertEqual(score(), {"win": 1})
        summary = next(summarize([dict(settings=settings, result=result)]))
        self.assertEqual(summary["shadow_chain"], {"full_clear": 1})
        for field in ("queen_down", "successor", "phase", "stomps", "mission_event", "defeated"):
            self.assertEqual(score(**{field: "1"}), {"incomplete": 1})

    def test_chain_does_not_credit_partial_queen_damage(self):
        archive = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        row = next(r for r in map(json.loads, (archive/"shadow_chain.jsonl").read_text().splitlines())
                   if r["log"] == "trials.txt#queen_98_1")
        block = (archive/"trials.txt").read_text().split("## queen_98_1\n")[1].split("## ")[0]
        hits = [e.split() for e in block.splitlines() if e.startswith("[Champion] BLAST ")]
        self.assertEqual(len({h[2] for h in hits}), int(row["result"]["bomb_hits"]))
        self.assertEqual(sum(float(h[3]) for h in hits), 880)
        self.assertGreaterEqual(row["settings"]["bombs"] - int(row["result"]["bomb_shots"]), 120)
        self.assertEqual(row["result"]["queen_down"], "false")
        self.assertEqual(row["result"]["successor"], "false")
        self.assertEqual(next(summarize([row]))["shadow_chain"], {"no_verified_transition": 1})
        self.assertEqual(next(summarize([row]))["outcomes"], {"dead": 1})

    def test_real_chain_carries_armor_and_charges_without_a_clear(self):
        archive = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        row = next(r for r in map(json.loads, (archive/"shadow_chain.jsonl").read_text().splitlines())
                   if r["log"] == "trials.txt#queen_101_1")
        block = (archive/"trials.txt").read_text().split("## queen_101_1\n")[1].split("## ")[0]
        before, after = block.split("[Champion] SUCCESSOR ")
        self.assertIn("[Champion] QUEEN ", before)
        self.assertIn("COMMIT bind shrouden stage=2/2", after)
        self.assertEqual(before.count("action=DUEL_REPAIR"), 2)
        self.assertIn("DUEL patch shrouden voidclothhat 230->830 kits=8->7", after)
        self.assertEqual(row["settings"]["kit"].count("voidcloth_kit"), 10)
        carry = parse_receipt(after.splitlines()[0])
        report = next(summarize([row]))
        for name, amount in dict(charges=39, bombs=124, pies=20, drinks=8, berries=5,
                                 kits=8, sword=47, head=230, body=830).items():
            key = "carry_" + name
            self.assertEqual(carry[key], str(amount))
            self.assertEqual(report["observed"][key], dict(n=1, min=amount, max=amount))
        self.assertEqual(row["result"]["defeated"], "1")
        self.assertEqual(report["outcomes"], {"dead": 1})
        self.assertEqual(report["order_handoff"], {"unconfirmed": 1})
        self.assertEqual(report["shadow_chain"], {"successor_without_clear": 1})
        cell = next(season_matrix([row]))["seasons"]["autumn"]
        self.assertEqual(cell["shadow_chain"], report["shadow_chain"])

    def test_queen_handoff_blocks_sorting_and_repairs_broken_robe(self):
        archive = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        raw = (archive/"trials.txt").read_text()
        old = raw.split("## queen_102_1\n")[1].split("## ")[0]
        self.assertIn("action=SORT_weapon", old)
        self.assertIn("target=orangestaff", old.split("action=SORT_weapon")[1].splitlines()[0])
        block = raw.split("## queen_104_1\n")[1].split("## ")[0]
        self.assertIn("TASK survive_boss_transition waiting", block)
        self.assertNotIn("SORT_weapon", block)
        events = [parse_receipt(line) for line in block.splitlines()
                  if line.startswith(("[Champion] QUEEN ", "[Champion] SUCCESSOR "))]
        self.assertEqual(len(events), 2)
        for item in ("charges", "bombs", "kits", "pies", "salads", "berries"):
            self.assertEqual(events[0]["carry_" + item], events[1]["carry_" + item])
        self.assertEqual(events[1]["carry_charges"], "37")
        self.assertEqual(events[1]["carry_body"], "0")
        self.assertIn("DUEL patch shrouden armor_voidcloth 0->830 kits=10->9", block)
        self.assertIn("DUEL patch shrouden voidclothhat 10->830 kits=9->8", block)
        self.assertIn("action=BOSS_ARMOR", block)

    def test_installed_index(self):
        scripts = Path(os.environ.get("DST_SCRIPTS", Path.home()/".local/share/dst-scripts/scripts"))
        if not scripts.is_dir():
            self.skipTest("set DST_SCRIPTS to check the local scrapbook")
        self.assertEqual(verify(scripts), 41)

    def test_manual_and_matrix(self):
        manual = (Path(__file__).resolve().parents[1]/"docs/BOSS_COMBAT.md").read_text()
        for key in CASES:
            self.assertIn(f"`{key}`", manual)
            for scene in SCENES:
                settings = config(key, scene)
                self.assertEqual(settings["members"], CASES[key])
                self.assertIn("members={", lua_value(settings))
                self.assertIn(settings["season"], ("autumn", "winter", "spring", "summer"))

    def test_result_fields(self):
        fields = parse_receipt("[Champion] TRIAL 1.00 phases=p1=4;p2=8 books= commit_end=withdraw: armor gone insert=true/head_kept=true")
        self.assertEqual(fields, dict(phases="p1=4;p2=8", books="", commit_end="withdraw: armor gone", insert="true/head_kept=true"))

    def test_diagnostics_and_duplicate_seeds(self):
        row = dict(settings=dict(boss="champion", scene="summer"), revision=code_id(),
                   build="765779", seed="4", result=dict(boss="champion", scene="summer",
                   defeated="1", required="1", phase="3", outcome="win"))
        scores = list(summarize([dict(row, seed=str(i)) for i in range(29)]))
        self.assertGreaterEqual(scores[0]["perfect_run_lower95"], .9)
        self.assertIsNone(next(summarize([row, row]))["perfect_run_lower95"])
        self.assertIsNone(next(summarize([dict(row, changed_during_trial=True)]))["perfect_run_lower95"])
        replay = dict(row, settings={**row["settings"], "replay": "debug-world"})
        summary = next(summarize([replay]))
        self.assertTrue(summary["replay"] and summary["tracked"])
        self.assertIsNone(summary["perfect_run_lower95"])
        self.assertEqual(len(list(summarize([row, dict(row, revision="another")]))), 2)
        for field, value, outcome in [("phase", "2", "incomplete"), ("start_stage", "3", "stage_clear"),
                                      ("required", "2", "incomplete")]:
            trial = dict(row, result={**row["result"], field: value})
            self.assertEqual(next(summarize([trial]))["outcomes"], {outcome: 1})

    def test_hunt_requires_both_mark_and_kill(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--hunt", "--dry-run", "--boss"]
        self.assertNotEqual(subprocess.run(cmd+["twins"], capture_output=True).returncode, 0)
        cfg = json.loads(subprocess.check_output(cmd+["warg"]))
        self.assertTrue(cfg["hunt"])
        self.assertTrue(cfg["surfaceProof"])
        end = dict(surface_full="true", surface_fatal="true", surface_other="0", surface_hits="31",
                   boss="warg", outcome="win", scene="baseline", arena="surface", season="autumn",
                   phase_start="day", defeated="1", required="1")
        def outcome(**fields):
            return next(summarize([dict(settings=cfg, result=dict(end, **fields))]))["outcomes"]
        self.assertEqual(outcome(hunt_kills="1"), {"unconfirmed_hunt": 1})
        self.assertEqual(outcome(hunt_marked="true", hunt_kills="0"), {"unconfirmed_hunt": 1})
        self.assertEqual(outcome(hunt_marked="true", hunt_kills="1"), {"win": 1})

    def test_eye_box_checks_native_loot_and_return(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--dry-run", "--boss"]
        for invalid in (["warg", "--terrarium"], ["eyeofterror", "--night-segs", "4"],
                        ["eyeofterror", "--terrarium", "--return-night"]):
            self.assertNotEqual(subprocess.run(cmd+invalid, capture_output=True).returncode, 0)
        cfg = json.loads(subprocess.check_output(cmd+["eyeofterror", "--terrarium", "--night-segs",
                                                      "4", "--return-night"]))
        self.assertTrue(cfg["cycle"] and cfg["terrarium"] and cfg["returnNight"])
        self.assertEqual(cfg["nightSegs"], 4)
        result = dict(boss="eyeofterror", scene="baseline", arena="surface", season="autumn",
                      phase_start="night", outcome="win", defeated="1", required="1",
                      terrarium_spawn="15.3", loot_confirmed="true", box_cooldown="true",
                      eye_depart_hp="600", eye_return="495.3", eye_return_hp="600",
                      kill_time="526.3", eye_return_hit="true")
        def outcome(**changes):
            return next(summarize([dict(settings=cfg, result={**result, **changes})]))["outcomes"]
        self.assertEqual(outcome(), {"win": 1})
        for field in ("terrarium_spawn", "loot_confirmed", "box_cooldown"):
            self.assertEqual(outcome(**{field: "-"}), {"unconfirmed_terrarium": 1})
        for broken in (dict(eye_return="-"), dict(eye_return="10"), dict(eye_depart_hp="0"),
                       dict(eye_return_hp="nan"), dict(kill_time="300")):
            self.assertEqual(outcome(**broken), {"no_return_clear": 1})
        self.assertEqual(outcome(eye_return_hit="false"), {"no_return_clear": 1})
        self.assertEqual(outcome(outcome="departed"), {"departed": 1})

    def test_toad_requires_matching_cap_variant_and_owned_rewards(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")), "--dry-run", "--cap", "--boss"]
        self.assertNotEqual(subprocess.run(cmd[:-2]+["--boss","toadstool_dark","--cap-chest"],
                                            capture_output=True).returncode,0)
        for args in (["daywalker"], ["toadstool", "--scene", "dusk"], ["toadstool_dark", "--prison"]):
            self.assertNotEqual(subprocess.run(cmd+args, capture_output=True).returncode, 0)
        for boss in ("toadstool", "toadstool_dark"):
            cfg = json.loads(subprocess.check_output(cmd+[boss]))
            self.assertEqual((cfg["arena"],cfg["phase"]), ("cap","night"))
            dark = boss == "toadstool_dark"
            result = dict(boss=boss, scene="baseline", arena="cap", season=cfg["season"], phase_start="night",
                          defeated="1", required="1", outcome="win", commit=boss, commit_end="victory",
                          cap_dark=str(dark).lower(), cap_skins="2" if dark else "1", cap_chopped="true",
                          cap_emerged="true", cap_counter="true", cap_timer="true", cap_kill="true",
                          cap_owned="true", loot_confirmed="true", cap_hits="12", cap_blasts="0", cap_powder_left="0", cap_bombs_left="0")
            def score(**changes):
                return next(summarize([dict(settings=cfg, result={**result, **changes})]))["outcomes"]
            self.assertEqual(score(), {"win":1})
            for field in ("commit","commit_end","cap_dark","cap_skins","cap_chopped","cap_emerged",
                          "cap_counter","cap_timer","cap_kill","cap_owned","loot_confirmed"):
                self.assertEqual(score(**{field:"-"}), {"unconfirmed_toad":1})
            self.assertEqual(score(cap_dark=str(not dark).lower()), {"unconfirmed_toad":1})

            cfg["capChest"] = True
            self.assertEqual(score(), {"unverified_supply":1})
            result.update(cap_store="true",cap_balanced="true",cap_visits="2")
            self.assertEqual(score(), {"win":1})
            for field in ("cap_store","cap_balanced","cap_visits"):
                self.assertEqual(score(**{field:"0"}), {"unverified_supply":1})

    def test_reef_requires_native_king_and_two_loot_chains(self):
        root=Path(__file__).resolve().parent
        cmd=[sys.executable,str(root/"champion_world.py"),"--dry-run","--reef","--boss"]
        for args in (["malbatross"],["crabking","--hunt"]):
            self.assertNotEqual(subprocess.run(cmd+args,capture_output=True).returncode,0)
        cfg=json.loads(subprocess.check_output(cmd+["crabking"]))
        self.assertEqual(cfg["arena"],"reef")
        self.assertEqual(cfg["kit"].count("hermit_pearl"),1)
        self.assertEqual(cfg["kit"].count("greengem"),8)
        self.assertGreaterEqual(cfg["food"]["wormlight"],1)
        for key in ("hermit_cracked_pearl","moon_altar_crown"):
            self.assertNotIn(key,cfg["kit"])
        archive=root.parent/"docs/reports/boss-20261217"
        rows=list(map(json.loads,(archive/"crab.jsonl").read_text().splitlines()))
        win=next(r for r in rows if r["result"]["outcome"]=="win")
        def score(**changes):
            return next(summarize([dict(win,result={**win["result"],**changes})]))["outcomes"]
        self.assertEqual(score(),{"win":1})
        for key in ("reef_native","reef_trades","reef_armed","reef_own","reef_pearl","reef_hoist","reef_stowed",
                    "reef_rows","reef_hull","reef_aboard","commit_end"):
            self.assertNotIn("win",score(**{key:"0"}),key)
        for change in (dict(reef_leaks="true"),dict(reef_hull="nan"),dict(reef_trades="8"),dict(boss_hp="1"),dict(arena="ocean")):
            self.assertNotIn("win",score(**change))

        win=next(r for r in rows if r["result"]["outcome"]=="win" and "reef_zero" in r["result"])
        for key in ("reef_zero","reef_death"):
            self.assertNotIn("win",score(**{key:"false"}))

    def test_device_requires_construction_and_all_phases(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--moon-device", "--dry-run", "--boss"]
        for args in (["crabking"], ["champion", "--start-stage", "2"]):
            run = subprocess.run(cmd + args, capture_output=True, text=True)
            self.assertNotEqual(run.returncode, 0)
            self.assertIn("--moon-device requires", run.stderr)
        cfg = json.loads(subprocess.check_output(cmd + ["champion"]))
        self.assertEqual(cfg["arena"], "moon_device")
        self.assertEqual(cfg["members"], ["alterguardian_phase1"])
        self.assertEqual(cfg["kit"].count("moonglass_charged"), 20)
        self.assertEqual(cfg["kit"].count("moonstorm_static_item"), 1)
        self.assertEqual(cfg["kit"].count("moonrockseed"), 1)
        self.assertIn("goldenpickaxe", cfg["kit"])
        self.assertIn("minerhat", cfg["kit"])
        self.assertFalse(any("amulet" in k or "alterguardianhat" in k for k in cfg["kit"] + cfg["worn"]))

    def test_device_recorded_kit_matches_native_start(self):
        archive = Path(__file__).resolve().parent.parent / "docs/reports/boss-20261217"
        rows = {r["log"]: r for r in map(json.loads, (archive/"device.jsonl").read_text().splitlines())}
        reference = rows["trials.txt#device_31_1"]
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--dry-run", "--boss", "champion", "--moon-device", "--recorded-kit",
               "--scene", "autumn", "--limit", "3800", "--insert", "60", "--trace", "--timescale", "24"]
        settings = json.loads(subprocess.check_output(cmd))
        self.assertEqual(settings, reference["settings"])
        # A recorded loadout must not reuse a world or merge dissimilar versions.
        batch = [rows[f"trials.txt#device_{n}_1"] for n in range(35, 39)]
        for row in batch:
            for key in ("kit", "food", "worn", "books"):
                self.assertEqual(row["settings"][key], settings[key])
        group, = season_matrix(batch)
        self.assertTrue(group["distinct_tracked_worlds"])
        self.assertEqual(group["missing"], [])
        self.assertEqual(len(list(season_matrix([reference, *batch]))), 2)

    def test_device_native_receipts(self):
        archive = Path(__file__).resolve().parent.parent / "docs/reports/boss-20261217"
        rows = list(map(json.loads, (archive/"device.jsonl").read_text().splitlines()))
        blocks = {s.splitlines()[0]: s for s in (archive/"trials.txt").read_text().split("## ")[1:]}
        wins = [r for r in rows if r["result"]["outcome"] == "win" and not r["changed_during_trial"]]
        self.assertTrue(wins)
        for r in rows:
            tag = r["log"].split("#")[1]
            if tag in ("device_22_1", "device_25_1"):
                self.assertEqual(r["result"]["outcome"], "incomplete_moon")
                self.assertIn("MOON end moon timeout loot 0.00 3.00 2.00 0.00", blocks[tag])
        # Trial 26 reached the native endpoint before the summary crashed.
        # Check the events and retain the launcher's error outcome.
        failed = next(r for r in rows if r["log"] == "trials.txt#device_26_1")
        self.assertEqual(failed["result"]["outcome"], "error")
        for row in [failed, *wins]:
            if row is not failed:
                self.assertEqual(next(summarize([row]))["outcomes"], {"win": 1})
                self.assertEqual(row["result"]["order_promoted"], "true")
                self.assertEqual(row["result"]["order_early"], "false")
            block = blocks[row["log"].split("#")[1]]
            def events(name):
                tag = "]: [Champion] MOON " + name + " "
                return [line.split(tag)[1].split() for line in block.splitlines() if tag in line]
            site, count, slots, builder = events("site")[0]
            self.assertEqual((count, builder), ("0.00", "true"))
            self.assertLessEqual(float(slots), 15)
            pays = events("pay")
            self.assertEqual([r[:-1] for r in pays], [
                [site, "wickerbottom", "1.00", "0.00", "0.00"],
                [site, "wickerbottom", "1.00", "20.00", "0.00"],
                [site, "wickerbottom", "1.00", "20.00", "1.00"]])
            device, paid, when = events("built")[0]
            self.assertEqual(paid, "true")
            self.assertFalse(events("foreign"))
            times = [float(r[-1]) for r in pays] + [float(when)]
            spawn, phases, deaths = (events(k) for k in ("spawn", "phase", "death"))
            self.assertEqual([len(spawn), len(phases), len(deaths)], [3]*3)
            self.assertEqual(len({r[1] for r in spawn}), 3)
            for n, hp in enumerate((10000, 13000, 14000)):
                tag, guid, parent, born = spawn[n]
                self.assertEqual((tag, parent), (f"{n+1}.00", device))
                self.assertEqual(phases[n][:-1], [tag, guid, f"{hp}.00"])
                self.assertEqual(deaths[n][:-1], [tag, guid, "wickerbottom", "0.00"])
                times.extend(map(float, [born, phases[n][-1], deaths[n][-1]]))
            self.assertEqual(events("event")[0][0], guid)
            orb, appeared = events("orb")[0]
            taken, collected = events("taken")[0]
            self.assertEqual(taken, orb)
            shell, source, opened = events("shell")[0]
            self.assertEqual(source, orb)
            mine = events("mine")
            self.assertTrue(all(r[:2] == [shell, "wickerbottom"] for r in mine))
            self.assertEqual([float(r[2]) for r in mine], [5, 4, 3, 2, 1, 0])
            times.extend(map(float, [appeared, collected, opened, *(r[-1] for r in mine)]))
            pieces = {r[1]: r[2] for r in events("piece") if r[0] == shell}
            self.assertEqual(set(pieces), {"moon_altar_"+k for k in ("crown","glass","icon","idol","seed","ward")})
            self.assertEqual(len(set(pieces.values())), 6)
            loot = {key: item for parent, key, item, _ in events("drop")
                    if parent == (guid if key in ("shard", "sketch") else shell)}
            self.assertEqual(set(loot), {"shard", "sketch", "crown", "seed"})
            self.assertEqual(loot, {key: item for key, item, _ in events("owned")})
            end = events("end")[0]
            if row is not failed:
                self.assertEqual(len(events("end")), 1)
            self.assertEqual(end[:-1], ["victory", "1.00", "3.00", "4.00", "6.00"])
            times.append(float(end[-1]))
            self.assertEqual(times, sorted(times))
        for field in ("moon_paid", "moon_built", "moon_solo", "moon_event", "moon_mined",
                      "moon_deaths", "moon_count", "moon_items", "moon_pieces", "commit_end"):
            invalid = dict(row, result=dict(row["result"], **{field: "0"}))
            self.assertEqual(next(summarize([invalid]))["outcomes"], {"incomplete_moon": 1})
        for item in ("alterguardianhat", "moonrockseed", "alterguardianhatshard"):
            settings = dict(row["settings"], kit=row["settings"]["kit"]+[item])
            invalid = dict(row, settings=settings, result=dict(row["result"], kit=",".join(settings["kit"])))
            self.assertEqual(next(summarize([invalid]))["outcomes"], {"incomplete_moon": 1})

    def test_reef_native_receipts(self):
        archive=Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        rows=list(map(json.loads,(archive/"crab.jsonl").read_text().splitlines()))
        blocks={s.splitlines()[0]:s for s in (archive/"trials.txt").read_text().split("## ")[1:]}
        for row in rows:
            if row["changed_during_trial"]:
                stats=next(summarize([row]))
                self.assertFalse(stats["tracked"])
                self.assertIsNone(stats["perfect_run_lower95"])
            result,cfg=row["result"],row["settings"]
            if result["outcome"]!="win":
                self.assertNotIn("win",next(summarize([row]))["outcomes"])
                continue
            self.assertEqual(next(summarize([row]))["outcomes"],{"win":1})
            block=blocks[row["log"].split("#")[1]]
            def events(name):
                tag="]: [Champion] REEF "+name+" "
                return [line.split(tag)[1].split() for line in block.splitlines() if tag in line]
            spawner,king,boat,winch,sockets,hp,dist=events("site")[0]
            self.assertEqual((sockets,hp),("0.00","12000.00"))
            self.assertNotEqual(spawner,king)
            self.assertGreater(float(dist),10)
            self.assertEqual(len(events("row")),int(result["reef_rows"]))
            self.assertEqual({r[0] for r in events("row")},{boat})
            gems=events("socket")
            self.assertEqual([int(float(r[2])) for r in gems],list(range(1,10)))
            self.assertEqual({int(float(r[4])) for r in gems},set(range(1,10)))
            self.assertEqual(gems[0][3:5],["hermit_pearl","5.00"])
            self.assertTrue(all(r[:2]==[king,"wickerbottom"] and r[3] in cfg["kit"] for r in gems))
            self.assertEqual(events("active")[0][:3],[king,"true","1.00"])
            hits=[r for r in events("damage") if float(r[2])<0]
            self.assertTrue(all(r[:2]==[king,"wickerbottom"] for r in hits))
            self.assertEqual(float(hits[-1][3]),0)
            self.assertEqual(events("death")[0][:2],[king,"true"])
            source,crown,drop=events("crown")[0]
            self.assertEqual(source,king)
            self.assertEqual(events("sunk")[0][0],crown)
            self.assertEqual(events("winched")[0][:3],[winch,crown,"true"])
            self.assertEqual(events("stowed")[0][:2],[boat,crown])
            self.assertEqual(events("pearl")[0][0],king)
            self.assertEqual(events("owned")[0][:2],[boat,events("pearl")[0][1]])
            self.assertEqual(events("end")[0][0],"victory")
            self.assertIn([king,"death"],[r[:2] for r in events("state")])
            death=events("death")[0]
            self.assertEqual(death[2],hits[-1][4])
            if "reef_zero" in result:
                self.assertEqual(float(death[3]),0)
            times=[float(death[2])]+[float(events(name)[0][-1]) for name in ("crown","sunk","winched","stowed","end")]
            self.assertEqual(times,sorted(times))

    def test_reef_night_control_and_missing_pearl(self):
        archive=Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        rows={r["log"].split("#")[1]:r for r in map(json.loads,(archive/"crab.jsonl").read_text().splitlines())}
        failed=rows["crab_21_1"]["result"]
        self.assertEqual((failed["reef_stowed"],failed["reef_pearl"]),("true","false"))
        refused=rows["crab_26_1"]
        self.assertNotIn("hermit_pearl",refused["settings"]["kit"])
        self.assertIn("opalpreciousgem",refused["settings"]["kit"])
        self.assertEqual((refused["result"]["outcome"],refused["result"]["reef_trades"]),("refused","0"))
        raw=(archive/"trials.txt").read_text().split("## crab_28_1\n")[1].split("## ")[0]
        knight=[line.split(" REEF knight ")[1].split() for line in raw.splitlines() if " REEF knight " in line]
        first=next(row for row in knight if row[1:4]==["12.00","10.00","false"])
        second=next(row for row in knight if row[:4]==[first[0],"12.00","20.00","true"])
        self.assertLess(float(first[-1]),float(second[-1]))
        self.assertIn("REEF owned",raw)

    def test_shoal_requires_native_kill_and_recovered_bill(self):
        root=Path(__file__).resolve().parent
        cmd=[sys.executable,str(root/"champion_world.py"),"--dry-run","--boss"]
        for args in (["sharkboi","--shoal"],["malbatross","--leak"]):
            self.assertNotEqual(subprocess.run(cmd+args,capture_output=True).returncode,0)
        archive=root.parent/"docs/reports/boss-20261217"
        rows=list(map(json.loads,(archive/"bird.jsonl").read_text().splitlines()))
        win=next(r for r in rows if r["log"]=="trials.txt#bird_4_1")
        self.assertTrue(win["settings"]["leak"])
        def score(**changes):
            return next(summarize([dict(win,result={**win["result"],**changes})]))["outcomes"]
        self.assertEqual(score(),{"win":1})
        for key in ("sea_native","sea_crossed","sea_own","sea_aboard","sea_bill","sea_hull","sea_rows","sea_patched","commit_end"):
            self.assertNotIn("win",score(**{key:"0"}),key)
        self.assertNotIn("win",score(arena="ocean"))
        self.assertNotIn("win",score(sea_leaks="true"))
        self.assertNotIn("win",score(sea_bill="37.5"))
        self.assertNotIn("win",score(sea_hull="nan"))

    def test_shoal_replay_preserves_weather_and_gear(self):
        root=Path(__file__).resolve().parent
        archive=root.parent/"docs/reports/boss-20261217"
        rows=map(json.loads,(archive/"bird.jsonl").read_text().splitlines())
        win=next(r for r in rows if r["log"]=="trials.txt#bird_13_1")
        cmd=[sys.executable,str(root/"champion_world.py"),"--dry-run","--boss","malbatross",
             "--shoal","--leak","--recorded-kit","--limit","420","--trace","--insert","8",
             "--timescale","10","--scene"]
        self.assertEqual(json.loads(subprocess.check_output(cmd+["mixed"])),self.melee_kit(win["settings"]))
        for scene,color in (("night","blue"),("autumn","red")):
            cfg=json.loads(subprocess.check_output(cmd+[scene]))
            self.assertEqual(cfg["kit"],self.melee_kit(win["settings"])["kit"])
            self.assertEqual(cfg["spinner"],"oceanfishinglure_spinner_"+color)

    def test_shoal_native_receipts(self):
        archive=Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        rows=list(map(json.loads,(archive/"bird.jsonl").read_text().splitlines()))
        blocks={s.splitlines()[0]:s for s in (archive/"trials.txt").read_text().split("## ")[1:]}
        for row in rows:
            self.assertFalse(row["changed_during_trial"])
            result,cfg=row["result"],row["settings"]
            if result["outcome"]!="win":
                self.assertNotIn("win",next(summarize([row]))["outcomes"])
                continue
            self.assertEqual(next(summarize([row]))["outcomes"],{"win":1})
            block=blocks[row["log"].split("#")[1]]
            def events(name):
                tag="]: [Champion] SEA "+name+" "
                return [line.split(tag)[1].split() for line in block.splitlines() if tag in line]
            site,boat,dist,bobber,spinner=events("site")[0]
            self.assertGreater(float(dist),20)
            self.assertEqual((bobber,spinner),(cfg["bobber"],cfg["spinner"]))
            where,deck,d,entry=events("entered")[0]
            self.assertEqual((where,deck),(site,boat))
            self.assertLess(float(d),20)
            self.assertEqual(len(events("row")),int(result["sea_rows"]))
            self.assertEqual({r[0] for r in events("row")},{boat})
            self.assertLessEqual(float(events("row")[0][-1]),float(entry))
            bird,home,hp,state,native,at=events("bird")[0]
            self.assertEqual((home,hp,native),(site,"5000.00","true"))
            self.assertGreaterEqual(float(at),float(entry))
            self.assertEqual(len(events("hook")),int(result["sea_hooks"]))
            self.assertTrue(all(h[0]==site for h in events("hook")))
            self.assertTrue(all(hit[:2]==[bird,"wickerbottom"] for hit in events("damage")))
            self.assertEqual(events("damage")[-1][3],"0.00")
            self.assertEqual(events("death")[0][:2],[bird,"true"])
            actor,bill,drop=events("bill")[0]
            ship,item,hull,owned=events("owned")[0]
            self.assertEqual((actor,ship,item),(bird,boat,bill))
            self.assertGreater(float(hull),0)
            self.assertGreaterEqual(float(drop),float(events("death")[0][-1]))
            self.assertGreaterEqual(float(owned),float(drop))
            self.assertEqual(events("end")[0][0],"victory")
            if cfg["leak"]:
                vessel,leak,active=events("leak")[0]
                self.assertEqual((vessel,active),(boat,"true"))
                patch=events("patch")[0]
                self.assertEqual(patch[:4],[boat,leak,"boatpatch","true"])
                self.assertEqual(float(patch[4])-float(patch[5]),1)

    def test_frostjaw_needs_three_landings_and_surrender(self):
        root=Path(__file__).resolve().parent
        cmd=[sys.executable,str(root/"champion_world.py"),"--dry-run","--boss"]
        for args in (["sharkboi","--ice-trade"],["crabking","--ice-hole"]):
            self.assertNotEqual(subprocess.run(cmd+args,capture_output=True).returncode,0)
        cfg=json.loads(subprocess.check_output(cmd+["sharkboi","--ice-hole","--ice-trade","--scene","winter"]))
        self.assertIn("oceanfishingrod",cfg["kit"])
        self.assertEqual(cfg["arena"],"ice_hole")
        archive=root.parent/"docs/reports/boss-20261217"
        rows=list(map(json.loads,(archive/"ice.jsonl").read_text().splitlines()))
        win=next(r for r in rows if r["log"]=="trials.txt#ice_2_1")
        def score(**changes):
            return next(summarize([dict(win,result={**win["result"],**changes})]))["outcomes"]
        self.assertEqual(score(),{"win":1})
        for key in ("ice_casts","ice_count","ice_fish","ice_spawn","ice_fight","ice_solo",
                    "ice_surrender","ice_trader","ice_trade","ice_boot","commit_end","boss_hp"):
            self.assertNotIn("win",score(**{key:"0"}),key)
        self.assertNotIn("win",score(arena="ice_proxy"))
        self.assertEqual(score(ice_fish="2",ice_casts="6"),{"unconfirmed_frostjaw":1})
        recovery=dict(win,settings=dict(win["settings"],iceTrade=False),result=dict(win["result"],ice_trade="false",ice_boot="false"))
        self.assertEqual(next(summarize([recovery]))["outcomes"],{"win":1})

    def test_frostjaw_native_evidence(self):
        archive=Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        rows=list(map(json.loads,(archive/"ice.jsonl").read_text().splitlines()))
        blocks={s.splitlines()[0]:s for s in (archive/"trials.txt").read_text().split("## ")[1:]}
        for row in rows:
            result,cfg=row["result"],row["settings"]
            self.assertFalse(row["changed_during_trial"])
            if result["outcome"]!="win":
                self.assertNotIn("win",next(summarize([row]))["outcomes"])
                continue
            self.assertEqual(next(summarize([row]))["outcomes"],{"win":1})
            block=blocks[row["log"].split("#")[1]]
            def events(name):
                tag="]: [Champion] ICE "+name+" "
                return [line.split(tag)[1].split() for line in block.splitlines() if tag in line]
            hole,radius,species,state=events("site")[0]
            self.assertEqual(state,"CREATEDARENA")
            self.assertEqual(len(events("cast")),int(result["ice_casts"]))
            self.assertEqual({x[0] for x in events("cast")+events("caught")},{hole})
            catches=events("caught")
            self.assertEqual(len({x[1] for x in catches}),3)
            self.assertEqual([x[4] for x in catches],["1.00","2.00","3.00"])
            shark,hp,count,spawn=events("spawn")[0]
            self.assertEqual((hp,count),("8000.00","3.00"))
            self.assertGreaterEqual(float(spawn),float(catches[-1][-1]))
            self.assertEqual(events("fighting")[0][0],shark)
            self.assertTrue(all(x[:2]==[shark,"wickerbottom"] for x in events("damage")))
            self.assertEqual(float(events("damage")[-1][3]),1)
            self.assertIn("defeat",[x[1] for x in events("state") if x[0]==shark])
            self.assertEqual(events("trader")[0][:2],[shark,"5.00"])
            if cfg["season"]=="winter":
                self.assertEqual(float(radius),24)
                self.assertLess(float(result["ice_end"]),24)
            if cfg["iceTrade"]:
                giver,fish,prefab,weight,qty,ok=events("give")[0][:6]
                self.assertEqual((giver,ok),(shark,"true"))
                self.assertIn((prefab,weight),{(x[2]+"_inv",x[3]) for x in catches})
                if events("bag"):
                    self.assertIn([fish,prefab,weight],[b[:3] for b in events("bag")])
                self.assertGreaterEqual(float(weight),150)
                boots={x[1] for x in events("boot") if x[0]==shark}
                self.assertEqual(len(boots),int(float(qty)))
                self.assertIn(events("owned")[0][1],boots)
                self.assertEqual(events("owned")[0][2],"4.00")
                if events("slot"):
                    guid,slot,count=events("slot")[0]
                    self.assertEqual(guid,events("owned")[0][1])
                    self.assertIn((slot,count),[("hands","uncounted"),("pack","counted")])
                if events("approach"):
                    source,merchant,actor,radius=events("approach")[0]
                    self.assertEqual(source,shark)
                    if float(merchant)>float(radius)-6.5:
                        self.assertLess(float(actor),float(merchant))
                    owner=events("owned")[0]
                    boot,dist,arena,land=next(x for x in events("landed") if x[0]==owner[1])
                    self.assertLess(float(dist),float(arena))
                    self.assertLessEqual(float(land),float(owner[-1]))
            else:
                self.assertEqual(events("give")+events("boot")+events("owned"),[])
                self.assertEqual((result["ice_trade"],result["ice_boot"]),("false","false"))
            self.assertEqual(events("end")[0][0],"victory")

    def test_frostjaw_manual_commands_replay_loadouts(self):
        root=Path(__file__).resolve().parent
        docs=root.parent/"docs"
        manual=(docs/"BOSS_COMBAT.md").read_text().split("### 大霜鲨 / Frostjaw")[1].split("### ")[0]
        recipes=manual.split("```sh\n")[1].split("```")[0].replace("\\\n"," ").splitlines()
        archive=docs/"reports/boss-20261217/ice.jsonl"
        settings=[row["settings"] for row in map(json.loads,archive.read_text().splitlines())
                  if row["result"]["outcome"]=="win"]
        self.assertEqual(len(recipes),2)
        for line in recipes:
            cmd=[sys.executable,str(root/"champion_world.py"),"--dry-run",*line.split()[2:]]
            cfg=json.loads(subprocess.check_output(cmd))
            self.assertIn(cfg,[self.melee_kit(x) for x in settings])

    def test_wagboss_requires_native_transition_and_chain_unlock(self):
        cmd=[sys.executable,str(Path(__file__).with_name("champion_world.py")),"--dry-run"]
        for flags in (["--wag-chain","--boss","wagboss_robot"],["--wag-build","--boss","wagboss_robot"],
                      ["--wag-arena","--boss","towers"]):
            self.assertNotEqual(subprocess.run(cmd+flags,capture_output=True).returncode,0)
        cmd+=["--wag-arena","--boss","wagboss_robot","--scene","autumn"]
        cfg=json.loads(subprocess.check_output(cmd))
        self.assertEqual(cfg,json.loads(subprocess.check_output(cmd+["--recorded-kit"])))
        self.assertEqual(cfg["kit"].count("orangestaff"),4)
        self.assertNotIn("darts",cfg)
        self.assertNotIn("voidcloth_boomerang",cfg["kit"])
        self.assertNotIn("bombs",cfg)
        self.assertEqual(cfg["food"]["dragonpie"],40)
        r=dict(boss="wagboss_robot",arena="wag_arena",scene="autumn",season="autumn",phase_start="day",outcome="win",
               worn=",".join(cfg["worn"]),darts="0",
               commit="wagboss_robot",war_perimeter="true",war_core="true",war_lever="true",war_inside="true",
               war_full="true",war_kill="true",war_successor="true",war_legs="3",loot_confirmed="true",
               required="1",defeated="1")
        def won(settings,result):
            return "win" in next(summarize([dict(settings=settings,result=result)]))["outcomes"]
        self.assertTrue(won(cfg,r))
        for field in ("commit","war_perimeter","war_core","war_lever","war_inside","war_full","war_kill",
                      "war_successor","war_legs","loot_confirmed","required","defeated"):
            self.assertFalse(won(cfg,dict(r,**{field:"0"})),field)
        self.assertFalse(won(dict(cfg,arena="land"),dict(r,arena="land")))
        cfg=json.loads(subprocess.check_output(cmd+["--wag-build","--wag-chain"]))
        self.assertFalse(won(cfg,r))
        r.update(worn=",".join(cfg["worn"]),darts="0",war_trades="7",war_placed="7",war_mission="celestial_C101",war_unlock="true",war_scion="true",war_rewards="true",war_world="true",
                 commit_end="victory",required="2",defeated="2")
        self.assertTrue(won(cfg,r))
        for field in ("war_mission","war_trades","war_placed","war_unlock","war_scion","war_rewards","war_world","commit_end"):
            self.assertFalse(won(cfg,dict(r,**{field:"0"})),field)
        self.assertFalse(won(dict(cfg,members=["wagboss_robot"]*2),r))

    def test_assembled_wag_chain_retains_site_and_replaces_weapon_kit(self):
        root=Path(__file__).resolve().parent
        config=json.loads((root.parent/"docs/reports/boss-20261217/legacy_kits.json").read_text())["wagboss_robot"]["assembled_chain"]
        path=root.parent/"docs/reports/boss-20261217/wag.jsonl"
        win=next(r for r in map(json.loads,path.read_text().splitlines()) if r["seed"]==config["seed"])
        self.assertEqual(win["result"]["outcome"],"win")
        cmd=[sys.executable,str(root/"champion_world.py"),"--dry-run","--boss","wagboss_robot",
             "--wag-arena","--wag-build","--wag-chain","--scene",config["scene"],"--trace","--insert","8",
             "--timescale","10","--limit","1800"]
        for flags in ([],["--recorded-kit"]):
            active=json.loads(subprocess.check_output(cmd+flags))
            self.assertEqual(active["kit"].count("sword_lunarplant"),3)
            self.assertIn("sword_lunarplant",active["worn"])
            self.assertNotIn("bombs",active)
            for key in ("members","arena","season","scene","wagBuild","wagChain"):
                self.assertEqual(active[key],win["settings"][key])

    def test_wag_chain_progress_is_separate_from_success(self):
        path=Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217/wag.jsonl"
        row=next(r for r in map(json.loads,path.read_text().splitlines()) if r["log"]=="trials.txt#wag_24_1")
        summary=next(summarize([row]))
        self.assertEqual(summary["outcomes"],{"dead":1})
        self.assertEqual(summary["wag_chain"],{"successor_without_clear":1})
        cell=next(season_matrix([row]))["seasons"]["spring"]
        self.assertEqual(cell["wag_chain"],summary["wag_chain"])
        row["result"]["war_legs"]="2"
        self.assertEqual(next(summarize([row]))["wag_chain"],{"no_verified_transition":1})
        row=next(r for r in map(json.loads,path.read_text().splitlines()) if r["log"]=="trials.txt#wag_49_1")
        self.assertEqual(next(summarize([row]))["wag_chain"],{"full_clear":1})
        for key in ("war_scion","war_unlock","war_world","war_rewards","commit_end"):
            damaged=dict(row,result={**row["result"],key:"false"})
            self.assertNotIn("win",next(summarize([damaged]))["outcomes"])

    def test_wagboss_evidence(self):
        root=Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        rows=list(map(json.loads,(root/"wag.jsonl").read_text().splitlines()))
        blocks={s.splitlines()[0]:s for s in (root/"trials.txt").read_text().split("## ")[1:]}
        seasons=set()
        for row in rows:
            cfg,r=row["settings"],row["result"]
            self.assertFalse(row["changed_during_trial"])
            block=blocks[row["log"].split("#")[1]]
            if row["log"] in {"trials.txt#wag_49_1","trials.txt#wag_50_1"}:
                self.assertIn("last supply exchanged for armor",block)
                self.assertIn("WAR ready armor_voidcloth voidclothhat 160.00",block)
                self.assertIn("1.00 5.00 true true",block)
                trades=[line.split()[-2][-1] for line in block.splitlines() if "WAR trade " in line]
                self.assertEqual(trades,list("1232222"))
                done=[line for line in block.splitlines() if "native action completed" in line]
                pies=sum("action=WAG_HEAL " in line or "action=DUEL_HEAL " in line for line in done)
                drinks=sum("action=WAG_MIND " in line for line in done)
                self.assertEqual((pies,drinks),(28,12) if r["outcome"]=="dead" else (10,13))
                self.assertEqual(int(r["food_used"]),pies+drinks)
                if r["outcome"]=="dead":
                    self.assertIn("spider_warrior -16.00",block)
                    self.assertEqual(r["war_successor"],"true")
            if r["outcome"]!="win":
                self.assertNotIn("win",next(summarize([row]))["outcomes"])
                continue
            self.assertEqual(next(summarize([row]))["outcomes"],{"win":1})
            def events(name):
                tag="]: [Champion] WAR "+name+" "
                return [line.split(tag)[1].split() for line in block.splitlines() if tag in line]
            state,lever,station,bot,_,_=events("site")[0]
            self.assertEqual(events("lever")[0][0],lever)
            expected=cfg["kit"].count("gestalt_cage_filled1") if cfg["wagBuild"] else 3
            self.assertIn(expected,range(1,6))
            self.assertEqual(events("lever")[0][2:],[f"{expected}.00",f"{6-expected}.00","true","true"])
            self.assertEqual(events("target")[0][:3],[bot,"wagboss_robot","22500.00"])
            self.assertEqual(events("death")[0][:2],[bot,"true"])
            self.assertTrue({"wagpunk_bits","chesspiece_wagboss_robot_sketch"}<={i[2] for i in events("drop") if i[0]==bot})
            robot,scion,hp,left,t=events("transition")[0]
            self.assertEqual(robot,bot)
            self.assertNotEqual(robot,scion)
            self.assertEqual(float(hp),16000)
            self.assertGreater(float(left),0)
            self.assertGreater(float(t),float(events("death")[0][2]))
            self.assertEqual(len({i[0] for i in events("leg") if i[1]==scion}),3)
            self.assertTrue(all(i[1] in ("wickerbottom","bomb_lunarplant") for i in events("damage")))
            if not cfg["wagChain"]:
                self.assertEqual(r["defeated"],"1")
                self.assertNotEqual(r.get("commit_end"),"victory")
                self.assertNotEqual(r.get("order_promoted"),"true")
            if cfg["wagBuild"]:
                self.assertEqual(state,"CONSTRUCT")
                self.assertEqual(events("mission")[0][:2],["celestial_C101","wagboss_robot"])
                self.assertEqual(len({i[1] for i in events("trade")}),7)
                trade=[i[2][-1] for i in events("trade")]
                self.assertEqual(trade[:3],list("123"))
                self.assertEqual(trade.count("1"),expected)
                self.assertEqual(trade.count("2"),6-expected)
                if expected==3:
                    self.assertEqual(trade,list("1231212"))
                self.assertEqual(events("placed")[-1],["7.00","6.00","true"])
                self.assertEqual(events("ready")[0][0],"armor_voidcloth")
            if events("relocated"):
                self.assertGreater(float(events("relocated")[0][1]),40)
                seasons.add(cfg["season"])
            if cfg["wagChain"]:
                self.assertEqual(events("target")[1][:3],[scion,"alterguardian_phase4_lunarrift","16000.00"])
                self.assertEqual(events("death")[1][:2],[scion,"true"])
                self.assertTrue({"wagstaff_item_1","wagstaff_item_2"}<={i[2] for i in events("scion_drop") if i[0]==scion})
                drops=[i[2] for i in events("scion_drop") if i[0]==scion]
                self.assertEqual(drops.count("lunar_seed"),5)
                self.assertIn("chesspiece_wagboss_lunar_sketch",drops)
                self.assertEqual(events("unlock"),[[scion,"true"]])
                self.assertEqual(events("end"),[["victory","CONSTRUCT","true"]])
        self.assertEqual(seasons,{"winter","spring","summer","autumn"})

        # On-island Scion failures retain actual shelter attempts,
        # separately from the open-world single-enemy fixture.
        for n,cycles in ((37,3),(38,2),(41,2)):
            log=blocks[f"wag_{n}_1"]
            completed=[line for line in log.splitlines() if "native action completed" in line]
            self.assertEqual(sum(" action=WAG_SHELTER " in line for line in completed),cycles)
            self.assertEqual(log.count(" supernova_burst_pst "),cycles)
            self.assertTrue(any(" action=WAG_LURE " in line for line in completed))
            self.assertTrue(any(" action=WAG_FLANK " in line for line in completed))
            self.assertIn("SCION fan",log)
        self.assertIn("SCION cannot cast",blocks["wag_41_1"])

    def test_vault_trial_requires_same_room_and_separate_key(self):
        cmd=[sys.executable,str(Path(__file__).with_name("champion_world.py")),"--dry-run"]
        for flags in (["--vault-key","--boss","towers"],["--vault-trial","--boss","crabking"],
                      ["--vault-trial","--boss","towers","--scene","dusk"]):
            self.assertNotEqual(subprocess.run(cmd+flags,capture_output=True).returncode,0)
        cfg=json.loads(subprocess.check_output(cmd+["--vault-trial","--boss","towers","--scene","autumn"]))
        self.assertEqual(cfg["members"],["vault_pillar_guard"]*4)
        r=dict(boss="towers",arena="vault_trial",scene="autumn",season="autumn",phase_start="night",outcome="win",
               commit="towers",commit_end="victory",tower_charges="4",tower_hits="4",tower_owned="5",tower_counter="false",
               tower_fatal="true",tower_blasts="4",loot_confirmed="true",required="4",defeated="4")
        def won(settings,result):
            return "win" in next(summarize([dict(settings=settings,result=result)]))["outcomes"]
        self.assertTrue(won(cfg,r))
        for field in ("commit","commit_end","tower_charges","tower_hits","tower_owned","tower_fatal","tower_blasts",
                      "loot_confirmed","defeated","required"):
            self.assertFalse(won(cfg,dict(r,**{field:"0"})),field)
        self.assertFalse(won(dict(cfg,arena="cave_proxy"),dict(r,arena="cave_proxy")))
        cfg["vaultKey"]=True
        self.assertFalse(won(cfg,r))
        self.assertFalse(won(cfg,dict(r,tower_sockets="3",vault_key="true")))
        self.assertTrue(won(cfg,dict(r,tower_sockets="4",vault_key="true")))

    def test_vault_evidence(self):
        root=Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        rows=list(map(json.loads,(root/"tower.jsonl").read_text().splitlines()))
        blocks={s.splitlines()[0]:s for s in (root/"trials.txt").read_text().split("## ")[1:]}
        wins=0
        for row in rows:
            cfg,r=row["settings"],row["result"]
            self.assertFalse(row["changed_during_trial"])
            block=blocks[row["log"].split("#")[1]]
            self.assertIn("Linked Master:",block)
            if r["outcome"]!="win":
                self.assertNotIn("win",next(summarize([row]))["outcomes"])
                continue
            wins+=1
            self.assertEqual(next(summarize([row]))["outcomes"],{"win":1})
            def events(name):
                tag="]: [Champion] TOWER "+name
                return [tokens[1:] for line in block.splitlines() if tag in line
                        for tokens in [line.split("]: [Champion] TOWER ")[1].split()] if tokens[0]==name]
            trial=events("key1")[0][0]
            self.assertEqual([(t,int(float(n)),int(float(left))) for t,n,p,left in events("charged")],
                             [(trial,i,4-i) for i in range(1,5)])
            guards={v:int(float(n)) for t,n,v,hp in events("guard") if t==trial and float(hp)==6000}
            self.assertEqual(set(guards.values()),{1,2,3,4})
            self.assertEqual(set(guards),{v for v,s,visible,brain,bound,size,node in events("awake")
                                  if (s,visible,brain,bound,size,node)==("false","true","true","true","5.00","Leash")})
            self.assertEqual(set(guards),{v for v,own,t in events("death") if own=="true"})
            self.assertEqual(set(guards),{v for v,own,amount,hp in events("damage") if own=="true" and float(hp)==0})
            self.assertEqual(len(events("death")),4)
            lit={i for i,_,_ in events("lit")}
            self.assertEqual(lit,{i for i,n in events("stack") if float(n)>=30})
            self.assertEqual(len(lit),4)
            self.assertEqual({v for i,v,amount in events("blast") if i in lit and float(amount)<=-6000},set(guards))
            self.assertEqual({i for i,v,d in events("blast")},lit)
            self.assertEqual(len(events("drop")),5)
            self.assertEqual({(item,k) for v,item,k,name in events("drop")},{tuple(e) for e in events("pickup")})
            self.assertEqual(len({i for i,k in events("pickup")}),5)
            for v,i,slot,name in events("drop"):
                k=int(float(slot))
                if k==5:
                    self.assertEqual((v,name),(events("death")[-1][0],"chesspiece_vault_pillar_guard_sketch"))
                else:
                    self.assertEqual((k,name),(guards[v],"vault_pillar_guard_piece_"+str(min(3,k))))
            if cfg["vaultKey"]:
                self.assertEqual(len({v for v,s,n in events("socket")}),4)
                self.assertEqual(len({s for v,s,n in events("socket")}),4)
                self.assertIn("action=TOWER_KEY",block)
                if row["log"]!="trials.txt#tower_9_1":
                    self.assertEqual(events("pedestal")[0][2],events("key")[0][0])
                    self.assertEqual(events("pedestal")[0][0],trial)
        self.assertGreater(wins,0)
        batch=[r for r in rows if r["revision"].startswith("4ea887d6") and r["settings"]["vaultKey"]]
        grid,=season_matrix(batch)
        self.assertTrue(grid["distinct_tracked_worlds"])
        self.assertFalse(grid["missing"])
        for cell in grid["seasons"].values():
            self.assertEqual(cell["outcomes"],{"win":1})
            self.assertEqual(cell["orders"],{"promoted_after_win":1})

    def test_bat_cave_setup(self):
        cmd=[sys.executable,str(Path(__file__).with_name("champion_world.py")),"--dry-run"]
        for args in (["--bat-cave","--boss","bat_boss","--raise-stalker"],
                     ["--bat-day","--boss","bat_boss"],["--bat-cave","--boss","rocky_boss"],
                     ["--bat-cave","--boss","bat_boss","--bat-day","--scene","night"]):
            self.assertNotEqual(subprocess.run(cmd+args,capture_output=True).returncode,0)
        cfg=json.loads(subprocess.check_output(cmd+["--bat-cave","--bat-day","--boss","bat_boss_shadow",
                                                     "--scene","mixed","--raise-stalker"]))
        self.assertEqual((cfg["arena"],cfg["phase"],cfg["cavePhase"]),("bat_cave","night","day"))
        self.assertTrue(cfg["rain"] and cfg["rocks"] and cfg["adds"] and cfg["raiseStalker"])
        self.assertEqual(cfg["kit"].count("fossil_piece"),8)
        self.assertEqual(cfg["kit"].count("shadowheart_infused"),1)

    def test_bat_recorded_kit_replays_both_clocks(self):
        root=Path(__file__).resolve().parent
        folder=root.parent/"docs/reports/boss-20261217"
        rows={r["log"]:r for r in map(json.loads,(folder/"bat.jsonl").read_text().splitlines())}
        for n in (9,11,12):
            row=rows[f"trials.txt#bat_{n}_1"]
            cmd=[sys.executable,str(root/"champion_world.py"),"--dry-run","--recorded-kit","--bat-cave",
                 "--boss","bat_boss" if n==9 else "bat_boss_shadow","--scene","winter" if n==12 else "spring",
                 "--timescale","10","--limit","480","--insert","8","--trace"]
            if n!=12:
                cmd.append("--bat-day")
            if n==11:
                cmd.append("--raise-stalker")
            self.assertEqual(json.loads(subprocess.check_output(cmd)),row["settings"])
            self.assertEqual(row["result"]["outcome"],"win")
        original=rows["trials.txt#bat_11_1"]
        for invalid in ({"defeated":"1"},{"bat_clones":"0"},{"bat_removed":"0"},{"cave_phase":"night"}):
            bad=dict(original,result=dict(original["result"],**invalid))
            self.assertNotIn("win",next(summarize([bad]))["outcomes"])

    def test_native_bat_provenance(self):
        folder=Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        raw=(folder/"trials.txt").read_text()
        wins=set()
        split=stunned=raised=False
        for row in map(json.loads,(folder/"bat.jsonl").read_text().splitlines()):
            cfg,r=row["settings"],row["result"]
            self.assertFalse(row["changed_during_trial"])
            if r["outcome"]!="win":
                continue
            self.assertEqual(next(summarize([row]))["outcomes"],{"win":1})
            block=raw.split("## "+row["log"].split("#")[1]+"\n")[1].split("## ")[0]
            self.assertIn("Linked Master:",block)
            events=[s.split("[Champion] BAT ")[1].split() for s in block.splitlines() if "]: [Champion] BAT " in s]
            def trace(k):
                return [e[1:] for e in events if e[0]==k]
            if cfg["scene"]=="mixed" and cfg["timescale"]==1:
                self.assertTrue(cfg["rain"] and cfg["rocks"] and cfg["adds"])
                self.assertEqual(trace("guard")[0][1],"wickerbottom")
                self.assertEqual((r["precipitation"],r["adds"]),("true","true"))
            den,inside,_=trace("den")[0]
            if cfg.get("cavePhase")=="day":
                self.assertEqual(float(inside),1)
                self.assertEqual(r["cave_phase"],"day")
                self.assertEqual(r["phase_start"],"night")
                self.assertEqual(trace("check")[0][5],"true")
            src,resident,hp,_=trace("resident")[0]
            self.assertEqual((src,float(hp)),(den,1500))
            parent=resident
            boss=cfg["boss"]
            dark=boss=="bat_boss_shadow"
            if dark:
                original,parent,converted=trace("convert")[0]
                self.assertEqual((original,converted),(resident,"true"))
            else:
                self.assertFalse(trace("convert"))
            self.assertEqual(trace("target")[0][:3],[parent,boss,"3000.00" if dark else "1500.00"])
            alive={parent}
            lineage={parent}
            for e in events:
                if e[0]=="pair":
                    self.assertTrue(dark)
                    self.assertIn(e[1],alive)
                    self.assertNotIn(e[2],lineage)
                    lineage.add(e[2])
                    alive.add(e[2])
                    split=True
                if e[0]=="death":
                    self.assertIn(e[1],alive)
                    self.assertEqual(e[2:4],["true","false"])
                    alive.remove(e[1])
            self.assertFalse(alive)
            self.assertEqual(int(r["defeated"]),len(lineage))
            self.assertEqual(int(r["bat_clones"]),len(lineage)-1)
            self.assertEqual({e[0] for e in trace("target")},lineage)
            self.assertEqual({e[0] for e in trace("hit") if float(e[3])==0},lineage)
            self.assertTrue(all(e[1]=="wickerbottom" for e in trace("hit")))
            self.assertEqual(len(trace("hit")),int(r["bat_hits"]))
            self.assertEqual([e[0] for e in trace("attached")],[e[0] for e in trace("removed")])
            if not dark and trace("removed") and int(r["bat_stuns"]):
                stunned=True
                self.assertTrue(any(float(off[1])-float(on[1])<2.5 for on,off in zip(trace("attached"),trace("removed"))))
                self.assertTrue(any(e[1]=="stun_pre" for e in trace("state")))
            last=trace("death")[-1][0]
            drops={key:item for source,item,key in trace("drop") if source==last}
            for key in (["atrium_ritual_organ_bat","chesspiece_batboss_shadow_sketch"] if dark else ["bat_bosscorpsehat"]):
                self.assertIn([last,drops[key],key],trace("pickup"))
            for k in ("bat_den","bat_full","bat_fatal","bat_hits","bat_counter","bat_owned","bat_converted","bat_removed","bat_clones"):
                bad=dict(row,result=dict(r))
                bad["result"].pop(k)
                self.assertNotIn("win",next(summarize([bad]))["outcomes"])
            if cfg.get("raiseStalker"):
                mound,heart,npc,consumed,ok,dist,state=trace("summon")[0]
                self.assertEqual((consumed,ok,state),("true","true","resurrect"))
                self.assertGreater(float(dist),16)
                follower,target,censer,distance=trace("lead")[0]
                self.assertEqual(follower,npc)
                self.assertIn(target,(den,resident))
                self.assertLessEqual(float(distance),16)
                self.assertEqual(block.count("]: [Champion] FOSSIL repair "+mound+" "),7)
                for k in ("bat_led","bat_raised","fossil_repairs","fossil_heart","resurrect"):
                    bad=dict(row,result=dict(r))
                    bad["result"].pop(k)
                    self.assertEqual(next(summarize([bad]))["outcomes"],{"unconfirmed_ritual":1})
                raised=True
            wins.add(boss)
        self.assertEqual(wins,{"bat_boss","bat_boss_shadow"})
        self.assertTrue(split and stunned and raised)

    def test_rock_herd_requires_matching_cave_encounter(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--rock-herd","--dry-run","--boss"]
        for args in (["rocky_boss","--scene","dusk"],["worm_boss"],["rocky_boss_shadow","--hunt"],["rocky_boss","--raise-stalker"],
                     ["rocky_boss_shadow","--raise-stalker","--kit","fossil_piece"]):
            self.assertNotEqual(subprocess.run(cmd+args,capture_output=True).returncode,0)
        for boss in ("rocky_boss","rocky_boss_shadow"):
            cfg=json.loads(subprocess.check_output(cmd+[boss,"--scene","mixed"]))
            self.assertEqual((cfg["arena"],cfg["phase"],cfg["cycle"]),("rock_herd","night",False))
            self.assertTrue(cfg["rocks"] and cfg["rain"] and cfg["adds"])

        cfg=json.loads(subprocess.check_output(cmd+["rocky_boss_shadow","--raise-stalker","--recorded-kit"]))
        self.assertTrue(cfg["raiseStalker"])
        self.assertEqual(cfg["kit"].count("fossil_piece"),8)
        self.assertEqual(cfg["kit"].count("shadowheart_infused"),1)
        self.assertIn("thurible",cfg["kit"])

    def test_rock_normal_speed_replay(self):
        root = Path(__file__).resolve().parent
        rows = (root.parent/"docs/reports/boss-20261217/rock.jsonl").read_text().splitlines()
        by_id = {row["log"]:row for row in map(json.loads,rows)}
        for num,boss in ((22,"rocky_boss_shadow"),(24,"rocky_boss")):
            row=by_id[f"trials.txt#rock_{num}_1"]
            cmd=[sys.executable,str(root/"champion_world.py"),"--boss",boss,"--recorded-kit",
                 "--rock-herd","--scene","mixed","--timescale","1","--insert","8","--trace",
                 "--limit","600","--dry-run"]
            if num==22:
                cmd.append("--raise-stalker")
            self.assertEqual(json.loads(subprocess.check_output(cmd)),row["settings"])
            self.assertEqual(row["result"]["outcome"],"win")

    def test_rock_herd_archive_follows_the_upgrade_and_loot(self):
        folder = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        logs = (folder/"trials.txt").read_text()
        wins,breaks,rituals = set(),set(),set()
        for row in map(json.loads,(folder/"rock.jsonl").read_text().splitlines()):
            self.assertFalse(row["changed_during_trial"])
            cfg,result=row["settings"],row["result"]
            self.assertEqual(cfg["arena"],"rock_herd")
            if result["outcome"]!="win":
                continue
            block=logs.split("## "+row["log"].split("#")[1]+"\n")[1].split("## ")[0]
            self.assertIn("Linked Master:",block)
            events=[s.split("[Champion] ROCK ")[1].split() for s in block.splitlines() if "]: [Champion] ROCK " in s]
            def trace(key):
                return [e[1:] for e in events if e[0]==key]
            member,herd,adult,asleep,*_=trace("adult")[0]
            self.assertEqual((adult,asleep),("true","true"))
            old,boss_id,group,hp=trace("upgrade")[0]
            self.assertEqual((old,group,float(hp)),(member,herd,4000))
            self.assertNotEqual(member,boss_id)
            name=cfg["boss"]
            shadow=name=="rocky_boss_shadow"
            if cfg.get("raiseStalker"):
                self.assertTrue(shadow)
                mound,heart,npc,consumed,raised,gap,*state=trace("summon")[0]
                self.assertEqual((consumed,raised),("true","true"))
                self.assertGreater(float(gap),16)
                if state:
                    self.assertEqual(state,["resurrect"])
                follower,target,censer,distance=trace("lead")[0]
                self.assertEqual((follower,target),(npc,boss_id))
                self.assertLessEqual(float(distance),16)
                pieces=[s.split("[Champion] FOSSIL ")[1].split() for s in block.splitlines()
                        if "]: [Champion] FOSSIL " in s]
                self.assertIn(["placed",mound,"true"],pieces)
                self.assertEqual([(e[1],float(e[2]),float(e[3])) for e in pieces if e[0]=="repair"],
                                 [(mound,i,i+1) for i in range(1,8)])
                for key in ("rock_assembled","rock_led","fossil_deploy","fossil_repairs","fossil_heart","resurrect"):
                    bad=dict(row,result=dict(result))
                    bad["result"].pop(key)
                    self.assertEqual(next(summarize([bad]))["outcomes"],{"unconfirmed_ritual":1})
                rituals.add(name)
            if shadow:
                src,new,ok=trace("convert")[0]
                self.assertEqual((src,ok),(boss_id,"true"))
                self.assertNotEqual(src,new)
                boss_id=new
            else:
                self.assertFalse(trace("convert"))
            self.assertEqual(trace("target")[0][:3],[boss_id,name,"5000.00" if shadow else "4000.00"])
            self.assertEqual(int(result["rock_hits"]),len(trace("hit")))
            for target,who,delta,hp,state in trace("hit"):
                self.assertEqual((target,who),(boss_id,"wickerbottom"))
                self.assertLess(float(delta),0)
            self.assertEqual(float(trace("hit")[-1][3]),0)
            self.assertEqual(trace("death")[0][:3],[boss_id,"true","false"])
            self.assertEqual(len(trace("mine")),int(result["rock_mines"]))
            self.assertEqual(sum(float(e[2])==0 for e in trace("mine")),int(result["rock_open"]))
            self.assertEqual(sum(e[1]=="stun_pre" for e in trace("state")),int(result["rock_stuns"]))
            if shadow:
                self.assertFalse(trace("mine"))
            if row["log"]=="trials.txt#rock_1_1":
                self.assertEqual([float(e[2]) for e in trace("mine")],[3,2,1,0]*4)
                self.assertEqual(int(result["rock_stuns"]),4)
            if int(result["rock_stuns"]):
                breaks.add(name)
                self.assertTrue(any(float(e[2])==0 and e[0]==boss_id for e in trace("mine")))
            loot={key:i for src,i,key in trace("drop") if src==boss_id}
            for key in (["atrium_ritual_organ_rocky","chesspiece_rockyboss_shadow_sketch"] if shadow else ["armor_rocky"]):
                self.assertIn([boss_id,loot[key],key],trace("pickup"))
            self.assertEqual(next(summarize([row]))["outcomes"],{"win":1})
            for key in ("rock_herd","rock_hits","rock_fatal","rock_counter","rock_full","rock_owned","rock_converted"):
                bad=dict(row,result=dict(result))
                bad["result"].pop(key)
                self.assertEqual(next(summarize([bad]))["outcomes"],{"unconfirmed_rock":1})
            wins.add(name)
        self.assertEqual(wins,{"rocky_boss","rocky_boss_shadow"})
        self.assertIn("rocky_boss",breaks)
        self.assertEqual(rituals,{"rocky_boss_shadow"})

    def test_worm_wave_uses_linked_caves(self):
        cmd = [sys.executable,str(Path(__file__).with_name("champion_world.py")),
               "--worm-wave","--dry-run","--boss"]
        for args in (["worm_boss","--scene","dusk"],["toadstool"],["worm_boss_shadow","--hunt"]):
            self.assertNotEqual(subprocess.run(cmd+args,capture_output=True).returncode,0)
        for boss in ("worm_boss","worm_boss_shadow"):
            cfg=json.loads(subprocess.check_output(cmd+[boss,"--scene","mixed"]))
            self.assertEqual((cfg["arena"],cfg["phase"],cfg["cycle"]),("worm_wave","night",False))
            self.assertTrue(cfg["rocks"] and cfg["rain"] and cfg["adds"])

    def test_native_worm_wave_provenance(self):
        folder = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        logs = (folder/"trials.txt").read_text()
        wins = set()
        for row in map(json.loads, (folder/"worm.jsonl").read_text().splitlines()):
            self.assertFalse(row["changed_during_trial"])
            cfg, result = row["settings"], row["result"]
            self.assertEqual(cfg["arena"], "worm_wave")
            block = logs.split("## "+row["log"].split("#")[1]+"\n")[1].split("## ")[0]
            self.assertIn("Linked Master:",block)
            if row["log"] == "trials.txt#worm_19_1":
                self.assertEqual(result["outcome"],"incomplete_worm")
                self.assertEqual(block.count("hound -16.00"),2)
                self.assertEqual(result["worm_fatal"],"false")
            if result["outcome"] != "win":
                continue
            boss = cfg["boss"]
            wins.add(boss)
            if row["log"] in ("trials.txt#worm_10_1","trials.txt#worm_17_1"):
                cmd = [sys.executable,str(Path(__file__).with_name("champion_world.py")),
                       "--boss",boss,"--recorded-kit","--worm-wave","--scene",cfg["scene"],
                       "--insert","8","--trace","--timescale","10","--limit","750","--dry-run"]
                self.assertEqual(json.loads(subprocess.check_output(cmd)),self.melee_kit(cfg))
            if row["log"] in ("trials.txt#worm_22_1","trials.txt#worm_23_1"):
                self.assertEqual(cfg["timescale"],1)
                self.assertEqual((result["order_early"],result["order_promoted"]),("false","true"))
            if row["log"] == "trials.txt#worm_22_1":
                self.assertIn("action=DUEL_TEMP",block)
                self.assertIn("WORM spare",block)
                self.assertGreater(float(result["temp_min"]),0)
                self.assertNotIn("cold:",result["lost_by"])
            if row["log"] == "trials.txt#worm_20_1":
                self.assertIn("target=hound ",block)
                self.assertRegex(block,r"WORM guard [0-9.]+ wickerbottom ")
                self.assertLess(block.index("WORM guard "),block.index("WORM convert "))
            events = [s.split("[Champion] WORM ")[1].split() for s in block.splitlines() if "]: [Champion] WORM " in s]
            def trace(name):
                return [e[1:] for e in events if e[0] == name]
            self.assertEqual(trace("wave")[0][:3], ["true","available","2"])
            root, hp = trace("spawn")[0]
            self.assertEqual(float(hp),5000)
            rewards = {"chesspiece_wormboss_sketch"}
            if boss=="worm_boss_shadow":
                original,root2,ok,state,hp0 = trace("convert")[0]
                self.assertEqual([original,ok,state,float(hp0)],[root,"true","stalker_corruption_pre",5000])
                self.assertNotEqual(root,root2)
                root=root2
                rewards = {"chesspiece_wormboss_shadow_sketch","atrium_ritual_organ_worm"}
            else:
                self.assertFalse(trace("convert"))
            self.assertEqual(len(trace("damage")),int(result["worm_redirects"]))
            for target,dirt,who,delta,left in trace("damage"):
                self.assertEqual([target,who],[root,"wickerbottom"])
                self.assertNotEqual(dirt,root)
                self.assertLess(float(delta),0)
            self.assertEqual(float(trace("damage")[-1][-1]),0)
            self.assertEqual(trace("death")[0][:3],[root,"true","false"])
            loot={k:i for target,i,k in trace("loot") if target==root}
            self.assertTrue(rewards.issubset(loot))
            self.assertEqual(trace("owned")[0][0],"true")
            if trace("pickup") or boss=="worm_boss_shadow":
                for name in rewards:
                    self.assertIn([root,loot[name],name],trace("pickup"))
            self.assertEqual(next(summarize([row]))["outcomes"],{"win":1})
            for key in ("worm_fatal","worm_wave","worm_redirects","worm_full","worm_owned","worm_converted"):
                bad=dict(row,result=dict(result))
                bad["result"].pop(key)
                self.assertEqual(next(summarize([bad]))["outcomes"],{"unconfirmed_worm":1})
        self.assertEqual(wins,{"worm_boss","worm_boss_shadow"})

    def test_cave_cap_archive_tracks_the_same_toad_and_damage_source(self):
        folder = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        logs = (folder/"trials.txt").read_text()
        emerged, won = set(), set()
        for row in map(json.loads, (folder/"toadstool.jsonl").read_text().splitlines()):
            self.assertFalse(row["changed_during_trial"])
            cfg, result = row["settings"], row["result"]
            if result.get("cap_emerged") != "true":
                self.assertNotEqual(result.get("outcome"), "win")
                continue
            boss = cfg["boss"]
            dark = boss == "toadstool_dark"
            emerged.add(boss)
            block = logs.split("## "+row["log"].split("#")[1]+"\n")[1].split("## ")[0]
            events = [s.split("[Champion] TOAD ")[1].split() for s in block.splitlines() if "]: [Champion] TOAD " in s]
            def trace(name):
                return [e[1:] for e in events if e[0] == name]
            cap, work, shard = trace("generated")[0]
            self.assertEqual((float(work),shard), (3, "2"))
            self.assertIn("CAP_READY", block)
            self.assertEqual([e[:3] for e in trace("chop")], [[cap,w,str(dark).lower()] for w in ("1.67","0.33","0.00")])
            self.assertEqual(bool(trace("burst")), dark)
            if dark:
                bird, = trace("bird")[0]
                c, source, distance, at = trace("burst")[0]
                self.assertEqual((c,source), (cap,bird))
                self.assertLessEqual(float(distance),3)
                self.assertLess(float(at),float(trace("chop")[0][-1]))
            (c,v,prefab,hp,_), = trace("emerge")
            self.assertEqual((c,prefab,float(hp)),(cap,boss,99999 if dark else 52500))
            if cfg.get("capChest"):
                (store, source, radius, upgraded), = trace("chest")
                self.assertEqual((source,upgraded),(cap,"true"))
                self.assertTrue(13 <= float(radius) <= 21)
                stock = {name:float(n) for box,name,n in trace("stock") if box==store}
                self.assertEqual(stock, dict(gunpowder=400,bomb_lunarplant=200,panflute=5,
                    icestaff=1,torch=1,wormlight=8,dragonpie=20,blowdart_pipe=20))
                initial = stock.copy()
                moved = dict.fromkeys(stock,0)
                for box,name,loss,gain,left,at in trace("take"):
                    self.assertEqual(box, store)
                    self.assertGreater(float(at),0)
                    self.assertGreater(float(loss),0)
                    self.assertEqual(loss,gain)
                    self.assertLessEqual(float(left)+float(loss),stock[name])
                    stock[name] = float(left)
                    moved[name] += float(gain)
                for name,field in (("gunpowder","cap_fetched"), ("bomb_lunarplant","cap_tree_stock"),
                                   ("panflute","cap_flutes")):
                    self.assertEqual(moved[name],int(result[field]))
                self.assertEqual(bool(trace("take")),int(result["cap_visits"])>0)
                if trace("balance") or result["outcome"]=="win":
                    self.assertEqual({e[1] for e in trace("balance")}, set(initial))
                    valid = True
                    for box,name,start,gain,left,gap in trace("balance"):
                        self.assertEqual((box,float(start),float(gain)),(store,initial[name],moved[name]))
                        self.assertEqual(float(gap),initial[name]-moved[name]-float(left))
                        valid = valid and float(gap)==0
                    if not valid:
                        self.assertEqual(result["cap_balanced"],"false")
                    if result["outcome"]=="win":
                        self.assertTrue(valid)
            if result["outcome"] == "missing_toad_loot":
                self.assertEqual(trace("death")[0][:3], [v,"true","false"])
                self.assertEqual(trace("cap_kill"), [[cap,v,"true"]])
                self.assertNotEqual(result["cap_owned"],"true")
                self.assertFalse(trace("owned"))
                self.assertNotIn("win",next(summarize([row]))["outcomes"])
                continue
            if result["outcome"] != "win":
                continue
            won.add(boss)
            self.assertEqual(next(summarize([row]))["outcomes"], {"win":1})
            self.assertFalse(trace("foreign"))
            self.assertTrue(any(e[0]==v for e in trace("attack")))
            self.assertEqual(len(trace("link")), int(result["cap_trees"]))
            self.assertEqual(len(trace("unlink")), int(result["cap_clear"]))
            for target,tree,*_ in trace("unlink"):
                self.assertEqual(target,v)
                self.assertTrue(any(e[:2]==[v,tree] for e in trace("link")))
            self.assertEqual(len(trace("blast")), int(result["cap_blasts"]))
            for pile,target,damage,hp,when in trace("blast"):
                self.assertEqual(v,target)
                self.assertGreater(float(damage),0)
                self.assertTrue(any(e[0]==pile and e[-1]=="true" for e in trace("stack")))
                self.assertTrue(any(e[:2]==[pile,v] and float(e[2])<float(when) for e in trace("lit")))
            self.assertEqual(trace("death")[0][:3], [v,"true","false"])
            self.assertEqual(trace("cap_kill"),[[cap,v,"true"]])
            count = "2.00" if dark else "1.00"
            self.assertEqual(trace("owned")[0][:4], [v,count,count,"true"])
            if row["log"] == "trials.txt#toad_55_1":
                self.assertEqual(trace("pack"),[["krampus_sack","15.00","14.00","492.00","5.00","40.00"]])
                self.assertFalse(trace("stock") or trace("take"))
                self.assertEqual(len({e[0] for e in trace("blast")}),13)
                self.assertEqual([float(e[2]) for e in trace("blast")],[8000]*12+[2400])
                self.assertEqual(len(trace("out")),13)
                self.assertEqual((result["cap_powder_left"],result["cap_bombs_left"],result["dart_shots"]),
                                 ("0","1","5"))
                self.assertEqual((result["order_early"],result["order_promoted"]),("false","true"))
                self.assertEqual([e[-1] for e in trace("drop") if e[2]=="blueprint"],
                                 ["blue_mushroomhat","green_mushroomhat","mushroom_light2","sleepbomb"])
                self.assertEqual(len([e for e in trace("drop") if e[2]=="shroom_skin"]),2)
                self.assertEqual(trace("death")[0][3],"411.03")
                self.assertEqual(trace("owned")[0][4],"417.13")
                self.assertIn("action=TOAD_HUSH", block)
                self.assertIn("action=TOAD_SUSTAIN", block)
                cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")), "--boss", boss,
                       "--recorded-kit", "--cap", "--scene", "spring", "--limit", "3600",
                       "--timescale", "10", "--trace", "--insert", "30", "--dry-run"]
                current=json.loads(subprocess.check_output(cmd))
                self.assertEqual(current["arena"],cfg["arena"])
                self.assertEqual(current["boss"],cfg["boss"])
                self.assertNotIn("gunpowder",current["food"])
                self.assertNotIn("bombs",current)
                self.assertIn("moonglassaxe",current["kit"])
            if row["log"] == "trials.txt#toad_36_1":
                self.assertEqual(len({e[0] for e in trace("blast")}), 6)
                self.assertEqual(sum(float(e[2]) for e in trace("blast")), 48000)
                self.assertEqual(len(trace("out")), 6)
                self.assertEqual(result["dart_shots"], "20")
                self.assertEqual((result["order_early"],result["order_promoted"]), ("false","true"))
                self.assertEqual([e[-1] for e in trace("drop") if e[2]=="blueprint"],
                                 ["red_mushroomhat","mushroom_light2"])
                self.assertTrue(any(e[2]=="shroom_skin" for e in trace("drop")))
                self.assertTrue(any(e[2]=="chesspiece_toadstool_sketch" for e in trace("drop")))
                cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")), "--boss", boss,
                       "--recorded-kit", "--cap", "--scene", cfg["scene"], "--limit", "3600",
                       "--timescale", "10", "--trace", "--insert", "30", "--dry-run"]
                active=json.loads(subprocess.check_output(cmd))
                for field in ("arena","boss","members","scene","season","phase"):
                    self.assertEqual(active[field],cfg[field])
                self.assertNotIn("gunpowder",active["food"])
                self.assertIn("moonglassaxe",active["kit"])
                self.assertNotIn("bombs",active)
        self.assertEqual(emerged, {"toadstool","toadstool_dark"})
        self.assertEqual(won, {"toadstool","toadstool_dark"})

    def test_scrappy_archive_tracks_heap_picks_counter_and_real_loot(self):
        folder = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        rows = list(map(json.loads, (folder/"scrappy.jsonl").read_text().splitlines()))
        logs = (folder/"trials.txt").read_text()
        prizes = set()
        linked = False
        for row in rows:
            self.assertFalse(row["changed_during_trial"])
            cfg, result = row["settings"], row["result"]
            block = logs.split("## "+row["log"].split("#")[1]+"\n")[1].split("## ")[0]
            if result["outcome"] == "error":
                continue
            self.assertEqual(parse_receipt(next(line for line in block.splitlines() if line.startswith("[Champion] TRIAL "))), result)
            if result["outcome"] != "win":
                continue
            summary, = summarize([row])
            self.assertEqual(summary["outcomes"], {"win": 1})
            self.assertEqual(summary["order_handoff"], {"promoted_after_win": 1})
            setup = [s.split("[ScrapSetup]")[1].split() for s in block.splitlines() if "]: [ScrapSetup]" in s]
            self.assertEqual([int(e[1]) for e in setup if e[0]=="cycle"], list(range(12)))
            self.assertIn(["cycle", "9", "1", "false", "false"], setup)
            self.assertIn(["cycle", "10", "0", "true", "false"], setup)
            self.assertIn(["cycle", "11", "10", "true", "true"], setup)
            ready, = [e for e in setup if e[0]=="READY"]
            if cfg.get("watchJunk"):
                self.assertIs(row.get("junk_ready"), True)
                self.assertIn(["defeat", "2", "forestjunkpile"], setup)
                self.assertIn("[Champion] PRISON owned ", block)
                self.assertEqual(setup[0][1], "linked")
                self.assertEqual(next(summarize([dict(row, junk_ready=False)]))["outcomes"], {"unconfirmed_junk_unlock":1})
                linked = True
                continue
            self.assertEqual(setup[0][1], "fixture")
            self.assertEqual(ready[-1], str(cfg["rifts"]).lower())
            events = [s.split("[Champion] SCRAP ")[1].split() for s in block.splitlines() if "]: [Champion] SCRAP " in s]
            heap, location, rifts = next(e[1:] for e in events if e[0]=="generated")
            self.assertEqual((float(heap), location, rifts), (float(ready[1]), "forestjunkpile", ready[-1]))
            picks = [e[1:5] for e in events if e[0]=="pick"]
            v = picks[0][1]
            self.assertEqual(picks, [[heap,v,"1.00","true"],[heap,v,"2.00","true"],[heap,v,"3.00","false"]])
            attacks = [e for e in events if e[0] in ("attack_swing","tackle_loop","cannon","attack_pounce")]
            self.assertTrue(any(e[1:3] == [v, "true"] for e in attacks))
            if "scrap_falls" in result:
                falls = [e for e in events if e[0]=="landed"]
                self.assertEqual(len(falls), int(result["scrap_falls"]))
                self.assertEqual(len({e[1] for e in falls}), len(falls))
                for _, guid, attacker, elapsed, when in falls:
                    self.assertEqual(attacker, v)
                    self.assertGreaterEqual(float(elapsed), .5)
                    self.assertTrue(any(e[:2]==["throw",v] and float(e[-2]) < float(when) for e in events))
            if cfg.get("postChampion"):
                self.assertIn(["equipment", heap, "true", "1.00"], events)
                self.assertEqual(sum(e[0]=="cannon" for e in attacks), int(result["scrap_shots"]))
            self.assertEqual(next(e[1:3] for e in events if e[0]=="minimum"), [v,"true"])
            self.assertEqual(float(next(e[-1] for e in events if e[0]=="defeat")), 1)
            hat, item, n, prize, time = next(e[1:] for e in events if e[0]=="owned")
            rewards = {e[2]:e[3:] for e in events if e[:2]==["reward",v]}
            self.assertIn("chesspiece_daywalker2_sketch", [r[0] for r in rewards.values()])
            self.assertEqual(rewards[hat][0], "scrap_monoclehat")
            self.assertEqual(sum(r[0]=="wagpunk_bits" for r in rewards.values()), int(float(n)))
            self.assertEqual(int(float(n)), int(result["scrap_bits"]))
            self.assertEqual(prize, result["scrap_prize"])
            self.assertEqual(rewards[item][1]+"_blueprint" if cfg["rifts"] else rewards[item][0], prize)
            prizes.add(cfg["rifts"])
        self.assertEqual(prizes, {False, True})
        self.assertTrue(linked)

    def test_scrappy_seasons_at_active_heap(self):
        archive = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        rows = {r["log"]:r for r in map(json.loads, (archive/"scrappy.jsonl").read_text().splitlines())}
        sample = [rows[f"trials.txt#scrap_{i}_1"] for i in (16,19,20,21)]
        matrix, = season_matrix(sample)
        self.assertTrue(matrix["distinct_tracked_worlds"])
        self.assertFalse(matrix["missing"])
        for row in sample:
            cfg, result = row["settings"], row["result"]
            self.assertEqual(cfg["arena"], "junkyard")
            self.assertTrue(cfg["rifts"] and cfg["postChampion"])
            self.assertGreater(int(result["scrap_shots"]), 0)
            season = matrix["seasons"][cfg["scene"]]
            self.assertEqual(season["outcomes"], {"win": 1})
            self.assertEqual(season["orders"], {"promoted_after_win": 1})
        self.assertEqual(sample[2]["result"]["precipitation"], "true")

    def test_scrappy_melee_finish_and_short_supply_refusal(self):
        archive = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        rows = {r["log"]:r for r in map(json.loads, (archive/"scrappy.jsonl").read_text().splitlines())}
        a, b = (rows[f"trials.txt#scrap_{i}_1"] for i in (17,18))
        self.assertEqual(a["revision"], b["revision"])
        self.assertEqual(a["settings"], dict(b["settings"], darts=100))
        self.assertEqual(b["settings"]["darts"], 80)
        win, refused = a["result"], b["result"]
        self.assertEqual((win["outcome"], win["dart_shots"], win["scrap_falls"]), ("win","100","12"))
        self.assertIn("hambat:43/", win["dealt"])
        self.assertEqual((refused["outcome"], refused["heap_picks"], refused["dart_shots"]), ("refused","0","0"))

    def test_scrappy_requires_prior_unlock_three_picks_and_the_matching_reward(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")), "--dry-run", "--boss"]
        for args in (["daywalker", "--junkyard"], ["daywalker2", "--rifts"], ["daywalker2", "--watch-junk"]):
            self.assertNotEqual(subprocess.run(cmd+args, capture_output=True).returncode, 0)
        cfg = json.loads(subprocess.check_output(cmd+["daywalker2", "--junkyard"]))
        self.assertEqual((cfg["arena"], cfg["prior"], cfg["rifts"]), ("junkyard", "fixture", False))
        result = dict(boss="daywalker2", scene="baseline", arena="junkyard", season="autumn", phase_start="day",
                      outcome="win", defeated="1", required="1", commit="daywalker2", commit_end="victory",
                      heap_picks="3", uncovered="true", scrap_counter="true", scrap_owned="true",
                      scrap_bits="4", scrap_prize="wagpunkbits_kit", scrap_surrender="true", loot_confirmed="true")
        def outcome(**changes):
            return next(summarize([dict(settings=cfg, result={**result, **changes})]))["outcomes"]
        self.assertEqual(outcome(), {"win": 1})
        for field in ("commit", "commit_end", "heap_picks", "uncovered", "scrap_counter", "scrap_owned",
                      "scrap_bits", "scrap_prize", "scrap_surrender", "loot_confirmed"):
            self.assertEqual(outcome(**{field: "-"}), {"unconfirmed_scrap": 1})
        self.assertEqual(outcome(scrap_prize="wagpunkhat_blueprint"), {"unconfirmed_scrap": 1})
        cfg = json.loads(subprocess.check_output(cmd+["daywalker2", "--junkyard", "--rifts"]))
        self.assertEqual(outcome(), {"unconfirmed_scrap": 1})
        for recipe in ("armorwagpunk", "wagpunkhat", "chestupgrade_stacksize", "wagpunkbits_kit"):
            self.assertEqual(outcome(scrap_prize=recipe+"_blueprint", scrap_bits="5"), {"win": 1})

    def test_cave_prison_wins_match_native_events(self):
        archive = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        rows = list(map(json.loads, (archive/"daywalker.jsonl").read_text().splitlines()))
        raw = (archive/"trials.txt").read_text()
        self.assertTrue(any(r["result"]["outcome"] == "win" for r in rows))
        for row in rows:
            self.assertFalse(row["changed_during_trial"])
            self.assertEqual(row["settings"]["arena"], "prison")
            block = raw.split("## "+row["log"].split("#")[1]+"\n")[1].split("## ")[0]
            self.assertIn("Linked Master: World generated", block)
            self.assertIn("[Champion] CAVE_READY", block)
            if row["result"]["outcome"] == "error":
                continue
            receipt = parse_receipt(next(s for s in block.splitlines() if s.startswith("[Champion] TRIAL")))
            self.assertEqual(receipt, row["result"])
            if receipt["outcome"] != "win":
                continue
            summary, = summarize([row])
            if "purpleamulet" in row["settings"]["kit"]:
                self.assertEqual(summary["outcomes"], {"unverified_no_amulet": 1})
            else:
                self.assertEqual(summary["outcomes"], {"win": 1})
                self.assertEqual(summary["order_handoff"], {"promoted_after_win": 1})
            events = [s.split("[Champion] PRISON ")[1].split() for s in block.splitlines() if "[Champion] PRISON " in s]
            def many(label):
                return [e[1:] for e in events if e[0] == label]
            def one(label):
                event, = many(label)
                return event
            if "purpleamulet" not in row["settings"]["kit"]:
                self.assertFalse(any("amulet" in e[0] for e in many("equip")))
                caps = [e for e in many("eat") if e[0] == "green_cap"]
                self.assertEqual(caps[-1][2], "true")
                last_leech = max(float(e[-1]) for e in many("leech"))
                self.assertLess(float(caps[-1][-1]), last_leech)
                self.assertTrue(any(e[0] == "cactus_meat_cooked" and float(e[1]) >= .46 and
                                    float(e[-1]) > last_leech for e in many("eat")))
            boss, n, shard = one("generated")
            self.assertEqual((float(n), shard), (3, "2"))
            pillars = {p for v, p, w in many("pillar") if v == boss and float(w) == 10}
            self.assertEqual(len(pillars), 3)
            self.assertEqual({e[0] for e in many("mine")}, pillars)
            self.assertEqual(one("freed")[0], boss)
            self.assertEqual(len({e for e, v, own, t in many("leech") if v == boss and own == "true"}), 3)
            self.assertEqual(len(many("attack_slam")), int(receipt["slams"]))
            broken = {p for p, hole, t in many("shatter")}
            self.assertTrue(broken <= pillars)
            self.assertEqual(len(broken), int(receipt["shattered"]))
            self.assertEqual({p for p, item, n in many("stone")}, broken)
            self.assertEqual(one("defeat")[0], boss)
            self.assertEqual([e[:2] for e in many("minimum")][-1], [boss, "true"])
            self.assertIn("chesspiece_daywalker_sketch", [e[2] for e in many("reward")])
            self.assertEqual(float(one("defeat")[-1]), 1)
            chest, helm, stones, fuel, end = one("owned")
            self.assertEqual((int(float(stones)), int(float(fuel))), (int(receipt["stone"]), int(receipt["horrorfuel"])))
            self.assertEqual(int(float(stones)), len({e[1] for e in many("stone")}))
            plans = {e[1]: e[-1] for e in many("reward") if e[0] == boss}
            self.assertEqual((plans[chest], plans[helm]), ("armordreadstone", "dreadstonehat"))

    def test_prison_seasonal_comparison_keeps_same_build_and_kit(self):
        archive = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        rows = list(map(json.loads, (archive/"daywalker.jsonl").read_text().splitlines()))
        study = [r for r in rows if r["log"] in {f"trials.txt#prison_{i}_1" for i in range(30,34)}]
        matrix, = season_matrix(study)
        self.assertTrue(matrix["distinct_tracked_worlds"])
        self.assertFalse(matrix["missing"])
        for season in matrix["seasons"].values():
            self.assertEqual(season["outcomes"], {"win": 1})
            self.assertEqual(season["orders"], {"promoted_after_win": 1})
        self.assertTrue(all(r["settings"]["arena"] == "prison" for r in study))
        self.assertEqual(next(r for r in study if r["settings"]["scene"] == "spring")["result"]["precipitation"], "true")

    def test_prison_responds_to_the_attacking_hound_before_resuming_mining(self):
        archive = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        raw = (archive/"trials.txt").read_text()
        for n in (37, 38):
            block = raw.split(f"## prison_{n}_1\n")[1].split("## ")[0]
            def steps(target):
                return [int(s.split("confirmed=")[1].split()[0]) for s in block.splitlines()
                        if "native action completed" in s and f"target={target} " in s]
            hound, pillars = steps("hound"), steps("daywalker_pillar")
            self.assertGreaterEqual(len(hound), 3)
            self.assertLess(min(pillars), min(hound))
            self.assertGreater(max(pillars), max(hound))
            self.assertIn("[Champion] PRISON freed ", block)

    def test_prison_refuses_missing_supplies_before_first_swing(self):
        archive = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        raw = (archive/"trials.txt").read_text()
        rows = {r["log"]: r for r in map(json.loads, (archive/"daywalker.jsonl").read_text().splitlines())}
        for n, why in [(35, "tough mining tool"), (36, "fresh green caps and cooked cactus")]:
            name = f"prison_{n}_1"
            r = rows["trials.txt#"+name]
            self.assertEqual(r["result"]["outcome"], "refused")
            self.assertEqual(r["result"]["pillars_mined"], "0")
            self.assertEqual(r["result"]["chains_broken"], "false")
            block = raw.split("## "+name+"\n")[1].split("## ")[0]
            self.assertIn("[Champion] PRISON refused "+why, block)
            self.assertNotIn("[Champion] PRISON mine ", block)
            if n == 35:
                self.assertIn("pickaxe", r["settings"]["kit"])
            else:
                self.assertNotIn("green_cap", r["settings"]["food"])

    def test_recorded_prison_kit_is_a_real_no_amulet_clear(self):
        root = Path(__file__).resolve().parent
        opts = [sys.executable, str(root/"champion_world.py"), "--boss", "daywalker", "--prison",
                "--recorded-kit", "--trace", "--insert", "30", "--timescale", "10", "--limit", "680",
                "--dry-run", "--scene"]
        snapshot = json.loads((root.parent/"docs/reports/boss-20261217/legacy_kits.json").read_text())["daywalker"]
        cfg = json.loads(subprocess.check_output(opts+[snapshot["scene"]]))
        self.assertFalse(any("amulet" in item for item in cfg["kit"] + cfg["worn"]))
        self.assertGreaterEqual(cfg["food"]["green_cap"], 5)
        self.assertGreaterEqual(cfg["food"]["cactus_meat_cooked"], 8)
        archive = root.parent/"docs/reports/boss-20261217/daywalker.jsonl"
        row, = (r for r in map(json.loads, archive.read_text().splitlines()) if str(r["seed"]) == snapshot["seed"])
        self.assertEqual(self.melee_kit(row["settings"]),cfg)
        self.assertEqual(row["result"]["prison_amulet"], "false")
        self.assertEqual(next(summarize([row]))["outcomes"], {"win": 1})

    def test_prison_requires_real_cave_surrender_and_post_loot(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--dry-run", "--prison", "--boss"]
        self.assertNotEqual(subprocess.run(cmd+["daywalker2"], capture_output=True).returncode, 0)
        cfg = json.loads(subprocess.check_output(cmd+["daywalker"]))
        self.assertEqual((cfg["arena"], cfg["phase"]), ("prison", "night"))
        result = dict(boss="daywalker", scene="baseline", arena="prison", season="autumn",
                      phase_start="night", outcome="win", defeated="1", required="1", slams="3",
                      commit="daywalker", commit_end="victory", pillars_mined="3", chains_broken="true",
                      leeches="3", shattered="2", stone="6", horrorfuel="4", surrender="true",
                      prison_owned="true", loot_confirmed="true", prison_amulet="false")
        def outcome(**changes):
            return next(summarize([dict(settings=cfg, result={**result, **changes})]))["outcomes"]
        self.assertEqual(outcome(), {"win": 1})
        for value in ("true", None):
            self.assertEqual(outcome(prison_amulet=value), {"unverified_no_amulet": 1})
        for field in ("pillars_mined", "chains_broken", "leeches", "slams", "shattered", "stone", "horrorfuel",
                      "surrender", "prison_owned", "loot_confirmed", "commit", "commit_end"):
            self.assertEqual(outcome(**{field: "-"}), {"unconfirmed_prison": 1})
        for bad in (dict(leeches="2"), dict(stone="5"), dict(shattered="1"), dict(stone="9"),
                    dict(slams="0"), dict(horrorfuel="3")):
            self.assertEqual(outcome(**bad), {"unconfirmed_prison": 1})

    def test_hive_receipts_match_actual_queen_guards_and_loot(self):
        archive = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        runs = list(map(json.loads, (archive/"beequeen.jsonl").read_text().splitlines()))
        raw = (archive/"trials.txt").read_text()
        self.assertEqual([r["result"]["outcome"] for r in runs[:7]],
                         ["refused", "timeout", "withdrawn", "withdrawn", "dead", "withdrawn", "dead"])
        self.assertEqual((runs[6]["result"]["commit_end"], runs[6]["result"]["boss_hp"]), ("victory", "0"))
        mixed = runs[25]["result"]
        self.assertEqual((mixed["adds"], mixed["precipitation"]), ("true", "true"))
        self.assertIn("lightning:12", mixed["lost_by"].split(","))
        self.assertIn("hound/attack:2", mixed["lost_by"].split(","))
        self.assertEqual(runs[27]["result"]["outcome"], "withdrawn")
        self.assertIn("Land route TASK lines: 598", raw.split("## hive_28_1\n")[1].split("## ")[0])
        self.assertIn("act=HIVE_REJOIN", raw.split("## hive_36_1\n")[1].split("## ")[0])
        matrix, = season_matrix(runs[33:37])
        self.assertTrue(matrix["distinct_tracked_worlds"])
        self.assertEqual(matrix["missing"], [])
        self.assertEqual(matrix["seasons"]["winter"]["outcomes"], {"refused": 1})
        for season in ("autumn", "summer", "spring"):
            self.assertEqual(matrix["seasons"][season]["outcomes"], {"win": 1})
        self.assertEqual(runs[37]["settings"]["timescale"], 6)
        self.assertEqual(runs[37]["result"]["outcome"], "win")
        self.assertEqual(runs[38]["result"]["adds"], "true")
        self.assertEqual(runs[39]["result"]["outcome"], "refused")
        self.assertEqual(runs[39]["result"]["hive_hammers"], "0")
        self.assertIn("HIVE refused glow berries", raw.split("## hive_40_1\n")[1].split("## ")[0])
        for r in runs:
            block = raw.split("## "+r["log"].split("#")[1]+"\n")[1].split("## ")[0]
            self.assertFalse(r["changed_during_trial"])
            if r["result"]["outcome"] == "error":
                continue
            d = parse_receipt(next(s for s in block.splitlines() if s.startswith("[Champion] TRIAL")))
            self.assertEqual(d, r["result"])
            if d["outcome"] != "win":
                continue
            summary, = summarize([r])
            self.assertEqual(summary["outcomes"], {"win": 1})
            self.assertEqual(summary["order_handoff"], {"promoted_after_win": 1})
            events = [s.split("[Champion] HIVE ")[1].split() for s in block.splitlines() if "[Champion] HIVE " in s]
            def many(label):
                return [e[1:] for e in events if e[0] == label]
            def one(label):
                row, = many(label)
                return row
            home, hive, work = one("generated")
            self.assertEqual(float(work), 16)
            self.assertEqual(len(many("hammer")), int(d["hive_hammers"]))
            self.assertTrue(all(e[0] == hive for e in many("hammer")))
            self.assertLess(float(many("hammer")[-1][1]), 12)
            base, queen, valid, state = one("summoned")
            self.assertEqual((base, valid, state), (home, "true", "emerge"))
            self.assertEqual(one("death")[:3], [queen, "true", "false"])
            self.assertTrue(all(e[0] == queen and e[2] == "false" for e in many("guard")))
            ids = {e[1] for e in many("guard")}
            self.assertEqual(len(ids), int(d["guards"]))
            self.assertEqual({e[0] for e in many("guard_death") if e[1] == "true"}, ids)
            self.assertTrue(all(e[0] in ids for e in many("sleep")))
            self.assertEqual(len(many("sleep")), int(d["guard_sleeps"]))
            self.assertEqual(len(many("focustarget")), int(d["focuses"]))
            self.assertEqual(len(many("screech")), int(d["screeches"]))
            hat, recipe, jelly, end = one("owned")
            self.assertIn([queen, hat, "hivehat", "nil"], many("reward"))
            self.assertIn([queen, recipe, "blueprint", "bundlewrap"], many("reward"))
            self.assertEqual(len({e[1] for e in many("reward") if e[0] == queen and e[2] == "royal_jelly"}),
                             int(float(jelly)))
            self.assertLess(float(one("death")[-1]), float(end))
            self.assertIn("DROP beequeen chesspiece_beequeen_sketch", block)
            safe, kills, checked = one("clear")
            self.assertEqual((safe, int(float(kills))), ("true", len(ids)))
            self.assertGreaterEqual(float(checked)-float(end), 5.99)

    def test_hive_requires_summon_guards_attribution_and_pickup(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--dry-run", "--hive", "--boss"]
        self.assertNotEqual(subprocess.run(cmd+["dragonfly"], capture_output=True).returncode, 0)
        cfg = json.loads(subprocess.check_output(cmd+["beequeen"]))
        self.assertEqual(cfg["arena"], "giant_hive")
        self.assertTrue(cfg["hive"])
        result = dict(boss="beequeen", scene="baseline", arena="giant_hive", season="autumn",
                      phase_start="day", outcome="win", defeated="1", required="1",
                      commit="beequeen", commit_end="victory", hive_hammers="7", hive_summon="true",
                      guards="8", guard_kills="8", swarm_clear="true", hive_jelly="6", hive_last_hit="true", hive_owned="true",
                      loot_confirmed="true", boss_healed="0", resets="0")
        def outcome(**changes):
            return next(summarize([dict(settings=cfg, result={**result, **changes})]))["outcomes"]
        self.assertEqual(outcome(), {"win": 1})
        for field in ("hive_hammers", "hive_summon", "guards", "guard_kills", "swarm_clear", "hive_jelly", "hive_last_hit",
                      "hive_owned", "loot_confirmed", "boss_healed", "resets", "commit", "commit_end"):
            self.assertEqual(outcome(**{field: "-"}), {"unconfirmed_hive": 1})
        for bad in (dict(guards="3", guard_kills="3"), dict(guard_kills="7"), dict(hive_jelly="5"),
                    dict(hive_hammers="0"), dict(boss_healed="1")):
            self.assertEqual(outcome(**bad), {"unconfirmed_hive": 1})

    def test_dragonfly_field_receipts_bind_ponds_spawn_waves_and_rewards(self):
        archive = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        runs = list(map(json.loads, (archive/"dragonfly.jsonl").read_text().splitlines()))
        raw = (archive/"trials.txt").read_text()
        self.assertEqual(runs[0]["result"]["outcome"], "error")
        for r in runs[1:3]:
            self.assertEqual(r["result"]["outcome"], "withdrawn")
            self.assertEqual(r["result"]["commit_end"], "outside lava field")
        first = runs[3]["result"]
        self.assertEqual((first["outcome"], first["kill_time"], first["lavae"]), ("win", "491.0", "18"))
        self.assertEqual((first["lava_ice"], first["lava_frozen"], first["fly_sleeps"]), ("6", "2", "3"))
        matrix, = season_matrix(runs[10:14])
        self.assertTrue(matrix["distinct_tracked_worlds"])
        self.assertEqual(matrix["missing"], [])
        self.assertEqual(runs[13]["result"]["precipitation"], "true")
        self.assertEqual(runs[14]["result"]["adds"], "true")
        self.assertEqual(runs[15]["result"]["phase_start"], "night")
        self.assertEqual(runs[15]["result"]["dark"], "true")
        refusal = runs[16]
        self.assertEqual(refusal["result"]["outcome"], "refused")
        self.assertEqual(refusal["result"]["boss_hp"], "27500")
        refused_log = raw.split("## drake_17_1\n")[1].split("## ")[0]
        self.assertIn("LAVA refused space for scale and blueprint", refused_log)
        self.assertNotIn("LAVA engaged", refused_log)
        light = [runs[17], *runs[19:22]]
        matrix, = season_matrix(light)
        self.assertTrue(matrix["distinct_tracked_worlds"])
        self.assertEqual(matrix["missing"], [])
        for r in light:
            self.assertNotIn("nightsword", r["settings"]["kit"])
            self.assertRegex(r["result"]["dealt"], r"^hambat:\d+/\d+$")
        validated = runs[10:16] + runs[17:22]
        for r in validated:
            self.assertEqual(r["result"]["outcome"], "win")
            self.assertEqual(r["revision"], runs[10]["revision"])
        for r in runs:
            block = raw.split("## " + r["log"].split("#")[1] + "\n")[1].split("## ")[0]
            self.assertFalse(r["changed_during_trial"])
            if r["result"]["outcome"] == "error":
                continue
            trial = parse_receipt(next(line for line in block.splitlines() if line.startswith("[Champion] TRIAL")))
            self.assertEqual(trial, r["result"])
            if trial["outcome"] != "win":
                self.assertNotIn("LAVA owned", block)
                continue
            summary = next(summarize([r]))
            self.assertEqual(summary["outcomes"], {"win": 1})
            self.assertEqual(summary["order_handoff"], {"promoted_after_win": 1})
            events = [line.split("[Champion] LAVA ")[1].split() for line in block.splitlines()
                      if "[Champion] LAVA " in line]
            def many(label):
                return [e[1:] for e in events if e[0] == label]
            def one(label):
                row, = many(label)
                return row
            nest, ponds, _, _ = one("generated")
            boss, home, hp, asleep = one("ready")
            self.assertEqual((home, hp, asleep), (nest, "27500.00", "false"))
            self.assertEqual(int(float(ponds)), int(trial["ponds"]))
            self.assertEqual(one("engaged")[:2], [boss, nest])
            self.assertEqual(one("death")[:3], [boss, "true", "false"])
            born = many("spawn")
            self.assertTrue(all(e[0] == boss and e[3] == "false" for e in born))
            ids = {e[1] for e in born}
            self.assertEqual(len(ids), int(trial["lavae"]))
            self.assertEqual(len(many("ended")), len(ids))
            self.assertEqual(many("ended")[-1][:2], [boss, "0.00"])
            for event, key in (("ice","lava_ice"), ("frozen","lava_frozen"), ("transform_fire","enrages"),
                               ("flute","flute_plays"), ("sleep","fly_sleeps")):
                self.assertEqual(len(many(event)), int(trial[key]))
                self.assertTrue(all(e[0] == boss for e in many(event)))
            self.assertTrue(all(e[1] in ids for e in many("ice")+many("frozen")))
            if r in validated:
                waves = [[e[1] for e in born if float(e[2]) == i] for i in (1, 2, 3)]
                self.assertEqual(list(map(len, waves)), [5, 6, 7])
                last = [wave[-1] for wave in waves]
                self.assertEqual([e[1] for e in many("frozen")], last)
                self.assertTrue(all(e[1] in last for e in many("ice")))
                self.assertEqual([len(many(k)) for k in ("transform_fire", "flute", "sleep")], [3]*3)
            scale, plan, end = one("owned")
            self.assertIn([boss, scale, "dragon_scales", "nil"], many("reward"))
            self.assertIn([boss, plan, "blueprint", "dragonflyfurnace"], many("reward"))
            self.assertLess(float(one("death")[-1]), float(end))

    def test_lava_field_requires_an_engaged_dragonfly_and_recovered_loot(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--dry-run", "--lava-field", "--boss"]
        self.assertNotEqual(subprocess.run(cmd+["beequeen"], capture_output=True).returncode, 0)
        cfg = json.loads(subprocess.check_output(cmd+["dragonfly"]))
        self.assertTrue(cfg["lavaField"])
        self.assertEqual(cfg["arena"], "lava_field")
        result = dict(boss="dragonfly", scene="baseline", arena="lava_field", season="autumn",
                      phase_start="day", outcome="win", defeated="1", required="1",
                      commit="dragonfly", commit_end="victory", ponds="6", lava_engaged="true",
                      lava_attack="true", fly_last_hit="true", fly_recovered="true", loot_confirmed="true",
                      lavae="18", lavae_ended="18", boss_healed="0", resets="0")
        def outcome(**changes):
            return next(summarize([dict(settings=cfg, result={**result, **changes})]))["outcomes"]
        self.assertEqual(outcome(), {"win": 1})
        for field in ("ponds", "lava_engaged", "lava_attack", "fly_last_hit", "fly_recovered",
                      "loot_confirmed", "lavae", "lavae_ended", "boss_healed", "resets", "commit", "commit_end"):
            self.assertEqual(outcome(**{field: "-"}), {"unconfirmed_dragonfly": 1})
        for bad in (dict(lavae_ended="17"), dict(resets="1"), dict(boss_healed="21000"), dict(ponds="0")):
            self.assertEqual(outcome(**bad), {"unconfirmed_dragonfly": 1})

    def test_fossil_world_receipts_trace_the_summon_and_returned_heart(self):
        archive = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        runs = list(map(json.loads, (archive/"fossils.jsonl").read_text().splitlines()))
        raw = (archive/"trials.txt").read_text()
        self.assertEqual(runs[6]["result"]["outcome"], "missing_fossils")
        self.assertEqual(runs[9]["settings"]["replay"], "bones_7_1")
        self.assertEqual(runs[9]["seed"], runs[6]["seed"])
        self.assertEqual(runs[9]["result"]["outcome"], "win")
        self.assertEqual(runs[19]["result"]["outcome"], "refused")
        self.assertIn("cold:6", runs[21]["result"]["lost_by"])
        normal = runs[23]
        self.assertEqual(normal["settings"]["timescale"], 1)
        self.assertEqual(normal["settings"]["food"]["dragonpie"], 6)
        self.assertEqual(normal["result"]["food_used"], "5")
        self.assertNotIn("cold:", normal["result"]["lost_by"])
        completed = [g for g in season_matrix(runs) if not g["missing"]]
        self.assertCountEqual([g["boss"] for g in completed], ["stalker_forest", "stalker", "stalker"])
        self.assertEqual(len({g["revision"] for g in completed}), 2)
        for group in completed:
            self.assertTrue(group["distinct_tracked_worlds"])
            for season in group["seasons"].values():
                self.assertEqual(season["outcomes"], {"win": 1})
                self.assertEqual(season["orders"], {"promoted_after_win": 1})
        for r in runs:
            block = raw.split("## " + r["log"].split("#")[1] + "\n")[1].split("## ")[0]
            self.assertFalse(r["changed_during_trial"])
            if r["result"]["outcome"] == "error":
                self.assertIn("bad argument #2 to 'format'", block)
                continue
            trial = parse_receipt(next(line for line in block.splitlines() if line.startswith("[Champion] TRIAL")))
            self.assertEqual(trial, r["result"])
            if trial["outcome"] == "refused":
                self.assertIn("FOSSIL refused short night", block)
                self.assertNotIn("FOSSIL placed", block)
                continue
            if trial["outcome"] != "win":
                self.assertNotIn("FOSSIL owned", block)
                continue
            summary = next(summarize([r]))
            self.assertEqual(summary["outcomes"], {"win": 1})
            self.assertEqual(summary["order_handoff"], {"promoted_after_win": 1})
            events = [line.split("[Champion] FOSSIL ")[1].split() for line in block.splitlines()
                      if "[Champion] FOSSIL " in line]
            def one(label):
                row, = [e[1:] for e in events if e[0] == label]
                return row
            cave = r["settings"]["boss"] == "stalker"
            self.assertEqual("[Champion] CAVE_READY" in block, cave)
            count, original, underground, left = one("ready")
            self.assertEqual((count, underground), ("8.00", str(cave).lower()))
            self.assertGreater(float(left), 59)
            mound, placed = one("placed")
            self.assertEqual(placed, "true")
            self.assertEqual([e[1:] for e in events if e[0] == "repair"],
                             [[mound, f"{i}.00", f"{i+1}.00", "1.00"] for i in range(1, 8)])
            m, heart, boss, fed, raised, start = one("summon")
            self.assertEqual((m, heart, fed, raised), (mound, original, "true", "true"))
            self.assertEqual({e[1] for e in events if e[0] == "counter"}, {boss} if cave else set())
            slain, fatal, night, end = one("death")
            self.assertEqual((slain, fatal, night), (boss, "true", "true"))
            reward, recovered, finished = one("owned")
            self.assertNotEqual(reward, original)
            self.assertEqual(recovered, count)
            self.assertLess(float(start), float(end))
            self.assertLess(float(end), float(finished))
            drops = [e[1:] for e in events if e[0] == "drop"]
            self.assertEqual([d for d in drops if d[2] == "shadowheart"], [[boss, reward, "shadowheart"]])
            self.assertEqual(len({d[1] for d in drops if d[0] == boss and d[2] == "fossil_piece"}), 8)

    def test_fossil_trials_require_native_assembly_and_final_blow(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--dry-run", "--fossils", "--boss"]
        for args in (["klaus"], ["stalker", "--night-segs", "3"], ["stalker_forest", "--scene", "dusk"]):
            self.assertNotEqual(subprocess.run(cmd+args, capture_output=True).returncode, 0)
        for boss, cave in (("stalker_forest", False), ("stalker", True)):
            cfg = json.loads(subprocess.check_output(cmd+[boss]))
            arena = "cave_fossil" if cave else "surface"
            self.assertEqual((cfg["arena"], cfg["phase"], cfg["fossils"]), (arena, "night", True))
            result = dict(boss=boss, scene="baseline", arena=arena, season="autumn", phase_start="night",
                          outcome="win", defeated="1", required="1", commit=boss, commit_end="victory",
                          fossil_deploy="true", fossil_repairs="7", fossil_heart="true", resurrect="true",
                          cave_fossil=str(cave).lower(), stalker_attack=str(cave).lower(),
                          stalker_last_hit="true", night_kill="true", fossil_drops="8", fossil_recovered="true",
                          heart_picked="true", loot_confirmed="true")
            def outcome(**changes):
                return next(summarize([dict(settings=cfg, result={**result, **changes})]))["outcomes"]
            self.assertEqual(outcome(), {"win": 1})
            for field in ("fossil_deploy", "fossil_repairs", "fossil_heart", "resurrect", "cave_fossil",
                          "stalker_attack", "stalker_last_hit", "night_kill", "fossil_drops", "fossil_recovered",
                          "heart_picked", "loot_confirmed", "commit", "commit_end"):
                self.assertEqual(outcome(**{field: "-"}), {"unconfirmed_fossils": 1})
            self.assertEqual(outcome(arena="cave_proxy"), {"invalid_environment": 1})
            self.assertEqual(outcome(stalker_last_hit="false"), {"unconfirmed_fossils": 1})
            self.assertEqual(outcome(night_kill="false"), {"unconfirmed_fossils": 1})

    def test_stash_requires_both_lives_deer_and_native_loot(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--dry-run", "--stash", "--boss"]
        for args in (["stalker"], ["klaus", "--hunt"]):
            self.assertNotEqual(subprocess.run(cmd+args, capture_output=True).returncode, 0)
        cfg = json.loads(subprocess.check_output(cmd+["klaus"]))
        self.assertTrue(cfg["stash"])
        result = dict(boss="klaus", scene="baseline", arena="surface", season="winter", phase_start="day",
                      outcome="win", defeated="1", required="1", bundles="4", commit="klaus", commit_end="victory",
                      sack_summon="true", klaus_first="true", klaus_second="true", deer_safe="true",
                      sack_key="true", sack_open="true", loot_confirmed="true")
        def outcome(**changes):
            return next(summarize([dict(settings=cfg, result={**result, **changes})]))["outcomes"]
        self.assertEqual(outcome(), {"win": 1})
        self.assertEqual(outcome(bundles="6"), {"win": 1})
        for field in ("sack_summon", "klaus_first", "klaus_second", "deer_safe", "sack_key", "sack_open",
                      "bundles", "loot_confirmed", "commit", "commit_end"):
            self.assertEqual(outcome(**{field: "-"}), {"unconfirmed_stash": 1})
        self.assertEqual(outcome(bundles="3"), {"unconfirmed_stash": 1})

    def test_stash_world_receipts_match_native_entity_ids(self):
        archive = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        runs = list(map(json.loads, (archive/"klaus.jsonl").read_text().splitlines()))
        raw = (archive/"trials.txt").read_text()
        cohort = runs[1:7]
        self.assertEqual(len({r["revision"] for r in cohort}), 1)
        self.assertEqual(len({r["seed"] for r in cohort}), 6)
        self.assertEqual({r["settings"]["scene"] for r in cohort},
                         {"winter", "spring", "summer", "autumn", "night", "mixed"})
        self.assertEqual(runs[7]["result"]["outcome"], "withdrawn")
        self.assertEqual(runs[7]["result"]["bundles"], "0")
        self.assertEqual(runs[10]["settings"], runs[7]["settings"])
        self.assertEqual(runs[10]["result"]["outcome"], "refused")
        refusal = raw.split("## sack_11_1\n")[1].split("## ")[0]
        self.assertIn("SACK refused armor durability", refusal)
        self.assertNotIn("SACK antler", refusal)
        self.assertEqual(runs[9]["settings"]["worn"][0], "armordreadstone")
        self.assertEqual(runs[9]["result"]["outcome"], "win")
        completed = [g for g in season_matrix(runs) if not g["missing"]]
        self.assertEqual(len({g["revision"] for g in completed}), 2)
        for group in completed:
            self.assertTrue(group["distinct_tracked_worlds"])
            for season in group["seasons"].values():
                self.assertEqual(season["outcomes"], {"win": 1})
                self.assertEqual(season["orders"], {"promoted_after_win": 1})
        for r in runs:
            block = raw.split("## " + r["log"].split("#")[1] + "\n")[1].split("## ")[0]
            trial = parse_receipt(next(line for line in block.splitlines() if line.startswith("[Champion] TRIAL")))
            self.assertEqual(trial, r["result"])
            self.assertFalse(r["changed_during_trial"])
            if r not in cohort and trial["outcome"] != "win":
                continue
            summary = next(summarize([r]))
            self.assertEqual(summary["outcomes"], {"win": 1})
            self.assertEqual(summary["order_handoff"], {"promoted_after_win": 1})
            events = [line.split("[Champion] SACK ")[1].split() for line in block.splitlines()
                      if "[Champion] SACK " in line]
            def event(label):
                matches = [row[1:] for row in events if row[0] == label]
                self.assertEqual(len(matches), 1, label)
                return matches[0]
            sack, boss, red, blue = event("summoned")
            self.assertEqual(len({sack, boss, red, blue}), 4)
            self.assertEqual([event(k)[0] for k in ("assigned", "antler", "wrongkey", "unlock")], [sack]*4)
            self.assertEqual([event(k)[0] for k in ("first_death", "returned", "second_death", "dropkey")], [boss]*4)
            self.assertEqual(float(event("returned")[1]), 5000)
            self.assertLess(float(event("first_death")[1]), float(event("returned")[2]))
            self.assertLess(float(event("returned")[2]), float(event("second_death")[1]))
            self.assertEqual(event("second_death")[2], "true")
            self.assertEqual(event("dropkey")[1], event("picked")[0])
            self.assertEqual(event("picked")[0], event("unlock")[1])
            self.assertLess(float(event("picked")[1]), float(event("unlock")[2]))
            self.assertEqual(len({e[2] for e in events if e[:2] == ["reward", sack]}), int(trial["bundles"]))
            for name, field in (("deer_fire_circle", "fire_circles"), ("deer_ice_circle", "ice_circles"),
                                ("krampus", "krampus")):
                self.assertEqual(len({e[1] for e in events if e[0] == name}), int(trial[field]))
                self.assertGreater(int(trial[field]), 0)

    def test_guardian_requires_original_chest_horn_and_key(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--dry-run", "--garden", "--boss"]
        for args in (["stalker"], ["minotaur", "--scene", "dusk"], ["minotaur", "--atrium"]):
            self.assertNotEqual(subprocess.run(cmd+args, capture_output=True).returncode, 0)
        cfg = json.loads(subprocess.check_output(cmd+["minotaur"]))
        self.assertEqual((cfg["arena"], cfg["phase"]), ("garden", "night"))
        result = dict(boss="minotaur", scene="baseline", arena="garden", season="autumn",
                      phase_start="night", outcome="win", defeated="1", required="1",
                      garden_pillars="4", guardian_awake="true", guardian_fought="true", guardian_hit="true", guardian_horn="true",
                      guardian_chest="true", guardian_key="true", loot_confirmed="true",
                      commit="minotaur", commit_end="victory")
        def outcome(**changes):
            return next(summarize([dict(settings=cfg, result={**result, **changes})]))["outcomes"]
        self.assertEqual(outcome(), {"win": 1})
        for field in ("garden_pillars", "guardian_awake", "guardian_fought", "guardian_hit", "guardian_horn", "guardian_chest",
                      "guardian_key", "loot_confirmed", "commit", "commit_end"):
            self.assertEqual(outcome(**{field: "-"}), {"unconfirmed_guardian": 1})
        self.assertEqual(outcome(arena="cave_proxy"), {"invalid_environment": 1})

    def test_pillar_needs_collision_and_stun(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--dry-run", "--pillar", "--boss", "minotaur"]
        self.assertNotEqual(subprocess.run(cmd, capture_output=True).returncode, 0)
        cfg = json.loads(subprocess.check_output(cmd+["--garden"]))
        self.assertTrue(cfg["pillar"])
        result = dict(boss="minotaur", scene="baseline", arena="garden", season="autumn",
                      phase_start="night", outcome="win", defeated="1", required="1",
                      garden_pillars="4", guardian_awake="true", guardian_fought="true",
                      guardian_hit="true", guardian_horn="true", guardian_chest="true",
                      guardian_key="true", loot_confirmed="true", commit="minotaur", commit_end="victory",
                      pillar_hits="1", guardian_stuns="1", pillar_stun="true", mission_kill="true")
        def outcome(**changes):
            return next(summarize([dict(settings=cfg, result={**result, **changes})]))["outcomes"]
        self.assertEqual(outcome(), {"win": 1})
        for field in ("pillar_hits", "guardian_stuns", "pillar_stun", "mission_kill"):
            self.assertEqual(outcome(**{field: "0"}), {"unconfirmed_pillar": 1})

    def test_real_guardian_loot_receipts_and_winter_meals(self):
        root = Path(__file__).resolve().parents[1]/"docs/reports/boss-20261217"
        runs = list(map(json.loads, (root/"guardian.jsonl").read_text().splitlines()))
        raw = (root/"trials.txt").read_text()
        def block(row):
            return raw.split("## "+row["log"].split("#")[1]+"\n")[1].split("## ")[0]
        self.assertEqual([r["result"]["outcome"] for r in runs[:3]],
                         ["timeout", "dead", "missing_guardian_loot"])
        self.assertEqual(runs[2]["result"]["guardian_chest"], "true")
        self.assertEqual(runs[2]["result"]["guardian_key"], "false")
        matrix, = season_matrix(runs[3:7])
        self.assertTrue(matrix["distinct_tracked_worlds"])
        self.assertEqual(matrix["missing"], [])
        for row in runs[3:7]:
            summary, = summarize([row])
            self.assertEqual(summary["outcomes"], {"win": 1})
            self.assertEqual(summary["order_handoff"], {"promoted_after_win": 1})
            line = block(row)
            boss = line.split("GARDEN generated ")[1].split()[0]
            source, horn = line.split("GARDEN horn ")[1].split()[:2]
            chest, key = line.split("GARDEN key ")[1].split()[:2]
            self.assertEqual(source, boss)
            self.assertIn("GARDEN birth", line)
            self.assertIn("GARDEN opened "+chest+" "+key+" ", line)
            self.assertIn("GARDEN owned "+horn+" "+key+" ", line)
            self.assertIn("HOUSEWORK RUMMAGE minotaurchest succeeded", line)
            self.assertIn("MISSION fact killed minotaur", line)
            self.assertGreater(int(row["result"]["guardian_leaps"]), 0)
            self.assertEqual(row["result"]["guardian_leaps"], row["result"]["guardian_misses"])
        self.assertIn("cold:", runs[4]["result"]["lost_by"])
        self.assertNotIn("cold:", runs[7]["result"]["lost_by"])
        self.assertIn("action=GUARDIAN_TEMP", block(runs[7]).split("GARDEN horn ")[1])

    def test_guardian_stun_is_tied_to_actual_pillar(self):
        root = Path(__file__).resolve().parents[1]/"docs/reports/boss-20261217"
        runs = list(map(json.loads, (root/"guardian.jsonl").read_text().splitlines()))
        raw = (root/"trials.txt").read_text()
        # Earlier observations are preserved even when the original listener
        # expected the wrong order. Do not silently turn a failure into a win.
        for row in runs[8:10]:
            self.assertEqual(row["result"]["outcome"], "missing_pillar_stun")
        matrix, = season_matrix(runs[11:15])
        self.assertTrue(matrix["distinct_tracked_worlds"])
        self.assertEqual(matrix["missing"], [])
        for row in runs[10:15]:
            summary, = summarize([row])
            self.assertEqual(summary["outcomes"], {"win": 1})
            self.assertEqual(summary["order_handoff"], {"promoted_after_win": 1})
            block = raw.split("## "+row["log"].split("#")[1]+"\n")[1].split("## ")[0]
            post = block.split("GARDEN flank ")[1].split()[0]
            boss = block.split("GARDEN generated ")[1].split()[0]
            at = block.split("GARDEN pillar_hit "+post+" "+boss+" ")[1].split()[0]
            self.assertIn("GARDEN stun ram "+at, block)
            self.assertIn("action=GUARDIAN_LURE", block)
            self.assertIn("GARDEN hazard ruins_cavein_obstacle", block)
        self.assertTrue(runs[11]["result"]["dealt"].startswith("hambat:"))
        self.assertNotIn("nightsword", runs[11]["settings"]["kit"])

    def test_chess_requires_native_upgrades_and_heart(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--dry-run", "--new-moon", "--boss"]
        self.assertNotEqual(subprocess.run(cmd+["twins"], capture_output=True).returncode, 0)
        cfg = json.loads(subprocess.check_output(cmd+["chess"]))
        self.assertTrue(cfg["newMoon"])
        result = dict(boss="chess", scene="baseline", arena="surface", season="autumn",
                      phase_start="night", outcome="win", defeated="3", required="3",
                      new_moon="true", hammered="true", loot_confirmed="true", heart_picked="true",
                      chess_order="shadow_knight:1,shadow_bishop:2,shadow_rook:3",
                      commit="chess", commit_end="victory")
        def outcome(**changes):
            return next(summarize([dict(settings=cfg, result={**result, **changes})]))["outcomes"]
        self.assertEqual(outcome(), {"win": 1})
        for field in ("new_moon", "hammered", "loot_confirmed", "heart_picked", "chess_order", "commit", "commit_end"):
            self.assertEqual(outcome(**{field: "-"}), {"unconfirmed_chess": 1})
        self.assertNotEqual(outcome(defeated="2"), {"win": 1})

    def test_chess_seasons_and_exact_drop(self):
        root = Path(__file__).resolve().parents[1]/"docs/reports/boss-20261217"
        runs = list(map(json.loads, (root/"chess.jsonl").read_text().splitlines()))
        raw = (root/"trials.txt").read_text()
        self.assertEqual(runs[1]["result"]["outcome"], "dead")
        self.assertEqual(runs[1]["result"]["heart_picked"], "false")
        matrix, = season_matrix(runs[5:9])
        self.assertTrue(matrix["distinct_tracked_worlds"])
        self.assertEqual(matrix["missing"], [])
        for row in runs[5:9]:
            summary, = summarize([row])
            self.assertEqual(summary["outcomes"], {"win": 1})
            self.assertEqual(summary["order_handoff"], {"promoted_after_win": 1})
            self.assertEqual(row["settings"]["nightSegs"], 2)
            self.assertNotEqual(row["result"]["phase_end"], "night")
            self.assertNotIn("hot:", row["result"]["lost_by"])
            self.assertNotIn("cold:", row["result"]["lost_by"])
            block = raw.split("## "+row["log"].split("#")[1]+"\n")[1].split("## ")[0]
            self.assertIn("action=CHESS_OPEN", block)
            self.assertIn("action=CHESS_HEART", block)
            self.assertEqual(block.count("[Champion] CHESS spawn "), 3)
            self.assertEqual(block.count("[Champion] CHESS death "), 3)
            rook, heart = block.split("[Champion] CHESS drop ")[1].split()[:2]
            self.assertIn("[Champion] CHESS death shadow_rook "+rook+" 3.00 shadow_knight,shadow_bishop", block)
            self.assertIn("[Champion] CHESS picked "+heart+" ", block)
            self.assertIn("[Champion] CHESS wear ", block)

    def test_twins_require_both_eyes_and_native_rewards(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--dry-run", "--boss", "twins", "--terrarium"]
        cfg = json.loads(subprocess.check_output(cmd))
        self.assertTrue(cfg["terrarium"])
        result = dict(boss="twins", scene="baseline", arena="surface", season="autumn",
                      phase_start="night", outcome="win", defeated="2", required="2",
                      terrarium_spawn="15.3", loot_confirmed="true", box_cooldown="true",
                      crimson="true", twin_manager="100", twin1_hp="0", twin2_hp="0",
                      twin1_hit="true", twin2_hit="true")
        def outcome(**changes):
            return next(summarize([dict(settings=cfg, result={**result, **changes})]))["outcomes"]
        self.assertEqual(outcome(), {"win": 1})
        for field in ("twin_manager", "crimson", "twin1_hit", "twin2_hit", "twin1_hp", "twin2_hp"):
            self.assertEqual(outcome(**{field: "-"}), {"unconfirmed_twins": 1})
        self.assertEqual(outcome(twin2_hp="1"), {"unconfirmed_twins": 1})
        self.assertEqual(outcome(loot_confirmed="false"), {"unconfirmed_terrarium": 1})
        self.assertNotEqual(outcome(defeated="1"), {"win": 1})

    def test_shore_requires_real_ocean_sample(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--dry-run", "--boss", "twins", "--scene", "rocks", "--shore"]
        self.assertNotEqual(subprocess.run(cmd, capture_output=True).returncode, 0)
        cfg = json.loads(subprocess.check_output(cmd + ["--terrarium"]))
        self.assertTrue(cfg["shore"] and cfg["rocks"])
        result = dict(boss="twins", scene="rocks", arena="surface", season="autumn",
                      phase_start="night", outcome="win", defeated="2", required="2",
                      terrarium_spawn="15.3", loot_confirmed="true", box_cooldown="true",
                      crimson="true", twin_manager="100", twin1_hp="0", twin2_hp="0",
                      twin1_hit="true", twin2_hit="true")
        for sample in ("-", "0", "17", "nan", "12", "14", "16"):
            row = dict(settings=cfg, result={**result, "shore_sample": sample})
            expected = "win" if sample in ("12", "14", "16") else "invalid_environment"
            self.assertEqual(next(summarize([row]))["outcomes"], {expected: 1})

    def test_twins_survivor_and_sketch_provenance(self):
        root = Path(__file__).resolve().parents[1]/"docs/reports/boss-20261217"
        archive = {r["log"]: r for r in map(json.loads, (root/"twins.jsonl").read_text().splitlines())}
        def twin(n):
            return archive[f"trials.txt#twin_{n}_1"]
        self.assertEqual(twin(2)["result"]["defeated"], "0")
        self.assertEqual(twin(4)["result"]["defeated"], "1")
        self.assertEqual(twin(5)["result"]["outcome"], "missing_loot")
        self.assertEqual(next(summarize([twin(6)]))["outcomes"], {"win": 1})
        self.assertFalse(twin(6)["changed_during_trial"])
        text = (root/"trials.txt").read_text().split("## twin_6_1\n")[1].split("## ")[0]
        for i in (1, 2):
            self.assertIn(f"COMMIT bind twinofterror{i}", text)
            self.assertIn(f"TWIN_DOWN twinofterror{i}", text)
        for drop in ("chesspiece_twinsofterror_sketch", "shieldofterror"):
            self.assertIn(f"DROP twinofterror2 {drop}", text)
        self.assertIn("COMMIT end twinofterror2 stage=2/2 reason=victory", text)

    def test_twins_two_returns_keep_identity_and_damage(self):
        root = Path(__file__).resolve().parents[1]/"docs/reports/boss-20261217"
        archive = {r["log"]: r for r in map(json.loads, (root/"twins.jsonl").read_text().splitlines())}
        row = archive["trials.txt#twin_9_1"]
        self.assertEqual(row["result"]["returns"], "2")
        self.assertEqual(row["result"]["outcome"], "timeout")
        self.assertEqual(row["result"]["helm_protection"], "true")
        text = (root/"trials.txt").read_text().split("## twin_9_1\n")[1].split("## ")[0]
        events = [line.split(" TERRARIUM ")[1].split() for line in text.splitlines()
                  if " TERRARIUM " in line and (" departed " in line or " returned " in line)]
        self.assertEqual([e[1] for e in events], ["departed", "returned", "departed", "returned", "departed"])
        self.assertEqual(len({e[0] for e in events}), 1)
        self.assertEqual({int(float(e[2])) for e in events}, {int(row["result"]["twin_manager"])})
        for i in [0, 2]:
            self.assertEqual(events[i][-1], events[i+1][-1])
            self.assertGreater(float(events[i+1][-1]), float(events[i+2][-1]))

    def test_twins_day_guard_uses_real_minion_strikes(self):
        root = Path(__file__).resolve().parents[1]/"docs/reports/boss-20261217"
        block = (root/"trials.txt").read_text().split("## twin_11_1\n")[1].split("## ")[0]
        hits = [line for line in block.splitlines() if "native action completed" in line and
                "action=DUEL_STRIKE" in line and "target=eyeofterror_mini" in line]
        self.assertGreaterEqual(sum("day=2" in line for line in hits), 20)
        self.assertGreaterEqual(sum("day=3" in line for line in hits), 20)
        self.assertIn("no walkable land route", block)
        self.assertIn("outcome=dead", block)

    def test_twins_no_amulet_coastal_clear(self):
        root = Path(__file__).resolve().parents[1]/"docs/reports/boss-20261217"
        archive = {r["log"]: r for r in map(json.loads, (root/"twins.jsonl").read_text().splitlines())}
        row = archive["trials.txt#twin_13_1"]
        cfg, result = row["settings"], row["result"]
        self.assertTrue(cfg["rocks"] and cfg["shore"] and cfg["terrarium"])
        self.assertFalse(any("amulet" in name for name in cfg["kit"] + cfg["worn"]))
        self.assertEqual(result["shore_sample"], "16")
        self.assertEqual(next(summarize([row]))["outcomes"], {"win": 1})
        block = (root/"trials.txt").read_text().split("## twin_13_1\n")[1].split("## ")[0]
        self.assertIn("TWIN inland", block)
        self.assertEqual(block.count("action=DUEL_CALM"), 30)

    def test_twins_three_nights_and_fixed_season_set(self):
        root = Path(__file__).resolve().parents[1]/"docs/reports/boss-20261217"
        archive = {r["log"]: r for r in map(json.loads, (root/"twins.jsonl").read_text().splitlines())}
        def twin(n):
            return archive[f"trials.txt#twin_{n}_1"]
        row = twin(15)
        self.assertEqual(twin(14)["result"]["outcome"], "fled")
        self.assertEqual(next(summarize([row]))["outcomes"], {"win": 1})
        self.assertTrue(row["settings"]["returnNight"])
        self.assertEqual((row["result"]["returns"], row["result"]["returns_hit"]), ("2", "2"))
        self.assertEqual(row["result"]["eye_return_hp"], row["result"]["eye_depart_hp"])
        self.assertEqual(row["result"]["eye_return_hit"], "true")
        self.assertEqual(row["result"]["commit_end"], "victory")
        rows = [twin(i) for i in range(16, 20)]
        matrix, = season_matrix(rows)
        self.assertTrue(matrix["distinct_tracked_worlds"])
        self.assertEqual(matrix["missing"], [])
        for run in rows:
            self.assertFalse(run["changed_during_trial"])
            self.assertEqual(run["revision"], row["revision"])
            self.assertEqual(run["settings"]["kit"], row["settings"]["kit"])
            outcome = "dead" if run["settings"]["scene"] == "winter" else "win"
            self.assertEqual(next(summarize([run]))["outcomes"], {outcome: 1})

    def test_twins_native_helm_repair(self):
        root = Path(__file__).resolve().parents[1]/"docs/reports/boss-20261217"
        archive = {r["log"]: r for r in map(json.loads, (root/"twins.jsonl").read_text().splitlines())}
        row = archive["trials.txt#twin_20_1"]
        self.assertEqual(row["settings"]["kit"].count("lunarplant_kit"), 6)
        self.assertNotIn("lunarplanthat", row["settings"]["kit"])
        self.assertEqual(next(summarize([row]))["outcomes"], {"win": 1})
        block = (root/"trials.txt").read_text().split("## twin_20_1\n")[1].split("## ")[0]
        self.assertIn("lunarplanthat 271->830 kits=6->5", block)
        self.assertIn("lunarplanthat 277->830 kits=5->4", block)

    def test_twins_separate_kit_sets_and_keep_losses(self):
        root = Path(__file__).resolve().parents[1]/"docs/reports/boss-20261217"
        archive = {r["log"]: r for r in map(json.loads, (root/"twins.jsonl").read_text().splitlines())}
        rows = [archive[f"trials.txt#twin_{i}_1"] for i in range(16, 24)]
        groups = list(season_matrix(rows))
        self.assertEqual(len(groups), 2)
        for g in groups:
            self.assertTrue(g["distinct_tracked_worlds"])
            self.assertEqual(g["missing"], [])
            self.assertEqual(sum(cell["outcomes"].get("win", 0) for cell in g["seasons"].values()), 3)
        self.assertEqual(rows[0]["result"]["outcome"], "dead")
        self.assertEqual(rows[-1]["result"]["outcome"], "dead")
        self.assertNotEqual(rows[0]["settings"]["kit"], rows[-1]["settings"]["kit"])

    def test_twins_spacing_must_complete_before_counting(self):
        root = Path(__file__).resolve().parents[1]/"docs/reports/boss-20261217"
        archive = {r["log"]: r for r in map(json.loads, (root/"twins.jsonl").read_text().splitlines())}
        text = (root/"trials.txt").read_text()
        rows = [archive[f"trials.txt#twin_{i}_1"] for i in range(24, 28)]
        matrix, = season_matrix(rows)
        self.assertTrue(matrix["distinct_tracked_worlds"])
        self.assertEqual(matrix["missing"], [])
        for cell in matrix["seasons"].values():
            self.assertEqual(cell["outcomes"], {"win": 1})
        self.assertTrue(all(not row["changed_during_trial"] for row in rows))
        for n in (24, 25):
            row = archive[f"trials.txt#twin_{n}_1"]
            self.assertEqual(next(summarize([row]))["outcomes"], {"win": 1})
            block = text.split(f"## twin_{n}_1\n")[1].split("## ")[0]
            self.assertTrue(any("action=TWIN_SPACE" in line and "native action completed" in line
                                for line in block.splitlines()))
            self.assertIn("DUEL patch twinofterror2 lunarplanthat", block)

    def test_eye_stock_arrival_and_daybreak(self):
        path = Path(__file__).resolve().parents[1]/"docs/reports/boss-20261217/eye.jsonl"
        fled, direct, stock, dawn = list(map(json.loads, path.read_text().splitlines()))[:4]
        self.assertEqual(fled["result"]["outcome"], "fled")
        self.assertEqual(direct["result"]["mouth_charges"], "19")
        self.assertEqual(direct["result"]["mini_hits"], "28")
        self.assertNotIn("terrarium", direct["settings"])
        self.assertEqual(stock["revision"], dawn["revision"])
        self.assertEqual(next(summarize([stock]))["outcomes"], {"win": 1})
        self.assertEqual(stock["result"]["commit_end"], "victory")
        self.assertEqual(dawn["result"]["commit_end"], "withdraw: departure")
        self.assertEqual(dawn["result"]["phase_end"], "day")
        self.assertEqual(dawn["result"]["outcome"], "departed")
        self.assertEqual(dawn["result"]["defeated"], "0")

    def test_eye_two_nights_and_fixed_season_kit(self):
        path = Path(__file__).resolve().parents[1]/"docs/reports/boss-20261217/eye.jsonl"
        archive = {row["log"]: row for row in map(json.loads, path.read_text().splitlines())}
        def eye(n):
            return archive[f"trials.txt#eye_{n}_1"]
        old, resumed = eye(5), eye(10)
        self.assertEqual(next(summarize([old]))["outcomes"], {"fled": 1})
        self.assertEqual(next(summarize([resumed]))["outcomes"], {"win": 1})
        result = resumed["result"]
        self.assertEqual(result["eye_depart_hp"], result["eye_return_hp"])
        self.assertGreater(float(result["eye_return"]), 480)
        self.assertEqual(result["eye_return_hit"], "true")
        self.assertEqual(eye(14)["result"]["outcome"], "dead")
        self.assertEqual(eye(17)["result"]["outcome"], "fled")
        rows = [eye(n) for n in (15, 16, 18, 19)]
        matrix, = season_matrix(rows)
        self.assertTrue(matrix["distinct_tracked_worlds"])
        self.assertEqual(matrix["missing"], [])
        for name, cell in matrix["seasons"].items():
            self.assertEqual(cell["outcomes"], {"win": 1}, name)
        for row in rows:
            self.assertEqual(row["result"]["eye_dark"], "false")
            self.assertEqual(row["result"]["loot_confirmed"], "true")
            self.assertEqual(row["result"]["box_cooldown"], "true")
        self.assertEqual(eye(16)["result"]["temp_meals"], "3")
        self.assertIn("cold:34", eye(16)["result"]["lost_by"])

    def test_eye_mixed_nights_and_queued_order(self):
        path = Path(__file__).resolve().parents[1]/"docs/reports/boss-20261217/eye.jsonl"
        rows = {row["log"]: row for row in map(json.loads, path.read_text().splitlines())}
        adds, rocks, dawn, dusk, queue, mixed = [rows[f"trials.txt#eye_{n}_1"] for n in range(20, 26)]
        self.assertEqual(len({r["revision"] for r in (adds, rocks, dawn, dusk, queue, mixed)}), 1)
        for row in (adds, rocks, queue, mixed):
            self.assertEqual(next(summarize([row]))["outcomes"], {"win": 1})
        self.assertIn("hound/attack", adds["result"]["lost_by"])
        for row in (dawn, dusk):
            self.assertEqual(row["result"]["outcome"], "departed")
            self.assertEqual(row["result"]["phase_end"], "day")
        self.assertEqual(next(summarize([queue]))["order_handoff"], {"promoted_after_win": 1})
        self.assertTrue(mixed["settings"]["rocks"] and mixed["settings"]["returnNight"])
        result = mixed["result"]
        self.assertEqual([result[k] for k in ("precipitation", "adds", "eye_return_hit", "eye_dark")],
                         ["true", "true", "true", "false"])
        self.assertEqual(result["eye_depart_hp"], result["eye_return_hp"])

    def test_real_warg_hunt_uses_bat_after_cane_timeout(self):
        root = Path(__file__).resolve().parent
        archive = root.parent/"docs/reports/boss-20261217"
        failed, autumn, spring = list(map(json.loads, (archive/"warg.jsonl").read_text().splitlines()))[:3]
        self.assertEqual(failed["result"]["dealt"], "cane:22/374")
        self.assertEqual(failed["result"]["hunt_kills"], "0")
        self.assertEqual(autumn["revision"], spring["revision"])
        self.assertEqual(spring["result"]["precipitation"], "true")
        for row in (autumn, spring):
            cfg = json.loads(subprocess.check_output([
                sys.executable, str(root/"champion_world.py"), "--boss", "warg", "--hunt",
                "--scene", row["settings"]["scene"], "--recorded-kit", "--trace",
                "--limit", "220", "--timescale", "10", "--dry-run"]))
            self.assertEqual(cfg, {**row["settings"], "surfaceProof": True})
            self.assertEqual(next(summarize([row]))["outcomes"], {"win": 1})
            self.assertEqual(row["result"]["hunt_kills"], "1")
            self.assertTrue(row["result"]["dealt"].startswith("hambat:"))
            self.assertIn("DUEL_MINION", row["result"]["steps"])

    def test_warg_hunt_scenarios_and_spear_failure(self):
        path = Path(__file__).resolve().parents[1]/"docs/reports/boss-20261217/warg.jsonl"
        archive = {row["log"]: row for row in map(json.loads, path.read_text().splitlines())}
        trials = [archive[f"trials.txt#warg_{i}_1"] for i in range(8, 19)]
        self.assertEqual(len({r["revision"] for r in trials}), 1)
        self.assertEqual(len({r["seed"] for r in trials}), 11)
        self.assertTrue(all(r["changed_during_trial"] is False for r in trials))
        spear = trials[-2]
        self.assertEqual(spear["result"]["dealt"], "spear:31/1054")
        self.assertEqual(spear["result"]["hunt_kills"], "0")
        self.assertEqual(next(summarize([spear]))["outcomes"], {"dead": 1})
        bats = [r for r in trials if r["result"]["dealt"].startswith("hambat:")]
        self.assertCountEqual((r["settings"]["scene"] for r in bats), SCENES.keys())
        for row in bats:
            result = row["result"]
            self.assertEqual(next(summarize([row]))["outcomes"], {"win": 1})
            self.assertEqual(result["hunt_kills"], "1")
            self.assertEqual(result["worn"].startswith("minerhat,"),
                             result["scene"] in {"night", "mixed", "dusk"})
        group, = season_matrix(bats)
        self.assertTrue(group["distinct_tracked_worlds"])
        self.assertEqual(group["missing"], [])
        scenes = {r["result"]["scene"]: r["result"] for r in bats}
        self.assertIn("lightning:11", scenes["spring"]["lost_by"])
        self.assertEqual([scenes["mixed"][k] for k in
                          ("adds", "precipitation", "phase_start", "phase_end")],
                         ["true", "true", "dusk", "night"])

    def test_first_full_shadow_clear_and_repeatable_kit(self):
        root = Path(__file__).resolve().parent
        archive = root.parent/"docs/reports/boss-20261217"
        row = next(r for r in map(json.loads, (archive/"shadow_chain.jsonl").read_text().splitlines())
                   if r["log"].endswith("#queen_105_1"))
        report = next(summarize([row]))
        self.assertEqual(report["shadow_chain"], {"full_clear": 1})
        # The old poll missed a same-tick promotion and retirement.
        self.assertEqual(report["order_handoff"], {"unconfirmed": 1})
        replay = json.loads(subprocess.check_output([
            sys.executable, str(root/"champion_world.py"), "--boss", "charlie_boss",
            "--shadow-chain", "--recorded-kit", "--scene", "autumn", "--limit", "1600",
            "--timescale", "10", "--trace", "--dry-run"]))
        self.assertEqual(replay["kit"].count("voidcloth_boomerang"),1)
        self.assertEqual(replay["kit"].count("houndstooth_blowpipe"),1)
        self.assertEqual(replay["pipeTeeth"],20)
        self.assertNotIn("bombs",replay)
        for field in ("arena","boss","members","scene","season","phase","shadowChain"):
            self.assertEqual(replay[field],row["settings"][field])
        block = (archive/"trials.txt").read_text().split("## queen_105_1\n")[1].split("## ")[0]
        self.assertEqual(block.count("[Champion] STOMP "), 12)
        self.assertIn("action=DUEL_BITE_ESCAPE", block)
        after = block.split("Order after victory:")[1]
        self.assertIn("take player_order from=survive_pursuit reason=chop", after)
        self.assertIn("FEEDBACK skipped kind=chop order=1", after)

    def test_damage_sources_count_trials_not_states(self):
        archive = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        row = next(r for r in map(json.loads, (archive/"shadow_chain.jsonl").read_text().splitlines())
                   if r["log"].endswith("#queen_104_1"))
        rows = [row] + [dict(row, result=dict(row["result"], lost_by=value))
                        for value in ("", None, "shadowthrall_mouth:25,bad")]
        damage = next(summarize(rows))["damage"]
        self.assertEqual(damage["measured"], 2)
        self.assertEqual(damage["sources"]["shadowthrall_mouth"], dict(hp=96, trials=1))
        self.assertEqual(next(season_matrix(rows))["seasons"]["autumn"]["damage"], damage)

    def test_environment_receipts_and_measured_ranges(self):
        settings = config("fuelweaver", "mixed")
        result = dict(boss="fuelweaver", scene="mixed", outcome="win", season="spring",
                      phase_start="dusk", arena="cave_proxy", required="1", defeated="1",
                      precipitation="true", adds="true", lowest="32", boss_healed="1200")
        row = dict(settings=settings, result=result, seed="11", build="765779", revision="abc")
        failed = dict(row, seed="12", result=dict(outcome="dead", lowest="0"))
        summary = next(summarize([row, failed]))
        self.assertEqual(summary["observed"]["lowest"], dict(n=2, min=0, max=32))
        self.assertEqual(summary["observed"]["boss_healed"], dict(n=1, min=1200, max=1200))
        self.assertEqual(summary["outcomes"], {"win": 1, "dead": 1})
        for field in ("arena", "season", "phase_start", "precipitation", "adds"):
            partial = dict(row, result={**result, field: "false"})
            self.assertEqual(next(summarize([partial]))["outcomes"], {"invalid_environment": 1})
        two = dict(row, settings={**settings, "members": ["one", "two"]})
        self.assertEqual(next(summarize([two]))["outcomes"], {"incomplete": 1})

    def test_recorded_kit_provenance(self):
        root = Path(__file__).resolve().parent
        kits = json.loads((root/"fixtures/boss_loadouts.json").read_text())
        raw = (root.parent/"docs/reports/boss-20261217/trials.txt").read_text()
        cmd = [sys.executable, str(root/"champion_world.py"), "--boss", "all", "--recorded-kit", "--dry-run"]
        replay = [json.loads(l) for l in subprocess.check_output(cmd, text=True).splitlines()]
        self.assertEqual(set(kits), {row["boss"] for row in replay})
        for row in replay:
            key = row["boss"]
            source = kits[key]
            if "seed" not in source:
                # These kits were changed after the archived clears.
                for field in ("kit","food","books","worn","darts","pipeTeeth"):
                    self.assertEqual(row.get(field),source.get(field))
                legacy=json.loads((root.parent/"docs/reports/boss-20261217/legacy_kits.json").read_text())
                source=row=legacy[key]
            block = next(b for b in raw.split("## ") if "using seed: " + source["seed"] + "\n" in b)
            trial = parse_receipt(next(l for l in block.splitlines() if l.startswith("[Champion] TRIAL")))
            self.assertEqual((trial["boss"], trial["scene"], trial["outcome"]), (key, source["scene"], "win"))
            self.assertEqual(row["kit"], trial["kit"].split(","))
            self.assertEqual(row["books"], list(filter(None, trial["books"].split(","))))
            self.assertEqual(row["food"], source["food"])
            self.assertEqual(row.get("worn", []), list(filter(None, trial.get("worn", "").split(","))))
            for field in ("darts", "bombs"):
                self.assertEqual(row.get(field, 0), int(trial.get(field, "0")))

    def test_arena_recovery_and_order_handoff(self):
        archive = Path(__file__).resolve().parent.parent/"docs/reports/boss-20261217"
        row = next(r for r in map(json.loads, (archive/"abomination.jsonl").read_text().splitlines())
                   if r["log"] == "trials.txt#abom_86_1")
        block = (archive/"trials.txt").read_text().split("## abom_86_1\n")[1].split("## ")[0]
        before, after = block.split("COMMIT cover shrouden")
        cover, resumed = after.split("COMMIT recovered shrouden")
        self.assertIn("head_kept=true/candidates=1", before)
        self.assertEqual(cover.count("TEMP_MEAL dragonpie"), 2)
        self.assertNotIn("COMMIT end", cover)
        self.assertIn("reason=victory candidates=1", resumed)
        self.assertEqual(row["result"]["cover_entries"], "1")
        self.assertEqual(row["result"]["cover_recoveries"], "1")
        self.assertEqual(next(summarize([row]))["order_handoff"], {"promoted_after_win": 1})
        row["result"]["order_early"] = "true"
        self.assertEqual(next(summarize([row]))["order_handoff"], {"early": 1})
        row["settings"]["insert"] = -1
        self.assertEqual(next(summarize([row]))["order_handoff"], {})

    def test_seasons_keep_distinct_revisions_equipment_and_losses(self):
        rows = []
        for n, season in enumerate(("winter", "spring", "summer", "autumn")):
            spec = config("leif", season)
            result = dict(boss="leif", season=season, scene=season, phase_start=spec["phase"],
                          arena=spec["arena"], precipitation="true", required="1", defeated="1",
                          outcome="dead" if n == 0 else "win")
            rows.append(dict(build="1", revision="a", changed_during_trial=False,
                             seed=n, settings=spec, result=result))
        group, = season_matrix(rows)
        self.assertEqual(group["missing"], [])
        self.assertTrue(group["distinct_tracked_worlds"])
        self.assertEqual(group["seasons"]["winter"]["outcomes"], {"dead": 1})
        self.assertEqual(group["seasons"]["spring"]["outcomes"], {"win": 1})
        self.assertFalse(next(season_matrix(rows + rows[:1]))["distinct_tracked_worlds"])
        for changed in (dict(revision="b"), dict(result=dict(rows[0]["result"], kit="other")),
                        dict(settings=dict(rows[0]["settings"], temperature=58))):
            split = list(season_matrix(rows[1:] + [dict(rows[0], **changed)]))
            self.assertEqual(len(split), 2)
            self.assertTrue(all(g["missing"] for g in split))

    def test_archived_abomination_evidence(self):
        # Match the replayable loadout to real events in the same world.
        root = Path(__file__).resolve().parent
        reports = root.parent/"docs/reports/boss-20261217"
        source = json.loads((root.parent/"docs/reports/boss-20261217/legacy_kits.json").read_text())["abomination"]
        rows = [json.loads(line) for line in (reports/"abomination.jsonl").read_text().splitlines()]
        block = next(b for b in (reports/"trials.txt").read_text().split("## ")
                     if "using seed: " + source["seed"] + "\n" in b)
        row = next(r for r in rows if str(r.get("seed")) == source["seed"])
        self.assertEqual(next(summarize([row]))["outcomes"], {"win": 1})
        self.assertEqual(row["settings"]["arena"], "shadow_arena")
        events = [line.split() for line in block.splitlines() if line.startswith("[Champion]")]
        self.assertEqual([int(float(e[2])) for e in events if e[1] == "STOMP"], list(range(1, 13)))
        blasts = [e for e in events if e[1] == "BLAST"]
        self.assertEqual(len({e[2] for e in blasts}), int(row["result"]["bomb_hits"]))
        self.assertLessEqual(len(blasts), int(row["result"]["bomb_shots"]))
        self.assertLessEqual(int(row["result"]["bomb_shots"]), source["bombs"])
        self.assertIn("MISSION event ms_defeated_shrouden", block)
        self.assertIn("COMMIT end shrouden stage=1/1 reason=victory", block)

    def test_atrium_requires_night_and_native_gate(self):
        base = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
                "--atrium", "--dry-run", "--boss"]
        for args in (["champion"], ["fuelweaver", "--scene", "dusk"]):
            self.assertNotEqual(subprocess.run(base+args, capture_output=True).returncode, 0)
        settings = json.loads(subprocess.check_output(base+["fuelweaver", "--scene", "winter"]))
        self.assertEqual((settings["season"], settings["arena"], settings["phase"]),
                         ("winter", "atrium", "night"))
        result = dict(boss="fuelweaver", scene="winter", arena="atrium", season="winter",
                      phase_start="night", required="1", defeated="1", outcome="win")
        row = dict(settings=settings, result=result)
        self.assertEqual(next(summarize([row]))["outcomes"], {"invalid_environment": 1})
        result["native_atrium"] = "true"
        self.assertEqual(next(summarize([row]))["outcomes"], {"incomplete": 1})
        result.update(loot_confirmed="true", mission_kill="true")
        self.assertEqual(next(summarize([row]))["outcomes"], {"win": 1})

    def test_replay_requires_linked_atrium(self):
        base = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
                "--replay-atrium", "isolated-run", "--dry-run", "--boss"]
        self.assertNotEqual(subprocess.run(base+["champion"], capture_output=True).returncode, 0)
        case = json.loads(subprocess.check_output(base+["fuelweaver"]))
        self.assertEqual((case["arena"], case["phase"]), ("atrium", "night"))
        self.assertEqual(case["replay"], str(Path("isolated-run").resolve()))

    def test_special_cases(self):
        self.assertEqual([len(GROUPS[k]) for k in ("twins", "chess", "towers")], [2, 3, 4])
        self.assertEqual(config("twins", "baseline")["phase"], "night")
        self.assertEqual(config("klaus", "baseline")["season"], "winter")
        self.assertEqual(config("crabking", "rocks")["arena"], "ocean")
        self.assertEqual(config("fuelweaver", "baseline")["arena"], "cave_proxy")
        self.assertTrue(config("leif", "mixed")["adds"])

    def test_shadow_room_needs_her_own_stomps_and_both_events(self):
        base = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
                "--shadow-arena", "--dry-run", "--scene", "spring", "--boss"]
        self.assertNotEqual(subprocess.run(base+["fuelweaver"], capture_output=True).returncode, 0)
        case = json.loads(subprocess.check_output(base+["abomination", "--worn", "lunarplanthat"]))
        for flags in (["--bombs","120"],["--kit","bomb_lunarplant"],["--food","gunpowder=1"],["--food","mitegland=1"]):
            self.assertNotEqual(subprocess.run(base+["abomination",*flags],capture_output=True).returncode,0)
        self.assertNotEqual(subprocess.run(base+["abomination", "--bombs", "-1"], capture_output=True).returncode, 0)
        self.assertEqual((case["arena"], case["season"], case["rain"]), ("shadow_arena", "spring", False))
        result = dict(boss="abomination", scene="spring", season="spring", phase_start="night",
                      arena="shadow_arena", native_room="true", defeated="1", required="1",
                      outcome="win", bombs="0", worn="lunarplanthat", eye_final="true", own_stomps="12", stomps="12",
                      mission_event="true", shadow_event="true", commit_end="victory")

        def score(**changes):
            return next(summarize([dict(settings=case, result={**result, **changes})]))["outcomes"]
        self.assertEqual(score(), {"win": 1})
        self.assertEqual(score(bombs="100"), {"invalid_loadout": 1})
        self.assertEqual(score(worn=""), {"invalid_loadout": 1})
        self.assertEqual(score(native_room="false"), {"invalid_environment": 1})
        for field in ("mission_event", "shadow_event", "eye_final", "own_stomps", "stomps", "commit_end"):
            self.assertEqual(score(**{field: "false"}), {"incomplete": 1})


if __name__ == "__main__":
    unittest.main()
