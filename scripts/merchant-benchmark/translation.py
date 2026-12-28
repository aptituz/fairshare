"""Translate public transaction fields locally, preserving labels and identifiers."""
import argparse
import json
import re
from collections import defaultdict
from pathlib import Path

from augmentation import public, evaluate, clean, catalog

WORDS = {
    "INST XFER": "SOFORTÜBERWEISUNG", "PURCHASE": "KARTENZAHLUNG",
    "SUBSCR": "ABO", "SUBSCRIPTION": "ABONNEMENT", "ENTMT": "UNTERHALTUNG",
    "GROCERY": "LEBENSMITTEL", "FOOD": "ESSEN", "RETAIL": "EINZELHANDEL",
    "TECH": "TECHNIK", "GAMING": "SPIELE", "MUSIC": "MUSIK", "RIDE": "FAHRT",
    "PAYMENT": "ZAHLUNG", "REFUND": "ERSTATTUNG", "TRANSFER": "ÜBERWEISUNG",
    "RECURRING": "WIEDERKEHREND", "DEBIT": "BELASTUNG", "CREDIT": "GUTSCHRIFT",
    "TRAVEL": "REISE", "DELIVERY": "LIEFERUNG", "FUEL": "KRAFTSTOFF",
    "CLOTHING": "BEKLEIDUNG", "ELECTRONICS": "ELEKTRONIK", "INSURANCE": "VERSICHERUNG",
}
TOKEN = re.compile(r"(?<![\w./:*])(" + "|".join(WORDS) + r")(?![\w./:])", re.I)


def translate(text, merchant):
    protected = set(re.findall(r"\w+", merchant.upper()))
    def replace(match):
        key = match[0].upper()
        return match[0] if protected.intersection(key.split()) else WORDS[key]
    return TOKEN.sub(replace, text.replace("DES:INST XFER ", "DES:SOFORTÜBERWEISUNG "))


def party(text):
    # Extract the counterparty from known public templates without consulting labels.
    fields = text.split("|")
    if len(fields) >= 6 and fields[0].startswith("**ID"):
        return fields[4]
    paypal = re.search(r"\bID:(.+?) INDN:", text)
    if paypal:
        return paypal[1]
    return re.split(r"\s+\d{2}/\d{2}\b", text, maxsplit=1)[0]


def run(path):
    train, test = public("train"), public("test")
    german = [(translate(d, m), m) for d, m in train]
    print("changed train/test", sum(a != b for a, b in zip(train, german)),
          sum(translate(d, m) != d for d, m in test))
    base = catalog()
    groups = {"English": train, "German": german, "German party": [(party(d), m) for d, m in german]}
    seen = {clean(d) for rows in groups.values() for d, _ in rows}
    held = [(translate(d, m), m) for d, m in test if clean(translate(d, m)) not in seen]
    def compare(rows):
        blocked = {clean(d) for d, _ in rows}
        print("catalog", len(rows), evaluate(base, rows))
        for label, pairs in groups.items():
            additions = [("", m, d) for d, m in pairs if clean(d) not in blocked]
            print(label, evaluate(base + additions, rows))
    compare(held)
    if path:
        labels = defaultdict(set)
        for record in json.loads(path.read_text()):
            labels[clean(record["descriptor"])].add(record["merchant"])
        assert all(len(v) == 1 for v in labels.values()), "Conflicting labels"
        compare([(d, next(iter(v))) for d, v in labels.items() if d])


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--private", type=Path)
    run(parser.parse_args().private)
