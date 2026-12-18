"""Check tactical evidence independently from a boss death."""
from collections import Counter
import unittest

from boss_cases import SCENES
from boss_suite import incompatible
from field_mechanics import mechanics, render
from melee_progress import LIVE, evidence


class FieldMechanicsTests(unittest.TestCase):
    def test_dawn_drill_changes_clock_without_claiming_a_kill(self):
        from field_mechanics import twin_exits
        from boss_report import summarize
        [(_,row,log)] = evidence(LIVE.parent/"boss-twins-dawn-20261218"/"normal")
        self.assertEqual((row["settings"]["dawnCharge"],row["audit"]),("normal","timeout"))
        windup,after = log.split("[Champion] DAWN normal ")
        guid = after.split()[0]
        self.assertIn(f"EYE {guid} charge_pre ",windup)
        self.assertIn(f"EYE {guid} charge_loop ",after)
        self.assertIn(" departed ",after)
        self.assertNotIn("BOX hit ",after)
        self.assertEqual(twin_exits(log),[Counter(dashes=1,steps=1)])
        fake = dict(row,result=dict(row["result"],outcome="win"))
        self.assertEqual(next(summarize([fake]))["outcomes"], {"drill":1})

    def test_charge_after_dawn_retreat(self):
        from field_mechanics import twin_exits
        [(_,row,log)] = evidence(LIVE/"twins-opening")
        self.assertEqual(row["audit"],"dead")
        self.assertEqual(twin_exits(log), [
            Counter(dashes=1, hits=1), Counter(dashes=0), Counter(dashes=4, hits=4)])
        # A continuing charge can hit after the order has been suspended.
        # A later attack after the next activation belongs to a new fight.
        hit = "[Champion] HIT t=1 twinofterror2 charge_loop\n"
        trace = ("[Champion] EYE 2 charge_loop 0.8\n"
                 "[Wickerbot] COMMIT end twinofterror1 reason=withdraw: departure\n"
                 "[Wickerbot] TWIN exit t=0.9\n" + hit + "[Champion] BOX on 1\n" + hit)
        self.assertEqual(twin_exits(trace), [Counter(dashes=1, hits=1, steps=1)])

    def test_flute_decision_is_not_confirmed_use(self):
        from field_mechanics import twin_flutes
        [(_,row,log)] = evidence(LIVE/"twins-opening-inland")
        self.assertEqual(row["audit"], "fled")
        self.assertEqual(twin_flutes(log), Counter(
            openings=14, opening_played=14, played=27, failed=34))
        opening = "[Wickerbot] TWIN opening t=1 attackers=2\n"
        failed = "[Wickerbot] TASK survive_pursuit failed cause=native action failed action=DUEL_CALM target=panflute\n"
        played = failed.replace("failed cause=native action failed","step cause=native action completed")
        self.assertEqual(twin_flutes(opening+failed+played+opening),
                         Counter(openings=2, opening_failed=1, played=1, failed=1))

    def test_twin_overlap_uses_recorded_impacts(self):
        from field_mechanics import twin_charges
        [(_,row,block)] = evidence(LIVE/"hunt-twins")
        self.assertEqual(row["audit"], "dead")
        self.assertEqual(twin_charges(block), Counter(
            normal=122, normal_hits=2, mouth=24, mouth_hits=10,
            both=23, both_impacted=4, both_hits=6))
        with self.assertRaisesRegex(ValueError, "unknown Twin"):
            twin_charges(block.replace("[Champion] EYE 115188.00 ", "[Champion] EYE 999.00 ", 1))
        [(_,row,block)] = evidence(LIVE/"twins-path")
        self.assertIn("[Wickerbot] TWIN dodge ", block)
        self.assertEqual(row["audit"], "timeout")
        self.assertEqual(twin_charges(block), Counter(
            normal=96, normal_hits=3, mouth=70, mouth_hits=8,
            both=26, both_impacted=1, both_hits=2))

    def test_twin_hits_on_same_frame_and_incomplete_trace(self):
        from field_mechanics import twin_charges
        start = """[Champion] BOX target 1 twinofterror1
[Champion] BOX target 2 twinofterror2
[Champion] EYE 1 charge_loop 2
[Champion] EYE 2 mouthcharge_loop 3
"""
        end = "[Champion] EYE 1 charge_pst 3\n"
        hit = "[Champion] HIT t=3 twinofterror1 charge_loop\n"
        self.assertEqual(twin_charges(start+end)["both"],0)
        for log in (start+hit, start+hit+end):
            self.assertEqual(twin_charges(log), Counter(
                normal=1, mouth=1, normal_hits=1, both=1, both_impacted=1, both_hits=1))
        with self.assertRaisesRegex(ValueError, "outside recorded state"):
            twin_charges(start+end+hit)

    def test_single_order_survives_daybreak_all_seasons(self):
        from field_mechanics import night_hits, hunt_supplies
        seasons = {"winter":(5,0),"spring":(0,0),"summer":(0,6),"autumn":(0,0)}
        builds = set()
        for season, food in seasons.items():
            [(_,row,log)] = list(evidence(LIVE.parent/"boss-terrarium-recall-20261218"/season))
            builds.add(row["revision"])
            result, config = row["result"], row["settings"]
            self.assertTrue(config["returnNight"] and config["huntBox"])
            self.assertEqual((config["nightSegs"],result["season"],row["audit"]),(4,season,"win"))
            self.assertEqual((log.count("BOX order "),log.count("BOX resume ")),(1,1))
            hits = night_hits(log)
            self.assertTrue(len(hits)==2 and min(hits)>0)
            self.assertEqual(tuple(sum(c) for c in list(zip(*hunt_supplies(log)))[-2:]),food)
            self.assertNotRegex(result["lost_by"],r"(cold|hot|heat):")
        self.assertEqual(len(builds),1)

    def test_real_hunt_returns_and_supply_use(self):
        from field_mechanics import night_hits, hunt_supplies
        from melee_audit import audit
        [(_, row, block)] = list(evidence(LIVE.parent/"boss-terrarium-recall-20261218"/"warm"))
        self.assertEqual(row["audit"],"win")
        self.assertEqual(night_hits(block),[62,24])
        self.assertEqual([n[-2] for n in hunt_supplies(block)], [3,1])
        self.assertEqual(block.count("BOX order "),1)
        self.assertEqual(block.count("BOX resume "),1)
        self.assertEqual(block.count("action=TERRARIUM_ON "),2)
        for original, fake in (("BOX resume ","BOX order "),("BOX phase ","missing "),
                               ("TERRARIUM engaged\t1\t2","TERRARIUM engaged\t2\t2"),
                               (" returned "," summoned ")):
            self.assertIn(original,block)
            with self.assertRaises(ValueError):
                audit(row,block.replace(original,fake,1))
        [(_, row, block)] = list(evidence(LIVE/"hunt-twins"))
        self.assertEqual(row["audit"],"dead")
        self.assertEqual(night_hits(block),[83,20,22,13])
        self.assertEqual(block.count("BOX trade "),1)
        self.assertEqual(block.count("BOX order "),1)
        self.assertEqual(block.count("TERRARIUM engaged"),4)
        self.assertEqual([sum(col) for col in zip(*hunt_supplies(block))],[16,6,3,4,2,0,0])

    def test_single_hunt_in_raw_and_archived_logs(self):
        from melee_audit import audit
        from boss_report import summarize
        [(_,row,block)] = list(evidence(LIVE/"hunt-mixed"))
        self.assertEqual(row["audit"],"win")
        self.assertTrue(row["settings"]["huntBox"])
        stamped = "\n".join("[00:12:03]: "+line for line in block.splitlines())
        self.assertEqual(audit(row,stamped),row["weapons"])
        self.assertEqual(block.count("[Champion] BOX order "),1)
        for text in ("TERRARIUM engaged","BOX hunt ","BOX order ","BOX on "):
            with self.assertRaises(ValueError):
                audit(row,block.replace(text,"removed ",1))
        bad = dict(row,result=dict(row["result"],box_hunt="false"))
        self.assertEqual(next(summarize([bad]))["outcomes"],{"unconfirmed_box":1})

    def test_box_requires_a_confirmed_order_and_personal_damage(self):
        from melee_audit import audit
        from boss_report import summarize
        rows = list(evidence(LIVE/"eye-seasons"))
        self.assertEqual({row["result"]["season"] for _,row,_ in rows},{"autumn","winter","spring","summer"})
        for _, row, block in rows:
            self.assertEqual(row["audit"],"win")
            for marker in ("BOX on ", "BOX order ", "BOX target ", "BOX death ", "BOX end ",
                           "action=TERRARIUM_ON ", "TERRARIUM ", "BOX hit "):
                with self.assertRaises(ValueError, msg=marker):
                    audit(row,block.replace(marker,"removed ",1))
            for key in ("guide_box","box_done","box_solo"):
                bad = dict(row,result=dict(row["result"], **{key:"false"}))
                self.assertEqual(next(summarize([bad]))["outcomes"],{"unconfirmed_box":1})
        old = list(evidence(LIVE/"box-start"))
        self.assertEqual(old[0][1]["audit"],"unconfirmed_box")
        self.assertNotEqual(old[1][1]["audit"],"win")

    def test_return_requires_the_same_eye_and_new_damage(self):
        from field_mechanics import night_hits
        from melee_audit import audit
        [(_, row, block)] = [entry for entry in evidence(LIVE/"eye-evening")
                            if entry[1]["settings"]["scene"]=="mixed"]
        self.assertEqual(night_hits(block), [72,14])
        flyback = next(s for s in block.splitlines() if " returned " in s and "TERRARIUM " in s)
        before, after = block.split(flyback)
        for bad in (before+after, before+flyback.replace(flyback.split()[4],"1.00")+after,
                    before+after+"\n"+flyback, block.replace("BOX on ","ignored ",1)):
            with self.assertRaises(ValueError):
                audit(row,bad)
        [(_, twins, trace)] = list(evidence(LIVE/"twins-four"))
        self.assertEqual(twins["audit"],"timeout")
        self.assertEqual(night_hits(trace),[119,0,20,4])
        self.assertEqual(trace.count("[Champion] BOX trade "),1)
        self.assertEqual(trace.count("[Champion] BOX on "),4)

    def test_twins_audit_when_one_twin_dies_before_dawn(self):
        # Synthetic audit input only. This is never added to the trial archive.
        from melee_audit import check_box
        cfg = dict(boss="twins",terrarium=True,kit=["nightmarefuel"],resumeBox=True,duskRecall=True)
        result = dict.fromkeys(("guide_box","box_done","box_solo","box_cooldown","loot_confirmed",
                                "eye_return_hit","crimson"),"true")
        result["twin_manager"]="3"
        actions = "\n".join(
            f"[Wickerbot] TASK player_order step cause=native action completed confirmed=1 action=TERRARIUM_{action} run=2 target=terrarium day=1"
            for action in ("FUEL","ON","ON"))
        trace = """BOX order 1.00 2.00 summon_twins 1.00 false
BOX trade 1.00 2.00 nightmarefuel true
BOX on 1.00 2.00 1.00 true
BOX target 4.00 twinofterror1 10000.00 10000.00
BOX target 5.00 twinofterror2 10000.00 10000.00
TERRARIUM 1.00 twins 3.00 4.00 5.00 17.00
BOX death 4.00 true 0.00
BOX hit 4.00 wickerbottom 0.00
TERRARIUM 1.00 departed 3.00 361.00 10000.00
BOX order 1.00 2.00 summon_twins 2.00 true
BOX on 1.00 2.00 2.00 true
BOX phase 1.00 dusk 610.00
TERRARIUM 1.00 reactivated 610.00
TERRARIUM 1.00 returned 3.00 800.00 10000.00
BOX death 5.00 true 0.00
BOX hit 5.00 wickerbottom 0.00
BOX end 1.00 true true true true"""
        def check(raw):
            check_box([("[Champion] "+s).split() for s in raw.splitlines()],cfg,result,actions)
        check(trace)
        for marker in ("BOX phase","BOX trade","BOX death 4.00","BOX hit 5.00","BOX target 5.00"):
            with self.assertRaises(ValueError):
                check(trace.replace(marker,"removed"))

    def test_dusk_stalls_remain_failures(self):
        [(_, row, block)] = list(evidence(LIVE/"twins-dusk"))
        self.assertEqual(row["audit"],"box_unavailable")
        self.assertEqual(block.count("TASK player_order interrupted cause=pursuit "),3)
        self.assertIn("PURSUIT escape threat=eyeofterror_mini ",block)
        [(_, row, block)] = list(evidence(LIVE/"twins-guard"))
        self.assertEqual(row["audit"],"box_unavailable")
        self.assertIn("Gave up after waiting",block)
        self.assertEqual(row["result"]["box_done"],"false")
        self.assertIn(" returned ",block)

    def test_night_in_sandstorm(self):
        [(_,row,log)] = list(evidence(LIVE/"sand-lit"))
        self.assertEqual((row["audit"],row["result"]["phase_start"]),("win","night"))
        readings = [s.split()[3:] for s in log.splitlines() if s.startswith("[Champion] SIGHT ")]
        self.assertGreater(len(readings),60)
        self.assertTrue(all(hat=="deserthat" and glow==lit==storm=="true" and float(speed)>=6
                            for hat,glow,lit,speed,storm in readings))
        self.assertEqual(log.count("[Champion] LIGHT wormlight_light "),2)
        self.assertEqual(sum("native action completed" in s and "action=DUEL_LIGHT " in s
                             for s in log.splitlines()),2)
        self.assertIn("action=ANTLION_GOGGLES ",log)

    def test_tribute_requires_both_native_actions_and_the_same_antlion(self):
        from melee_audit import audit
        from boss_report import summarize
        [(folder,row,block)] = list(evidence(LIVE/"sand-cold"))
        self.assertEqual(row["audit"],"win")
        for tag in ("accept","give","angry","target","end"):
            with self.assertRaises(ValueError):
                audit(row,block.replace("SAND "+tag+" ", "SAND "+tag+" wrong ",1))
        for action in ("ANTLION_ARMOR","ANTLION_TRIBUTE"):
            with self.assertRaises(ValueError):
                audit(row,block.replace("action="+action+" ","action=missing "))
        with self.assertRaises(ValueError):
            audit(row,block.replace("true 1.00 1.00","true 1.00 0.00",1))
        bad = dict(row,result=dict(row["result"],ant_tribute="false"))
        self.assertEqual(next(summarize([bad]))["outcomes"],{"unverified_tribute":1})
        [(folder,failed,_)] = list(evidence(LIVE/"sand-first"))
        self.assertEqual((failed["result"]["surface_fatal"],failed["audit"]),("true","unconfirmed_tribute"))

    def test_nest_batch(self):
        rows = list(evidence(LIVE/"nest-aim"))
        self.assertEqual(len({r["revision"] for _,r,_ in rows}),1)
        self.assertCountEqual([r["settings"]["scene"] for _,r,_ in rows],
                              [s for s in SCENES if not incompatible("moose",s)])
        for _,row,log in rows:
            cfg, result = row["settings"],row["result"]
            self.assertTrue(cfg["spinProof"] and cfg["mooseNest"] and cfg["nestRod"])
            self.assertEqual((result["season"],result["nest_bound"]),("spring","true"))
            if row["audit"] == "win":
                self.assertEqual(result["nest_kills"],"5")
                self.assertNotIn("[Champion] NEST outside",log)
                if cfg.get("adds"):
                    self.assertEqual(result["guard_own"],"true")
        for name, causes in (("nest-alert", {"lightning"}), ("nest-return", {"monstermeat","red_cap"})):
            seen = set()
            for _,row,log in evidence(LIVE/name):
                for line in log.splitlines():
                    if line.startswith("[Champion] NEST outside "):
                        self.assertNotEqual(row["audit"],"win")
                        seen.add(line.split()[4])
            self.assertEqual(seen,causes)

    def test_farm_events(self):
        from melee_audit import check_crop, events
        from boss_report import summarize
        rows = list(evidence(LIVE/"crop"))
        self.assertEqual({r["settings"]["scene"] for _,r,_ in rows},{"baseline","mixed"})
        for _,row,block in rows:
            result = row["result"]
            self.assertEqual(row["audit"],"win")
            stream = [e.split() for e in events(block) if e.startswith("[Champion] CROP ")]
            guid = next(e.split()[3] for e in events(block) if e.startswith("[Champion] FIELD target "))
            check_crop(stream,guid,result)
            for index, column, fake in ((2,5,guid),(16,5,"-"),(3,3,stream[2][3]),(18,3,"123"),
                                        (18,5,"false"),(19,3,"0"),(0,3,"nan")):
                bad = [e[:] for e in stream]
                bad[index][column] = fake
                with self.assertRaises(ValueError):
                    check_crop(bad,guid,result)
            for key in ("crop_spawn","crop_fruit"):
                wrong = dict(row,result=dict(result,**{key:"false"}))
                self.assertEqual(next(summarize([wrong]))["outcomes"],{"unverified_crop":1})

    def test_spin_contacts(self):
        from melee_audit import spin_counts
        stream = [("[Champion] "+s).split() for s in
                  ("NEST spin_pre 3 true 25","SPIN miss 3 9 5 37 26","SPIN hit 3 2 1 44 27",
                   "NEST spin_pst_loop 3 true 30")]
        result = dict(spin_miss="1",spin_hit="1")
        self.assertEqual(spin_counts(stream,result), dict(hit=1,miss=1,near=1))
        for bad in (stream[1:],stream+[stream[1]],stream[:2],stream+stream,
                    [stream[0],stream[1],stream[2][:5]+["5","44","27"]]):
            with self.assertRaises(ValueError):
                spin_counts(bad,result)

    def test_nest_evidence(self):
        from melee_audit import check_nest
        result = dict(nest_bound="true",nest_kills="5")
        def event(s):
            return ("[Champion] NEST "+s).split()
        stream = [event("rod 9 44 8")]
        stream.extend(event(f"hatch 8 {k} 525") for k in range(5))
        stream.extend(map(event,["calls 8 1 5","bound 8 7 5 5","calls 8 6 5.1"]))
        stream.extend(event(f"pursuit {k} true false 13") for k in range(5))
        stream.extend(map(event,["guardian 8 7 true 5 80","lightning 9 90"]))
        for k in range(5):
            stream.extend(map(event,[f"spin_pre {k} true 83",f"spin_pst_loop {k} true 86",
                                     f"death {k} true 87",f"damage {k} true true spin_pst_loop 0 87"]))
        check_nest(stream,"7",result)
        for wrong in [stream[:-1], stream[:-4],stream + [stream[-2]],stream[:2]+stream[3:],
                      stream[:-1]+[event("damage 4 false true spin_pst_loop 0 87")]]:
            with self.assertRaises(ValueError):
                check_nest(wrong,"7",result)
        with self.assertRaises(ValueError):
            check_nest(stream,"6",result)

    def test_warg_mark_and_hounds(self):
        from melee_audit import audit
        hunts = list(evidence(LIVE/"hunt"))
        self.assertEqual(len({r["revision"] for _,r,_ in hunts}),1)
        self.assertCountEqual([r["settings"]["scene"] for _,r,_ in hunts],SCENES)
        spawned = killed = 0
        for _, row, log in hunts:
            cfg, x = row["settings"], row["result"]
            self.assertTrue(cfg["surfaceProof"] and cfg["hunt"])
            self.assertIn("minerhat",cfg["kit"])
            self.assertEqual((row["audit"],x["hunt_marked"],x["hunt_kills"]),("win","true","1"))
            self.assertEqual(x["surface_hits"],"31")
            self.assertTrue(x["dealt"].startswith("hambat:31/"))
            seen, own, pies = mechanics(row,log)
            self.assertTrue(0 < own <= seen and 0 <= pies <= 3)
            spawned += seen
            killed += own
            with self.assertRaisesRegex(ValueError,"matching Warg"):
                audit(row,log.replace("HUNT warg ", "HUNT warg 99",1))
        self.assertEqual((spawned,killed),(68,56))

    def test_winter_bearger(self):
        _, old, _ = next(evidence(LIVE/"coldbear"))
        self.assertIn("cold:121", old["result"]["lost_by"])
        runs = list(evidence(LIVE/"warmbear"))
        self.assertCountEqual([r["settings"]["scene"] for _,r,_ in runs],["night","dusk"])
        for _, row, block in runs:
            cfg, x = row["settings"], row["result"]
            self.assertEqual((cfg["fieldSeason"],x["season"],row["audit"]),("winter","winter","win"))
            self.assertEqual(cfg["food"]["firenettles_dried"],4)
            self.assertEqual(mechanics(row,block),(8,"16/16",0))
            self.assertLess(block.index("BEAR protected"),block.index("WARMING"))
            warm = [s for s in block.splitlines() if s.startswith("[Champion] WARMING ")]
            self.assertEqual(len(warm),3)
            self.assertTrue(all(s.split()[3]=="true" for s in warm))
            self.assertEqual(sum("native action completed" in s and "action=DUEL_TEMP " in s
                                 for s in block.splitlines()),3)
            self.assertNotIn("cold:",x["lost_by"])
            self.assertGreater(float(x["temp_min"]),0)

    def test_results_and_observations(self):
        self.assertEqual((LIVE/"field.md").read_text(), "\n".join(render())+"\n")
        totals = Counter()
        for key, name in (("bearger","bearger"), ("spiderqueen","brood"), ("moose","moose")):
            group = list(evidence(LIVE/name))
            self.assertEqual(len({r["revision"] for _, r, _ in group}), 1)
            self.assertCountEqual([r["settings"]["scene"] for _, r, _ in group],
                                  [s for s in SCENES if not incompatible(key,s)])
            for _, row, log in group:
                cfg, x = row["settings"], row["result"]
                self.assertEqual((cfg["boss"], cfg["surfaceProof"], row["audit"]),(key,True,"win"))
                self.assertEqual((x["surface_full"],x["surface_fatal"],x["surface_other"]),("true","true","0"))
                if cfg["scene"] == "mixed":
                    self.assertEqual((x["season"],x["phase_start"],x["phase_end"],x["precipitation"],x["guard_own"]),
                                     ("spring","dusk","day" if key=="bearger" else "night","true","true"))
                first, second, third = mechanics(row, log)
                if key == "moose":
                    self.assertEqual((second,third),(first,0))
                    self.assertEqual(log.count("action=DUEL_UNEQUIP"), first)
                    totals["honks"] += first
                if key == "spiderqueen":
                    self.assertEqual(sum(map(int, first.split("/"))),second)
                    totals.update(spiders=second, strikes=third)
                if key == "bearger" and x["season"] in ("winter","spring"):
                    self.assertEqual((first,third),(8,0))
                    self.assertEqual(second, f"{x['bear_yawns']}/{x['bear_yawns']}")
                    totals["yawns"] += int(x["bear_yawns"])
                    with self.assertRaises(ValueError):
                        mechanics(row, log.replace("BEAR protected","missing",1))
        self.assertEqual(totals, dict(honks=40,spiders=15,strikes=45,yawns=44))
