# mojo-bindgen

[![CI](https://github.com/MoSafi2/mojo_bindgen/actions/workflows/ci.yml/badge.svg)](https://github.com/MoSafi2/mojo_bindgen/actions/workflows/ci.yml)

`mojo-bindgen` turns C headers into Mojo modules. Use the command line to
choose which declarations to expose and whether to load a shared library at
runtime or link it when you build.

## Install from Mojo Forge

In a Mojo workspace, add the Forge channel once and install the CLI.

```console
pixi workspace channel prepend https://prefix.dev/mojo-forge
pixi add mojo-bindgen
```

For a new project, run `pixi init -c https://conda.modular.com/max -c conda-forge`
in an empty directory first.

## Draw a PNG with Cairo

![Twenty-four overlapping circles in cyan, violet and pink on a dark blue background](docs/images/cairo-orbit.png)

Install Cairo and generate `cairo.mojo` from its header. The `--link dynamic`
option tells the generated module to load Cairo at runtime.

```console
pixi add cairo
pixi run mojo-bindgen .pixi/envs/default/include/cairo/cairo.h --link dynamic --library cairo -o cairo.mojo
```

Save this as `main.mojo`. Each iteration draws the same circle, then rotates
the canvas by 15 degrees around the center of the image.

```mojo
from std.ffi import CStringSpan, c_char
from std.math import pi
import cairo as c


def main() raises:
    var image = c.cairo_image_surface_create(materialize[c.CAIRO_FORMAT_ARGB32](), 640, 480)
    var ctx = c.cairo_create(image)
    c.cairo_set_source_rgb(ctx, 0.04, 0.07, 0.15)
    c.cairo_paint(ctx)

    c.cairo_translate(ctx, 320, 240)
    c.cairo_set_line_width(ctx, 4)
    for i in range(24):
        var t = Float64(i) / 23
        c.cairo_set_source_rgba(ctx, 0.2 + 0.8 * t, 0.9 - 0.6 * t, 1.0 - 0.5 * t, 0.85)
        c.cairo_arc(ctx, 84, 0, 120, 0, 2 * pi)
        c.cairo_stroke(ctx)
        c.cairo_rotate(ctx, 2 * pi / 24)

    var path = CStringSpan("orbit.png\0")
    var status = c.cairo_surface_write_to_png(
        image, rebind[Pointer[c_char, ImmUntrackedOrigin]](path.ptr())
    )
    c.cairo_destroy(ctx)
    c.cairo_surface_destroy(image)
    if status != c.CAIRO_STATUS_SUCCESS:
        raise Error("Could not write orbit.png")
```

Build and run the program, then open `orbit.png` in the project directory.

```console
pixi run mojo build main.mojo -o draw
pixi run ./draw
```

## From C to Mojo

Suppose a C library stores a route and exposes its waypoints through `geometry.h`.

```c
typedef struct {
    double x;
    double y;
} Point;

const Point *waypoint(unsigned index);
double distance(const Point *a, const Point *b);
```

```console
pixi run mojo-bindgen geometry.h -o geometry.mojo
```

The generated `geometry.mojo` preserves the layout of `Point`. A C
`const Point *` becomes an optional read-only pointer because it can be null.
Here is the generated struct and the first wrapper.

```mojo
@align(8)
@fieldwise_init
struct Point(TrivialRegisterPassable, Copyable, Movable):
    var x: c_double
    var y: c_double

def waypoint(index: c_uint) abi(.c) -> Optional[Pointer[Point, ImmUntrackedOrigin]]:
    return external_call["waypoint", Optional[Pointer[Point, ImmUntrackedOrigin]], c_uint](index)
```

The library owns both points, so the Mojo caller can pass them straight to
`distance`. Save this as `measure.mojo`.

```mojo
from geometry import distance, waypoint


def main():
    var start = waypoint(0)
    var end = waypoint(1)
    print(distance(start, end))
```

<details>
<summary>Build the C library and run the example</summary>

Save this implementation as `geometry.c`. The two waypoints are at (0, 0) and (3, 4).

```c
#include "geometry.h"
#include <math.h>

const Point *waypoint(unsigned index) {
    static const Point route[] = {{0, 0}, {3, 4}};
    return index < 2 ? &route[index] : 0;
}

double distance(const Point *a, const Point *b) {
    return hypot(b->x - a->x, b->y - a->y);
}
```

By default, the generated bindings use direct linking. Compile the C code and
link its object file and the math library into the Mojo executable.

```console
cc -c geometry.c -o geometry.o
pixi run mojo build measure.mojo -Xlinker geometry.o -Xlinker -lm -o measure
pixi run ./measure
```

The program prints `5.0`.

</details>

## More examples

- [SQLite](examples/sqlite/) — Open an in-memory database and execute queries.
- [zlib](examples/zlib/) — Write and read a compressed file.
- [libpng](examples/libpng/) — Work with PNG images.
- [Cairo](examples/cairo/) — Draw a composite scene and read the PNG back.

## Other installation routes

- **GitHub Releases** — Download the Pixi manifest and matching checksums from
  [GitHub Releases](https://github.com/MoSafi2/mojo_bindgen/releases). Verify the
  manifest, save it as `pixi.toml` in an empty directory and run `pixi install`.
- **Source** — Clone this repository and run `pixi run --locked mojo-bindgen --help`.
  The first invocation builds the CLI. See [Contributing](CONTRIBUTING.md) for tests and packaging.

[CLI guide](docs/cli.md) · [ABI support](docs/abi.md) · [Architecture](docs/architecture.md) · [MIT license](LICENSE)
