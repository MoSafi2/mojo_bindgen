# mojo-bindgen

[![CI](https://github.com/MoSafi2/mojo_bindgen/actions/workflows/ci.yml/badge.svg)](https://github.com/MoSafi2/mojo_bindgen/actions/workflows/ci.yml)

Generate Mojo bindings from C headers. Use the CLI or the [Mojo API](docs/api.md)
to select declarations and link symbols directly or load a shared library at runtime.

## Install from Mojo Forge

Use [Pixi](https://pixi.sh) 0.87 or later and a C toolchain on Linux x86-64-v3,
Linux ARM64 (glibc 2.35+ on Linux), or Apple Silicon macOS. ARM64 supports
scalars, pointers and compatible callbacks. Pass records by pointer on ARM64.
See [ABI support](docs/abi.md) for details.

Save this as `pixi.toml` in an empty directory. One package installs the
CLI, importable Mojo sources and the required libclang bindings.

```toml
[workspace]
name = "bindings"
channels = ["https://forge.mojolang.org", "https://conda.modular.com/max", "conda-forge"]
platforms = [
    { name = "linux-x64", subdir = "linux-64", glibc = "2.35" },
    { name = "linux-arm", subdir = "linux-aarch64", glibc = "2.35" },
    "osx-arm64",
]

[dependencies]
mojo = "==1.3.0"
mojo-bindgen = "==0.5.0"
```

```bash
pixi install
pixi run mojo-bindgen --version
```

Each CLI build requires its matching stable compiler. In an existing project,
keep your compiler version explicit so Pixi cannot select an older one.
Check the [supported compilers](.github/compilers.json) before upgrading.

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
