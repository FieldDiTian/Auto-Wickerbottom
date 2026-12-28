import unittest

from death_scenarios import selected, verdict


class DeathReplay(unittest.TestCase):
    def test_restore_slots_are_independent_of_world_count(self):
        from types import SimpleNamespace
        from train import restore_slots
        opts = SimpleNamespace(parallel=9)
        self.assertEqual(restore_slots(opts), 1)
        opts.parallel_loads = 2
        self.assertEqual(restore_slots(opts), 2)
        opts.parallel = 1
        self.assertEqual(restore_slots(opts), 1)

    def test_first_dusk_requires_both_original_shards(self):
        import hashlib
        from pathlib import Path
        from tempfile import TemporaryDirectory
        from unittest.mock import patch
        import train
        from death_scenarios import handover_matches
        base = "love-lxx-day257"
        code = dict(existing_home=True)
        gen = train.WORLDS[base]["shards"]["Master"]["generation"]
        with TemporaryDirectory() as td, patch.object(train, "DATA", Path(td)), patch.object(train, "check_baseline"):
            pinned = {}
            for shard, spec in train.WORLDS[base]["shards"].items():
                p = Path(td) / "worlds" / base / shard / "save/session" / spec["session"] / gen
                p.parent.mkdir(parents=True)
                p.write_bytes(shard.encode())
                p.with_suffix(".meta").write_bytes(b'dusk')
                pinned[shard] = hashlib.sha256(shard.encode() + b'dusk').hexdigest()
            self.assertTrue(handover_matches(base, code, gen, pinned))
            self.assertFalse(handover_matches(base, {}, gen, pinned))
            self.assertFalse(handover_matches(base, code, "0000000360", pinned))
            self.assertFalse(handover_matches(base, code, gen, dict(pinned, Caves="changed")))
            self.assertFalse(handover_matches(base, code, gen, dict(pinned, Master="changed")))

    def test_only_original_import_can_require_resident_setup(self):
        import train
        base = "winter"
        replay = dict(generation=train.WORLDS[base]["shards"]["Master"]["generation"], existing_home=True)
        self.assertTrue(train.original_handover(base, replay))
        self.assertFalse(train.original_handover(base, dict(replay, generation="0000000282")))
        self.assertFalse(train.original_handover(base, dict(replay, existing_home=False)))
        self.assertFalse(train.original_handover(base, None))
        self.assertFalse(train.needs_spring_fridge("spring", True, True, replay))


    def test_retired_base_is_history_only(self):
        bank = {"old": dict(case="run/summer"), "active": dict(case="run/winter")}
        self.assertEqual(list(selected(bank, None, False)), ["active"])
        self.assertFalse(selected(bank, "old", True))

    def test_pinned_replays_skip_only_portal_starts(self):
        bank = {"first": dict(portal=True), "home": {}, "cold": dict(portal=False)}
        self.assertEqual(selected(bank, None, False), bank)
        self.assertEqual(set(selected(bank, None, True)), {"home", "cold"})
        self.assertFalse(selected(bank, "first", True))
        self.assertEqual(selected(bank, "home", True), {"home": {}})

    def setUp(self):
        self.case = dict(start=13, until=15, avoid="starving")
        self.rows = [dict(shard="Master", resident=True, day=13+i//96, hp=110,
                          prefab="wickerbottom", sim=5*i, totals=dict(starving=0))
                     for i in range(193)]
        self.report = dict(errors=[], deaths=[], native_deaths=[])

    def test_raid_requires_a_confirmed_pull_post_kill_and_intact_home(self):
        case = dict(self.case, defense=True)
        for row in self.rows:
            row["home"] = dict(settled=True, losses=0)
        run = lambda: verdict(case, self.rows, self.report)
        self.assertFalse(run())
        self.rows[-1]["defense"] = dict(targeted=1, atPost=2, killed=3)
        self.assertTrue(run())
        self.rows[1]["home"]["losses"] = 1
        self.assertFalse(run())
        self.rows[1]["home"]["losses"] = 0
        for record in [dict(targeted=1, killed=3), dict(targeted=2, atPost=1, killed=3),
                       dict(targeted=1, atPost=2)]:
            self.rows[-1]["defense"] = record
            self.assertFalse(run())

    def test_an_intact_home_is_required_of_a_home_case(self):
        case = dict(self.case, avoid="home")
        run = lambda: verdict(case, self.rows, self.report)
        self.assertFalse(run())
        for row in self.rows:
            row["home"] = dict(harm=[])
        self.assertTrue(run())
        self.rows[-1]["home"] = dict(harm=[dict(sim=900, guid=1, name="treasurechest", cause="fire")])
        self.assertFalse(run())

    def test_cave_damage_cannot_be_hidden_by_surface_samples(self):
        injured = dict(self.rows[1], shard="Caves", totals=dict(starving=1))
        self.assertFalse(verdict(self.case, self.rows + [injured], self.report))

    def test_short_insanity_requires_recovery_and_confirmed_kills(self):
        case = dict(self.case, avoid="insane")
        def run(**changes):
            end = dict(longest=599, current=0, zero=False, fights=1, kills=1)
            end.update(changes)
            start = dict(longest=0, current=0, zero=False, fights=0, kills=0)
            rows = [dict(r, frame=.033333333333333, sanity=80, totals=dict(insane=0), mind=start) for r in self.rows]
            rows[-1].update(totals=dict(insane=2*599), mind=end)
            return verdict(case, rows, self.report)
        self.assertTrue(run())
        self.assertTrue(run(fights=0, kills=0))
        for fail in (dict(longest=600), dict(zero=True), dict(current=1), dict(kills=0)):
            self.assertFalse(run(**fail))
        self.assertFalse(verdict(case, [dict(r, totals=dict(insane=1)) for r in self.rows], self.report))

    def test_dawn_required(self):
        self.assertTrue(verdict(self.case, self.rows, self.report))
        self.assertFalse(verdict(self.case, self.rows[:-1], self.report))
        self.assertFalse(verdict(self.case, self.rows[:7]+self.rows[8:], self.report))

    def test_native_death_and_exposure(self):
        self.assertFalse(verdict(self.case, self.rows, dict(self.report, native_deaths=[{}])))
        for field in (dict(totals={}), dict(totals=dict(starving=1)), dict(ghost=True),
                      dict(invincible=True), dict(clients=1)):
            self.assertFalse(verdict(self.case, [dict(self.rows[0], **field)]+self.rows[1:], self.report))

    def test_first_night_limits_continuous_darkness_and_requires_a_living_resident(self):
        case = dict(start=1, until=2, avoid="dark")
        rows = [dict(r, day=1+i//96, guid=12, shardDark=0, shardDarkDamage=0, totals=dict(dark=0))
                for i,r in enumerate(self.rows[:97])]
        self.assertTrue(verdict(case,rows,self.report))
        for frames,passed in [(1, True), (150, True), (151, False)]:
            last = dict(rows[-1], shardDark=frames/30, totals=dict(dark=frames))
            self.assertEqual(verdict(case,rows[:-1]+[last],self.report), passed)
        for field in (dict(shardDarkDamage=1), dict(shardDark=-1), dict(shardDarkDamage=None)):
            self.assertFalse(verdict(case,rows[:-1]+[dict(rows[-1],**field)],self.report))
        rows[-1]["guid"] = 13
        self.assertFalse(verdict(case,rows,self.report))
        rows[-1].update(guid=12, totals=dict(dark=1))
        self.assertFalse(verdict(case,rows,self.report))
