"""Offline nearest-neighbor merchant identification with an abstention margin."""
import json
import subprocess
from collections import defaultdict

import numpy as np
from sklearn.feature_extraction.text import TfidfVectorizer

from benchmark import CACHE, examples, group, norm, scores, seed


def clean(text):
    return norm(text).replace(" ", "")


class Matcher:
    def __init__(self, groups):
        names = defaultdict(set)
        for _, name, *aliases in groups:
            for field in [name, *aliases]:
                if len(clean(field)) >= 3:
                    names[clean(field)].add(name)
        self.fields = sorted(names)
        self.labels = np.array([next(iter(names[f])) if len(names[f]) == 1 else ""
                                for f in self.fields])
        self.vector = TfidfVectorizer(analyzer="char", ngram_range=(2, 5), dtype=np.float32)
        self.index = self.vector.fit_transform(self.fields).T

    def predict(self, texts):
        fields = [clean(t) for t in texts]
        similarity = (self.vector.transform(fields) @ self.index).toarray()
        result = []
        for field, row in zip(fields, similarity):
            i = row.argmax()
            label = self.labels[i]
            runner = row[self.labels != label].max(initial=0)
            ratio = len(self.fields[i]) / max(len(field), 1)
            accept = (row[i] >= .75 and row[i] - runner >= .15 and .65 <= ratio <= 1.4
                      and (len(field) >= 6 or field == self.fields[i]))
            result.append(label if accept else "")
        return np.array(result)


def catalog():
    return json.loads(subprocess.check_output([CACHE / "detect", "--teacher"]))


def main():
    groups = catalog()
    matcher = Matcher(groups)
    # Challenge known identities with a spelling error not present in the index.
    cases = {}
    for _, name, *_ in groups:
        key = clean(name)
        if len(key) < 8:
            continue
        i = 1 + seed(key) % (len(key) - 2)
        typo = key[:i] + key[i+1] + key[i] + key[i+2:]
        if typo not in matcher.fields:
            cases.setdefault(typo, set()).add(name)
    pairs = [(k, next(iter(v))) for k, v in cases.items() if len(v) == 1]
    texts, labels = zip(*pairs)
    pred = matcher.predict(texts)
    data = examples()
    keys = sorted(set(data) - {group(f) for f in matcher.fields}, key=seed)[:3000]
    other = matcher.predict([data[k][0] for k in keys])
    report = {"identities": len(set(matcher.labels) - {""}), "typos": len(pairs),
              "typo_scores": scores(pred, np.array(labels)), "non_exact_public_names": len(keys),
              "non_exact_public_matches": int((other != "").sum())}
    print(json.dumps(report))
    (CACHE / "identity-report.json").write_text(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
