#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
prefix=${1:-$PWD/build/prefix}
sdk=${CONDA_PREFIX:?Run through Pixi}
export MODULAR_HOME="$sdk/share/max" LD_LIBRARY_PATH="$sdk/lib"
mkdir -p "$prefix/bin" "$prefix/lib/mojo" build
exec 9>build/build.lock
flags=(--num-threads 1)
if [[ $(uname) == Linux ]]; then
    flock 9
    flags+=(--target-cpu x86-64-v3)
    hash_cmd=(sha256sum)
else
    hash_cmd=(shasum -a 256)
fi
key=$(
    { mojo --version
      "${hash_cmd[@]}" scripts/native_build.sh pixi.lock "$sdk/lib/mojo/clang.mojoc"
      find src/mojo_bindgen src/main.mojo -name '*.mojo' -exec "${hash_cmd[@]}" {} + | LC_ALL=C sort
    } | "${hash_cmd[@]}"
)
if [[ $# == 0 && -x "$prefix/bin/mojo-bindgen" && -s "$prefix/lib/mojo/mojo_bindgen.mojoc" &&
      -f build/key && $(cat build/key) == "$key" ]]; then
    exit 0
fi
stage=$(mktemp -d "$PWD/build/build.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
export TMPDIR="$stage"
mojo precompile --Werror -I "$sdk/lib/mojo" src/mojo_bindgen -o "$stage/mojo_bindgen.mojoc"
mojo build --Werror -O3 "${flags[@]}" -I src src/main.mojo -o "$stage/mojo-bindgen"
if [[ $(uname) == Linux ]]; then patchelf --set-rpath '$ORIGIN/../lib' "$stage/mojo-bindgen"; fi
mv "$stage/mojo-bindgen" "$prefix/bin/"
mv "$stage/mojo_bindgen.mojoc" "$prefix/lib/mojo/"
if [[ $# == 0 ]]; then echo "$key" >build/key; fi
