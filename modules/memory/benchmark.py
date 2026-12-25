"""Deterministic regression scenarios. Gold sets are curated, not learner outcomes."""
from .store import Memory, DAY

COURSE = [
    {"id": "iterate", "name": "把修正后的位置用于下一轮估计", "requires": [["combine"]]},
    {"id": "track", "name": "跟踪小车连续位置", "requires": [["iterate"]]},
]
# target, events in chronological order, expected verified boundary
CASES = [
    ("pow", "mul:seen", ""),
    ("pow", "mul:claim", ""),
    ("pow", "mul:ok", "mul"),
    ("pow", "mul:ok mul:fail", ""),
    ("pow", "mul:ok mul:dispute", ""),
    ("pow", "mul:ok wait", ""),
    ("kf", "bayes:ok", "bayes"),
    ("kf", "weight:seen predict:ok", "predict"),
    ("kf", "weight:ok weight:fail bayes:ok", "bayes"),
    ("combine", "weight:ok predict:ok", "predict weight"),
    ("iterate", "predict:ok weight:claim", "predict"),
    ("track", "predict:ok weight:ok", "predict weight"),
    ("track", "combine:ok", "combine"),
    ("track", "weight:ok combine:ok iterate:ok", "iterate"),
    ("track", "", ""),
]


def evaluate():
    totals = {k: [0, 0, 0, 0] for k in ("mention", "direct", "boundary")}
    now = 0
    m = Memory(clock=lambda: now)
    m.extend(COURSE)
    try:
        for i, (target, ledger, gold) in enumerate(CASES):
            user = str(i)
            for j, item in enumerate(ledger.split()):
                if item == "wait":
                    now += DAY * 8
                    continue
                key, event = item.split(":")
                for kind in (["explain", "apply"] if event == "ok" else [event]):
                    m.record(user, key, str(j)+kind, kind)
            neighbors = [x for route in m.cards[target][1] for x in route]
            neighbors.extend(m.bridges.get(target, ()))
            mention = {k for k in neighbors if m.history(user, k)}
            results = {"mention": mention}
            for name, fn in (("direct", m.context), ("boundary", m.boundary)):
                results[name] = {a["id"] for a in fn(user, target)["anchors"]}
            expected = set(gold.split())
            for name, predicted in results.items():
                stats = totals[name]
                stats[0] += len(predicted & expected)
                stats[1] += len(predicted - expected)
                stats[2] += len(expected - predicted)
                stats[3] += predicted == expected
    finally:
        m.db.close()
    return totals


if __name__ == "__main__":
    print("method TP FP FN exact /", len(CASES))
    for key, values in evaluate().items():
        print(key, *values)
