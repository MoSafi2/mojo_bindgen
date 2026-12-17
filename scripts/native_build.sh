#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
prefix=${1:-$PWD/mojo/build/prefix}
sdk=${CONDA_PREFIX:?Run through Pixi}
export MODULAR_HOME="$sdk/share/max" LD_LIBRARY_PATH="$sdk/lib"
mkdir -p "$prefix/bin" "$prefix/lib/mojo" mojo/build
exec 9>mojo/build/build.lock
flock 9
key=$(
    { mojo --version
      sha256sum scripts/native_build.sh pixi.lock "$sdk/lib/mojo/clang.mojoc"
      find mojo/mojo_bindgen mojo/main.mojo -name '*.mojo' -print0 | sort -z | xargs -0 sha256sum
    } | sha256sum
)
if [[ $# == 0 && -x "$prefix/bin/mojo-bindgen" && -s "$prefix/lib/mojo/mojo_bindgen.mojoc" &&
      -f mojo/build/key && $(cat mojo/build/key) == "$key" ]]; then
    exit 0
fi
stage=$(mktemp -d "$PWD/mojo/build/build.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
export TMPDIR="$stage"
mojo precompile --Werror -I "$sdk/lib/mojo" mojo/mojo_bindgen -o "$stage/mojo_bindgen.mojoc"
mojo build --Werror -O3 --target-cpu x86-64-v3 --num-threads 1 -I mojo mojo/main.mojo -o "$stage/mojo-bindgen"
patchelf --set-rpath '$ORIGIN/../lib' "$stage/mojo-bindgen"
mv "$stage/mojo-bindgen" "$prefix/bin/"
mv "$stage/mojo_bindgen.mojoc" "$prefix/lib/mojo/"
if [[ $# == 0 ]]; then echo "$key" >mojo/build/key; fi
