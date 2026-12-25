import json
import tempfile
import unittest
from pathlib import Path

from modules.memory.benchmark import COURSE, CASES, evaluate
from modules.memory.packet import packet
from modules.memory.store import Memory, DAY


class ExtendedTests(unittest.TestCase):
    def setUp(self):
        self.now = 0
        self.m = Memory(clock=lambda: self.now)
        self.addCleanup(self.m.db.close)

    def passed(self, key, suffix=""):
        for kind in ("explain", "apply"):
            self.m.record("u", key, kind+suffix, kind)

    def test_replay_after_withdrawal(self):
        self.passed("weight")
        self.m.record("u", "weight", "bad", "fail")
        with self.assertRaises(KeyError):
            self.m.withdraw("other", "weight", "bad", "错判")
        state = self.m.withdraw("u", "weight", "bad", "判卷错误")
        self.assertEqual(state["status"], "verified")
        self.assertEqual(self.m.history("u", "weight")[-1]["reason"], "判卷错误")
        self.m.forget("u", "weight")
        self.assertEqual(self.m.db.execute("SELECT count(*) FROM withdrawn").fetchone()[0], 0)

    def test_delayed_recall(self):
        self.passed("weight")
        self.passed("weight", "2")
        self.assertEqual(self.m.state("u", "weight")["next_review_at"], 7*DAY)
        self.now += DAY
        self.passed("weight", "3")
        self.assertEqual(self.m.state("u", "weight")["next_review_at"], 15*DAY)
        self.now += 15*DAY
        self.assertEqual(self.m.state("u", "weight")["status"], "needs_review")

    def test_literal_only(self):
        hits = self.m.observe("u", "turn1", "我不会加权平均，能解释 Kalman Filter 吗？")
        self.assertEqual({r["skill"] for r in hits}, {"weight", "kf"})
        self.assertFalse(self.m.boundary("u", "kf")["anchors"])
        self.assertEqual(self.m.search("u", "Kalman")[0]["id"], "kf")

    def test_graph_rollback(self):
        for rows in [
            [{"id":"a","name":"甲","requires":[["b"]]}, {"id":"b","name":"乙","requires":[["a"]]}],
            [{"id":"a","name":"甲","aliases":["卡尔曼滤波"]}],
            [{"id":"a","name":"甲","requires":[["missing"]]}],
        ]:
            with self.assertRaises(ValueError):
                self.m.extend(rows)
            self.assertNotIn("a", self.m.cards)
        self.m.extend(COURSE)

    def test_catalog_reload(self):
        with tempfile.TemporaryDirectory() as folder:
            p = Path(folder)/"m.db"
            m = Memory(p)
            m.extend(COURSE)
            m.db.close()
            m = Memory(p)
            try:
                self.assertIn("track", m.cards)
            finally:
                m.db.close()

    def test_alternatives(self):
        self.m.extend([{"id":"new","name":"测试","requires":[["combine"],["bayes"]]}])
        self.passed("bayes")
        self.assertEqual(self.m.boundary("u", "new")["anchors"][0]["id"], "bayes")

    def test_budget(self):
        self.m.extend(COURSE)
        self.passed("weight")
        self.m.save("u", "journal", "j", "独立完成", "apply")
        self.m.save("u", "interaction", "i", "小车隐私", "x")
        self.m.save("b", "journal", "j", "小车隐私", "apply")
        self.m.save("u", "material", "a", "小车"*500, "doc")
        for budget in range(150, 600, 25):
            result = packet(self.m, "u", "track", "小车", budget)
            self.assertLessEqual(len(result), budget)
            self.assertNotIn("隐私", result)
            self.assertEqual(json.loads(result)["missing"], 3)
        self.assertIn("独立完成", result)
        with self.assertRaises(ValueError):
            packet(self.m, "u", "track", budget=2)

    def test_scenarios(self):
        self.assertEqual(evaluate()["boundary"][3], len(CASES))

    def test_model_cannot_grade_or_invent_sources(self):
        from modules.memory.extract import suggest
        result = suggest("不会合并两个估计", {"weight": "加权平均"}, lambda _: json.dumps([
            {"skill": "weight", "quote": "合并两个估计"},
            {"skill": "weight", "quote": "虚构"},
            {"skill": "weight", "quote": "不会", "kind": "apply"},
            {"skill": "fake", "quote": "不会"},
        ]))
        self.assertEqual(result, [{"skill": "weight", "quote": "合并两个估计", "offset": 2}])
        self.assertEqual(self.m.history("u", "weight"), [])

    def test_remote_disabled(self):
        from unittest.mock import patch
        from modules.memory.extract import suggest
        with patch.dict("os.environ", {"METATUTOR_ALLOW_REMOTE": "0"}):
            with self.assertRaises(RuntimeError):
                suggest("测试", {"x": "示例"})

    def test_responses_format(self):
        from modules.memory.extract import response_text
        payload = {"status":"completed", "output":[{"type":"reasoning"},
            {"type":"message", "role":"assistant", "content":[
                {"type":"output_text","text":"["},{"type":"output_text","text":"]"}]}]}
        self.assertEqual(response_text(payload), "[]")
        with self.assertRaises(RuntimeError):
            response_text(dict(payload, status="incomplete"))
        with self.assertRaises(RuntimeError):
            response_text({"output":[]})

    def test_negative_recall(self):
        from modules.memory.extract import suggest
        catalog = {"mul":"乘法", "kf":"卡尔曼滤波"}
        text = "我不会乘法，但卡尔曼滤波没听懂。"
        hits = suggest(text, catalog, lambda _: "[]")
        self.assertEqual({h["skill"] for h in hits}, set(catalog))
        for h in hits:
            self.assertTrue(text[h["offset"]:].startswith(h["quote"]))
        self.assertFalse(suggest("同桌说，我不会乘法。", catalog, lambda _: "[]"))
