"""Compare full replay and state reads on repeated mentions. No external data."""
from statistics import median
from time import perf_counter_ns
from .store import Memory
from .evidence import replay


def measure(fn):
    times = []
    for _ in range(15):
        start = perf_counter_ns()
        fn()
        times.append((perf_counter_ns() - start) / 1e6)
    return round(median(times), 3)


def run():
    for count in (100, 1000, 10000):
        m = Memory(clock=lambda: 20000)
        try:
            with m.db:
                m.db.executemany("""INSERT INTO evidence(user_id,skill,source,kind,at)
                    VALUES ('u','weight',?,?,?)""",
                    ((str(i), {1:"apply", 2:"explain"}.get(i, "seen"), i)
                     for i in range(count)))

            def full():
                rows = m.db.execute("""SELECT source,kind,at FROM evidence
                    WHERE user_id='u' AND skill='weight'
                    AND seq NOT IN (SELECT seq FROM withdrawn) ORDER BY seq""")
                return replay(rows, m.clock())

            def current():
                return m.state("u", "weight")

            reference = full()
            if not reference.items() <= current().items():
                raise AssertionError("state mismatch")
            print(count, "events, median ms, full/current", measure(full), measure(current))
        finally:
            m.db.close()


if __name__ == "__main__":
    run()
