#!/usr/bin/env bash
# Test from a clean project with the requested compiler and no checkout imports.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
version=$(awk -F'"' '/^version =/ {print $2; exit}' pixi.toml)
compiler=${MOJO_VERSION:-1.3.0}
case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) platform=linux-64 ;;
    Linux-aarch64) platform=linux-aarch64 ;;
    Darwin-arm64) platform=osx-arm64 ;;
    *) exit 1 ;;
esac
platform_spec="\"$platform\""
if [[ $platform == linux-* ]]; then
    platform_spec="{ name = \"native-linux\", subdir = \"$platform\", glibc = \"2.35\" }"
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp packaging/conda/{test_import.mojo,native_smoke.h,test_libraries.mojo} "$work/"
cd "$work"
unset MOJO_PKG_PATH MOJO_BINDGEN_CLANG_LIBRARY_PATH MODULAR_HOME LD_LIBRARY_PATH CONDA_PREFIX
if [[ ${1:-} == github ]]; then
    base="https://github.com/MoSafi2/mojo_bindgen/releases/download/v$version"
    curl -fsSL --retry 3 "$base/pixi-$compiler.toml" -o pixi.toml
else
    dependency="\"==$version\""
    if [[ ${1:-} != forge ]]; then
        path="$root/dist/release/mojo-bindgen-$version-mojo${compiler//./_}_${platform//-/_}_0.conda"
        digest=$(shasum -a 256 "$path" | cut -d' ' -f1)
        dependency="{ url = \"file://$path\", sha256 = \"$digest\" }"
    fi
    cat >pixi.toml <<TOML
[workspace]
name = "installed"
channels = ["${BINDGEN_CHANNEL:-https://forge.mojolang.org}", "https://conda.modular.com/max", "conda-forge"]
platforms = [$platform_spec]
[dependencies]
mojo = "==$compiler"
mojo-bindgen = $dependency
TOML
fi
pixi install
pixi run --locked mojo --version | grep -F "Mojo $compiler "
pixi run --locked mojo-bindgen --version | grep -F "$version"
pixi run --locked mojo-bindgen native_smoke.h -o bindings.mojo
grep -q native_accept bindings.mojo
pixi run --locked bash -ec '
    test "$(mojo-bindgen --print-mojo-path)" = "$CONDA_PREFIX/lib/mojo"
    test -f "$CONDA_PREFIX/lib/mojo/clang/__init__.mojo"
    test -f "$CONDA_PREFIX/lib/mojo/mojo_bindgen/__init__.mojo"
    mojo build -O0 test_import.mojo -o consumer
    ./consumer
'
pixi add zlib libsqlite
pixi run --locked bash -ec '
    mojo-bindgen "$CONDA_PREFIX/include/zlib.h" --allow compressBound --link dynamic --library z -o z_api.mojo
    mojo-bindgen "$CONDA_PREFIX/include/sqlite3.h" --allow sqlite3_libversion_number --link dynamic --library sqlite3 -o sqlite_api.mojo
    for level in 0 3; do
        mojo build -O"$level" test_libraries.mojo -o libraries
        ./libraries
    done
'
