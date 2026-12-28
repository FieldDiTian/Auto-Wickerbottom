import json
from pathlib import Path
import tempfile
import unittest

import home_trial
import train
from trial_lines import log_lines


class HomeTrial(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        (self.root/"Master.log").write_text("")
        (self.root/"Master.trace.jsonl").write_text("")

    def rows(self, *rows):
        (self.root/"samples.jsonl").write_text("".join(json.dumps(row)+"\n" for row in rows))

    def test_long_records_cross_poll_and_character_boundaries(self):
        stamp = b"[00:00:01]: "
        for tag in ("[WickerTrace] ", "[Training] SAMPLE "):
            body = (tag+json.dumps({"text":"灯"*3000},ensure_ascii=False)).encode()
            reader = train.TrialLines()
            self.assertEqual(reader.feed((stamp+body)[:4095]+b"\n"), "")
            parts = [body[i:i+3000] for i in range(0,len(body),3000)]
            result = ""
            lines = [(stamp+body)[:4095]+b"\n"]
            for i, part in enumerate(parts,1):
                lines.append(stamp+f"[WickerLong] {i}/{len(parts)} ".encode()+part+b"\t\n")
                result += reader.feed(lines[-1])
            self.assertEqual(result, (stamp+body+b"\n").decode())
            self.assertEqual(list(log_lines(lines+[b"end\n"])), [result]+["\n"]*len(parts)+["end\n"])
            self.assertEqual(list(log_lines([result.encode()])), [result])
            self.assertEqual(reader.feed(b"ordinary\n",final=True), "ordinary\n")
            for bad in (b"", stamp+b"[WickerLong] 2/4 tail\t\n"):
                reader.feed((stamp+body)[:4095]+b"\n")
                with self.assertRaises(ValueError):
                    reader.feed(bad,final=True)
                reader = train.TrialLines()

    def sample(self, sim, **changes):
        defaults = dict(sim=sim, observed_unix=sim/16, day=178, daySeconds=480, season="spring",
                        guid=1, shard="Master", resident=True, hp=125, hunger=100, sanity=200,
                        directed=False, invincible=False, clients=0, prefab="wickerbottom", carried={},
                        home=dict(settled=True,x=1,z=1,stores={"log":2},counts={"fields":1},
                                  losses=0,events=[],flingers=[],burning=0,burnt=0,uncovered=0,ripe=0))
        return {**defaults, **changes}

    def test_surface_episode_evidence(self):
        self.rows(self.sample(0), self.sample(5))
        self.assertIsNone(home_trial.summarize(self.root)["surface_sanity"]["recovered"])
        def row(t, kills):
            totals = dict.fromkeys(home_trial.survival_daily.SECONDS, 0)
            totals.update(insane=420, ate=0, spent=0, combat=0, other=0)
            return self.sample(t, frame=1/30, totals=totals,
                               mind=dict(longest=420, current=0, zero=False, fights=1, kills=kills))
        self.rows(row(0,0), row(5,1))
        self.assertEqual(home_trial.summarize(self.root)["surface_sanity"],
                         dict(longest_seconds=14, recovered=True, fights=1, kills=1))

    def test_separate_death_drops_and_ghost(self):
        first, second = self.sample(5,carried={"log":4}), self.sample(10,carried={"log":6})
        second["home"]["stores"] = []
        self.rows(self.sample(0,resident=False),first,self.sample(6,shard="Caves"),
                  second,self.sample(15,ghost=True,invincible=True), self.sample(20))
        report = home_trial.summarize(self.root)
        self.assertTrue(report["clean"] and report["dead"])
        self.assertEqual(report["carried_delta"], {"log":2})
        self.assertEqual(report["delta"], {"log":-2})
        self.assertEqual(report["materials_per_day"]["log"], 0)
        self.assertIsNone(report["food_days"])
        self.assertAlmostEqual(report["days"], 10/480)
        self.assertEqual(report["speed"], 16)

    def test_arrival_without_census_and_death_between_samples(self):
        zero = dict(food=0, demand=75)
        self.rows(self.sample(5, stategraph="wicker_shadow_arrival", stock=zero),
                  self.sample(10, stock=dict(food=710, demand=75)))
        (self.root/"Master.log").write_text(
            "[00:01:03]: [Wickerbot] INCIDENT death entity=wickerbottom cause=eyeplant day=178\n")
        report = home_trial.summarize(self.root)
        self.assertTrue(report["late_stock"])
        self.assertTrue(report["dead"])
        self.assertFalse(report["terminal_sample"])
        self.assertAlmostEqual(report["food_days"][0], 710/75)

    def test_lighting_requires_ten_complete_days_and_zero_damage(self):
        (self.root/"Caves.log").write_text("")
        (self.root/"Caves.trace.jsonl").write_text("")
        rows = []
        for i in range(961):
            sim = i*5
            dusk = dict(sim=sim, fuel=300, night=150) if sim%480==300 else None
            rows.extend([self.sample(sim, travelEpoch=1, shardDark=0, shardDarkDamage=0, dusk=dusk),
                         self.sample(sim, resident=False, shard="Caves", shardDark=0, shardDarkDamage=0)])
        def report():
            self.rows(*rows)
            return home_trial.summarize(self.root)["linked_light"]
        self.assertTrue(report()["sv1_light_ok"])
        for row in rows:
            row["maxDarkFrames"]=0
        rows[-4].update(shardDark=5, maxDarkFrames=150)
        rows[-2].update(shardDark=9, maxDarkFrames=150)
        self.assertTrue(report()["sv1_light_ok"])
        rows[-2].update(maxDarkFrames=151)
        self.assertFalse(report()["sv1_light_ok"])
        rows[-2].update(maxDarkFrames=150)
        # A takeover at dusk crosses seasonal changes in phase lengths.
        # Two real dusks can fall in the same 480-second elapsed bin.
        for row in rows:
            row["dusk"]=None
        rows[0]["phase"]="dusk"
        times = [0,421,901,1410,1890,2370,2882,3360,3870,4350]
        for i,t in enumerate(times):
            rows[2*((t+4)//5)]["dusk"]=dict(sim=t, day=178+i, fuel=300, night=150)
        self.assertTrue(report()["sv1_light_ok"])
        initial=rows[0].pop("dusk")
        self.assertFalse(report()["sv1_light_ok"])
        # The resident may arrive after observer installation. Only a real
        # same-phase inventory sample proves the takeover reserve.
        rows[0]["stock"]=dict(fuel=300, night=150)
        rows[0]["phase"]="day"
        self.assertFalse(report()["sv1_light_ok"])
        rows[0]["phase"]="dusk"
        self.assertTrue(report()["sv1_light_ok"])
        rows[0]["stock"]["fuel"]=299
        self.assertFalse(report()["sv1_light_ok"])
        rows[0].pop("stock")
        for i,t in enumerate(times[1:],1):
            r=rows[2*((t+4)//5)]
            r.update(phase="dusk",day=r["dusk"].pop("day"))
        rows[0]["dusk"]=initial
        self.assertTrue(report()["sv1_light_ok"])
        rows[0]["dusk"]["fuel"]=299
        self.assertFalse(report()["sv1_light_ok"])
        rows[0]["dusk"]["fuel"]=300
        rows[-2]["shardDarkDamage"]=1
        self.assertFalse(report()["sv1_light_ok"])
        rows[-2]["shardDarkDamage"]=0
        del rows[300:302]
        self.assertFalse(report()["sv1_light_ok"])

    def test_fixed_light_does_not_prove_coverage(self):
        r = self.sample(5, phase="night", in_light=False)
        self.assertIsNone(home_trial.night_lights([r]))
        r["home"]["lights"] = [{"on":True},{"on":False}]
        self.assertEqual(home_trial.night_lights([r]),
                         dict(samples=1, fixed_on=1, actor_dark_while_on=1))

    def test_food_window_does_not_shift_with_missing_days(self):
        rows = [dict(complete=True, ate=60, spent=75, first10_ratio_to_date=1.4,
                     stock_days=4, food_gate=True) for _ in range(11)]
        rows[10].update(stock_days=0, food_gate=False)
        self.assertIsNone(home_trial.food_checkpoint(rows[:9]))
        self.assertEqual(home_trial.food_checkpoint(rows),
                         dict(ratio=1.4, reserve=4, passed=True, ate=600, spent=750))
        rows[9].update(first10_ratio_to_date=None, food_gate=None)
        self.assertIsNone(home_trial.food_checkpoint(rows)["passed"])
        rows[0].update(complete=False)
        self.assertIsNone(home_trial.food_checkpoint(rows))

    def test_discontinuity(self):
        for final in [self.sample(1), self.sample(10,guid=2), self.sample(10,resident=False)]:
            self.rows(self.sample(5), final, self.sample(15))
            self.assertEqual(len(home_trial.first_life(self.root/"samples.jsonl")),1)
        moved = self.sample(10)
        moved["home"]["x"] += 7
        self.rows(self.sample(5), moved)
        with self.assertRaises(ValueError):
            home_trial.summarize(self.root)

    def test_only_confirmed_within_life(self):
        path = self.root/"Master.trace.jsonl"
        def event(action, **extra):
            return dict(dict(type="outcome", action=action, sim=6, status="confirmed"), **extra)
        events = [event("PICK", sim=5), event("PICK", status="failed"), event("PICK", entity="grass"),
                  event("PICK", sim=11), event("RUMMAGE",context={"task":"store"}),
                  event("FETCH",native="RUMMAGE"), event("ADDWETFUEL",entity="firepit"),
                  event("PICKUP",context={"task":"tidy_ground"})]
        path.write_text("".join(json.dumps(e)+"\n" for e in events))
        report = home_trial.receipts(path,5,10)
        self.assertEqual(report["picks"], {"grass":1})
        self.assertEqual(report["fuel"], {"firepit":1})
        self.assertEqual(report["actions"]["put_away"],1)
        self.assertEqual(report["actions"]["tidied"],1)

    def test_requests_and_actual_death(self):
        path = self.root/"Master.log"
        path.write_text("""[00:00:01]: [RemoteCommand] print("[Training] TEMPLATE_FLINGER ")
[00:00:02]: [Wickerbot] CRAFT_REQUEST id=1 product=torch state=4
[00:01:02]: [Wickerbot] CRAFT_REQUEST id=1 product=torch state=0
[00:01:02]: [Wickerbot] TASK survive_dark step cause=native action completed confirmed=1 action=EQUIP run=2 target=torch day=181
[00:01:03]: [Wickerbot] INCIDENT death entity=wickerbottom cause=NIL stimulus=darkness day=181
""")
        report = home_trial.incidents(path)
        self.assertEqual(report["template_placements"],0)
        self.assertEqual(report["death"]["stimulus"],"darkness")
        self.assertEqual(report["timeouts"],{"torch":1})
        self.assertEqual(report["requests"],{"torch":1})
        self.assertEqual(report["lighting_steps"],{"EQUIP/torch":1})


if __name__ == "__main__":
    unittest.main()
