#!/usr/bin/env bash
# Run with pixi run bash scripts/benchmark.sh [executable] [repetitions]
set -euo pipefail
binary=${1:-mojo/build/prefix/bin/mojo-bindgen}
include=$PWD/examples/.pixi/envs/default/include
export LD_LIBRARY_PATH="$CONDA_PREFIX/lib"
export MOJO_BINDGEN_CLANG_LIBRARY_PATH="$CONDA_PREFIX/lib/libclang.so"
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
mkdir "$out/generated"
export TMPDIR="$out"
echo 'header,run,elapsed_ms,peak_kib,bytes,precompile_ms'
for header in "$include"/{sqlite3.h,cairo/cairo.h,png.h,zlib.h} tests/stress/fixtures/*/input.h; do
    for ((i=1; i<=${2:-3}; ++i)); do
        start=$(date +%s%N)
        "$binary" "$header" -I "$include" --no-doc-comments --diagnostics silent -o "$out/bindings.mojo" &
        pid=$!
        peak=0
        while [[ -r /proc/$pid/status ]]; do
            rss=$(awk '/^VmHWM:/ {print $2}' "/proc/$pid/status" 2>/dev/null || true)
            if (( rss > peak )); then peak=$rss; fi
            sleep 0.01
        done
        wait "$pid"
        elapsed=$((($(date +%s%N)-start)/1000000))
        cp "$out/bindings.mojo" "$out/generated/__init__.mojo"
        start=$(date +%s%N)
        mojo precompile --Werror "$out/generated" -o "$out/generated.mojoc"
        echo "$header,$i,$elapsed,$peak,$(stat -c %s "$out/bindings.mojo"),$((($(date +%s%N)-start)/1000000))"
    done
done
