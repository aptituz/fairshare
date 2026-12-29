"""Cache public business names and labels outside the checkout."""
import json
from pathlib import Path
from urllib.request import urlopen
import duckdb

CACHE = Path.home() / ".cache" / "fairshare-merchant-benchmark"
NSI = "31d2b3b128ac4bb2448fcb562b1e2e5399a27907"
RELEASE = "2026-12-16.0"
BASE = f"https://stac.overturemaps.org/{RELEASE}/places/place"

def get(url):
    with urlopen(url, timeout=60) as response:
        return json.load(response)

def places():
    db = duckdb.connect(config={"threads": 6})
    db.execute("INSTALL httpfs; LOAD httpfs")
    for part in ["00010", "00011", "00009"]:
        path = CACHE / f"{RELEASE}-taxonomy-{part}.parquet"
        if path.exists():
            db.execute("SELECT * FROM read_parquet(?) LIMIT 1", [str(path)])
            continue
        url = get(f"{BASE}/{part}/{part}.json")["assets"]["aws"]["href"]
        print("Reading", part, flush=True)
        db.execute("""COPY (SELECT names.primary AS merchant, taxonomy.primary AS label
            FROM read_parquet(?) WHERE bbox.xmin BETWEEN 5.85 AND 15.05
            AND bbox.ymin BETWEEN 47.25 AND 55.1 AND addresses[1].country='DE'
            AND confidence >= 0.8 AND names.primary IS NOT NULL
            AND taxonomy.primary IS NOT NULL) TO ? (FORMAT PARQUET)""", [url, str(path.with_suffix(".partial"))])
        path.with_suffix(".partial").replace(path)
        print(db.sql(f"select count(*) from '{path}'").fetchall(), flush=True)

BRANDS = {
    "shop/supermarket": "Supermarkt", "shop/bakery": "Bäckerei",
    "shop/electronics": "Elektronik", "shop/clothes": "Mode",
    "shop/chemist": "Drogerie", "shop/sports": "Sportgeschäft",
    "amenity/restaurant": "Restaurant", "amenity/fast_food": "Restaurant",
    "amenity/fuel": "Tankstelle", "amenity/cafe": "Café",
    "amenity/pharmacy": "Apotheke", "tourism/hotel": "Unterkunft",
    "leisure/fitness_centre": "Fitness", "amenity/parking": "Parken",
}

def brands():
    output = CACHE / f"brands-{NSI}.json"
    if output.exists():
        return
    pairs = []
    for group, label in BRANDS.items():
        data = get(f"https://raw.githubusercontent.com/osmlab/name-suggestion-index/{NSI}/data/brands/{group}.json")
        for item in data["items"]:
            tags = item.get("tags", {})
            region = item.get("locationSet", {})
            include = region.get("include", [])
            if "de" in region.get("exclude", []) or not any(x in include for x in ["de", "001", "150"]):
                continue
            for key in ["name", "brand", "name:de", "short_name"]:
                if tags.get(key):
                    pairs.append((tags[key], label))
    output.write_text(json.dumps(sorted(set(pairs)), ensure_ascii=False))

if __name__ == "__main__":
    CACHE.mkdir(parents=True, exist_ok=True)
    brands()
    places()
