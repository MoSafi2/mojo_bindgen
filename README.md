# mojo-bindgen

[![CI](https://github.com/MoSafi2/mojo_bindgen/actions/workflows/ci.yml/badge.svg)](https://github.com/MoSafi2/mojo_bindgen/actions/workflows/ci.yml)

Generate Mojo bindings from C headers. Use the CLI or the [Mojo API](docs/api.md)
to select declarations and link symbols directly or load a shared library at runtime.

## Install from Mojo Forge

In an existing Mojo workspace, add the channel once and install the package.
This gives you the CLI, the Mojo API and `libclang_mojo`.

**Linux only** — If your workspace uses Pixi’s default Linux platform,
declare glibc 2.35 first. Replace `linux-64` with `linux-aarch64` on ARM64.

```bash
pixi workspace platform edit linux-64 --glibc 2.35
```

**Install on Linux or macOS**

```bash
pixi workspace channel prepend https://prefix.dev/mojo-forge
pixi add mojo-bindgen
```

**Starting from scratch?** In an empty directory, run this first with
[Pixi](https://pixi.sh) 0.87 or later, then use the commands above.

```bash
pixi init -c https://conda.modular.com/max -c conda-forge
```

Supported platforms are Linux x86-64-v3, Linux ARM64 and Apple Silicon macOS.
Keep your project's Mojo constraint explicit when upgrading. Each prebuilt
CLI matches a [supported stable compiler](.github/compilers.json), starting
at 1.3.0. On ARM64, pass records by pointer. See [ABI support](docs/abi.md).

## Call zlib from Mojo

Find the maximum space required to compress 1,024 bytes. Install zlib,
generate just the `compressBound` binding and load the library dynamically.

```bash
pixi add zlib
pixi run bash -c 'mojo-bindgen "$CONDA_PREFIX/include/zlib.h" --allow compressBound --link dynamic --library z -o z_api.mojo'
cat > main.mojo <<'MOJO'
from z_api import compressBound


def main():
    print(compressBound(1024))
MOJO
pixi run mojo build main.mojo -o bound
pixi run ./bound
```

With standard zlib this prints `1037`. For a file round trip see the
[zlib example](examples/zlib/). Other examples cover [SQLite](examples/sqlite/),
[Cairo](examples/cairo/) and [libpng](examples/libpng/).

## Other installation routes

- **GitHub Releases** — Download [pixi-1.3.0.toml](https://github.com/MoSafi2/mojo_bindgen/releases/download/v0.5.0/pixi-1.3.0.toml)
  and [SHA256SUMS-1.3.0](https://github.com/MoSafi2/mojo_bindgen/releases/download/v0.5.0/SHA256SUMS-1.3.0).
  Verify the manifest digest, rename the file to `pixi.toml` and run `pixi install`.
  The generator comes from GitHub and Pixi resolves its dependencies from the listed channels.
- **Source** — Clone this repository and run `pixi run --locked mojo-bindgen --help`.
  The first invocation builds the CLI. See [Contributing](CONTRIBUTING.md) for tests and packaging.

[CLI guide](docs/cli.md) · [Mojo API](docs/api.md) · [Architecture](docs/architecture.md) · [MIT license](LICENSE)
