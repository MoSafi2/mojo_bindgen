#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
prefix=${1:-$PWD/build/prefix}
sdk=${CONDA_PREFIX:?Run through Pixi}
export MODULAR_HOME="$sdk/share/max" LD_LIBRARY_PATH="$sdk/lib"
mkdir -p "$prefix/bin" "$prefix/lib/mojo" build
exec 9>build/build.lock
if [[ $(uname) == Linux ]]; then flock 9; fi
key=$(
    { mojo --version
      sha256sum scripts/native_build.sh pixi.lock "$sdk/lib/mojo/clang.mojoc"
      find src/mojo_bindgen src/main.mojo -name '*.mojo' -print0 | sort -z | xargs -0 sha256sum
    } | sha256sum
)
if [[ $# == 0 && -x "$prefix/bin/mojo-bindgen" && -s "$prefix/lib/mojo/mojo_bindgen.mojoc" &&
      -f build/key && $(cat build/key) == "$key" ]]; then
    exit 0
fi
stage=$(mktemp -d "$PWD/build/build.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
export TMPDIR="$stage"
mojo precompile --Werror -I "$sdk/lib/mojo" src/mojo_bindgen -o "$stage/mojo_bindgen.mojoc"
cpu=()
if [[ $(uname) == Linux ]]; then cpu=(--target-cpu x86-64-v3); fi
mojo build --Werror -O3 "${cpu[@]}" --num-threads 1 -I src src/main.mojo -o "$stage/mojo-bindgen"
if [[ $(uname) == Linux ]]; then patchelf --set-rpath '$ORIGIN/../lib' "$stage/mojo-bindgen"; fi
mv "$stage/mojo-bindgen" "$prefix/bin/"
mv "$stage/mojo_bindgen.mojoc" "$prefix/lib/mojo/"
if [[ $# == 0 ]]; then echo "$key" >build/key; fi
