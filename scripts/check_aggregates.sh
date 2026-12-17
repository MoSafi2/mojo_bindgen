#!/usr/bin/env bash
# Run in a scratch directory with the path to mojo-bindgen as $1.
set -euo pipefail
cat >aggregates.h <<'HEADER'
struct Tail { int x; unsigned char y; };
struct Hole { char x; double y; };
struct Wide { double a,b,c; };
struct Tail inc(struct Tail x);
int consume(int a,int b,int c,int d,int e,int f, struct Tail x);
struct Wide widen(struct Wide x);
struct Hole hole(struct Hole x);
union U {int a; float b;};
union U test_union(union U x);
union Other { double d; int i; };
union Other unsupported(union Other value);
HEADER
cat >aggregates.c <<'C'
#include "aggregates.h"
struct Tail inc(struct Tail x) { x.x++; x.y++; return x; }
int consume(int a,int b,int c,int d,int e,int f, struct Tail x) {
    return a+b+c+d+e+f+x.x+x.y;
}
struct Wide widen(struct Wide x) { x.c += x.a + x.b; return x; }
struct Hole hole(struct Hole x) { x.y += x.x; return x; }
union U test_union(union U x) { x.a += 11; return x; }
C
cc -fPIC -shared aggregates.c -o libaggregates.so
export LD_LIBRARY_PATH="$PWD:$LD_LIBRARY_PATH"
for mode in direct dynamic; do
    flags=()
    if [[ $mode == dynamic ]]; then flags=(--library-path "$PWD/libaggregates.so"); fi
    "$1" aggregates.h --link "$mode" "${flags[@]}" -o aggregate_api.mojo
    if grep -q '^def unsupported(' aggregate_api.mojo; then exit 1; fi
    cat >verify.mojo <<'MOJO'
from std.testing import assert_equal
from std.ffi import c_int, c_char, c_uchar, c_double
from aggregate_api import Tail, Wide, Hole, inc, consume, widen, hole

def main() raises:
    var t = inc(Tail(c_int(30), c_uchar(5)))
    assert_equal(t.x, c_int(31))
    assert_equal(t.y, c_uchar(6))
    assert_equal(consume(1,2,3,4,5,6,t), c_int(58))
    assert_equal(widen(Wide(1.0,2.0,4.0)).c, c_double(7))
    assert_equal(hole(Hole(c_char(5), 1.5)).y, c_double(6.5))
MOJO
    link=()
    if [[ $mode == direct ]]; then
        link=(-Xlinker "$PWD/libaggregates.so")
        cat >>verify.mojo <<'MOJO'
    from aggregate_api import U, test_union
    var u = test_union(U(c_int(23)))
    assert_equal(u.unsafe_get[c_int](), c_int(34))
MOJO
    elif grep -q '^def test_union(' aggregate_api.mojo; then
        exit 1
    fi
    for opt in 0 3; do
        mojo build --Werror -O"$opt" verify.mojo "${link[@]}" -o verify
        ./verify
    done
done
