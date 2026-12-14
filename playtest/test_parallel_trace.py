"""Replay traces without opening a game window or altering any save."""
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import behavior_audit as audit
import decision_trace
import train


class ParallelTrace(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.spec = dict(replica="spring-02", batch=self.root.name, fault="remove-target")
        self.path = self.root / self.spec["replica"] / "Master.log"
        self.path.parent.mkdir()
        (self.path.parent / "source.json").write_text(json.dumps(self.spec))

    def log(self, stage, **changes):
        row = dict(batch=self.spec["batch"], replica=self.spec["replica"], shard="Master",
                   mode=self.spec["fault"], stage=stage, sim={"armed":1,"started":2,"triggered":3,
                   "verified":12.75,"failed":8}[stage], order=1, first=21, second=22,
                   gotFirst=False, gotSecond=True, moveReached=False, reason="same_order_completed")
        row.update(changes)
        return f"[00:00:04]: [Fault] {stage} {json.dumps(row)}\n"

    def review(self, text):
        self.path.write_text(text)
        return audit.review([self.path])

    def prefix(self):
        return self.log("armed")+self.log("started")+self.log("triggered",reason="marker-1")

    def test_plans_preserve_replica_and_fault(self):
        plan = train.replicas(["spring", "winter"], 4, ["control", "remove-target"])
        self.assertEqual(plan["winter-04"], ("winter","remove-target"))
        self.assertEqual(plan["spring-01"], ("spring","control"))
        status = self.root / "status.json"
        status.write_text(json.dumps(dict(replicas=plan)))
        self.assertEqual(train.recorded_plan(self.root,["spring"]),
                         {k:v for k,v in plan.items() if v[0]=="spring"})
        status.write_text(json.dumps(dict(replicas={"../spring": ["spring",None]})))
        with self.assertRaises(ValueError):
            train.recorded_plan(self.root,["spring"])

    def test_worker_replays_only_selected_replica_as_a_trial(self):
        plan = train.replicas(["spring"], 2, ["control", "remove-target"])
        (self.root/"status.json").write_text(json.dumps(dict(replicas=plan)))
        (self.root/"mod").mkdir()
        (self.root/"fault.lua").touch()
        args = ["train", "_worker", "--repeat", str(self.root), "--replica", "spring-02"]
        with patch("sys.argv", args), patch.object(train,"worker") as worker:
            train.main()
        _, names, options = worker.call_args.args
        self.assertEqual(names, ["spring-02"])
        self.assertTrue(options.trial)
        self.assertEqual(options.instances, {"spring-02": ("spring","remove-target")})

    def test_stop_flag_is_scoped_to_one_replica(self):
        run = self.root / "runs" / "current"
        run.mkdir(parents=True)
        (run.parent/"latest.json").write_text('"current"')
        plan = train.replicas(["spring"],2,["control","remove-target"])
        (run/"status.json").write_text(json.dumps(dict(replicas=plan,state="training")))
        with patch("sys.argv", ["train","stop","--replica","spring-02"]), patch.object(train,"DATA",self.root), \
                patch("train.fcntl.flock", side_effect=BlockingIOError), patch("sys.stdout",io.StringIO()):
            train.main()
        self.assertEqual(list(run.glob("stop*")), [run/"stop-spring-02"])

    def test_runtime_error_preserves_first_mod_frame(self):
        incident = ('[00:01:39]: [string "../mods/autonomous_wickerbottom/scripts/wic..."]:86: '
                    "variable 'COOLING' is not declared\nLUA ERROR stack traceback:\n"
                    '    scripts/strict.lua:23 in () ?\n'
                    '    ../mods/autonomous_wickerbottom/scripts/wicker_fire_fuel.lua:86 in (field) UseFuel\n'
                    '    ../mods/autonomous_wickerbottom/scripts/wicker_climate.lua:825 in (field) CampNightFire\n')
        report = self.review(self.prefix()+self.log("verified")+incident)
        self.assertEqual(report["summary"]["status"], "review")
        self.assertIn("scripts/wicker_fire_fuel.lua:86",audit.markdown(report,self.root))

    def test_never_credit_missing_or_incomplete_faults(self):
        for data in ("", self.log("armed"), self.prefix()):
            s = self.review(data)["summary"]
            self.assertEqual(s["status"], "incomplete")
            self.assertEqual(s["faults"][0]["verdict"], "incomplete")
        s = self.review(self.prefix()+self.log("verified"))["summary"]
        self.assertEqual(s["faults"][0]["seconds"], 9.75)
        self.assertEqual(s["status"], "no_flags")

    def test_reject_wrong_targets_or_simulation(self):
        for changes in ({"gotFirst":True}, {"gotSecond":False}, {"order":3}, {"first":22},
                        {"replica":"spring-01"}, {"batch":"another"}, {"shard":"Caves"}, {"sim":1}):
            s = self.review(self.prefix()+self.log("verified", **changes))["summary"]
            self.assertEqual(s["by_rule"], {"fault_failed":1})
        self.assertEqual(self.review(self.log("verified"))["summary"]["status"], "review")
        self.assertEqual(self.review(self.prefix()+self.log("failed", reason="lost_actor"))
                         ["summary"]["faults"][0]["reason"], "lost_actor")

    def test_move_needs_actual_arrival(self):
        self.spec["fault"]="move-interrupt"
        (self.path.parent/"source.json").write_text(json.dumps(self.spec))
        for arrived, verdict in [(True,"verified"),(False,"failed")]:
            s = self.review(self.prefix()+self.log("verified",gotFirst=True,moveReached=arrived))["summary"]
            self.assertEqual(s["faults"][0]["verdict"], verdict)

    def test_guide_marker_and_rotation(self):
        (self.path.parent/"source.json").unlink()
        log = "[00:00:01]: [Wickerbot] REPORT Master-1 reason=guide file=wicker_report_01.json\n"
        data = self.review(log)
        self.assertEqual(data["summary"]["by_rule"], {"guide_report":1})
        path = self.path.parent / "save" / "wicker_report_01.json"
        path.parent.mkdir()
        for token, current in [("Master-1",True),("Master-9",False)]:
            path.write_bytes(b"KLEI     1 "+json.dumps(dict(meta=dict(schema=1,id=token,complete=False),
                                                         events=[])).encode())
            markdown = audit.markdown(data, self.root)
            self.assertEqual("save/wicker_report_01.json" in markdown, current)
            self.assertEqual("(部分 / partial)" in markdown, current)
        self.assertEqual(self.review("[00:00:01]: [Wickerbot] RECORDER write failed file\n")
                         ["summary"]["by_rule"], {"recorder_error":1})

    def test_streaming_trace_isolation(self):
        out = io.StringIO()
        def row(replica):
            return json.dumps(dict(batch="b",replica=replica,shard="Master",seq=1))
        train.copy_traces("[00:00:01]: [WickerTrace] "+row("a")+"\t\n",out,"b","a","Master")
        self.assertEqual(out.getvalue(),row("a")+"\n")
        with self.assertRaises(ValueError):
            train.copy_traces("[00:00:02]: [WickerTrace] "+row("c")+"\n",out,"b","a","Master")
        self.path.write_text(out.getvalue()+'{"batch"')
        self.assertEqual(len(list(decision_trace.rows(self.path))),1)
        self.path.write_text(out.getvalue()+row("c")+"\n")
        with self.assertRaises(ValueError):
            list(decision_trace.rows(self.path))


if __name__=="__main__":
    unittest.main()
