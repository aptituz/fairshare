"""Measure compact public catalogs. Private descriptors and results stay in memory."""
import json
from pathlib import Path
import subprocess
import sys
import zlib
from collections import Counter

import duckdb

from benchmark import CACHE, RELEASE, TYPES
from identity import Matcher, catalog, clean


def options(length, names, categories, frequency, retail):
    yield "full"
    if frequency >= 2:
        yield "repeated"
    if frequency >= 5:
        yield "frequent"
    if frequency >= 10:
        yield "common"
    if names != 1 or categories != 1:
        return
    yield "unique"
    if length >= 5:
        yield "unique5"
    if frequency >= 2:
        yield "chains"
    if retail:
        yield "retail"
    if retail and frequency >= 2:
        yield "retail_chains"


def run(path):
    records = json.loads(path.read_text())
    labels, descriptions = {}, {}
    for row in records:
        key, name = clean(row["descriptor"]), clean(row["merchant"])
        descriptions.setdefault(key, row["descriptor"])
        if not key or not name or labels.setdefault(key, name) != name:
            raise ValueError("Invalid or conflicting labels")
    keys = list(labels)
    swift = subprocess.check_output([CACHE / "detect", "--identity"],
                                    input="\n".join(descriptions.values())+"\n", text=True).splitlines()
    assert len(swift) == len(keys)
    predicted = {"swift": swift, "experimental": Matcher(catalog()).predict(keys)}
    files = sorted(CACHE.glob(f"{RELEASE}-taxonomy-*.parquet"))
    db = duckdb.connect(config={"threads": 4})
    # Match the benchmark's Python normalization exactly, including German sharp S.
    db.create_function("fold_name", clean, ["VARCHAR"], "VARCHAR")
    db.execute("""CREATE TEMP TABLE folded AS
        SELECT fold_name(merchant) AS k, merchant, label FROM read_parquet(?)""",
               [list(map(str, files))])
    cursor = db.execute("""SELECT k, min(merchant), count(DISTINCT merchant),
        count(DISTINCT label), count(*), bool_and(label IN (SELECT unnest(?))
        OR ends_with(label, '_restaurant')) FROM folded WHERE length(k)>=4
        GROUP BY k ORDER BY k""", [list(TYPES)])
    compressors = {}
    sizes, counts, matches = Counter(), Counter(), {"baseline": set()}
    while batch := cursor.fetchmany(20000):
        for key, display, names, categories, frequency, retail in batch:
            line = (key + "\t" + display + "\n").encode()
            for variant in options(len(key), names, categories, frequency, retail):
                if variant not in compressors:
                    compressors[variant] = zlib.compressobj(3)
                    matches[variant] = set()
                counts[variant] += 1
                sizes[variant] += len(compressors[variant].compress(line))
                if key in labels:
                    matches[variant].add(key)
    for variant, compressor in compressors.items():
        sizes[variant] += len(compressor.flush())
    for variant, hits in matches.items():
        result = {}
        for model, guesses in predicted.items():
            stats = Counter()
            for key, prediction in zip(keys, guesses):
                answer = clean(prediction) or (key if key in hits else "")
                stats["miss" if not answer else "correct" if answer == labels[key] else "wrong"] += 1
            result[model] = dict(stats)
        print(variant, counts[variant], sizes[variant], result)


if __name__ == "__main__":
    run(Path(sys.argv[1]))
