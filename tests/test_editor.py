import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from modules.memory.editor import Editor, USER
from modules.memory.store import Memory
from modules.memory.packet import packet


class EditorTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.editor = Editor(self.root)
        self.addCleanup(self.editor.db.close)
        self.state = self.editor.apply(dict(op="read", legacy=["", "", "旧笔记"]))

    def send(self, op, **data):
        self.state = self.editor.apply(dict(op=op, rev=self.state["rev"], **data))
        return self.state.get("selected")

    def create(self, name):
        return self.send("create", name=name, note="记录", x=250, y=340)

    def test_partial_sync_retains_other_dialogs(self):
        def chat(cid):
            return dict(node="weight", id=cid, messages=[dict(role="user",content="计算")])
        self.send("read", chats=[chat("a")])
        self.send("read", chats=[chat("b")], partial=True)
        self.assertEqual(set(self.state['dialogs']), {"a","b"})
        self.send("read", chats=[chat("b")])
        self.assertEqual(set(self.state['dialogs']), {"b"})

    def test_quiz_replay_and_withdrawal(self):
        for _ in range(2):
            self.send("grade", id="weight", attempt="900", score=80)
        self.assertEqual(self.state["nodes"]["weight"]["status"],"needs_review")
        self.assertEqual(len(self.state["nodes"]["weight"]["history"]),1)
        self.send("withdrawGrade", id="weight", attempt="900")
        self.assertEqual(self.state["nodes"]["weight"]["status"],"unseen")
        self.send("grade", id="weight", attempt="901", score=100)
        self.assertEqual(self.state["nodes"]["weight"]["status"],"learning")

    def test_coverage_verified_without_writing_fake_mastery(self):
        for i,kind in enumerate(("explain","apply")):
            self.editor.mem.record(USER, "pow", f"exercise-{i}", kind)
        self.send("read")
        self.assertEqual(self.state["nodes"]["mul"]["coveredBy"],"pow")
        self.assertEqual(self.state["nodes"]["mul"]["status"],"unseen")
        self.send("review",id="mul")
        self.assertNotIn("coveredBy",self.state["nodes"]["mul"])
        self.send("review",id="mul")
        self.send("grade",id="pow",score=80,attempt="321")
        self.assertNotIn("coveredBy",self.state["nodes"]["mul"])

    def test_migrate_keeps_manual_changes_and_deleted_topics(self):
        self.send("read", grade="一年级", seeds={"一年级":{"数学与建模":["原始A","原始B"]}})
        def key(name):
            return next(k for k,n in self.state["nodes"].items() if n["name"]==name)
        keep = key("原始A")
        self.send("edit", id=keep,name="我的课程",note="我的笔记")
        self.send("review", id=keep)
        self.send("delete", id=key("原始B"))
        old = json.loads(self.editor.db.execute("SELECT body FROM desktop_graph").fetchone()[0])
        old["curriculumVersion"] = 2
        with self.editor.db:
            self.editor.db.execute("UPDATE desktop_graph SET body=?", (json.dumps(old),))
        req = {"grade":"一年级","seeds":{"一年级":{"数学与建模":[
            {"name":"原始A","legacy":True},{"name":"原始B","legacy":True},{"name":"新课程"}]}}}
        self.send("read", **req)
        self.assertEqual(self.state["nodes"][keep]["note"],"我的笔记")
        self.assertTrue(self.state["nodes"][keep]["review"])
        self.assertEqual(key("我的课程"),keep)
        self.assertTrue(key("新课程"))
        self.assertNotIn("原始B",[n["name"] for n in self.state["nodes"].values()])
        rev=self.state["rev"]
        self.send("read", **req)
        self.assertEqual(self.state["rev"],rev)

    def test_restart_and_external(self):
        self.send("edit", id="weight", name="按比例融合", note="位置实验")
        path = self.root / "Knowledge/weight.md"
        self.assertEqual(path.read_text(encoding="utf8"), "位置实验")
        path.write_text("实测记录", encoding="utf8")
        with self.assertRaises(ValueError):
            self.send("edit", id="weight", name="覆盖", note="旧版本")
        self.send("read")
        m = Memory(str(self.root / "memory.db"))
        self.addCleanup(m.db.close)
        self.assertEqual(m.search(USER, "加权平均")[0]["canonical_name"], "按比例融合")
        self.assertIn("实测记录", packet(m, USER, "weight"))
        self.assertEqual(m.state(USER, "weight")["status"], "unseen")
        path.rename(self.root/"moved.md")
        self.send("read")
        self.assertEqual(self.state["missing"], "weight")
        self.send("restoreFile", id="weight")
        self.assertEqual(path.read_text(encoding="utf8"), "实测记录")
        moved = self.root/"external.md"
        path.rename(moved)
        moved.write_text("改后的实验",encoding="utf8")
        self.send("read")
        self.send("restoreFile",id="weight",path=str(moved))
        preview = self.editor.apply(dict(op="preview",rev=self.state["rev"],id="weight"))
        self.assertEqual(preview["references"][0][2],"改后的实验")
        self.assertTrue(moved.exists())

    def test_merge_undo(self):
        m = self.editor.mem
        key = self.create("融合基础")
        m.record(USER, "weight", "proof", "explain")
        m.record(USER, "weight", "second", "apply")
        self.send("merge",id="weight",target=key)
        self.assertEqual(self.state["tasks"][2],key)
        self.assertEqual(m.search(USER,"加权平均")[0]["status"],"verified")
        self.assertIn("旧笔记",packet(m,USER,key))
        self.assertEqual(m.boundary(USER,"combine")["anchors"][0]["id"],key)
        self.send("undo")
        self.assertEqual(m.state(USER,"weight")["status"],"verified")
        self.assertEqual(m.history(USER,key),[])
        self.assertEqual(self.state["tasks"][2],"weight")

    def test_edges(self):
        key=self.create("旋转")
        self.send("link",id=key,target="predict",type="requires",reason="坐标变换")
        with self.assertRaises(ValueError):
            self.send("link",id="predict",target=key,type="requires",reason="循环")
        self.send("read")
        self.assertIn(key,[s["id"] for s in self.editor.mem.boundary(USER,"predict")["gaps"]])
        self.send("fold",id="predict")
        self.send("move",id=key,x=174,y=222)
        self.send("unlink",id=key,target="predict")
        self.assertEqual(self.state["nodes"][key]["x"],174)
        self.assertFalse(any(e["from"]==key for e in self.state["edges"]))
        self.send("delete",id="predict")
        self.assertNotIn("predict",self.editor.mem.cards)
        self.assertIsNone(self.state["tasks"][1])
        self.send("undo")
        self.assertIn("predict",self.editor.mem.cards)

    def test_reject_stale_and_duplicate(self):
        rev = self.state["rev"]
        with self.assertRaises(ValueError):
            self.create("加权平均")
        self.send("move",id="motion",x=327,y=381)
        with self.assertRaises(ValueError):
            self.editor.apply(dict(op="delete",rev=rev,id="motion"))

    def test_interrupted_projection(self):
        with patch("modules.memory.editor.os.replace",side_effect=OSError("busy")):
            with self.assertRaises(OSError):
                self.send("edit", id="weight",name="测量加权",note="恢复")
        self.send("read")
        self.assertEqual((self.root/"Knowledge/weight.md").read_text(encoding="utf8"),"恢复")
        self.assertEqual(json.loads((self.root/"Graph/nodes.json").read_text(encoding="utf8"))["weight"]["name"],"测量加权")
