#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(awk -F'"' '/^version =/ {print $2}' pixi.toml)
grep -Fxq "comptime VERSION = \"$version\"" mojo/mojo_bindgen/_version.mojo
grep -Fxq "  version: \"$version\"" mojo/conda.recipe/recipe.yaml
[[ ${GITHUB_REF_TYPE:-} != tag || $GITHUB_REF_NAME == "v$version" ]]

mkdir -p mojo/build dist/release
work=$(mktemp -d "$PWD/mojo/build/package.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
export TMPDIR="$work"
archive=libclang_mojo-0.3.0-conda-channel.tar.gz
curl -fsSL --retry 3 "https://github.com/MoSafi2/mojo_libclang/releases/download/v0.3.0/$archive" -o "$work/$archive"
echo "550dc29ecf7b3ff6a4e9a2b354863741d192468db105ceeb72a83bb63cccc148  $work/$archive" | sha256sum -c -
tar -xzf "$work/$archive" -C "$work"
channel="$work/libclang_mojo-0.3.0-channel"

# Limit the source tree to build inputs. Never copy Pixi environments or outputs.
mkdir -p "$work/source"
cp --parents -r LICENSE pixi.{toml,lock} scripts/native_build.sh mojo/{main.mojo,mojo_bindgen,conda.recipe} "$work/source/"
rattler-build build --recipe "$work/source/mojo/conda.recipe/recipe.yaml" \
    --output-dir "$work/output" -c "file://$channel" -c https://conda.modular.com/max/ -c conda-forge
package=("$work/output/linux-64/mojo-bindgen-$version-"*.conda)
[[ ${#package[@]} == 1 && -f $package ]]
name=$(basename "$package")
sha=$(sha256sum "$package" | cut -d' ' -f1)
base="https://github.com/MoSafi2/mojo_bindgen/releases/download/v$version"
cp "$package" dist/release/
{
    sed '/^patchelf =/,$d' pixi.toml
    echo "mojo-bindgen = { url = \"$base/$name\", sha256 = \"$sha\" }"
} >dist/release/pixi.toml
(cd dist/release && sha256sum "$name" pixi.toml >SHA256SUMS)
