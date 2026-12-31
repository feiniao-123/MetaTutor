"""Reviewable course catalog and evidence-bounded retrieval."""
import json
import re
import unicodedata
from functools import lru_cache
from .cards import CARDS, BRIDGES, ALIASES


def norm(s):
    return unicodedata.normalize("NFKC", s).casefold().strip()


def load_catalog(rows, *, defaults=True):
    cards, bridges, aliases = (dict(CARDS), dict(BRIDGES), dict(ALIASES)) if defaults else ({}, {}, {})
    for row in rows:
        key = row["id"]
        if not re.fullmatch("[a-z][a-z0-9]{0,47}", key) or key in cards:
            raise ValueError("重复或非法 ID")
        routes = row.get("requires", [])
        if not isinstance(routes, list) or any(not isinstance(r, list) or not r for r in routes):
            raise ValueError("requires 应为非空组的列表")
        for field in ("aliases", "bridges"):
            if not isinstance(row.get(field, []), list):
                raise ValueError(field)
        cards[key] = row["name"], routes
        bridges[key] = row.get("bridges", [])
        aliases[key] = row.get("aliases", [])
    names = {}
    for key, (name, routes) in cards.items():
        for label in [key, name, *aliases[key]]:
            token = norm(label)
            if not token or names.setdefault(token, key) != key:
                raise ValueError("别名冲突或为空")
        for group in [bridges.get(key, ()), *routes]:
            if len(set(group)) != len(group) or key in group or set(group) - cards.keys():
                raise ValueError("关系重复、自指或引用不存在")
    done = set()

    def check(k, chain):
        if k in chain:
            raise ValueError("硬前置存在环")
        if k not in done:
            for route in cards[k][1]:
                for child in route:
                    check(child, chain | {k})
            done.add(k)

    for key in cards:
        check(key, set())
    return cards, bridges, aliases


def desktop_catalog(graph):
    """A desktop library owns its complete catalog. Validate before publishing."""
    rows = []
    for key, node in graph["nodes"].items():
        parents, bridges = [], []
        for edge in graph["edges"]:
            if edge["to"] == key:
                (parents if edge["type"] == "requires" else bridges).append(edge["from"])
        rows.append(dict(id=key, name=node["name"], aliases=node["aliases"],
                         requires=[parents] if parents else [], bridges=bridges))
    return load_catalog(rows, defaults=False)


class Graph:
    def extend(self, rows):
        """Install reviewed, shared catalog additions in a single transaction."""
        if self.db.execute("SELECT 1 FROM sqlite_master WHERE name='desktop_graph'").fetchone():
            raise ValueError("个人图谱请通过图谱编辑接口添加节点")
        encoded = [json.dumps(r, ensure_ascii=False) for r in rows]
        with self.db:
            self.db.executemany("INSERT INTO catalog(payload) VALUES (?)", [(s,) for s in encoded])
            catalog = self._load()
        self.cards, self.bridges, self.aliases = catalog

    def _load(self):
        if self.db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='desktop_graph'").fetchone():
            row = self.db.execute("SELECT body FROM desktop_graph WHERE id=1").fetchone()
            if row:
                return desktop_catalog(json.loads(row[0]))
        return load_catalog(json.loads(r[0]) for r in self.db.execute("SELECT payload FROM catalog"))

    def boundary(self, user, target, limit=4, *, explain=False):
        """Nearest verified skills, unresolved leaves and intermediate gaps."""
        if limit < 1:
            raise ValueError("limit")

        now = self.clock()
        selected = {}

        @lru_cache(None)
        def state(k):
            return self._state_at(user, k, now)

        @lru_cache(None)
        def walk(k):
            if state(k)["status"] == "verified":
                return (k,), ()
            options = []
            for group in self.cards[k][1]:
                parts = [walk(x) for x in group]
                anchors = tuple(dict.fromkeys(a for aa, _ in parts for a in aa))
                gaps = tuple(dict.fromkeys(g for _, gg in parts for g in gg))
                options.append((anchors, gaps, group))
            a, g, selected[k] = min(options, key=lambda pair: (len(pair[1]), len(pair[0])),
                                    default=((), (), ()))
            return a, g + (k,)

        a, g = walk(target)
        path = None
        bridge = None
        if target in g:
            g = g[:-1]
            options = [k for k in self.bridges.get(target, ()) if state(k)["status"] == "verified"]

            if options:
                paths = {r["id"]: r for r in self._visible(user, "path")}
                best = max(options, key=lambda k: paths.get(target+"/"+k, {}).get("updated", -1))
                bridge = best
                a = tuple(dict.fromkeys((*a, best)))
                if best in a[:limit]:
                    path = paths.get(target+"/"+best)
        result = dict(target=state(target), anchors=[state(k) for k in a[:limit]],
                    gaps=[state(k) for k in g[:limit]], path=path,
                    omitted_anchors=max(0, len(a)-limit), omitted_gaps=max(0, len(g)-limit))

        if explain:
            # Full chosen route only. No alternate branches or unrelated history.
            result["route"] = [
                {"skill": k, "requires": list(selected[k]), "status": state(k)["status"]}
                for k in (*g, target) if k in selected
            ]
            result["bridge"] = bridge
            result["as_of"] = now
        return result

    def mentions(self, text):
        """Literal student mentions only. No generated grades."""
        for key, (name, _) in self.cards.items():
            for label in sorted([name, *self.aliases[key]], key=len, reverse=True):
                match = re.search(re.escape(label), text, re.I)
                if match:
                    yield {"skill": key, "quote": match.group(), "offset": match.start()}
                    break

    def observe(self, user, source, text):
        mentions = list(self.mentions(text))
        if mentions:
            self.record_many(user, source, {hit["skill"]: "seen" for hit in mentions})
        return mentions
