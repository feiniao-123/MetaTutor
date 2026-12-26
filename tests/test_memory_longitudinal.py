import json
import tempfile
import unittest
from pathlib import Path

from modules.memory.extract import suggest
from modules.memory.packet import packet
from modules.memory.store import Memory, DAY


class LongitudinalTests(unittest.TestCase):
    def setUp(self):
        self.now = 0
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = Path(folder.name)/"learning.sqlite"
        self.reopen()

    def reopen(self):
        if hasattr(self, "m"):
            self.m.db.close()
        self.m = Memory(self.path, clock=lambda: self.now)
        self.addCleanup(self.m.db.close)

    def test_conflict_rolls_back_all_skills(self):
        self.m.record("u", "kf", "t", "claim")
        with self.assertRaises(ValueError):
            self.m.observe("u", "t", "我不会乘法和卡尔曼滤波")
        self.reopen()
        self.assertEqual(self.m.history("u", "mul"), [])
        self.assertEqual(self.m.state("u", "kf")["status"], "uncertain")

    def test_retracted_notes_do_not_resurface(self):
        for user in ("u", "v"):
            self.m.record(user, "weight", "s", "apply")
            self.m.save(user, "journal", "a", "加权平均答对了", "s")
        self.m.withdraw("u", "weight", "s", "误判")
        for phase in range(2):
            self.reopen()
            self.assertNotIn("答对了", packet(self.m, "u", "weight", "加权平均"))
            self.assertIn("答对了", packet(self.m, "v", "weight", "加权平均"))
            self.assertEqual(len(self.m.notes("u", "journal")), 1)
            self.m.forget("u", "weight")
        self.m.save("u", "journal", "a", "加权平均新笔记", "s2")
        self.assertIn("新笔记", packet(self.m, "u", "weight", "加权平均"))

    def test_withdrawn_path(self):
        self.m.record("u", "weight", "a", "explain")
        self.m.record("u", "weight", "b", "apply")
        self.m.record("u", "kf", "p", "seen")
        self.m.save("u", "path", "kf/weight", "读数比例", "p")
        self.assertIsNotNone(self.m.boundary("u", "kf")["path"])
        self.m.withdraw("u", "kf", "p", "来源错误")
        for fn in (self.m.context, self.m.boundary):
            self.assertIsNone(fn("u", "kf")["path"])

    def test_self_report_is_not_grade(self):
        catalog = {"weight": "加权平均", "kf": "卡尔曼滤波"}
        hits = suggest("我搞懂了加权平均，但卡尔曼滤波没听懂。", catalog, lambda _: "[]")
        self.assertEqual({h["skill"] for h in hits}, set(catalog))
        self.m.record_many("u", "turn", {h["skill"]: "seen" for h in hits})
        self.assertEqual(self.m.boundary("u", "kf")["anchors"], [])

    def test_180_days_with_restarts_and_retries(self):
        # Independent schedule: two passes every five days, then no check for 60 days.
        for day in range(180):
            self.now = day*DAY
            if day % 13 == 0:
                self.reopen()
            if day < 120 and day % 5 == 0:
                for kind in ("explain", "apply"):
                    for _ in range(2):
                        self.m.record_many("u", f"{day}-{kind}", {"weight":kind, "predict":kind})
            self.m.observe("u", f"chat-{day}", "复习加权平均和位置预测")
            self.m.observe("v", f"chat-{day}", "复习加权平均和位置预测")
            for user in ("u", "v"):
                expected = {"weight","predict"} if user == "u" and day < 171 else set()
                ctx = json.loads(packet(self.m, user, "combine"))
                self.assertEqual({row[0] for row in ctx["anchors"]}, expected, day)
                self.assertEqual(ctx["missing"], 2-len(expected))
        self.assertEqual(len(self.m.history("u","weight")), 228)

    def test_route_explains_only_selected_branch(self):
        self.m.extend([{"id":"alternative", "name":"任选其一",
                        "requires":[["combine"], ["pow"]]}])
        self.m.record("u", "mul", "a", "apply")
        self.m.record("u", "mul", "b", "explain")
        ctx = self.m.boundary("u", "alternative", explain=True)
        self.assertEqual([r["skill"] for r in ctx["route"]], ["pow","alternative"])
        self.assertEqual(ctx["route"][0]["requires"], ["mul"])
        self.assertEqual(ctx["anchors"][0]["id"], "mul")
        self.assertNotIn("route", self.m.boundary("u", "alternative"))

    def test_single_time_for_entire_query(self):
        for kind in ("apply","explain"):
            self.m.record_many("u",kind,{"weight":kind,"predict":kind})
        times = iter([7*DAY-1, 7*DAY])
        self.m.clock = lambda: next(times)
        self.assertEqual(len(self.m.boundary("u","combine")["anchors"]), 2)
        self.assertEqual(len(self.m.boundary("u","combine")["anchors"]), 0)

    def test_same_response_comparison(self):
        from modules.memory.paired_eval import compare
        calls = []
        def empty(messages):
            calls.append(messages)
            return "[]"
        self.assertEqual(compare("我上周看过卡尔曼滤波的介绍。", empty), (set(), {"kf"}))
        self.assertEqual(len(calls), 1)
        self.assertEqual(compare("我同学说，我学会了乘法。", empty), (set(), set()))

    def test_compaction_matches_full_replay(self):
        import random
        from modules.memory.evidence import replay
        rng = random.Random(184)
        memory = Memory(clock=lambda: self.now)
        self.addCleanup(memory.db.close)
        kinds = ["apply","explain","fail","dispute","claim","study"] + ["seen"]*20
        for n in range(500):
            self.now += rng.choice([0, 20, DAY, 8*DAY])
            user = rng.choice(["a","b"])
            memory.record(user,"mul",str(n),rng.choice(kinds))
            rows = memory.history(user,"mul")
            if n % 4 == 0:
                memory.withdraw(user,"mul",rng.choice(rows)["source"],"wrong")
                rows = memory.history(user,"mul")
            expected = replay([r for r in rows if r["withdrawn_at"] is None], self.now)
            actual = memory.state(user,"mul")
            self.assertEqual(expected, {k:actual[k] for k in expected}, n)
