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

        self.db.execute("""CREATE TABLE IF NOT EXISTS hidden_notes(
            user_id TEXT NOT NULL, category TEXT NOT NULL, id TEXT NOT NULL,
            PRIMARY KEY(user_id,category,id))""")
        self.db.execute("CREATE INDEX IF NOT EXISTS by_source ON evidence(user_id,source)")

        self.db.execute("CREATE INDEX IF NOT EXISTS timeline ON evidence(user_id, skill, seq)")
        self.db.execute("""CREATE INDEX IF NOT EXISTS graded_timeline
            ON evidence(user_id, skill, seq) WHERE kind <> 'seen'""")

    def _visible(self, user, category):
        """Exclude withdrawn sources and notes detached by a forget operation."""
        return [dict(row) for row in self.db.execute("""
            SELECT id, body, source, updated FROM notes n
            WHERE user_id=? AND category=? AND NOT EXISTS (
                SELECT 1 FROM hidden_notes h WHERE h.user_id=n.user_id
                AND h.category=n.category AND h.id=n.id)
            AND NOT EXISTS (SELECT 1 FROM evidence e JOIN withdrawn w USING(seq)
                WHERE e.user_id=n.user_id AND e.source=n.source)
            ORDER BY updated DESC,id""", (user, category))]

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
        return self.record_many(user, source, {skill: kind})[skill]

    def record_many(self, user, source, events):
        """One source, one transaction. events maps skill IDs to trusted event kinds."""
        if not events or not user.strip() or not source.strip() or any(
                k not in self.cards or v not in KINDS for k, v in events.items()):
            raise ValueError("无效的用户、技能、来源或事件")
        with self.db:
            at = self.clock()
            for skill, kind in events.items():
                self.db.execute("""INSERT INTO evidence(user_id,skill,source,kind,at)
                    VALUES (?,?,?,?,?) ON CONFLICT(user_id,skill,source) DO NOTHING""",
                                (user, skill, source, kind, at))
                old = self.db.execute("""SELECT kind FROM evidence WHERE user_id=?
                    AND skill=? AND source=?""", (user, skill, source)).fetchone()[0]
                if old != kind:
                    raise ValueError("同一来源的结果不一致，请核对后另记纠错事件")
            return {skill: self._state_at(user, skill, at) for skill in events}

    def forget(self, user, skill):
        if skill not in self.cards:
            raise KeyError(skill)
        with self.db:
            # Keep personal notes readable, but do not revive them in tutor retrieval.
            self.db.execute("""INSERT OR IGNORE INTO hidden_notes
                SELECT user_id,category,id FROM notes WHERE user_id=? AND source IN
                (SELECT source FROM evidence WHERE user_id=? AND skill=?)""", (user, user, skill))
            self.db.execute("""DELETE FROM withdrawn WHERE seq IN
                (SELECT seq FROM evidence WHERE user_id=? AND skill=?)""", (user, skill))
            self.db.execute("DELETE FROM evidence WHERE user_id=? AND skill=?", (user, skill))

            self.db.execute("""DELETE FROM hidden_notes WHERE user_id=? AND category='path'
                AND (id LIKE ? OR id LIKE ?)""", (user, skill + "/%", "%/" + skill))
            self.db.execute("""DELETE FROM notes WHERE user_id=? AND category='path'
                AND (id LIKE ? OR id LIKE ?)""", (user, skill + "/%", "%/" + skill))

    def state(self, user, skill):
        return self._state_at(user, skill, self.clock())

    def _state_at(self, user, skill, now):
        name = self.cards[skill][0]
        # Only the first active event can establish exposed. The last carries
        # recency and expiry. Every intervening non-mention is still replayed.
        rows = self.db.execute("""
            SELECT source,kind,at FROM evidence WHERE seq IN (
                SELECT seq FROM evidence WHERE user_id=?1 AND skill=?2 AND kind <> 'seen'
                    AND seq NOT IN (SELECT seq FROM withdrawn)
                UNION ALL
                SELECT (SELECT seq FROM evidence WHERE user_id=?1 AND skill=?2
                    AND seq NOT IN (SELECT seq FROM withdrawn) ORDER BY seq LIMIT 1)
                UNION ALL
                SELECT (SELECT seq FROM evidence WHERE user_id=?1 AND skill=?2
                    AND seq NOT IN (SELECT seq FROM withdrawn) ORDER BY seq DESC LIMIT 1)
            ) ORDER BY seq""", (user, skill))
        return dict(id=skill, canonical_name=name, **replay(rows, now))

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
            self.db.execute("""DELETE FROM hidden_notes WHERE user_id=? AND category=?
                AND id=? AND EXISTS (SELECT 1 FROM notes WHERE user_id=? AND category=?
                AND id=? AND source<>?)""", (user, category, key, user, category, key, source))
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
            self.db.execute("DELETE FROM hidden_notes WHERE user_id=? AND category=? AND id=?",
                            (user, category, key))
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
        paths = {r["id"]: r for r in self._visible(user, "path")}
        path = None
        for key in sorted(self.bridges.get(target, ()), key=lambda k: target+"/"+k not in paths):
            entry = self.state(user, key)
            if entry["status"] == "verified":
                anchors.append(entry)
                path = paths.get(target + "/" + key)
                break
        return dict(target=self.state(user, target), anchors=anchors, gaps=gaps, path=path)
