"""Only a first handover of the original spring save gets the lost meat."""
from collections import Counter
import unittest

import train


class SpringFridge(unittest.TestCase):
    def test_handover_scope(self):
        for world in train.SETS["homes"]:
            self.assertEqual(train.needs_spring_fridge(world, True, True, None), world == "spring")
        self.assertFalse(train.needs_spring_fridge("spring", True, False, None))
        self.assertFalse(train.needs_spring_fridge("spring", False, True, None))
        self.assertFalse(train.needs_spring_fridge("spring", True, True, {"portal": True}))

    def test_actual_stacks(self):
        src = train.DATA / "worlds/spring/Master/save/session/653470AC34EB4341/0000000193"
        if not src.exists():
            self.skipTest("imported save unavailable")
        data = src.read_bytes()
        lots = train.spring_meat(data)
        self.assertEqual(len(lots), 10)
        counts = Counter()
        for prefab, count, time in lots:
            counts[prefab] += count
            self.assertGreater(time, 0)
        self.assertEqual(counts, {"smallmeat_dried": 55, "meat_dried": 10, "plantmeat": 2,
                                  "meat": 10, "monstermeat": 42, "meatballs": 3, "perogies": 3})
        self.assertEqual([t for k, _, t in lots if k == "monstermeat"],
                         [2748.4812636418, 2682.7024833108, 2566.7227857012])
        with self.assertRaises(ValueError):
            train.spring_meat(data.replace(b'prefab="monstermeat"', b'prefab="lightbulb"'))


if __name__ == "__main__":
    unittest.main()
