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
    if [[ $(uname -m) == x86_64 ]]; then flags+=(--target-cpu x86-64-v3); fi
    hash_cmd=(sha256sum)
else
    hash_cmd=(shasum -a 256)
fi
key=$(
    { mojo --version
      "${hash_cmd[@]}" scripts/native_build.sh pixi.lock
      find "$sdk/lib/mojo/clang" src/mojo_bindgen src/main.mojo -name '*.mojo' -exec "${hash_cmd[@]}" {} + | LC_ALL=C sort
    } | "${hash_cmd[@]}"
)
if [[ $# == 0 && -x "$prefix/bin/mojo-bindgen" && -s "$prefix/lib/mojo/mojo_bindgen/__init__.mojo" &&
      -f build/key && $(cat build/key) == "$key" ]]; then
    exit 0
fi
stage=$(mktemp -d "$PWD/build/build.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
export TMPDIR="$stage"
# Importable modules must be compiled by the consumer's Mojo compiler.
cp -R src/mojo_bindgen "$stage/"
mojo build -O3 "${flags[@]}" -I src src/main.mojo -o "$stage/mojo-bindgen"
if [[ $(uname) == Linux ]]; then patchelf --set-rpath '$ORIGIN/../lib' "$stage/mojo-bindgen"; fi
mv "$stage/mojo-bindgen" "$prefix/bin/"
if [[ $# == 0 ]]; then
    # Retire only the previous generated module in the checkout's build prefix.
    for old in "$prefix/lib/mojo/mojo_bindgen" "$prefix/lib/mojo/mojo_bindgen.mojoc"; do
        if [[ -e $old ]]; then mv "$old" "$stage/previous-${old##*/}"; fi
    done
fi
mv "$stage/mojo_bindgen" "$prefix/lib/mojo/"
if [[ $# == 0 ]]; then echo "$key" >build/key; fi
