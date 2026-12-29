"""Merchant-disjoint local test. Only aggregate metrics leave memory."""
import json
import sys
from collections import Counter, defaultdict
from pathlib import Path

import duckdb

from benchmark import CACHE, RELEASE
from identity import clean, catalog, Matcher


def learn(rows, excluded):
    patterns = defaultdict(set)
    for desc, name in rows:
        if name == excluded or len(name) < 3 or desc == name:
            continue
        if name in desc:
            before, _, after = desc.partition(name)
            patterns[before, after].add(name)
    return patterns


def candidates(desc, patterns):
    # Apply learned wrappers in reverse, equivalent to generating catalog aliases.
    for (before, after), sources in patterns.items():
        if desc.startswith(before) and desc.endswith(after):
            key = desc[len(before):len(desc)-len(after)]
            if len(key) >= 4:
                yield key, len(sources)


def run(path):
    rows = sorted({(clean(r["descriptor"]), clean(r["merchant"])) for r in json.loads(path.read_text())})
    assert len(dict(rows)) == len(rows)
    matcher = Matcher(catalog())
    guesses = matcher.predict([d for d, _ in rows])
    rules = [list(candidates(d, learn(rows, m))) for d, m in rows]
    targets = {d for d, _ in rows} | {k for group in rules for k, _ in group}
    targets.update(m for _, m in rows)
    files = sorted(CACHE.glob(f"{RELEASE}-taxonomy-*.parquet"))
    db = duckdb.connect(config={"threads": 3})
    result = db.execute("SELECT DISTINCT merchant FROM read_parquet(?)", [list(map(str, files))])
    available = set()
    total = 0
    while batch := result.fetchmany(25000):
        total += len(batch)
        available.update(targets.intersection(clean(n) for n, in batch))
    print("catalog size, known labels, patterns, repeated patterns", total,
          len(available & {m for _, m in rows}), len(learn(rows, None)),
          sum(len(s) >= 2 for s in learn(rows, None).values()))
    for mode in ("baseline", "exact", "repeated", "any"):
        counts = Counter()
        for (d, m), guess, options in zip(rows, guesses, rules):
            answer = clean(guess)
            if not answer and mode != "baseline" and d in available and len(d) >= 4:
                answer = d
            if not answer and mode in ("repeated", "any"):
                possible = {k for k, support in options if k in available and (support >= 2 or mode == "any")}
                if len(possible) == 1:
                    answer = possible.pop()
            counts["miss" if not answer else "correct" if answer == m else "wrong"] += 1
        print(mode, dict(counts))


if __name__ == "__main__":
    run(Path(sys.argv[1]))
