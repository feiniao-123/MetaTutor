"""Local, single-owner graph editor. SQLite is canonical, Markdown is editable."""
from modules.memory.learning import sync, approve, project_coverage
import copy
import json
import math
import os
from pathlib import Path
import time
import uuid

from modules.memory.graph import desktop_catalog, norm
from modules.memory.store import Memory
from modules.memory.packet import packet


USER = "local"
TASKS = ["motion", "predict", "weight", "combine", "kf"]


def encode(obj):
    return json.dumps(obj, ensure_ascii=False, allow_nan=False)


def initial(memory, legacy):
    positions = {
        "motion": (110, 95), "predict": (343, 95), "weight": (110, 263),
        "combine": (343, 263), "kf": (575, 263), "bayes": (575, 95),
        "mul": (110, 431), "pow": (343, 431),
    }
    nodes = {}
    for key, (x, y) in positions.items():
        aliases = [*memory.aliases.get(key, [])]
        if key == "motion":
            name = "位置与速度"
        else:
            name = aliases.pop(0)
            aliases.append(memory.cards[key][0])
        nodes[key] = dict(name=name, aliases=aliases, x=x, y=y, note="", folded=False)
    for key, body in zip(TASKS, legacy):
        nodes[key]["note"] = body
    edges = []
    for target, (_, groups) in memory.cards.items():
        for parent in (groups[0] if groups else []):
            edges.append(dict(to=target, **{"from": parent}, type="requires", reason="前置知识"))
    for parent in memory.bridges["kf"]:
        edges.append(dict(to="kf", **{"from": parent}, type="bridge", reason="可选讲解起点"))
    edges.extend([{"from":"motion","to":"predict","type":"requires","reason":"由速度推算位移"},
                  {"from":"combine","to":"kf","type":"bridge","reason":"从一次修正理解连续更新"}])
    return dict(nodes=nodes, edges=edges, tasks=list(TASKS))


def add_alias(node, name):
    if norm(name) not in {norm(s) for s in [node["name"], *node["aliases"]]}:
        node["aliases"].append(name)


def position(node, request):
    for axis, limit in (("x", 3880), ("y", 2920)):
        value = float(request[axis])
        if not math.isfinite(value):
            raise ValueError("无效坐标")
        node[axis] = min(limit, max(95 if axis == "x" else 48, value))


def edit(graph, req):
    nodes, edges = graph["nodes"], graph["edges"]
    op = req["op"]
    key = req.get("id")
    if op == "create":
        key = "n" + uuid.uuid4().hex
        nodes[key] = dict(name="", aliases=[], note="", folded=False)
        if req.get("kind") == "space":
            nodes[key]["kind"] = "space"
        elif graph.get("spatial"):
            parent = req.get("space")
            if nodes.get(parent, {}).get("kind") != "space":
                raise ValueError("请选择所属空间")
            nodes[key]["space"] = parent
    node = nodes[key]
    if op in ("create", "edit"):
        name = req["name"].strip()
        if not name or len(name) > 80 or "\n" in name:
            raise ValueError("名称需为 1 至 80 字的单行文本")
        old = node["name"]
        node.update(name=name, note=req["note"])
        if old:
            add_alias(node, old)
        if "spaceRole" in req:
            role = req["spaceRole"]
            if node.get("kind") != "space" or role not in ("subject", "project"):
                raise ValueError("请选择学科或项目空间")
            sources = req.get("subjects", [])
            if not isinstance(sources, list) or (sources and role != "project"):
                raise ValueError("请重新选择关联学科")
            for source in sources:
                parent = nodes.get(source, {})
                if (source == key or parent.get("kind") != "space"
                        or parent.get("spaceRole") == "project"):
                    raise ValueError("请选择其他基础学科空间")
            node["spaceRole"] = role
            edges[:] = [e for e in edges if not (e.get("projectLink") and
                        (e["to"] == key or (role == "project" and e["from"] == key)))]
            linked = {e["from"] for e in edges if e["to"] == key}
            for source in dict.fromkeys(sources):
                if source not in linked:
                    edges.append({"from":source, "to":key, "type":"bridge",
                                  "reason":"项目基础学科", "projectLink":True})
    if op in ("move", "create"):
        position(node, req)
    elif op == "fold":
        node["folded"] = not node["folded"]
    elif op == "compact":
        if node.get("kind") == "space":
            raise ValueError("请选择具体知识点")
        node["compact"] = not node.get("compact", False)
    elif op == "review":
        if node.get("kind") == "space":
            raise ValueError("请在具体知识点上标记补习")
        if node.get("review"):
            del node["review"]
        else:
            node["review"] = True
    elif op == "bind":
        i = req["index"]
        if not 0 <= i < len(graph["tasks"]) or graph["tasks"][i] is not None:
            raise ValueError("任务已关联，请先刷新")
        graph["tasks"][i] = key
    elif op in ("link", "unlink"):
        target = req["target"]
        if target == key or target not in nodes:
            raise ValueError("请选择另一个节点")
        edges[:] = [e for e in edges if (e["from"], e["to"]) != (key, target)]
        if op == "link":
            if req["type"] not in ("requires", "bridge") or not req["reason"].strip():
                raise ValueError("请选择关系并填写关联说明")
            edges.append({"from":key,"to":target,"type":req["type"],"reason":req["reason"].strip()})
            nodes[target]["folded"] = False
    elif op in ("delete", "merge"):
        target = req["target"] if op == "merge" else None
        children = [n for n in nodes.values() if n.get("space") == key]
        if children and target is None:
            raise ValueError("空间内还有节点，请先转移或合并空间")
        if target in nodes and (nodes[target].get("kind") == "space") != (node.get("kind") == "space"):
            raise ValueError("仅能合并同类型节点")
        for child in children:
            child["space"] = target
        for keys in graph.get("dialogs", {}).values():
            keys[:] = list(dict.fromkeys(target if k == key else k for k in keys if k != key or target))
        if op == "merge" and not target:
            raise ValueError("合并目标无效")
        if target is not None:
            if target == key or target not in nodes:
                raise ValueError("合并目标无效")
            other = nodes[target]
            for alias in [node["name"], key, *node["aliases"]]:
                add_alias(other, alias)
            if node["note"]:
                other["note"] = (other["note"] + "\n\n## " + node["name"] + "\n" + node["note"]).lstrip()
        del nodes[key]
        graph["tasks"] = [target if v == key else v for v in graph["tasks"]]
        unique = {}
        for e in edges:
            a, b = [target if e[k] == key else e[k] for k in ("from", "to")]
            if not a or not b or a == b:
                continue
            if (a,b) in unique:
                kept = unique[a,b]
                if kept["type"] != e["type"]:
                    raise ValueError("合并产生不同类型的重叠连线，请先调整关系")
                if kept["reason"] != e["reason"]:
                    kept["reason"] += " / " + e["reason"]
            else:
                unique[a,b] = {**e, "from":a, "to":b}
        graph["edges"] = list(unique.values())
        key = target
    elif op != "edit":
        raise ValueError("无效操作")
    return key


class Editor:
    def __init__(self, folder):
        self.root = Path(folder)
        self.root.mkdir(parents=True, exist_ok=True)
        self.mem = Memory(str(self.root / "memory.db"))
        self.db = self.mem.db
        self.db.execute("""CREATE TABLE IF NOT EXISTS desktop_graph(
            id INTEGER PRIMARY KEY, body TEXT, revision INTEGER, backup TEXT, pending TEXT)""")
        self.db.commit()

    def project(self, pending):
        # Replay interrupted exports. Never replace a conflicting external edit.
        for name, (before, after) in pending.items():
            file = self.root / name
            file.parent.mkdir(parents=True, exist_ok=True)
            current = file.read_text(encoding="utf-8-sig") if file.exists() else None
            if current == after:
                continue
            if current is not None and current != before:
                raise ValueError(f"外部文件变化，请备份并移开冲突文件后重试：{file}")
            if after is None:
                file.unlink()
            else:
                tmp = file.with_suffix(file.suffix + ".tmp")
                tmp.write_text(after, encoding="utf-8")
                os.replace(tmp, file)
        self.db.execute("UPDATE desktop_graph SET pending=NULL WHERE id=1")

    def export(self, old, graph):
        pending = {}
        for k in old["nodes"].keys() | graph["nodes"].keys():
            before, after = (g["nodes"].get(k, {}).get("note") for g in (old,graph))
            if before != after:
                pending[f"Knowledge/{k}.md"] = [before, after]
        for kind in ("nodes", "edges"):
            path = f"Graph/{kind}.json"
            file = self.root / path
            value = graph[kind]
            if kind == "nodes":
                value = {k:{**{a:b for a,b in n.items() if a!="note"}, "path":f"Knowledge/{k}.md"}
                         for k,n in value.items()}
            pending[path] = [file.read_text(encoding="utf-8") if file.exists() else None, encode(value)]
        return pending

    def index(self, graph):
        # Layout changes must not make an old learning path look newly learned.
        previous = {(r["category"], r["id"]):r for r in self.db.execute(
            """SELECT * FROM notes WHERE user_id=? AND
               (source LIKE 'graph:%' OR source LIKE 'edge:%')""", (USER,))}
        rows = [(USER,"material","node/"+k,n["note"],"graph:"+k,time.time())
                for k,n in graph["nodes"].items() if n["note"].strip()]
        for e in graph["edges"]:
            if e["type"] == "bridge":
                key = e["to"]+"/"+e["from"]
                rows.append((USER,"path",key,e["reason"],"edge:"+key,time.time()))
        for row in rows:
            prior = previous.pop(row[1:3], None)
            if prior is not None:
                if prior["body"] != row[3]:
                    self.db.execute("UPDATE notes SET body=?, updated=? WHERE user_id=? AND category=? AND id=?",
                                    (row[3], row[5], *row[:3]))
            else:
                self.db.execute("INSERT INTO notes VALUES(?,?,?,?,?,?)", row)
        for category, key in previous:
            self.db.execute("DELETE FROM notes WHERE user_id=? AND category=? AND id=?", (USER,category,key))

    def apply(self, req):
        with self.db:
            self.db.execute("BEGIN IMMEDIATE")
            row = self.db.execute("SELECT * FROM desktop_graph WHERE id=1").fetchone()
            if row and row["pending"]:
                self.project(json.loads(row["pending"]))
        with self.db:
            self.db.execute("BEGIN IMMEDIATE")
            row = self.db.execute("SELECT * FROM desktop_graph WHERE id=1").fetchone()
            op = req["op"]
            rev = row["revision"] if row else 0
            if op != "read" and (not row or req["rev"] != rev):
                raise ValueError("图谱已变化，请刷新后重试")
            if row:
                g = json.loads(row["body"])
            elif (req.get("grade") in {"一年级","二年级","三年级","四年级","五年级","六年级",
                                       "七年级","八年级","九年级","高一","高二","高三"}
                  and req.get("seeds") and not any(req.get("legacy", []))
                  and not req.get("chats")
                  and not self.db.execute("SELECT 1 FROM evidence LIMIT 1").fetchone()):
                # A new school profile shouldn't start with the robotics demo.
                g = dict(nodes={}, edges=[], tasks=[None]*len(TASKS))
            else:
                g = initial(self.mem, req.get("legacy", []))
            old = copy.deepcopy(g) if row else {"nodes":{}}
            backup = row["backup"] if row else None
            selected = None
            changed = False
            if row:
                for k,n in g["nodes"].items():
                    file = self.root / "Knowledge" / (k+".md")
                    if not file.exists():
                        if op == "restoreFile" and req["id"] == k:
                            content = n["note"]
                            if req.get("path"):
                                replacement = Path(req["path"].strip().strip('"'))
                                if not replacement.is_absolute() or replacement.suffix.lower() != ".md":
                                    raise ValueError("请填写 Markdown 文件的完整路径")
                                content = replacement.read_text(encoding="utf-8-sig")
                            file.parent.mkdir(exist_ok=True)
                            with file.open("x", encoding="utf-8") as recovered:
                                recovered.write(content)
                            if content != n["note"]:
                                n["note"] = content
                                changed = True
                            continue
                        return dict(missing=k,error=f"笔记文件已移动或缺失：{file}",rev=rev)
                    body = file.read_text(encoding="utf-8-sig")
                    if body != n["note"]:
                        if op not in ("read","restoreFile"):
                            raise ValueError("笔记已在外部修改，请刷新后再编辑")
                        n["note"] = body
                        changed = True
            baseline = copy.deepcopy(g) if changed else old
            if op == "read" and ("grade" in req or "chats" in req):
                sync(self.db, USER, g, req)
            moved = []
            if op == "preview":
                return json.loads(packet(self.mem, USER, req["id"], budget=2400))
            if op in ("grade", "withdrawGrade"):
                key, attempt = req["id"], req["attempt"]
                if key not in g["nodes"] or not isinstance(attempt, str) or not attempt.isdigit() or len(attempt)>24:
                    raise ValueError("无法定位作答记录")
                source = "quiz/" + attempt
                if op == "grade":
                    score = req.get("score")
                    if type(score) is not int or score not in range(0, 101, 10):
                        raise ValueError("试卷分数无效")
                    kind = "study" if score == 100 else "fail"
                    # A paper is a diagnostic event, never proof of mastery.
                    self.db.execute("""INSERT INTO evidence(user_id,skill,source,kind,at)
                        VALUES (?,?,?,?,?) ON CONFLICT(user_id,skill,source) DO NOTHING""",
                        (USER,key,source,kind,time.time()))
                    if self.db.execute("SELECT kind FROM evidence WHERE user_id=? AND skill=? AND source=?",
                                       (USER,key,source)).fetchone()[0] != kind:
                        raise ValueError("重复试卷结果不一致")
                else:
                    self.db.execute("""INSERT OR IGNORE INTO withdrawn
                        SELECT seq,?,? FROM evidence WHERE user_id=? AND skill=? AND source=?""",
                        ("学生撤销试卷",time.time(),USER,key,source))
            elif op == "undo":
                if not backup:
                    raise ValueError("暂无备份")
                snap = json.loads(backup)
                g = snap["graph"]
                for seq, key in snap["moved"]:
                    self.db.execute("UPDATE evidence SET skill=? WHERE seq=?", (key,seq))
                backup = None
            elif op == "approve":
                approve(g, req)
            elif op not in ("read","restoreFile"):
                selected = edit(g, req)
                if op == "merge":
                    moved = [[r[0], req["id"]] for r in self.db.execute(
                        "SELECT seq FROM evidence WHERE skill=? AND user_id=?", (req["id"],USER))]
                    self.db.execute("UPDATE evidence SET skill=? WHERE skill=? AND user_id=?",
                                    (selected,req["id"],USER))
            if not row or g != old or op == "undo":
                desktop_catalog(g)
                if op == "read" and g != baseline and row:
                    backup = None
                elif row and op != "undo":
                    backup = encode(dict(graph=old,moved=moved))
                self.index(g)
                pending = self.export(baseline,g)
                if op in ("delete","merge"):
                    pending[f"Backup/before-{rev}-{op}.json"] = [None, backup]
                rev += 1
                self.db.execute("INSERT OR REPLACE INTO desktop_graph VALUES(1,?,?,?,?)",
                                (encode(g),rev,backup,encode(pending)))
        with self.db:
            self.db.execute("BEGIN IMMEDIATE")
            latest = self.db.execute("SELECT pending,revision FROM desktop_graph WHERE id=1").fetchone()
            if latest["revision"] != rev:
                raise ValueError("图谱已变化，请刷新")
            if latest["pending"]:
                self.project(json.loads(latest["pending"]))
            m = self.mem
            m.cards,m.bridges,m.aliases = desktop_catalog(g)
            for key,n in g["nodes"].items():
                n.update(m.state(USER,key),history=m.history(USER,key))
            project_coverage(g)
            return dict(**g,rev=rev,undo=bool(backup),selected=selected,folder=str(self.root))
