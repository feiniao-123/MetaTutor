"""Replay evidence without confusing mention frequency with mastery."""
DAY = 86400


def replay(rows, now):
    proofs, pending = {}, {}
    status, due, verified, last = "unseen", None, None, None
    interval = 7
    for row in rows:
        k, last, source = row["kind"], row["at"], row["source"]
        if due is not None and last >= due:
            status, pending, due, interval = "needs_review", {}, None, 7
        if k in ("fail", "dispute"):
            status = "needs_review" if k == "fail" else "uncertain"
            proofs, pending, due, interval = {k: source}, {}, None, 7
        elif k in ("explain", "apply"):
            if status == "verified" and last - verified < DAY:
                continue
            pending[k] = source
            if len(pending) == 2:
                if status == "verified":
                    interval = min(interval * 2, 56)
                proofs, pending = pending, {}
                status, verified, due = "verified", last, last + interval * DAY
            elif status != "verified":
                proofs = pending.copy()
                status = "understood" if k == "explain" else "practiced"
                if due is None:
                    due = last + 7 * DAY
        elif status in ("unseen", "exposed", "learning"):
            if k == "study":
                status = "learning"
            elif k == "claim":
                status = "uncertain"
            elif status == "unseen":
                status = "exposed"
            if k != "seen" or not proofs:
                proofs = {status: source}
    if due is not None and now >= due:
        status = "needs_review"
    return dict(status=status, evidence_ids=list(proofs.values()), last_seen_at=last,
                last_verified_at=verified, next_review_at=due)
