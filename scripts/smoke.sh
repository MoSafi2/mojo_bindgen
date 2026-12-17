#!/usr/bin/env bash
set -euo pipefail
root=$PWD
work=$(mktemp -d "$root/mojo/build/smoke.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
cp mojo/conda.recipe/{test_import.mojo,native_smoke.h} "$work/"
export TMPDIR="$work" LD_LIBRARY_PATH="$CONDA_PREFIX/lib"
export MOJO_BINDGEN_CLANG_LIBRARY_PATH="$CONDA_PREFIX/lib/libclang.so"
bg=$root/mojo/build/prefix/bin/mojo-bindgen
cd "$work"
"$bg" --help >help
grep -q -- '--public-header' help
[[ $("$bg" --version) == "mojo-bindgen $(awk -F'"' '/^version =/ {print $2}' "$root/pixi.toml")" ]]
imports=$("$bg" --print-mojo-path)
test -s "$imports/mojo_bindgen.mojoc"
"$bg" native_smoke.h --dump-cir cir.json --dump-mojo-ir ir.json --layout-tests layout.mojo >out.mojo
jq -e . cir.json ir.json >/dev/null
grep -q native_accept out.mojo
test -s layout.mojo
"$bg" native_smoke.h --link-mode owned-dl-handle --library-path libnative.so -o loaded.mojo
grep -q native_accept loaded.mojo
"$bg" native_smoke.h --print-clang-args -D FEATURE=1 | jq -e 'any(.[]; contains("FEATURE=1"))'
code=0
"$bg" native_smoke.h --unknown value 2>err || code=$?
[[ $code == 2 ]]
grep -q 'unknown option' err
code=0
"$bg" missing.h -o missing.mojo 2>err || code=$?
[[ $code == 1 && ! -e missing.mojo ]]
mojo build --Werror -O0 -I "$imports" test_import.mojo -o test_import
./test_import
