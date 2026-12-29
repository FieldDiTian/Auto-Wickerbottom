import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace

import sv_auto as scoring


class AutomaticScore(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name) / "new" / "spring"
        self.root.mkdir(parents=True)
        self.opts = SimpleNamespace(days=3, minutes=None, speed=16, orders=False, approve=False,
                                    solo=False, keep_world=False, until_death=True, trial=True)
        scoring.save(self.root / "source.json", dict(world="spring", fault=None))
        self.result = {s:dict(session=s, loaded="001", digest=s) for s in ("Master","Caves")}
        scoring.save(self.root / "result.json", self.result)
        self.data = dict(build="new", run="new/spring", started="03", eligible=True,
                         conditions=scoring.conditions(self.root,self.opts,"v1"), points={"hp":10,"dark":-20},
                         per_day={"hp":5,"dark":-10}, days=2, total=-10, failure=None,
                         comparison=None,warnings=[])

    def previous(self, name, state="finished", **fields):
        root = self.root.parents[1] / name / "spring"
        root.mkdir(parents=True)
        scoring.save(root.parent / "status.json", dict(state=state))
        data = dict(self.data, started="01", run=name+"/spring", build="old")
        data.update(fields)
        scoring.save(root / "score.json", data)
        scoring.register(root, data)

    def test_matched(self):
        self.previous("before")
        self.previous("repeat", build="new")
        self.previous("stop","stopped")
        self.previous("bad",eligible=False)
        self.previous("later",started="04")
        self.result["Caves"]["digest"] = "different"
        scoring.save(self.root / "result.json", self.result)
        self.previous("other", conditions=scoring.conditions(self.root,self.opts,"v1"))
        self.assertEqual(scoring.baseline(self.root,self.data)["run"], "before/spring")

    def test_repeat(self):
        self.previous("repeat", build="new")
        old = scoring.baseline(self.root,self.data)
        self.assertEqual(scoring.compare(old,self.data)["kind"],"repeat")

    def test_direction(self):
        old = dict(self.data,build="old",points={"hp":12,"dark":-25},days=1,
                   per_day={"hp":12,"dark":-25},total=-999,failure="fire")
        change = scoring.compare(old,self.data)
        self.assertEqual(change["improved"],{"dark":5})
        self.assertEqual(change["regressed"],{"hp":-2})
        self.assertEqual(change["daily_delta"]["dark"],15)
        self.assertIn("fire",scoring.render(dict(self.data,comparison=change)))

    def test_scores_from_closed_logs(self):
        import json
        from unittest.mock import patch
        vitals = dict(hp=125, sanity=250, hunger=150)
        row = dict(shard="Master", resident=True, daySeconds=480, guid=10,
                   maximum=vitals, wetBands=[0,0,0], sim=0, day=1, **vitals,
                   home=dict(harm=[],guardVersion=2, storedHunger=25,stores=dict(log=2)))
        rows = [row,dict(row,shard="Caves",resident=False),dict(row,sim=5,sanity=247,wetBands=[1,1,1])]
        (self.root/"samples.jsonl").write_text("".join(json.dumps(r)+"\n" for r in rows))
        (self.root/"Caves.log").touch()
        log = self.root/"Master.log"
        log.write_text("".join("[00:01]: [Training] SCORE "+json.dumps(
            dict(kind="kill",sim=1,tick=30,guid=1,name=n))+"\n"
            for n in ["deerclops","deerclops","mutateddeerclops","bird_mutant","spiderden",
                      "mutatedbird","bird_mutant_spitter","lunarfrog","spider_water"]))
        audit = dict(dark_damage=0,counted_darkness=dict(Master=1,Caves=0),
                     terminal=False,dark_bound_seconds=1)
        with patch("light_trial.audit",return_value=audit):
            points = scoring.evaluate(self.root)["points"]
            self.assertEqual(points["boss"],400)
            self.assertEqual(points["minor"],3)
            self.assertEqual(points["sanity_drop"],-6)
            self.assertEqual(points["darkness"],-5)
            self.assertEqual(points["wet50"],-3)
            impact = dict(sim=0.5, cause="smashed", name="deciduoustree", guid=9, by="shadowmeteor")
            receipt = "[00:00]: [Training] HOME_HARM " + json.dumps(impact) + "\n"
            log.write_text(receipt + log.read_text())
            legacy = scoring.evaluate(self.root)
            self.assertEqual(legacy["points"], points)
            self.assertTrue(legacy["warnings"])
            row["home"].update(guardVersion=3, harm=[impact, dict(impact, cause="hit", sim=2)])
            (self.root/"samples.jsonl").write_text("".join(json.dumps(r)+"\n" for r in rows))
            report = scoring.evaluate(self.root)
            self.assertEqual(report["points"], points)
            self.assertEqual(len(report["meteors"]), 2)
            self.assertFalse(report["warnings"])
            log.write_text(receipt + receipt.replace("shadowmeteor","deerclops"))
            self.assertEqual(scoring.evaluate(self.root)["failure"]["by"], "deerclops")
            log.write_text(receipt)
            audit["dark_damage"] = 1
            self.assertEqual(scoring.evaluate(self.root)["total"],-999)
            audit["dark_damage"] = 0
            log.write_text(receipt + '[00:02]: [Training] HOME_HARM {"cause":"fire","sim":2}\n')
            self.assertEqual(scoring.evaluate(self.root)["total"],-999)
            report = scoring.evaluate(self.root)
            self.assertAlmostEqual(report["days"],2/480)
            self.assertEqual(report["points"],{})
            log.write_text('[00:01]: [Training] DARK_HARM {"cause":"darkness","sim":1}\n'+log.read_text())
            self.assertEqual(scoring.evaluate(self.root)["failure"]["cause"],"darkness")
            audit["dark_damage"] = 34
            death = '[00:03]: [Training] DEATH day=239 {"x":2,"z":3,"hp":0}\n'
            hit = '[00:03]: [Training] DARK_HARM {"cause":"darkness","sim":3,"day":239,"x":2,"z":3}\n'
            log.write_text(death + '[00:03]: [Wickerbot] BITTEN by=nil\n' + hit)
            self.assertEqual(scoring.evaluate(self.root)["failure"]["sim"],3)
            for other in (hit.replace("00:03","00:04"), hit.replace('"z":3','"z":4'),
                          '[00:03]: [Training] SAMPLE {}\n'+hit):
                log.write_text(death + other)
                self.assertNotIn("sim",scoring.evaluate(self.root)["failure"])
