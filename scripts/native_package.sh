#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(awk -F'"' '/^version =/ {print $2; exit}' pixi.toml)
compiler=$(mojo --version | awk 'NR == 1 {print $2}')
[[ $compiler =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
grep -Fxq "comptime VERSION = \"$version\"" src/mojo_bindgen/_version.mojo
grep -Fxq "  version: \"$version\"" packaging/conda/recipe.yaml
mkdir -p build dist/release
work=$(mktemp -d "$PWD/build/package.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
export TMPDIR="$work"
mkdir "$work/source"
tar cf - LICENSE pixi.{toml,lock} scripts/native_build.sh src packaging/conda | tar xf - -C "$work/source"
recipe="$work/source/packaging/conda/recipe.yaml"
sed "s/^  mojo_version:.*/  mojo_version: \"$compiler\"/" packaging/conda/recipe.yaml >"$recipe"
rattler-build build --recipe "$recipe" --output-dir "$work/output" \
    -c "${BINDGEN_CHANNEL:-https://forge.mojolang.org}" -c https://conda.modular.com/max/ -c conda-forge
packages=("$work/output"/*/mojo-bindgen-"$version"-mojo"${compiler//./_}"_*.conda)
[[ ${#packages[@]} == 1 && -f ${packages[0]} ]]
cp "${packages[0]}" dist/release/
