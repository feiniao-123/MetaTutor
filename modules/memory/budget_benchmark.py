"""Sweep character budgets. Independent oracle checks if the first gap + an anchor fits."""
import json

from .benchmark import COURSE
from .packet import packet
from .store import Memory


def pair_fits(full, budget):
    for anchor in full["anchors"]:
        subset = dict(full, anchors=[anchor], gaps=full["gaps"][:1], references=[])
        subset["omitted"] = subset != full
        if len(json.dumps(subset, ensure_ascii=False, separators=(",", ":"))) <= budget:
            return True
    return False


def gaps_first(full, budget):
    """Replay the original gaps-first order on a fixture without references."""
    row = dict(full, anchors=[], gaps=[])
    for group in ("gaps", "anchors"):
        for item in full[group]:
            row[group].append(item)
            if len(json.dumps(row, ensure_ascii=False, separators=(",", ":"))) > budget:
                row[group].pop()
                row["omitted"] = True
    return row


def run():
    m = Memory()
    try:
        m.extend(COURSE)
        for kind in ("apply", "explain"):
            m.record("u", "weight", kind, kind)
        full = json.loads(packet(m, "u", "track", budget=2000))
        feasible = balanced = baseline = 0
        for budget in range(150, 351):
            raw = packet(m, "u", "track", budget=budget)
            row = json.loads(raw)
            if len(raw) > budget or row["missing"] != 3:
                raise AssertionError(budget)
            if pair_fits(full, budget):
                feasible += 1
                old = gaps_first(full, budget)
                baseline += bool(old["anchors"] and old["gaps"][:1] == full["gaps"][:1])
                balanced += bool(row["anchors"] and row["gaps"][:1] == full["gaps"][:1])
        print("budgets 150..350, feasible", feasible, "gaps-first", baseline, "balanced", balanced)
        return balanced, feasible
    finally:
        m.db.close()


if __name__ == "__main__":
    run()
