"""Check the native cave and the actual inventory trail in packed trials."""
import json
import unittest
from boss_coverage import ARCHIVE
from boss_report import summarize, season_matrix


class CapPack(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.rows = [json.loads(line) for line in (ARCHIVE/"caps.jsonl").read_text().splitlines()]
        cls.logs = {s.splitlines()[0]:s for s in (ARCHIVE/"trials.txt").read_text().split("## ")[1:]}

    def test_same_cap_and_bag(self):
        for row in self.rows:
            with self.subTest(log=row["log"]):
                s,r = row["settings"],row["result"]
                self.assertEqual(next(summarize([row]))["outcomes"], {row["audit"]:1})
                if not s.get("capPack") or r.get("cap_emerged")!="true":
                    continue
                self.assertFalse(row["changed_during_trial"])
                block = self.logs[row["log"].split("#")[1]]
                self.assertIn("Linked Master: World generated on build ",block)
                self.assertIn("using seed: "+str(row["seed"]),block)
                events = [l.split() for l in block.splitlines() if l.startswith("[Champion] ")]
                def trace(name):
                    return [e[3:] for e in events if e[1:3]==["TOAD",name]]
                (cap,work,shard), = trace("generated")
                self.assertEqual((work,shard),("3.00","2"))
                (hole,v,prefab,hp,_), = trace("emerge")
                dark = prefab=="toadstool_dark"
                self.assertEqual((hole,prefab,float(hp)), (cap,s["boss"],99999 if dark else 52500))
                self.assertEqual(bool(trace("burst")),dark)
                expected = ["0.50","0.00"] if "moonglassaxe" in s["kit"] else ["1.67","0.33","0.00"]
                self.assertEqual([e[:3] for e in trace("chop")],[[cap,left,str(dark).lower()] for left in expected])
                (pack,belt,bag,powder,songs,bombs), = trace("pack")
                self.assertEqual((pack,float(belt),float(bag)), ("krampus_sack",15,14))
                self.assertEqual((float(powder),float(songs),float(bombs)),
                                 (s["food"]["gunpowder"],s["kit"].count("panflute"),s["bombs"]))
                self.assertEqual(r["cap_store"],"false")
                doses = sum(e[1:3]==["TEMP_MEAL","mitegland"] and e[-1]=="true" for e in events)
                self.assertEqual(doses,int(r["cap_glands"]))
                self.assertEqual(len(trace("unlink")),int(r["cap_clear"]))
                self.assertEqual(len(trace("blast")),int(r["cap_blasts"]))
                for stack,target,damage,_,when in trace("blast"):
                    self.assertEqual(target,v)
                    self.assertGreater(float(damage),0)
                    self.assertTrue(any(e[0]==stack and e[-1]=="true" for e in trace("stack")))
                    self.assertTrue(any(e[:2]==[stack,v] and float(e[2])<float(when) for e in trace("lit")))
                if row["audit"]=="win":
                    if s.get("capGuard"):
                        guard, = [e for e in events if e[1:3]==["GUARD","hound"]]
                        self.assertEqual(guard[4], "true")
                        for key,expected in (("guard_own","unconfirmed_guard"),("adds","invalid_environment")):
                            bad=dict(row,result={**r,key:"false"})
                            self.assertEqual(next(summarize([bad]))["outcomes"], {expected:1})
                    self.assertEqual(trace("death")[0][:3], [v,"true","false"])
                    self.assertEqual(trace("cap_kill"),[[cap,v,"true"]])
                    self.assertEqual(trace("owned")[0][0],v)
                    self.assertEqual(r["order_promoted"],"true")
                    for k,x in (("cap_pack","false"),("cap_glands","11"),("cap_store","true")):
                        bad = dict(row,result={**r,k:x})
                        self.assertEqual(next(summarize([bad]))["outcomes"], {"unconfirmed_pack":1})

    def test_guard_evidence(self):
        confirmed = {r["settings"]["scene"] for r in self.rows
                     if r["settings"].get("capGuard") and r["audit"]=="win"
                     and r["settings"]["boss"]=="toadstool" and r["result"]["guard_own"]=="true"}
        self.assertTrue({"mixed","adds"} <= confirmed)

    def test_four_seasons(self):
        groups = [g for g in season_matrix(self.rows) if g["boss"]=="toadstool"]
        self.assertTrue(any(g["distinct_tracked_worlds"] and not g["missing"]
                            and all(c["outcomes"].get("win") for c in g["seasons"].values()) for g in groups))
