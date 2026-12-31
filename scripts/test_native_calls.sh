#!/usr/bin/env bash
# Run generated bindings against the host C ABI with the root Pixi toolchain.
set -euo pipefail
root=$PWD
work=$(mktemp -d "$root/build/native-calls.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
cp packaging/conda/native_smoke.h tests/runtime/native_calls/* "$work/"
cd "$work"
bg=(bash "$root/scripts/native_exec.sh")
"${bg[@]}" --version
"${bg[@]}" native_smoke.h --abi strict -o direct_api.mojo
"${bg[@]}" by_value.h --target arm64-apple-macosx15.0 -o apple.mojo
"${bg[@]}" by_value.h --target aarch64-unknown-linux-gnu -o arm_linux.mojo
cc -fPIC -c impl.c -o impl.o
if [[ $(uname) == Darwin ]]; then
    library=$work/libnative.dylib
    cc -dynamiclib impl.o -o "$library"
else
    library=$work/libnative.so
    cc -shared impl.o -o "$library"
fi
"${bg[@]}" native_smoke.h --abi strict --link dynamic --library-path "$library" -o dynamic_api.mojo
flags=(-D ASSERT=all)
# Keep deprecations visible while exercising runtime behavior on nightly.
if [[ $(mojo --version) != *.dev* ]]; then flags+=(--Werror); fi
for opt in 0 3; do
    mojo build "${flags[@]}" -O"$opt" test_calls.mojo -Xlinker "$work/impl.o" -o calls
    ./calls
done
