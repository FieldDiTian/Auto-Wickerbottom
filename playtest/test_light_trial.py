import json
from pathlib import Path
import tempfile
import unittest

from light_trial import audit


class LinkedTrial(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.p = Path(tmp.name)
        def row(shard, epoch, sim, dark):
            return dict(shard=shard, travelEpoch=epoch, guid=10+epoch, sim=sim, daySeconds=480,
                        shardDark=dark, resident=True, lightTrip=True)
        rows = [row("Master", 2, 0, 0), row("Master", 2, 5, 1),
                dict(shard="Caves", resident=False, sim=10, shardDark=0),
                row("Caves", 3, 22, 0), row("Caves", 3, 27, 2),
                row("Master", 4, 30, 1), row("Master", 4, 35, 1)]
        def save(name, items):
            (self.p/name).write_text("".join(json.dumps(r)+"\n" for r in items))
        save("samples.jsonl", rows)
        save("Caves.trace.jsonl", [dict(type="outcome", action="PICK", status="confirmed", sim=24,
                                         entity="flower_cave_double", context=dict(task="bulb_expedition"))])
        save("Master.trace.jsonl", [dict(type="action", token=2, item="lightbulb", sim=32),
                                     dict(type="outcome", token=2, action="ADDFUEL", status="confirmed",
                                          sim=33, entity="lantern")])
        for shard, kinds in (("Master", ["departure", "arrival"]), ("Caves", ["arrival", "departure"])):
            (self.p/(shard+".log")).write_text("".join(
                f"[00:00:05]: [Wickerbot] SHARD {kind} {i} x\n" for i,kind in enumerate(kinds, 3)))

    def test_replay_follows_only_a_proven_return(self):
        from death_scenarios import verdict
        case = dict(start=4, until=5, avoid="other")
        report = dict(errors=[], native_deaths=[], deaths=[])
        rows = []
        for sim in range(0, 36, 5):
            epoch = 2 if sim < 10 else 3 if sim < 30 else 4
            for shard in ("Master", "Caves"):
                rows.append(dict(shard=shard, travelEpoch=epoch, guid=100+epoch, sim=sim,
                                 daySeconds=480, day=5 if sim==35 else 4, hp=125,
                                 prefab="wickerbottom", totals=dict(other=0), shardDark=0,
                                 resident=(epoch==3)==(shard=="Caves")))
        def check(series):
            (self.p/"samples.jsonl").write_text("".join(json.dumps(r)+"\n" for r in series))
            return verdict(case, series, report, self.p)
        self.assertTrue(check(rows))
        self.assertFalse(check(rows[:6]+rows[7:]))  # missing nonresident surface sample
        self.assertFalse(check(rows[:7]+rows[8:]))  # missing cave sample
        for field in (dict(guid=9), dict(ghost=True), dict(totals=dict(other=1)),
                      dict(resident=False),dict(travelEpoch=7)):
            self.assertFalse(check(rows[:7]+[dict(rows[7],**field)]+rows[8:]))
        (self.p/"Master.log").write_text("")
        self.assertFalse(check(rows))

    def test_only_the_proven_arrival_is_credited(self):
        from death_scenarios import verdict
        case = dict(start=4, until=5, avoid="dark")
        report = dict(errors=[], native_deaths=[], deaths=[])
        proof = dict(epoch=3, guid=103, item=12, lamp="minerhat", ticks=90, frames=90, start=180, before=0)
        def check(evidence, damage=0, extra=0):
            rows = []
            for sim in range(0, 36, 5):
                epoch = 2 if sim < 10 else 3 if sim < 30 else 4
                for shard in ("Master", "Caves"):
                    cave = shard=="Caves"
                    row = dict(shard=shard, travelEpoch=epoch, guid=100+epoch, sim=sim,
                               daySeconds=480, day=5 if sim==35 else 4, hp=125, tick=30*sim, frame=1/30,
                               prefab="wickerbottom", totals=dict(dark=90 if cave and epoch==3 else 0),
                               shardDarkDamage=damage if cave and sim>=10 else 0,
                               shardDark=(3 if cave and sim>=10 else 0)+(extra if sim==35 and not cave else 0),
                               resident=(epoch==3)==cave)
                    if epoch==3 and cave:
                        row["arrivalLight"]=evidence
                    rows.append(row)
            (self.p/"samples.jsonl").write_text("".join(json.dumps(r)+"\n" for r in rows))
            return audit(self.p), verdict(case, rows, report, self.p)
        result, passed = check(proof)
        self.assertTrue(passed)
        self.assertEqual(result["credited_seconds"], 3)
        self.assertEqual(result["dark_per_day"], 0)
        self.assertGreater(result["raw_dark_per_day"], 0)
        self.assertFalse(result["sv1_light_ok"])
        for wrong in (None, *[dict(proof, **change) for change in
                    [dict(guid=7),dict(epoch=2),dict(lamp="torch"),dict(ticks=91),dict(before=1),
                     dict(frames=91),dict(start=290),dict(item=None),dict(start=0)]]):
            measured, passed = check(wrong)
            self.assertEqual(measured["credited_seconds"], 0, wrong)
            self.assertTrue(passed, "three uncredited seconds still fit within five")
        self.assertFalse(check(proof, damage=1)[1])
        self.assertTrue(check(proof, extra=1/30)[1])
        self.assertTrue(check(proof, extra=5)[1])
        self.assertFalse(check(proof, extra=151/30)[1])
        with (self.p/"Caves.log").open("a") as log:
            log.write("[00:00:40]: [Training] DARK_DAMAGE 20\n")
        self.assertFalse(check(proof)[1])

    def test_darkness_across_a_portal(self):
        from light_trial import exposure
        def measure(tail, head, lit=True, edges=True):
            src = dict(resident=True, guid=20, travelEpoch=2, prefab="wickerbottom",
                       shardDarkDamage=0, shardDark=4, maxDarkFrames=120, sim=5)
            dst = dict(src, guid=21, travelEpoch=3)
            if edges:
                src["darkEdge"] = dict(epoch=2, head=0, tail=tail, lit=True)
                dst["darkEdge"] = dict(epoch=3, head=head, tail=0, lit=lit)
            return exposure({"Master": [src], "Caves": [dst]}, {2: [src], 3: [dst]},
                            [2, 3], {"Master": 4, "Caves": 4}, 0, True)
        self.assertEqual(measure(120, 120)["dark_bound_seconds"], 8)
        self.assertFalse(measure(120, 120)["exposure_ok"])
        self.assertTrue(measure(120, 0)["exposure_ok"])
        self.assertTrue(measure(30, 120)["exposure_ok"])
        self.assertFalse(measure(31, 120)["exposure_ok"])
        self.assertFalse(measure(120, 120, edges=False)["exposure_ok"])
        self.assertFalse(measure(120, 120, edges=False)["dark_bound_exact"])
        self.assertFalse(measure(0, 120, lit=False)["exposure_ok"])

    def test_no_light_between_two_transfers(self):
        from light_trial import linked_dark_bound
        def edge(epoch, head, tail, lit, total, present=True):
            return dict(resident=present, travelEpoch=epoch, maxDarkFrames=60, shardDark=total,
                        darkEdge=dict(epoch=epoch, head=head, tail=tail, lit=lit))
        samples = {"Master": [edge(1, 0, 0, True, 2), edge(1, 0, 60, True, 4, False),
                              edge(3, 60, 0, True, 6)],
                   "Caves": [edge(2, 60, 60, False, 2)]}
        self.assertEqual(linked_dark_bound(samples, [1, 2, 3], set()), (6, True))
        samples["Caves"] = [edge(2, 60, 60, True, 4)]
        self.assertEqual(linked_dark_bound(samples, [1, 2, 3], set()), (4, True))
        self.assertEqual(linked_dark_bound(samples, [1, 2, 3], {2, 3}), (2, True))
        samples["Caves"][0]["darkEdge"]["epoch"] = 9
        self.assertIsNone(linked_dark_bound(samples, [1, 2, 3], set())[0])

    def test_continuous_darkness_proof(self):
        from light_trial import dark_bound
        legacy = [dict(shardDark=n) for n in (0, 3, 6)]
        self.assertEqual(dark_bound(legacy), (6, False))
        self.assertEqual(dark_bound([legacy[0], legacy[1], *legacy[1:]]), (3, False))
        precise = [dict(r, maxDarkFrames=n) for r,n in zip(legacy, (0,90,90))]
        self.assertEqual(dark_bound(precise), (3, True))
        for invalid in (-1, 0, 89, 181, None):
            self.assertIsNone(dark_bound(precise[:-1]+[dict(precise[-1], maxDarkFrames=invalid)])[0])

    def test_transfer(self):
        result = audit(self.p)
        self.assertEqual(result["seconds"], 35)
        self.assertFalse(result["exposure_ok"])
        self.assertEqual(sum(result["darkness"].values()), 3)
        trip = result["trips"][0]
        self.assertEqual((trip["epoch"], trip["lighting"], trip["picks"], trip["returned"],
                          trip["bulb_refills_after_return"]), (3, True, 1, True, 1))
        self.assertIsNone(trip["carried_on_return"])
        self.assertIsNone(trip["harvested"])
        self.assertIsNone(result["spoiled_observed"])

    def test_batch_receipts(self):
        samples = self.p/"samples.jsonl"
        data = [json.loads(line) for line in samples.read_text().splitlines()]
        for r in data:
            r.update(carried=dict(lightbulb=5 if r.get("travelEpoch")==4 else 3),
                     bulbGoal=40, spoiledBulbs=int(r["sim"]==35))
        samples.write_text("".join(json.dumps(r)+"\n" for r in data))
        def receipt(shard, sim, action, target, count, token, result="confirmed"):
            row = dict(type="attempt", session="sample", token=token, sim=sim, result=result,
                       action=action, target=target, changes=dict(items=dict(lightbulb=count)))
            with (self.p/(shard+".trace.jsonl")).open("a") as stream:
                stream.write(json.dumps(row)+"\n")
        for _ in range(2):
            receipt("Caves", 24, "EXPEDITION_PICK_LIGHTBULB", "flower_cave_triple", 3, 4)
        receipt("Caves", 25, "EXPEDITION_PICK_LIGHTBULB", "flower_cave_triple", 3, 5, "failed")
        receipt("Master", 31, "CHILL_EXPEDITION_LIGHTBULBS", "icebox", -2, 6)
        result = audit(self.p)
        trip = result["trips"][0]
        self.assertEqual((trip["goal"], trip["harvested"], trip["triple_picks"],
                          trip["net_carried"], trip["chilled"]), (40, 3, 1, 2, 2))
        self.assertEqual(result["spoiled_observed"], 1)

    def test_icebox_deposit_by_housework_after_return(self):
        # The first storage task can finish the delivery after the expedition ends.
        put = dict(type="attempt", action="STORE_lightbulb", target="icebox", token=6,
                   result="confirmed", native="RUMMAGE", sim=31, changes=dict(items=dict(lightbulb=-7)))
        with (self.p/"Master.trace.jsonl").open("a") as stream:
            for r in (dict(put, sim=2), put, put, dict(put, token=7, result="failed"),
                      dict(put, token=8, target="treasurechest"),
                      dict(put, token=9, changes=dict(items=dict(lightbulb=4)))):
                stream.write(json.dumps(r)+"\n")
        self.assertEqual(audit(self.p)["trips"][0]["chilled"], 7)

    def test_reused_tokens_after_return(self):
        def append(file, *rows):
            with (self.p/file).open("a") as f:
                for row in rows:
                    f.write(json.dumps(row)+"\n")
        for shard, epoch, start in [("Caves",5,40),("Master",6,50)]:
            for source, kind in [(shard, "arrival"), ("Master" if shard=="Caves" else "Caves", "departure")]:
                with (self.p/(source+".log")).open("a") as log:
                    log.write(f"[00:00:30]: [Wickerbot] SHARD {kind} {epoch} x\n")
            for sim in (start,start+5):
                append("samples.jsonl", dict(shard=shard, travelEpoch=epoch, guid=10+epoch,
                       sim=sim, daySeconds=480, shardDark=2, resident=True, lightTrip=True))
        for at, amount in [(24,1),(42,3)]:
            pick=dict(type="attempt", action="EXPEDITION_PICK_LIGHTBULB", result="confirmed",
                      target="flower_cave", session="one", token=7, sim=at,
                      changes=dict(items=dict(lightbulb=amount)))
            torch=dict(type="attempt", native="EQUIP", item="torch", session="one",
                       token=8, result="confirmed", sim=at+1)
            append("Caves.trace.jsonl", pick, pick, torch, torch)
        append("Caves.trace.jsonl", dict(type="outcome",action="PICK",status="confirmed",
               sim=42,entity="flower_cave_triple",context=dict(task="bulb_expedition")))
        result=audit(self.p)
        self.assertEqual([r["harvested"] for r in result["trips"]],[1,3])
        self.assertEqual(result["receipts"]["torch_EQUIP"],2)

    def test_requests_are_distinct_from_timeouts_and_equips(self):
        with (self.p/"Master.log").open("a") as log:
            for state in (4, 0):
                log.write(f"[00:01:18]: [Wickerbot] CRAFT_REQUEST id=2 product=torch state={state}\n")
        with (self.p/"Master.trace.jsonl").open("a") as log:
            log.write(json.dumps(dict(type="outcome", action="EQUIP", entity="torch",
                                      token=3, status="confirmed", sim=34))+"\n")
            for token in (3,4):
                log.write(json.dumps(dict(type="attempt", native="EQUIP", item="torch",
                                          token=token, result="confirmed", sim=34))+"\n")
        result = audit(self.p)
        self.assertEqual(result["torch_requests"], 1)
        self.assertEqual(result["receipts"]["torch_EQUIP"], 2)
        self.assertEqual(result["torch_pending_samples"], 0)

    def test_native_death_between_samples(self):
        with (self.p/"Master.log").open("a") as log:
            log.write('[00:00:40]: [Training] DEATH day=382 {"cause":"DARKNESS"}\n')
        result = audit(self.p)
        self.assertTrue(result["terminal"])
        self.assertEqual(result["seconds"], 35)
        self.assertFalse(result["exposure_ok"])

    def test_missing_receipt(self):
        (self.p/"Caves.log").write_text("")
        with self.assertRaises(ValueError):
            audit(self.p)

    def test_failed_pick_and_other_fuel(self):
        for shard, old, new in (("Caves","confirmed","failed"), ("Master","lightbulb","slurtleslime")):
            p = self.p/(shard+".trace.jsonl")
            p.write_text(p.read_text().replace(old,new))
        trip = audit(self.p)["trips"][0]
        self.assertEqual((trip["picks"], trip["bulb_refills_after_return"]), (0,0))
