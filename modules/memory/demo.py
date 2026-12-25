from .store import Memory


def demo():
    m = Memory()
    for user, skill in [("甲", "weight"), ("乙", "bayes"), ("丙", "predict"), ("丁", None)]:
        if skill:
            m.record(user, skill, "复述1", "explain")
            m.record(user, skill, "变式2", "apply")
        ctx = m.context(user, "kf")
        print(user, [a["canonical_name"] for a in ctx["anchors"]] or "无已验证起点")
    m.record("甲", "weight", "错题3", "fail")
    print("甲答错后", m.context("甲", "kf"))
    print("历史依据", m.history("甲", "weight"))
    m.db.close()


if __name__ == "__main__":
    demo()
