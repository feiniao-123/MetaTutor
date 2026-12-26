"""Serialize only supported facts. The limit counts Unicode characters including JSON."""
import json
from .graph import norm


def grams(s):
    s = norm(s)
    return {s[i:i+2] for i in range(len(s)-1)} or {s}


def packet(memory, user, target, query="", budget=800):
    ctx = memory.boundary(user, target, limit=len(memory.cards))

    def compact(row):
        return [row["id"], row["canonical_name"], row["status"], row["evidence_ids"]]

    data = dict(target=compact(ctx["target"]), missing=len(ctx["gaps"]),
                omitted=False, gaps=[], anchors=[], references=[])

    def encode():
        return json.dumps(data, ensure_ascii=False, separators=(",", ":"))

    if len(encode()) > budget:
        raise ValueError("预算不足以容纳目标和缺口数量")

    def offer(group, value):
        data[group].append(value)
        if len(encode()) > budget:
            data[group].pop()
            data["omitted"] = True
            return False
        return True

    for row in ctx["gaps"]:
        offer("gaps", compact(row))
    for row in ctx["anchors"]:
        offer("anchors", compact(row))
    path = ctx["path"]
    if path and any(path["id"] == target+"/"+a[0] for a in data["anchors"]):
        offer("references", ["path", path["source"], path["body"]])

    # Same-source details compete with lexical matches, never with evidence.
    linked = {source for row in [data["target"], *data["anchors"], *data["gaps"]]
              for source in row[3]}
    terms = grams(query) if query.strip() else set()
    ranked = []
    for category in ("journal", "material"):
        for note in memory._visible(user, category):
            tokens = grams(note["body"])
            score = len(tokens & terms) / len(tokens | terms)
            if note["source"] in linked or score:
                ranked.append((note["source"] in linked, score, note["updated"],
                               [category, note["source"], note["body"]]))
    used = set()
    for _, _, _, item in sorted(ranked, reverse=True):
        if item[-1] not in used and offer("references", item):
            used.add(item[-1])
    return encode()
