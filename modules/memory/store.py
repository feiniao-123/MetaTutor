"""Local prototype. Only trusted assessment code may submit graded events."""
import sqlite3
import time
from .graph import Graph, norm
from .evidence import replay, DAY
KINDS = {"seen", "claim", "study", "explain", "apply", "fail", "dispute"}


class Memory(Graph):
    def __init__(self, path=":memory:", clock=time.time):
        self.clock = clock
        self.db = sqlite3.connect(path)
        self.db.row_factory = sqlite3.Row
        self.db.execute("""CREATE TABLE IF NOT EXISTS evidence(
            seq INTEGER PRIMARY KEY, user_id TEXT NOT NULL, skill TEXT NOT NULL,
            source TEXT NOT NULL, kind TEXT NOT NULL, at REAL NOT NULL,
            UNIQUE(user_id, skill, source))""")

        self.db.execute("""CREATE TABLE IF NOT EXISTS notes(
            user_id TEXT NOT NULL, category TEXT NOT NULL, id TEXT NOT NULL,
            body TEXT NOT NULL, source TEXT NOT NULL, updated REAL NOT NULL,
            PRIMARY KEY(user_id,category,id))""")

        self.db.execute("CREATE TABLE IF NOT EXISTS catalog(payload TEXT NOT NULL)")
        self.cards, self.bridges, self.aliases = self._load()

        self.db.execute("""CREATE TABLE IF NOT EXISTS withdrawn(
            seq INTEGER PRIMARY KEY, reason TEXT NOT NULL, withdrawn_at REAL NOT NULL)""")

    def withdraw(self, user, skill, source, reason):
        if not reason.strip():
            raise ValueError("请说明撤销原因")
        with self.db:
            row = self.db.execute("""SELECT seq FROM evidence WHERE
                user_id=? AND skill=? AND source=?""", (user, skill, source)).fetchone()
            if not row:
                raise KeyError(source)
            self.db.execute("INSERT OR IGNORE INTO withdrawn VALUES (?,?,?)",
                            (row[0], reason, self.clock()))
        return self.state(user, skill)

    def record(self, user, skill, source, kind):
        if skill not in self.cards or kind not in KINDS or not user.strip() or not source.strip():
            raise ValueError("无效的用户、技能、来源或事件")
        with self.db:
            self.db.execute("""INSERT INTO evidence(user_id,skill,source,kind,at)
                VALUES (?,?,?,?,?) ON CONFLICT(user_id,skill,source) DO NOTHING""",
                            (user, skill, source, kind, self.clock()))
            if self.db.execute("""SELECT kind FROM evidence WHERE user_id=?
                    AND skill=? AND source=?""", (user, skill, source)).fetchone()[0] != kind:
                raise ValueError("同一来源的结果不一致，请核对后另记纠错事件")
        return self.state(user, skill)

    def forget(self, user, skill):
        if skill not in self.cards:
            raise KeyError(skill)
        with self.db:
            self.db.execute("""DELETE FROM withdrawn WHERE seq IN
                (SELECT seq FROM evidence WHERE user_id=? AND skill=?)""", (user, skill))
            self.db.execute("DELETE FROM evidence WHERE user_id=? AND skill=?", (user, skill))

            self.db.execute("""DELETE FROM notes WHERE user_id=? AND category='path'
                AND (id LIKE ? OR id LIKE ?)""", (user, skill + "/%", "%/" + skill))

    def state(self, user, skill):
        name = self.cards[skill][0]
        rows = self.db.execute("""SELECT source,kind,at FROM evidence
            WHERE user_id=? AND skill=? AND seq NOT IN (SELECT seq FROM withdrawn) ORDER BY seq""", (user, skill))
        return dict(id=skill, canonical_name=name, **replay(rows, self.clock()))

    def search(self, user, query):
        return [self.state(user, key) for key, card in self.cards.items()
                if any(norm(query) in norm(s) for s in (key, card[0], *self.aliases[key]))]


    def history(self, user, skill):
        return [dict(r) for r in self.db.execute("""SELECT source,kind,at,reason,withdrawn_at FROM evidence LEFT JOIN withdrawn USING(seq)
            WHERE user_id=? AND skill=? ORDER BY seq""", (user, skill))]

    def save(self, user, category, key, body, source):
        """Upsert a source-backed note. Path keys are target/anchor."""
        if category not in {"material", "preference", "interaction", "path", "journal"}:
            raise ValueError(category)
        if not all(x.strip() for x in (user, key, body, source)):
            raise ValueError("缺少来源或内容")
        if category == "path":
            target, anchor = key.split("/")
            if anchor not in self.bridges.get(target, ()):
                raise ValueError("未知的理解路径")
        with self.db:
            self.db.execute("""INSERT INTO notes VALUES(?,?,?,?,?,?)
                ON CONFLICT(user_id,category,id) DO UPDATE SET
                body=excluded.body,source=excluded.source,updated=excluded.updated""",
                            (user, category, key, body, source, self.clock()))

    def notes(self, user, category, query=""):
        return [dict(r) for r in self.db.execute("""SELECT id,body,source,updated
            FROM notes WHERE user_id=? AND category=? AND
            (instr(body,?) OR instr(id,?)) ORDER BY updated DESC,id""",
            (user, category, query, query))]

    def remove(self, user, category, key):
        with self.db:
            self.db.execute("DELETE FROM notes WHERE user_id=? AND category=? AND id=?",
                            (user, category, key))

    def context(self, user, target):
        """Return the local evidence boundary, without drafting tutor responses."""
        routes = self.cards[target][1]
        candidates = [[self.state(user, k) for k in route] for route in routes]
        required = min(candidates, default=[], key=lambda route:
                       sum(x["status"] != "verified" for x in route))
        gaps = [x for x in required if x["status"] != "verified"]
        anchors = [x for x in required if x["status"] == "verified"]
        paths = {r["id"]: r for r in self.notes(user, "path", target + "/")}
        path = None
        for key in sorted(self.bridges.get(target, ()), key=lambda k: target+"/"+k not in paths):
            entry = self.state(user, key)
            if entry["status"] == "verified":
                anchors.append(entry)
                path = paths.get(target + "/" + key)
                break
        return dict(target=self.state(user, target), anchors=anchors, gaps=gaps, path=path)
