# Merchant classification experiment

Run from this directory on a Mac with Xcode selected and Python 3.12.

```sh
uv venv --python 3.12 "$HOME/.cache/fairshare-ml-env"
source "$HOME/.cache/fairshare-ml-env/bin/activate"
uv pip install -r requirements.txt
./run.sh
```

The first run downloads public data using DuckDB httpfs and HTTPS. All cache
files, Swift executable, model.npz and report.json live under
~/.cache/fairshare-merchant-benchmark. No account, statement, or private input
is required. Delete that directory to clear local artifacts. The app does
not load the model. The NPZ contains float weights, intercepts, IDF, labels
and threshold. Inference also requires the exact text cleaning, scikit-learn
hashing and TF-IDF settings in benchmark.py.

## Sources

- [Overture Places](https://docs.overturemaps.org/guides/places/), December 2026
  release, German addresses in three overlapping geographic partitions.
  Read primary names and taxonomy, requiring existence confidence >= 0.8.
  Confidence is not category accuracy. See source-specific CDLA Permissive
  2.0 and Apache 2.0 [attribution guidance](https://docs.overturemaps.org/attribution/).
- [Name Suggestion Index](https://github.com/osmlab/name-suggestion-index),
  pinned in fetch.py. Use name, brand, German name and short name for
  Germany, Europe or global entries. This simplified filter does not evaluate
  regional polygons. Retain the [BSD notice](https://github.com/osmlab/name-suggestion-index/blob/31d2b3b128ac4bb2448fcb562b1e2e5399a27907/LICENSE.md)
  before distributing a derived catalog. No source data or weights are bundled.

## Method and limitations

Group by normalized name before splitting. Remove groups with conflicting mapped
labels. Per class reserve up to 300 names each for validation and test and cap
training at 20,000 names. The split separates normalized full names, not entire
chains. Different branch names can cross splits. Generate four training variants
and one deterministic test variant per held-out name. Examples use invented
transaction wrappers, not extracted statements.

Compare the production Swift business-type detector with exact NSI fallback
and then a hashed character 3–5 gram linear model on residual cases.
The dictionary is frozen independently of the split. Choose the lowest
validation score cutoff giving at least 95% precision on 50 or more extra
answers. If none qualifies, abstain. Scores are not calibrated probabilities.
Coverage counts answered rows over all rows. Precision counts agreements with
Overture over answered rows. Wrong includes disagreements with imperfect labels.
The control set probes false positives on unrelated industries. It is not
part of threshold selection. No personal budget labels are predicted.

## Comparing precedence

The comparison uses the same held-out rows and fixed validation cutoff for
all four strategies. It omits the extra NSI dictionary so only the production
rules and model vary. First means the other method fills abstentions.
Overlap counts distinguish conflicts from additional answers. For unrelated
industries, control_in_scope_predictions counts only predictions of one of
the 13 model classes. Production rules can correctly identify other types.
This measures business types only. It cannot evaluate canonical merchant names.

## Weak supervision experiment

After the baseline run, use `./run.sh --teacher` with the same environment
and cached public inputs. Run `python -m unittest test_teacher` for the
training filters. The Swift extension in Teacher.swift is appended to a
cached copy of the detector so it can read private aliases without changing
production visibility. Types come from the canonical name or catalog group.
Only the baseline classes participate. Synthetic examples include joined
names, truncation, branch suffixes and processor prefixes. Normalization
removes digits, so terminal numbers alone do not add distinct examples.

Exclude an entire catalog entry if any of its names matches a validation or
test group. Filter generated variants again, remove conflicting normalized
labels, and prefer existing public labels. This protects full-name splits,
though related branches may still overlap. The experiment keeps the same
split and model settings, recalculates the validation threshold and also
reports model scores at the baseline cutoff of 0.80. Cache outputs use the
teacher- prefix. Only public aggregate metrics belong in teacher-results.json.

## Expanded experiment

Run `./run.sh --expanded` after the baseline, then `python identity.py`.
The first command adds the catalog, detector keywords and synthetic contextual
examples. Each distinct teacher example receives sample weight 8. Variations
include shortened words, legal forms, character deletion and umlaut spelling.
The validation procedure and original 13-class public test remain unchanged.
The test cannot establish precision on the additional types. The control
count tracks original-class predictions because some formerly unrelated
industries now belong to supported classes. Model files stay in the cache.

The independent identity experiment fits a character TF-IDF nearest-neighbor
index on catalog names and aliases. It rejects ambiguous, low-similarity and
length-mismatched candidates. It tests adjacent transpositions absent from
the index on known names of at least eight letters. The 3,000 public names
outside the exact catalog may include related branches. Matches there are
unverified, so they are not counted as errors. Neither model is loaded by iOS.

## Catalog size experiment

After rebuilding the Swift helper with run.sh, run
`python compact.py /absolute/path/outside/checkout/export.json`.
This requires cached public Places partitions. The script keeps private
descriptions in memory, prints only aggregate counts, and measures zlib
level 3 bytes for sorted normalized key and display name pairs. Sizes exclude
any lookup index. Repeated counts refer to source rows, not verified branches.
The Swift baseline receives the first exported wording per normalized key,
without personal corrections. It includes built-in identity suggestions.
Exact public matches fill blanks only. Scoring compares normalized identities,
so it does not measure display spelling or business type. The export is a
small selected sample and some confirmations accepted existing predictions.

## Open Enrichment fallback

Run `python3 open_enrichment.py` to regenerate the Swift rules from the pinned
[Open Enrichment](https://github.com/steveharrison/openenrichment/tree/564abe1b88b023d090d678ad0b7e30ed9cc204c7)
CC0 data for Germany, Spain and global merchants. Review regexes and MCC
overrides before updating the revision. No CSV or example descriptions are saved.
Pass the detector executable from run.sh as the first argument to evaluate
instead. This uses synthetic card headings and compares case-folded names
without punctuation or spaces. It measures coverage on the source's own
examples, not generalization to independent statements.

Of 549 examples, exact matches rose from 248 to 455 and missing predictions
fell from 243 to 36. Other predictions include parent brands and spelling variants.
