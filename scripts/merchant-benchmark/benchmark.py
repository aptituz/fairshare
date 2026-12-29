"""Offline evaluation using only public POIs, public brands and invented transaction wrappers."""
import argparse
import collections
import hashlib
import json
import re
import subprocess
import unicodedata

import duckdb
import numpy as np
from sklearn.feature_extraction.text import HashingVectorizer, TfidfTransformer
from sklearn.linear_model import SGDClassifier

from fetch import CACHE, NSI, RELEASE

TYPES = {
    "bakery": "Bäckerei", "cafe": "Café", "coffee_shop": "Café",
    "grocery_store": "Supermarkt", "organic_grocery_store": "Supermarkt",
    "hotel": "Unterkunft", "gas_station": "Tankstelle", "pharmacy": "Apotheke",
    "electronics_store": "Elektronik", "parking": "Parken", "parking_garage": "Parken",
    "gym": "Fitness", "clothing_store": "Mode", "sporting_goods_store": "Sportgeschäft",
    "drugstore": "Drogerie", "restaurant": "Restaurant",
}

def norm(name):
    text = unicodedata.normalize("NFKD", name.casefold()).encode("ascii", "ignore").decode()
    return " ".join(re.findall("[a-z]+", text))

def group(name):
    # Combine terminal numbers, punctuation, and legal-suffix variants before splitting.
    return re.sub(r"\b(gmbh|co|kg|ag|filiale|ohg|mbh|ug)\b", "", norm(name)).replace(" ", "")

def seed(key):
    return int(hashlib.sha256(key.encode()).hexdigest()[:12], 16)

def unique(pairs):
    result = {}
    for name, label in pairs:
        key = group(name)
        if len(key) < 4 or len(name) > 85 or re.search(r"[\n\r@]|\d{6}", name):
            continue
        if key in result and result[key][1] != label:
            result[key] = ("", None)
        elif key not in result or len(name) < len(result[key][0]):
            result[key] = (name, label)
    return {k: v for k, v in result.items() if v[1]}

def examples():
    paths = sorted(CACHE.glob(f"{RELEASE}-taxonomy-*.parquet"))
    rows = duckdb.execute("""SELECT DISTINCT merchant, label FROM read_parquet(?)
        WHERE label IN (SELECT unnest(?)) OR ends_with(label, '_restaurant')
        ORDER BY merchant, label""", [list(map(str, paths)), list(TYPES)]).fetchall()
    return unique((name, TYPES.get(label, "Restaurant")) for name, label in rows)

def variants(name, key):
    # Keep one unmodified input and three artificial statement-style descriptions.
    name = " ".join(name.split())
    return [name, "Kartenzahlung\\n" + name.upper().replace(" ", ".") + "/TEST",
            "PAYPAL *" + name.upper().replace(" ", "")[:19],
            "Basislastschrift\\n" + name[:24] + " " + str(seed(key) % 10000)]

def party(text):
    return text.split("\\n")[-1].removeprefix("PAYPAL *").removesuffix("/TEST")

def scores(pred, y):
    mask = pred != ""
    return {"suggested": int(mask.sum()), "correct": int((pred == y).sum()),
            "wrong": int(((pred != y) & mask).sum()), "coverage": round(float(mask.mean()), 4),
            "precision": round(float((pred[mask] == y[mask]).mean()), 4) if mask.any() else None}

def strategies(base, ml):
    return {"rules": base, "model": ml,
            "model_first": np.where(ml != "", ml, base),
            "rules_first": np.where(base != "", base, ml)}

def overlap(base, ml):
    both = (base != "") & (ml != "")
    return {"agree": int((both & (base == ml)).sum()),
            "disagree": int((both & (base != ml)).sum()),
            "rules_only": int(((base != "") & (ml == "")).sum()),
            "model_only": int(((base == "") & (ml != "")).sum()),
            "neither": int(((base == "") & (ml == "")).sum())}

def bank_variants(name):
    text = norm(name.replace("ä", "ae").replace("ö", "oe").replace("ü", "ue"))
    joined = text.replace(" ", "")
    short = re.sub(r"markt|versicherung|gesellschaft|apotheke|backerei",
                   lambda m: {"markt": "mkt", "versicherung": "vers", "gesellschaft": "ges",
                              "apotheke": "apo", "backerei": "back"}[m[0]], text)
    return [text, short, joined[:18], "ec " + text[:20], "pos " + joined[:16],
            text + " gmbh co kg", " ".join(w[:5] for w in text.split()),
            joined[:4] + joined[5:] if len(joined) >= 9 else joined]


def teaching_rows(groups, held_out, labels, data, expanded=False):
    pairs = []
    for label, *names in groups:
        if label not in labels or any(group(n) in held_out for n in names):
            continue
        for name in names:
            compact = name.replace(" ", "")
            fields = [name, compact, name[:15], compact[:12], name.replace("ü", "ue"),
                          name + " Filiale 4711", "SUMUP *" + name, name + ".Musterstadt"]
            for field in fields + (bank_variants(name) if expanded else []):
                key = group(field)
                if len(key) < 3 or key in held_out or (key in data and data[key][1] != label):
                    continue
                pairs.append((norm(field), label))
    # Drop ambiguous normalized descriptors rather than picking a winner.
    choices = collections.defaultdict(set)
    for field, label in pairs:
        choices[field].add(label)
    return [(field, next(iter(types))) for field, types in sorted(choices.items()) if len(types) == 1]

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--teacher", action="store_true")
    parser.add_argument("--expanded", action="store_true")
    args = parser.parse_args()
    expanded = args.expanded
    teacher = args.teacher or expanded
    prefix = "expanded-" if expanded else "teacher-" if teacher else ""
    data = examples()
    brands = unique(json.loads((CACHE / f"brands-{NSI}.json").read_text()))
    by_type = collections.defaultdict(list)
    for k, (_, label) in data.items():
        by_type[label].append(k)
    train, valid, test = [], [], []
    for label, keys in sorted(by_type.items()):
        keys.sort(key=seed)
        if len(keys) < 250:
            continue
        # A fixed cap prevents restaurants from dominating the experiment.
        n = min(300, len(keys) // 10)
        test.extend(keys[:n])
        valid.extend(keys[n:2*n])
        train.extend(keys[2*n:2*n+20000])
    print("counts", len(data), len(train), len(valid), len(test), len(brands), flush=True)
    # A frozen external dictionary may know holdout names. Never fit the ML model on them.
    vector = HashingVectorizer(analyzer="char_wb", ngram_range=(3, 5), n_features=131072,
                               alternate_sign=False, norm=None, dtype=np.float32)
    tfidf = TfidfTransformer(sublinear_tf=True)
    def features(texts):
        return vector.transform(norm(party(t)) for t in texts)
    from itertools import chain
    targets = np.repeat([data[k][1] for k in train], 4)
    rows = []
    if teacher:
        groups = json.loads(subprocess.check_output([CACHE / "detect", "--types" if expanded else "--teacher"]))
        labels = {g[0] for g in groups} if expanded else set(targets)
        rows = teaching_rows(groups, set(valid + test), labels, data, expanded)
        assert rows and not {group(field) for field, _ in rows}.intersection(valid + test)
        print("teacher examples", len(rows), flush=True)
        targets = np.concatenate([targets, [label for _, label in rows]])
    x = features(chain((v for k in train for v in variants(data[k][0], k)),
                       (field for field, _ in rows)))
    model = SGDClassifier(loss="log_loss", alpha=0.000003, random_state=42, max_iter=25, tol=0.0005)
    weights = None
    if expanded:
        model.set_params(n_jobs=4)
        weights = np.ones(len(targets), dtype=np.float32)
        weights[-len(rows):] = 8
    model.fit(tfidf.fit_transform(x), targets, sample_weight=weights)
    print("fitted", model.coef_.nbytes + tfidf.idf_.nbytes + model.intercept_.nbytes, flush=True)

    def evaluate(keys):
        texts = [variants(data[k][0], k)[seed("format"+k) % 4] for k in keys]
        y = np.array([data[k][1] for k in keys])
        result = subprocess.run([CACHE / "detect"], input="\n".join(texts)+"\n",
                                text=True, capture_output=True, check=True)
        base = np.array(result.stdout.splitlines())
        assert len(base) == len(keys)
        wide = np.array([b or brands.get(group(party(t)), ("", ""))[1] for t, b in zip(texts, base)])
        probs = model.predict_proba(tfidf.transform(features(texts)))
        return y, base, wide, model.classes_[probs.argmax(axis=1)], probs.max(axis=1)

    y, _, wide, prediction, confidence = evaluate(valid)
    threshold = 1.01
    for cut in np.arange(50, 100) / 100:
        selected = (wide == "") & (confidence >= cut)
        if selected.sum() >= 50 and (prediction[selected] == y[selected]).mean() >= .95:
            threshold = float(cut)
            break
    y, base, wide, prediction, confidence = evaluate(test)
    extra = np.where((wide == "") & (confidence >= threshold), prediction, "")
    report = {"training_names": len(train), "validation_names": len(valid), "test_names": len(test),
              "threshold": threshold, "baseline": scores(base,y), "expanded": scores(wide,y),
              "hybrid": scores(np.where(extra != "", extra, wide),y), "ml_only_additions": scores(extra,y),
              "by_type": {str(t): scores(extra[y == t], y[y == t]) for t in np.unique(y)}}
    if teacher:
        report["teacher_examples"] = len(rows)
        report["fixed_cutoff_model"] = scores(np.where(confidence >= .8, prediction, ""), y)
    ml = np.where(confidence >= threshold, prediction, "")
    conflict = (base != "") & (ml != "") & (base != ml)
    report["comparison"] = {k: scores(v, y) for k, v in strategies(base, ml).items()}
    report["overlap"] = overlap(base, ml)
    report["conflicts_correct"] = {k: int((conflict & (v == y)).sum())
                                   for k, v in [("rules", base), ("model", ml)]}
    if expanded:
        report["types"] = list(model.classes_)
        report["teacher_weight"] = 8
    # Negative controls are public POIs in unrelated sectors, kept out of model fitting.
    paths = sorted(CACHE.glob(f"{RELEASE}-taxonomy-*.parquet"))
    others = duckdb.execute("""SELECT DISTINCT merchant, label FROM read_parquet(?)
        WHERE label IN ('dentist', 'lawyer', 'bank', 'car_dealer', 'veterinarian',
                        'museum', 'cinema', 'florist', 'hair_salon', 'library')
        ORDER BY merchant, label""", [list(map(str, paths))]).fetchall()
    negatives = unique(others)
    control = sorted(negatives.keys() - data.keys(), key=seed)[:2000]
    for k in control:
        data[k] = (negatives[k][0], "other")
    _, rules, unknown, guess, conf = evaluate(control)
    report["control_in_scope_predictions"] = {
        k: int(np.isin(v, list(TYPES.values())).sum())
        for k, v in strategies(rules, np.where(conf >= threshold, guess, "")).items()}
    report["controls"] = {"total": len(control), "unanswered": int((unknown == "").sum()),
                          "ml_false_positives": int(((unknown == "") & (conf >= threshold)).sum())}
    if expanded:
        # Some previous controls now have supported labels, e.g. museums.
        report["controls"] = {"total": len(control), "original_type_predictions":
                              report["control_in_scope_predictions"]["model"]}
    report["diagnostics"] = {str(c): scores(np.where((wide == "") & (confidence >= c), prediction, ""), y)
                             for c in [0.5, 0.8, 0.9, 0.95, 0.99]}
    print(json.dumps(report, ensure_ascii=False))
    (CACHE / (prefix + "report.json")).write_text(json.dumps(report, indent=2, ensure_ascii=False))
    np.savez_compressed(CACHE / (prefix + "model.npz"), labels=model.classes_, weights=model.coef_,
                        intercept=model.intercept_, idf=tfidf.idf_, threshold=threshold)

if __name__ == "__main__":
    main()
