# mojo-bindgen

[![CI](https://github.com/MoSafi2/mojo_bindgen/actions/workflows/ci.yml/badge.svg)](https://github.com/MoSafi2/mojo_bindgen/actions/workflows/ci.yml)

Generate Mojo bindings from C headers. Use the CLI or the [Mojo API](docs/api.md)
to select declarations and link symbols directly or load a shared library at runtime.

## Install from Mojo Forge

In your Mojo workspace, add the Forge channel once, then install `mojo-bindgen`.
Pixi installs the CLI, the Mojo API and `libclang_mojo` together.

```console
pixi workspace channel prepend https://prefix.dev/mojo-forge
pixi add mojo-bindgen
```

For a new project, run `pixi init -c https://conda.modular.com/max -c conda-forge`
in an empty directory first.

## Compute a CRC-32 checksum with zlib

Install zlib and generate a Mojo binding for its `crc32` function.

```console
pixi add zlib
pixi run mojo-bindgen .pixi/envs/default/include/zlib.h --allow crc32 --link dynamic --library z -o zlib_api.mojo
```

Save this as `main.mojo`. The string literal stays alive while zlib reads its bytes.

```mojo
from zlib_api import crc32


def main():
    var data: StaticString = "123456789"
    var buf = rebind[Pointer[UInt8, ImmUntrackedOrigin]](data.unsafe_ptr())
    var checksum = crc32(0, buf, UInt32(data.byte_length()))
    print(checksum)
```

```console
pixi run mojo build main.mojo -o checksum
pixi run ./checksum
```

The standard CRC-32 test input `123456789` gives `3421780262` (`0xCBF43926`).
For a file round trip see the [zlib example](examples/zlib/). Other examples
cover [SQLite](examples/sqlite/), [Cairo](examples/cairo/) and [libpng](examples/libpng/).

## Other installation routes

- **GitHub Releases** — Download the Pixi manifest and matching checksums from
  [GitHub Releases](https://github.com/MoSafi2/mojo_bindgen/releases). Verify the
  manifest, save it as `pixi.toml` in an empty directory and run `pixi install`.
- **Source** — Clone this repository and run `pixi run --locked mojo-bindgen --help`.
  The first invocation builds the CLI. See [Contributing](CONTRIBUTING.md) for tests and packaging.

[CLI guide](docs/cli.md) · [ABI support](docs/abi.md) · [Mojo API](docs/api.md) · [Architecture](docs/architecture.md) · [MIT license](LICENSE)
