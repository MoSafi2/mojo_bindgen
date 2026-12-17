#!/usr/bin/env bash
set -euo pipefail
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
shopt -s globstar nullglob
# One file per invocation avoids the formatter's multiprocessing dependency.
cd "$repo_root"
for source in src/**/*.mojo \
    tests/{acceptance,compile_fail,drivers,examples,runtime,suites,support,unit}/**/*.mojo \
    packaging/conda/*.mojo; do
    mblack --quiet --line-length 100 "$@" "${source}"
done
