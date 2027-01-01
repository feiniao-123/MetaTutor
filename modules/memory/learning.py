"""Project templates and transcripts separately from user-approved concepts."""
import json
import time
import uuid

from .graph import norm


def sync(db, user, graph, request):
    nodes = graph["nodes"]
    names = {norm(s): k for k, n in nodes.items()
             for s in [k, n["name"], *n["aliases"]]}
    links = {(e["from"], e["to"]) for e in graph["edges"]}

    def node(name, source):
        token = norm(name)
        if token not in names:
            key = names[token] = "n" + uuid.uuid4().hex
            nodes[key] = dict(name=name, aliases=[], note="", folded=False,
                              x=110, y=95, origin=source)
        return names[token]

    def link(a, b, why):
        if a and a != b and (a, b) not in links:
            graph["edges"].append({"from": a, "to": b, "reason": why, "type": "bridge"})
            links.add((a, b))

    grade = request.get("grade")
    seeds = request.get("seeds")
    if grade and seeds and (graph.get("grade") != grade or graph.get("curriculumVersion", 0) < 3):
        upgrade = bool(graph.get("spatial"))
        graph["grade"] = grade
        levels = list(seeds)
        current = levels.index(grade)
        boundary = next((p for p in (16, 12, 9, 6, 3) if current >= p), 0)
        compact_before = {16: 12, 12: 9, 9: 6, 6: 3, 3: 1}.get(boundary, 0)
        catalog = {}
        entry = None
        if not upgrade and nodes:
            base = node("智能车定位", "空间")
            nodes[base]["kind"] = "space"
            for n in nodes.values():
                if n.get("kind") != "space":
                    n.setdefault("space", base)
        for year in levels[:current+1]:
            for strand, items in seeds[year].items():
                if upgrade and strand in ("数学与建模","科学与工程","信息与实践") and norm(strand) not in names:
                    continue
                parent = node(strand, "空间")
                if nodes[parent].get("origin") == "空间":
                    nodes[parent]["kind"] = "space"
                if nodes[parent].get("kind") != "space":
                    continue
                for item in items:
                    item = item if isinstance(item,dict) else {"name":item,"legacy":True}
                    title = item["name"]
                    if upgrade and item.get("legacy") and norm(title) not in names:
                        continue
                    key = node(title, "年级")
                    n = nodes[key]
                    if n.get("kind") == "space":
                        continue
                    if n.get("origin") == "年级":
                        n.setdefault("space", parent)
                        n.setdefault("year", year)
                        n["details"] = list(dict.fromkeys(n.get("details",[]) + item.get("details",[])))
                    catalog[key] = item.get("parents",[])
                    if year == grade and not entry:
                        entry = key
        for key, n in nodes.items():
            if n.get("kind") == "space":
                continue
            year = n.get("year")
            if year in levels:
                level = levels.index(year)
            elif key in ("mul", "pow"):
                level = 1 if key == "mul" else 6
                maths = names.get(norm("数学与建模"))
                if nodes.get(maths, {}).get("kind") == "space" and n.get("space") == names.get(norm("智能车定位")):
                    n["space"] = maths
            else:
                continue
            n["level"] = level
            n["prior"] = level < current and level < 12
            n["foundation"] = level < compact_before
        graph.update(curriculumVersion=3, gradeLevel=current, spatial=True, entry=entry)
        # Only explicit relationships can compress a prerequisite. Never infer
        # mastery, or replace the learner's own edges with a template.
        if upgrade:
            graph["edges"] = [e for e in graph["edges"] if not (
                e.get("reason") in {s + " · 课程顺序" for s in ("数学与建模","科学与工程","信息与实践")}
                and e.get("type")=="bridge" and e["from"] in catalog and e["to"] in catalog)]
            links = {(e["from"],e["to"]) for e in graph["edges"]}
        for target, parents in catalog.items():
            for label in parents:
                source = names.get(norm(label))
                if source and source != target:
                    link(source, target, "递进知识")
        for a, b, why in [
            ("平面直角坐标系", "一次函数", "在坐标系中表示函数"),
            ("一次函数", "位置预测", "用一次函数描述匀速运动"),
            ("匀变速直线运动", "位置与速度", "从运动学建立位置模型"),
            ("导数", "位置与速度", "位移对时间求导得到速度"),
            ("比与比例", "加权平均", "按比例分配权重"),
            ("条件概率", "贝叶斯更新", "用条件概率更新判断"),
            ("正态分布", "卡尔曼滤波", "描述估计误差"),
            ("线性代数", "卡尔曼滤波", "向量表示多维状态"),
            ("概率论", "统计建模", "从样本到概率模型"),
            ("函数性质", "算法基础", "输入与输出的映射"),
            ("程序设计", "位置预测", "用程序验证预测模型"),
            ("程序设计", "单片机", "编写控制程序"),
            ("机器视觉", "机器人运动学", "视觉定位与运动控制"),
        ]:
            source, target = names.get(norm(a)), names.get(norm(b))
            if source and target:
                link(source, target, why)
    for n in nodes.values():
        if n.get("kind") == "space" and n.get("origin") == "空间":
            n.setdefault("spaceRole", "project" if "智能车定位" in [n["name"], *n["aliases"]] else "subject")
    if "chats" not in request:
        return
    dialogs = graph.setdefault("dialogs", {})
    stale = set() if request.get('partial') else set(dialogs)
    for chat in request["chats"]:
        cid = chat["id"]
        messages = [{k: m[k] for k in ("role", "content", "note", "error") if k in m}
                    for m in chat["messages"] if m.get("content")]
        if not messages:
            continue
        stale.discard(cid)
        body = json.dumps(messages, ensure_ascii=False)
        old = db.execute("SELECT body FROM notes WHERE user_id=? AND category='journal' AND id=?",
                         (user, "dialog/" + cid)).fetchone()
        keys = dialogs.setdefault(cid, [])
        anchor = chat.get("node")
        if anchor in nodes and anchor not in keys:
            keys.append(anchor)
        if old and body == old[0]:
            continue
        db.execute("INSERT OR REPLACE INTO notes VALUES(?,?,?,?,?,?)",
                   (user, "journal", "dialog/" + cid, body, "dialog:" + cid, time.time()))
    for cid in stale:
        del dialogs[cid]
        db.execute("DELETE FROM notes WHERE user_id=? AND category='journal' AND id=?",
                   (user, "dialog/" + cid))

def approve(graph, request):
    nodes = graph["nodes"]
    anchor = request["id"]
    source = nodes[anchor]
    space = anchor if source.get("kind") == "space" else source.get("space")
    if nodes.get(space, {}).get("kind") != "space":
        raise ValueError("请先选择知识空间")
    keys = graph["dialogs"][request["cid"]]
    if anchor not in keys:
        raise ValueError("请先同步来源对话")
    names = {norm(s): k for k, n in nodes.items() for s in [k, n["name"], *n["aliases"]]}
    for item in request["approved"]:
        name = item["name"].strip()
        if not name or len(name) > 80 or len(name.splitlines()) > 1:
            raise ValueError("无效知识点名称")
        if norm(name) in names:
            key = names[norm(name)]
        else:
            key = names[norm(name)] = "n" + uuid.uuid4().hex
            nodes[key] = dict(name=name, aliases=[], note=item["summary"][:800], folded=False,
                              x=110, y=95, origin="答疑", space=space)
            if anchor != space:
                graph["edges"].append({"from":anchor, "to":key, "reason":"答疑拓展", "type":"bridge"})
        if key not in keys:
            keys.append(key)

def project_coverage(graph):
    """Annotate the returned view only. Never mutate the stored graph or evidence."""
    nodes = graph["nodes"]
    parents = {}
    for edge in graph["edges"]:
        if edge["type"] == "requires" or edge["reason"] == "递进知识":
            parents.setdefault(edge["to"], []).append(edge["from"])
    active = {k for group in graph.get("dialogs", {}).values() for k in group}
    for target, n in nodes.items():
        if n.get("review") or n["status"] in ("needs_review","uncertain"):
            continue
        if n["status"] != "verified" and not n.get("compact"):
            continue
        pending = list(parents.get(target, ()))
        visited = {target}
        while pending:
            key = pending.pop()
            if key in visited:
                continue
            visited.add(key)
            p = nodes[key]
            if (p.get("review") or p.get("kind") == "space" or p.get("note", "").strip()
                    or key in active or p.get("history") or p["status"] != "unseen"):
                continue
            p.setdefault("coveredBy", target)
            pending.extend(parents.get(key, ()))
