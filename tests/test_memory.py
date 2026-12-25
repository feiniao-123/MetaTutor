import tempfile
import unittest
from pathlib import Path
from modules.memory.store import Memory, DAY


class MemoryTests(unittest.TestCase):
    def setUp(self):
        self.now = 0
        self.m = Memory(clock=lambda: self.now)
        self.addCleanup(self.m.db.close)

    def verify(self, key):
        self.m.record("a", key, "1", "apply")
        self.m.record("a", key, "2", "explain")

    def test_routes(self):
        for key in ("bayes", "weight", "predict"):
            self.verify(key)
            self.assertEqual(self.m.context("a", "kf")["anchors"][0]["id"], key)
            self.m.record("a", key, "3", "fail")
            self.assertFalse(self.m.context("a", "kf")["anchors"])

    def test_no_inheritance(self):
        self.verify("pow")
        self.assertEqual(self.m.state("a", "mul")["status"], "unseen")

    def test_diagnose(self):
        self.m.record("a", "mul", "0", "claim")
        self.assertEqual(self.m.context("a", "pow")["gaps"][0]["status"], "uncertain")
        self.m.record("a", "mul", "x", "fail")
        self.assertEqual(self.m.context("a", "pow")["gaps"][0]["id"], "mul")
        self.verify("mul")
        self.assertEqual(self.m.context("a", "pow")["anchors"][0]["id"], "mul")

    def test_expiry(self):
        self.verify("mul")
        self.now = 7 * DAY
        self.assertEqual(self.m.state("a", "mul")["status"], "needs_review")
        self.m.record("a", "mul", "3", "apply")
        self.assertEqual(self.m.state("a", "mul")["status"], "practiced")

    def test_replay(self):
        for _ in range(2):
            self.m.record("a", "mul", "x", "apply")
        with self.assertRaises(ValueError):
            self.m.record("a", "mul", "x", "explain")
        self.assertEqual(self.m.state("a", "mul")["status"], "practiced")

    def test_correction(self):
        self.verify("weight")
        self.m.record("a", "weight", "3", "dispute")
        self.m.record("a", "weight", "4", "seen")
        self.assertEqual(self.m.search("a", "加权")[0]["status"], "uncertain")

    def test_persistence(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "test.db"
            m = Memory(path)
            m.record("a", "kf", "x", "seen")
            m.db.close()
            m = Memory(path)
            try:
                m.forget("b", "kf")
                self.assertEqual(m.state("a", "kf")["status"], "exposed")
                m.forget("a", "kf")
                self.assertEqual(m.state("a", "kf")["status"], "unseen")
            finally:
                m.db.close()

    def test_path(self):
        self.verify("bayes")
        self.verify("weight")
        self.m.save("a", "path", "kf/bayes", "先更新判断", "反馈1")
        self.assertEqual(self.m.context("a", "kf")["anchors"][0]["id"], "bayes")
        self.m.record("a", "bayes", "3", "fail")
        self.assertIsNone(self.m.context("a", "kf")["path"])
        self.m.forget("a", "bayes")
        self.assertFalse(self.m.notes("a", "path"))

    def test_notes(self):
        for kind in ("material", "preference", "journal", "interaction"):
            self.m.save("a", kind, "1", "旧", "s1")
            self.m.save("a", kind, "1", "新", "s2")
            self.assertFalse(self.m.notes("b", kind))
            self.assertEqual(self.m.notes("a", kind, "新")[0]["source"], "s2")
            self.m.remove("a", kind, "1")
            self.assertFalse(self.m.notes("a", kind))

    def test_required(self):
        self.verify("weight")
        ctx = self.m.context("a", "combine")
        self.assertEqual([x["id"] for x in ctx["gaps"]], ["predict"])
        self.assertEqual(ctx["anchors"][0]["evidence_ids"], ["1", "2"])
