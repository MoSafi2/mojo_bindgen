[![CI](https://github.com/MoSafi2/mojo_bindgen/actions/workflows/ci.yml/badge.svg)](https://github.com/MoSafi2/mojo_bindgen/actions/workflows/ci.yml)

# mojo-bindgen

Generate Mojo 1.3.0 FFI bindings from C headers. The command and importable
library share one Mojo implementation built on [libclang](https://clang.llvm.org/docs/LibClang.html).
Choose direct linking or runtime loading of a shared library.

## Build from source

Use [Pixi](https://pixi.sh) on Linux x86-64-v3 with glibc 2.35 or newer.
Install a C toolchain and the development headers for your library. The lockfile
pins Mojo 1.3.0, Clang 18 and [libclang_mojo 0.3.0](https://github.com/MoSafi2/mojo_libclang/releases/tag/v0.3.0).

```bash
pixi install --locked
pixi run --locked build
pixi run --locked mojo-bindgen --help
pixi run --locked mojo-bindgen mojo/conda.recipe/native_smoke.h -o bindings.mojo
```

The build produces `mojo/build/prefix/bin/mojo-bindgen` and
`mojo/build/prefix/lib/mojo/mojo_bindgen.mojoc`. Use `pixi run mojo-bindgen`
in the checkout for the commands below.

## Install a native release

For releases that include a Pixi manifest, download `pixi.toml` and
`SHA256SUMS` from the same [GitHub release](https://github.com/MoSafi2/mojo_bindgen/releases)
into an empty directory. Verify and install the pinned Conda artifacts with

```bash
sha256sum --ignore-missing -c SHA256SUMS
pixi install
pixi run mojo-bindgen --version
pixi shell
```

The Mojo-only release ends the pip distribution, Python API and Typer completion
options. Existing generation flags, diagnostic modes and the Mojo API remain
available. Build and test instructions are in [CONTRIBUTING.md](CONTRIBUTING.md).

## Public Mojo interfaces

`mojo-bindgen --print-mojo-path` prints the installed import directory. Compile
against it with Mojo 1.3.0:

```mojo
from mojo_bindgen import BindgenOptions, bindgen

def main() raises:
    var result = bindgen(BindgenOptions("input.h"))
    print(result.bindings_source)
```

The Conda package installs the module on the compiler import path. Use the
exact compiler version that produced the module. See the [API guide](mojo/README.md)
for libclang configuration and compilation.

## Command line

Run `mojo-bindgen --help` for every public option, accepted value and example.
Use `--help-dev` for intermediate representations and Clang inspection.
Bindings go to stdout by default. Diagnostics go to stderr. Use
`--color=auto|always|never` for terminal styling. Auto mode respects
`NO_COLOR` and redirected output. JSON and generated code stay plain.

To validate a header without writing bindings, run

```bash
mojo-bindgen api.h --check --abi=strict --report report.json
```

`--check` supports reports and developer dumps. Omit `--output` and
`--layout-tests` in this mode. Give each output a separate path. Use
`--library-path` only with dynamic linking. Exit status 0 indicates success,
1 indicates generation or policy failure, and 2 indicates invalid arguments.
Use `-Werror` to fail on warnings.

## Quick start

Generate bindings from a primary header:

```bash
mojo-bindgen path/to/header.h -o bindings.mojo --link direct
```

Pass common Clang inputs with structured flags:

```bash
mojo-bindgen include/mylib.h \
  -I ./include \
  -D MYLIB_FEATURE=1 \
  --std c11 \
  -o mylib_bindings.mojo
```

Add sibling public headers with repeated `--header`. The primary header
and public headers are included in an internal umbrella header. Transitive
`#include` files are parsed by Clang and contribute declarations by default.
Use `--scope public` to select declarations from the listed headers.

```bash
mojo-bindgen include/mylib.h \
  --header include/mylib_extra.h --scope public \
  -I ./include \
  -o mylib_bindings.mojo
```

Repeat `--allow NAME` to select exact C names or `--block NAME` to
exclude declarations. Blocking takes precedence when selecting roots.
Required types and constants are retained even when blocked or declared
in transitive headers. Selecting an enumerator retains its whole enum.
The library equivalents are `BindgenOptions.public_only`, `allowlist`, and
`blocklist`. Filtering happens after parsing, so Clang still checks includes.

By default the parser uses `-std=gnu11` when no C standard is provided. Pin a
standard explicitly if your header requires one:

```bash
mojo-bindgen include/mylib.h --std c99 -o mylib_bindings.mojo
```

Pass additional Clang flags after `--`. The generator forwards them in order.

```bash
mojo-bindgen include/mylib.h -o mylib_bindings.mojo -- -fms-extensions
```

## Linking modes

`mojo-bindgen` supports two output styles:

- `direct`
  Direct FFI wrappers. Use this when the target library is linked at Mojo build
  time.
- `dynamic`
  Dynamic runtime symbol lookup via `OwnedDLHandle` for loading a
  shared library (`.so`, `.dylib`).

Examples:

```bash
# default
mojo-bindgen include/mylib.h --link direct -o mylib_bindings.mojo

# runtime-loaded shared library
mojo-bindgen include/mylib.h \
  --link dynamic \
  --library-path /usr/lib/libmylib.so \
  -o mylib_bindings_dl.mojo
```

## What works today?

`mojo-bindgen` evolves quickly, but it already supports a useful slice of real C
headers and is practical today as a starting point for generating bindings.

Current support includes:

- **Parsing and mapping:** real C parsing through `libclang`, raw arguments after
  `--`, and a structured IR pipeline.
- **Primitive types:** scalar types, typedef chains, pointers with const-aware
  mutability, fixed arrays, incomplete-array decay cases, complex values,
  vector extension types, and representable atomics.
- **Mojo-native numeric mapping:** vector types map to `SIMD[...]`, complex
  values map to `ComplexSIMD[...]`, and representable atomics map to
  `Atomic[...]`.
- **Records:** structs, anonymous members, mixed layouts that combine plain
  fields and bitfields, synthesized padding, and custom alignment emission
  where Mojo can represent the layout faithfully.
- **Bitfields:** bitfields are emitted through explicit storage fields plus
  synthesized getter and setter methods.
- **Unions:** eligible unions map to `UnsafeUnion[...]`; unions that cannot
  be represented safely fall back to opaque `Array[...]` storage with
  diagnostics to preserve layout. On x86-64 Linux, fixed direct calls also
  accept and return natural four-byte unions with exactly an int followed
  by a float. Other by-value unions and dynamic union calls remain stubs.
- **Opaque and difficult layouts:** incomplete records, packed layouts, and
  alignment-sensitive record storages are preserved conservatively as opaque byte
  storage when a faithful typed layout is not possible.
- **Callbacks and function pointers:** callback typedefs, function-pointer
  fields, and function-pointer parameters and returns are preserved in Mojo via
  emitted `comptime` callback declarations and synthesized aliases when needed.
- **Functions:** thin wrappers are generated under both link modes. Dynamic calls
  use public, owner-borrowing `OwnedDLHandle` callables. Checked variadic wrappers
  are available in `external_call` mode.
- **Globals and constants:** because Mojo does not currently expose native C
  globals directly, supported globals map through generated `GlobalVar` /
  `GlobalConst` helper structs with synthesized `load()` / `store()` methods;
  constants and supported object-like macros map to `comptime` declarations.
- **Macros:** integer, float, string, and char literal macros, foldable macro
  chains, supported casts, and `sizeof(type)` expressions are emitted as Mojo
  code.
- **Debug IR output:** the CLI has hidden maintainer flags for serialized parser
  and Mojo IR sidecars. IR JSON follows the current implementation and is
  unversioned; snapshots must change with the schemas. See the
  [IR contracts](docs/ir_contracts.md) for stage boundaries and debug codecs.

## Current limitations

Known gaps you may still hit in generated code. For ABI-sensitive surfaces,
verify emitted layouts and symbols against your target toolchain.

- **Macros:** function-like macros, predefined macros, and more complex
  preprocessor behavior are preserved but usually emitted as comments for
  end-user review.
- **Variadics:** direct-call wrappers require exact declared types for the fixed
  prefix. Mojo promotes Bool and 8- and 16-bit integers to C int and Float32
  to double in the tail. Use generic pointers for strings. Dynamic-mode variadics
  remain comment stubs because `OwnedDLHandle` has no variadic ABI metadata.
- **Non-prototype / K&R-style functions:** older C declaration styles are only
  partially modeled and should be treated with caution.
- **Records with hostile layouts:** some packed, ABI-sensitive, or otherwise
  difficult record layouts cannot be emitted as fully typed Mojo structs and
  fall back to opaque storage; layout-sensitive declarations may still require
  manual verification.
- **Anonymous members:** anonymous struct and union members are preserved
  structurally, but they are not automatically promoted into a flattened parent
  record surface.
- **Atomics:** atomic support is conservative. Representable atomic fields and
  pointer-based usage work, but atomic globals are still emitted as stubs and
  some surfaces require manual handling. Bindings use `Atomic[T]`; incompatible
  atomic storage is opaque and is never silently treated as non-atomic storage.
- **Extended floating types:** Clang's source format and geometry determine
  numeric compatibility. Unsupported formats (including x87 `long double`) use
  aligned opaque storage. Records containing them retain faithful size/alignment,
  but unsupported by-value functions, callbacks and globals are not exposed as
  callable numeric interfaces; diagnostics explain these stubs. C pointer-based
  access remains available. `sizeof` uses source geometry.
- **By-value returns:** direct-link bindings use Mojo 1.3 C ABI declarations for
  eligible typed records containing fixed arrays. Packed, padded, explicitly
  aligned, bitfield, atomic, flexible-tail and opaque layouts remain conservative.
  Dynamic loading still requires `RegisterPassable` return types.
- **Linkage and compiler edge cases:** `inline`, compiler-specific linkage
  hints, and other extension-heavy cases can still require manual review and
  may lead to symbol mismatches at runtime.
- **Public-header model:** the primary header and any `--header` values
  are included in an internal umbrella header. Transitive `#include` files are
  visible to Clang in both scopes. Use `--scope all` (the default)
  to include their declarations.

## Real-world examples

The repository includes worked examples and smoke programs for:

- SQLite: [examples/sqlite](examples/sqlite)
- Cairo: [examples/cairo](examples/cairo)
- libpng: [examples/libpng](examples/libpng)
- zlib: [examples/zlib](examples/zlib)

These examples do more than generate bindings: their `generate.sh` scripts also
build smoke artifacts or run small functional tests to check the usability of
the generated bindings. They pass `--layout-tests` explicitly when they need
layout-test sidecars.

The test suite also has end-to-end runtime coverage for:

- by-value records and enums
- callbacks and function-pointer returns
- globals and constants
- vectors and complex values
- atomic pointer-based APIs
- opaque forward declarations
- pointer-to-array and array-decay cases
- both `external_call` and `owned_dl_handle` link modes

See [tests/e2e/README.md](tests/e2e/README.md) for the current runtime case
matrix.

## Troubleshooting

### The generated module is empty or missing declarations

`mojo-bindgen` parses the primary header plus any headers listed with
`--header` through an internal umbrella header. If a thin wrapper only
includes another header whose declarations you care about, pass that included
header with `--header` or use it as the primary header directly. Normal
transitive `#include` files are also visible to Clang and may appear in output.

### Parsing fails on project headers

Most parser failures are missing include paths, target flags, or defines. Add
the same flags your C build uses with `-I` / `--include`, `-D` / `--define`,
`-U` / `--undefine`, `--target`, `--sysroot`, `--std`, or raw arguments after `--`.

### Debugging parser failures

Print the normalized Clang arguments that `mojo-bindgen` will use:

```bash
mojo-bindgen include/mylib.h -I ./include --print-clang-args
```

Write diagnostics as JSON while still generating normal output:

```bash
mojo-bindgen include/mylib.h \
  --diagnostics json \
  --diagnostics-output diagnostics.json \
  -o mylib_bindings.mojo
```

Dump the preprocessed input that Clang sees:

```bash
mojo-bindgen include/mylib.h \
  -I ./include \
  --dump-preprocessed mylib.preprocessed.c \
  -o mylib_bindings.mojo
```

### Build succeeds but symbols are missing at runtime

Double-check:

- `--library` and `--link-name`
- your Mojo link flags for `external_call`
- your `--library-path` for `owned_dl_handle`
- whether the original C declaration involved tricky `inline` or exotic layout that needs manual review.

## License

Licensed under the **MIT License**. See [LICENSE](LICENSE).

---

Contributing: [CONTRIBUTING.md](CONTRIBUTING.md).

## ABI diagnostics

Use `--report report.json` for the mapped declaration count, ABI issue count
and combined frontend and ABI diagnostics. `--abi=strict` exits with status 1
before writing bindings if an unsupported function, callback alias or global
would be stubbed. Inline declarations without a stable symbol are exempt.
`--abi=silent` silences ABI warnings while keeping explicit reports complete.
The Mojo API exposes `abi_diagnostics` on both result types. Set
`MojoEmitOptions(strict_abi=True)` to fail generation on these issues.
The unused `ffi_origin` option has been removed.
