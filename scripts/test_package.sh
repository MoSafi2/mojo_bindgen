#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../dist/release"
sha256sum -c SHA256SUMS
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sed "s|https://github.com/MoSafi2/mojo_bindgen/releases/download/v[^/]*/|file://$PWD/|" pixi.toml >"$work/pixi.toml"
cp ../../mojo/conda.recipe/{test_import.mojo,native_smoke.h} "$work/"
cd "$work"
pixi install
pixi run --locked mojo-bindgen native_smoke.h -o bindings.mojo
grep -q native_accept bindings.mojo
pixi run --locked bash -ec '
    test "$(mojo-bindgen --print-mojo-path)" = "$CONDA_PREFIX/lib/mojo"
    export MOJO_BINDGEN_CLANG_LIBRARY_PATH="$CONDA_PREFIX/lib/libclang.so"
    mojo build --Werror -O0 test_import.mojo -o consumer
    ./consumer
'
