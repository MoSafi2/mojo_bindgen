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

# Ordered driver arguments and values that resemble top-level switches.
"$bg" native_smoke.h -U FLAG -DFLAG=2 -I/a=b --clang-arg --version --print-clang-args |
    jq -e 'index("-UFLAG") < index("-DFLAG=2") and index("-I/a=b") and index("--version")'
for flags in '--target=aarch64-linux-gnu' '--sysroot=/example/sdk' '--clang-arg=-nostdinc'; do
    "$bg" native_smoke.h "$flags" --print-clang-args | jq -e 'all(.[]; startswith("-I") | not)'
done
cat >names.h <<'HEADER'
int guard(int lambda);
int guard_(void);
int lambda(void);
int unknown();
int known(void);
int redeclared();
int redeclared(int);
typedef int (*OldCallback)();
HEADER
"$bg" names.h --std c11 --link-mode owned-dl-handle --link-mode external-call \
    --dump-cir names.json -o names.mojo
grep -q 'def guard_(' names.mojo
grep -q 'def guard__(' names.mojo
grep -q 'def lambda_(' names.mojo
grep -q 'external_call\["guard"' names.mojo
grep -q 'def known()' names.mojo
grep -q 'def redeclared(' names.mojo
if grep -q '^def unknown(' names.mojo; then exit 1; fi
jq -e '[.. | objects | select(.has_prototype == false)] | length >= 2' names.json
mkdir generated
cp names.mojo generated/__init__.mojo
mojo precompile --Werror generated -o generated.mojoc

code=0
"$bg" names.h --std c11 --strict-abi --report report.json --diagnostics json \
    --diagnostics-output warnings.json -o rejected.mojo || code=$?
[[ $code == 1 && ! -e rejected.mojo ]]
jq -e '.abi_issues >= 2 and any(.diagnostics[]; .stage == "abi" and .decl_id == "unknown")' report.json
jq -e 'any(.[]; .stage == "abi")' warnings.json
"$bg" names.h --std c11 --no-warn-abi --diagnostics json --diagnostics-output quiet.json >/dev/null
jq -e 'all(.[]; .stage != "abi")' quiet.json
cat >forward.h <<'HEADER'
union Pending;
extern union Pending *p;
/// lowercase fragment
int forward_call(union Pending *value);
HEADER
"$bg" forward.h -o generated/__init__.mojo
grep -q 'struct Pending:' generated/__init__.mojo
mojo precompile --Werror generated -o generated.mojoc
cat >promotion.h <<'HEADER'
int probe(int fixed, ...);
HEADER
cat >promotion.c <<'C'
#include <stdarg.h>
int probe(int fixed,...) {
 va_list ap; va_start(ap,fixed);
 int a=va_arg(ap,int), b=va_arg(ap,int), c=va_arg(ap,int), d=va_arg(ap,int), e=va_arg(ap,int);
 double f=va_arg(ap,double); va_end(ap);
 return fixed==6 && a==-120 && b==255 && c==-32000 && d==65535 && e==1 && f==1.125;
}
C
"$bg" promotion.h -o promotion.mojo
cc -c promotion.c -o promotion.o
cat >check.mojo <<'MOJO'
from std.testing import assert_equal
from std.ffi import c_int
from promotion import probe

def main() raises:
    assert_equal(probe(c_int(6), Int8(-120), UInt8(255), Int16(-32000),
                       UInt16(65535), True, Float32(1.125)), c_int(1))
MOJO
for opt in 0 3; do
    mojo build --Werror -O"$opt" check.mojo -Xlinker "$PWD/promotion.o" -o check
    ./check
done
bash "$root/scripts/check_aggregates.sh" "$bg"
cat >foreign.h <<'HEADER'
typedef struct Details { int value; } Details;
typedef Details *Handle;
int internal_api(void);
#define PRIVATE_FLAG 17
HEADER
cat >public.h <<'HEADER'
#include "foreign.h"
#define API_FLAG 42
int use_handle(Handle value);
int other_api(void);
HEADER
echo 'int extra_api(void);' >extra.h
"$bg" public.h --public-header extra.h --header-scope public --blocklist other_api -o public.mojo
grep -q '^def extra_api(' public.mojo
grep -q '^def use_handle(' public.mojo
grep -q '^comptime API_FLAG' public.mojo
if grep -Eq 'internal_api|other_api|PRIVATE_FLAG' public.mojo; then exit 1; fi
"$bg" public.h --allowlist use_handle --blocklist Details -o generated/__init__.mojo
grep -q '^struct Details' generated/__init__.mojo
grep -q '^def use_handle(' generated/__init__.mojo
if grep -Eq 'internal_api|other_api|API_FLAG' generated/__init__.mojo; then exit 1; fi
mojo precompile --Werror generated -o generated.mojoc
