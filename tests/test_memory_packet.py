import json
import unittest

from modules.memory.benchmark import COURSE
from modules.memory.budget_benchmark import pair_fits
from modules.memory.packet import packet
from modules.memory.store import Memory


class PacketCoverage(unittest.TestCase):
    def setUp(self):
        self.m = Memory()
        self.addCleanup(self.m.db.close)
        self.m.extend(COURSE)

    def verify(self, key, prefix=""):
        for kind in ("apply", "explain"):
            self.m.record("u", key, prefix + kind, kind)

    def check_sweep(self, target):
        raw = packet(self.m, "u", target, budget=5000)
        full = json.loads(raw)
        feasible = 0
        for budget in range(150, len(raw)+2):
            encoded = packet(self.m, "u", target, budget=budget)
            row = json.loads(encoded)
            self.assertLessEqual(len(encoded), budget)
            self.assertEqual(row["missing"], full["missing"])
            self.assertEqual(row["target"], full["target"])
            for group in ("anchors", "gaps", "references"):
                for item in row[group]:
                    self.assertIn(item, full[group])
            self.assertEqual(row["omitted"], row != dict(full, omitted=row["omitted"]))
            if full["gaps"] and pair_fits(full, budget):
                feasible += 1
                self.assertEqual(row["gaps"][0], full["gaps"][0])
                self.assertTrue(row["anchors"], budget)
        return feasible

    def test_entire_budget_range(self):
        self.verify("weight")
        self.assertGreater(self.check_sweep("track"), 0)
        self.check_sweep("combine")
        self.check_sweep("kf")
        self.check_sweep("pow")

    def test_skip_oversize_evidence_without_truncating(self):
        self.verify("weight", '长来源"\\'*40)
        self.verify("predict")
        self.m.extend([{"id": "mix", "name":"位置与读数", "requires":[["weight","predict","mul"]]}])
        self.assertGreater(self.check_sweep("mix"), 0)
        ctx = json.loads(packet(self.m, "u", "mix", budget=240))
        self.assertEqual([a[0] for a in ctx["anchors"]], ["predict"])

    def test_no_revival(self):
        self.verify("weight")
        self.m.save("u","journal","ref","读数练习", "apply")
        self.m.withdraw("u","weight","apply","错题")
        for budget in (160,220,330,800):
            ctx = json.loads(packet(self.m,"u","track","读数",budget))
            self.assertEqual(ctx["anchors"], [])
            self.assertEqual(ctx["references"], [])
            self.assertEqual(ctx["missing"], 4)
