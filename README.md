# mojo-bindgen

[![CI](https://github.com/MoSafi2/mojo_bindgen/actions/workflows/ci.yml/badge.svg)](https://github.com/MoSafi2/mojo_bindgen/actions/workflows/ci.yml)

Generate Mojo 1.3.0 bindings from C headers. The CLI and the
[Mojo library](docs/api.md) share a [libclang](https://clang.llvm.org/docs/LibClang.html)
parser. Link C symbols at build time or load a shared library at runtime.

## Install from a release

Use [Pixi](https://pixi.sh) 0.87.0 or newer on Linux x86-64-v3 with glibc
2.35 or newer. Install a C toolchain and the development headers for your library.

Download [`pixi.toml`](https://github.com/MoSafi2/mojo_bindgen/releases/download/v0.4.0/pixi.toml)
and [`SHA256SUMS`](https://github.com/MoSafi2/mojo_bindgen/releases/download/v0.4.0/SHA256SUMS)
into an empty directory. Verify the manifest there, then let Pixi install the
native CLI, Mojo library and Mojo 1.3.0 toolchain.

```bash
sha256sum --ignore-missing -c SHA256SUMS
pixi install
pixi run mojo-bindgen --version
pixi shell
```

**Upgrading from 0.3?** Version 0.4 uses a native Mojo CLI and library.
The Python API and pip package have been retired. See the
[CLI migration table](CHANGELOG.md#cli-migration) for renamed options.

## Try it from source

Build from source on Linux x86-64-v3 or Apple Silicon macOS. On macOS, install
the Xcode command line tools. The [ABI guide](docs/abi.md) covers call restrictions.
The lockfile pins Mojo 1.3.0, Clang 18 and
[libclang_mojo 0.3.0](https://github.com/MoSafi2/mojo_libclang/releases/tag/v0.3.0).

From the repository root, generate bindings for the included sample and
run the generated layout checks.

```bash
pixi install --locked
pixi run --locked mojo-bindgen packaging/conda/native_smoke.h \
  -o build/bindings.mojo --layout-tests build/check_layout.mojo
pixi run --locked mojo build -I build build/check_layout.mojo -o build/check_layout
./build/check_layout
```

The Pixi task builds the CLI on first use. In a checkout, replace
`mojo-bindgen` below with `pixi run mojo-bindgen`.

## Generate bindings for your library

```bash
mojo-bindgen include/api.h --header include/extra.h --scope public \
  -Iinclude -DFEATURE=1 --std=c17 -o api.mojo
```

- **Headers.** The default `--scope all` includes transitive headers.
  `--scope public` starts from the primary header and each repeated `--header`.
  If a wrapper only includes other files, list the desired headers explicitly.
- **Names.** Repeat `--allow NAME` to select exact C names. `--block NAME`
  takes precedence when selecting roots. Required types and constants remain
  available even when blocked. Selecting an enumerator retains its whole enum.
- **Parsing.** Match your C build's include paths, macros and language standard
  (default `gnu11`). Pass additional Clang flags after `--`. Selection happens
  after parsing, so even excluded headers must parse successfully.
- **Output.** Bindings go to stdout unless you use `-o`. Use separate paths for
  bindings, layout tests, diagnostics and reports. Keep the layout test beside
  its bindings so Mojo can resolve the generated module import.

### Choose how symbols resolve

The default `--link direct` expects the consumer to link the C library.
For example, compile a Mojo program that imports `api.mojo` with
`mojo build main.mojo -Xlinker -lfoo` when the library is named `libfoo.so`.

For runtime loading, supply a library name and optionally its path.

```bash
mojo-bindgen include/api.h --link dynamic --library foo \
  --library-path /opt/foo/lib/libfoo.so -o api.mojo
```

If a symbol is missing, verify that the library exports it and check
`--link-name`, the linker flags or the runtime path. An inline C definition
may have no exported symbol. See the [ABI reference](docs/abi.md) for
differences between link modes.

### Check a header in CI

```bash
mojo-bindgen include/api.h -Iinclude --check --abi strict \
  --report report.json --diagnostics json --diagnostics-output diagnostics.json
```

`--check` runs generation without writing bindings or layout tests. It does
not compile the output or load the library. `--abi strict` fails on unsupported
callable bindings. `-Werror` also fails on warnings. Exit codes are `0` for
success, `1` for generation or policy failure and `2` for invalid arguments.

Use `--help` for the full option list and `--help-dev` for
[debugging the generator](docs/architecture.md). Diagnostics default to
stderr. Automatic colors respect `NO_COLOR` and redirected output.

## More examples

The [SQLite](examples/sqlite/), [Cairo](examples/cairo/),
[libpng](examples/libpng/) and [zlib](examples/zlib/) examples exercise
generated bindings against real libraries. To run one from a checkout, use

```bash
pixi install --locked --manifest-path examples/pixi.toml
pixi run example-zlib
```

See [Contributing](CONTRIBUTING.md) for the repository layout, build and
release process, and the [test guide](tests/README.md) for individual suites.

[MIT license](LICENSE)
