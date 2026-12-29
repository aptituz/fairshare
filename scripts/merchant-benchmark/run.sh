#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
cache="$HOME/.cache/fairshare-merchant-benchmark"
mkdir -p "$cache"
src=../../ios/Fairshare/Features/DKB
cat "$src/MerchantDetector.swift" Teacher.swift > "$cache/MerchantDetector.swift"
swiftc -O "$src"/{DKBStatement,GermanMerchants,OpenEnrichment}.swift "$cache/MerchantDetector.swift" main.swift -o "$cache/detect"
export OPENBLAS_NUM_THREADS=1 VECLIB_MAXIMUM_THREADS=1
if [[ $# == 0 ]]; then python fetch.py; fi
python benchmark.py "$@"
