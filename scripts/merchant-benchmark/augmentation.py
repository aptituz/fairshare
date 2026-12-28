"""Offline evaluation. Only aggregate counts go to stdout. Never persist personal examples."""
import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
import re
from urllib.request import urlopen

import duckdb

from benchmark import CACHE, norm
from identity import Matcher, catalog, clean

REV = "dcb5e807abb9cce5858ebcfee509c224c85bb860"


def public(split):
    path = CACHE / f"cc3k-{REV}-{split}.parquet"
    if not path.exists():
        url = f"https://huggingface.co/datasets/crossingminds/credit_card_3k/resolve/{REV}/data/{split}-00000-of-00001.parquet"
        with urlopen(url, timeout=60) as response:
            path.write_bytes(response.read())
    return duckdb.execute('SELECT string, merchant FROM read_parquet(?)', [str(path)]).fetchall()


def variants(name):
    words = norm(name).split()
    joined = clean(name)
    if len(joined) < 4:
        return set()
    fields = {joined[:n] for n in (8, 12, 16, 20)}
    fields.update(prefix + joined for prefix in ("paypal", "sumup", "pos", "ec", "adyen"))
    fields.update(joined + suffix for suffix in ("gmbh", "filiale", "markt", "de"))
    fields.add(clean(name.lower().replace("ä", "ae").replace("ü", "ue").replace("ö", "oe")))
    fields.add("".join(w[:5] for w in words))
    fields.add(joined.replace("markt", "mkt").replace("versicherung", "vers"))
    return fields - {joined}


def evaluate(groups, pairs):
    guesses = Matcher(groups).predict([d for d, _ in pairs])
    return dict(Counter("miss" if not p else "correct" if clean(p) == clean(m) else "wrong"
                        for p, (_, m) in zip(guesses, pairs)))


def experiment(path):
    train, test = public("train"), public("test")
    base = catalog()
    known = {clean(g[1]) for g in base}
    markers = re.compile(r"\b(?:gmbh|deutschland|berlin|hamburg|münchen|munich|frankfurt|koeln|düsseldorf|lastschrift|kartenzahlung)\b|\.de\b", re.I)
    print("public rows, distinct brands, German markers, catalog brands shared",
          len(train + test), len({clean(m) for _, m in train + test}),
          sum(bool(markers.search(d)) for d, _ in train + test),
          len(known & {clean(m) for _, m in train + test}))
    seen = {clean(d) for d, _ in train}
    holdout = [(d, m) for d, m in test if clean(d) not in seen]
    public_groups = [("", m, d) for d, m in train]
    print("public held out", len(holdout), evaluate(base, holdout), evaluate(base + public_groups, holdout))
    if not path:
        return
    records = json.loads(path.read_text())
    labels = defaultdict(set)
    for row in records:
        labels[clean(row["descriptor"])].add(row["merchant"])
    assert all(len(v) == 1 for v in labels.values()), "Conflicting labels"
    rows = [(d, next(iter(ms))) for d, ms in labels.items() if d]
    counts = Counter(clean(m) for _, m in rows)
    # Exclude exact public descriptors. Generate synthetic aliases only from other confirmations.
    blocked = set(labels)
    external = [("", m, d) for d, m in train if clean(d) not in blocked]
    print("public overlap with confirmed merchants", len({clean(m) for _, m in train + test} & set(counts)))
    print("catalog", evaluate(base, rows), "catalog + public", evaluate(base + external, rows))
    results = defaultdict(Counter)
    generated = set()
    for d, m in rows:
        other = [(text, label) for text, label in rows if text != d]
        names = {label for _, label in other}
        personal = [("", label, text) for text, label in other]
        extra = []
        for label in sorted(names):
            aliases = variants(label)
            generated.update(aliases)
            extra.append(("", label, *sorted(aliases)))
        split = "repeat" if counts[clean(m)] > 1 else "single"
        original = evaluate(base + personal, [(d, m)])
        augmented = evaluate(base + personal + extra, [(d, m)])
        results[split, "personal"].update(original)
        results[split, "synthetic"].update(augmented)
        results[split, "fallback"].update(augmented if "miss" in original else original)
    print("distinct synthetic fields", len(generated))
    for k, v in results.items():
        print(k, dict(v))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--private", type=Path)
    experiment(parser.parse_args().private)
