# Use mojo-bindgen from Mojo

The package ships source modules. Pixi selects the matching CLI build for your stable compiler (1.3.0 or later). The
[public exports](../src/mojo_bindgen/__init__.mojo) include `bindgen` for
headers and `generate_from_unit` for an existing C intermediate representation
(CIR).

## Generate bindings in memory

Save this program as `build/consumer.mojo` after running `pixi run build`.
It uses the sample header in this repository.

```mojo
from mojo_bindgen import BindgenOptions, bindgen

def main() raises:
    var options = BindgenOptions("packaging/conda/native_smoke.h")
    options.public_only = True
    options.layout_tests = True
    options.output = "bindings.mojo"
    var result = bindgen(options)
    print(result.bindings_source, end="")
```

Run these commands from the repository root inside `pixi shell`.

```bash
export LD_LIBRARY_PATH="$CONDA_PREFIX/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export MOJO_BINDGEN_CLANG_LIBRARY_PATH="$CONDA_PREFIX/lib/libclang.so"
export MOJO_BINDGEN_CLANG_RESOURCE_DIR="$CONDA_PREFIX/lib/clang/18"
imports=$(build/prefix/bin/mojo-bindgen --print-mojo-path)
mojo build --Werror -I "$imports" build/consumer.mojo -o build/consumer
./build/consumer > build/bindings.mojo
```

The Conda package installs the module on the compiler's import path.
Use `mojo-bindgen --print-mojo-path` to locate that directory.

## Configure a run

| Goal | `BindgenOptions` field |
| --- | --- |
| Add entry headers | `include_headers` |
| Restrict roots to entry headers | `public_only` |
| Select or exclude exact C names | `allowlist` and `blocklist` |
| Configure the compiler | `clang_options` for structured `ClangOptions` or `compile_args` for explicit arguments |
| Select runtime loading | `emit_options.linking = LinkMode.OWNED_DL_HANDLE` with `LinkMode` from `mojo_bindgen.ir` |
| Set a shared library path | `emit_options.library_path_hint` |
| Fail on ABI issues | `emit_options.strict_abi = True` |

`bindgen` returns a `BindgenResult`. Inspect `unit.diagnostics` for Clang
messages and `abi_diagnostics` for unsupported bindings. The result also
contains `mojo_module`, `bindings_source` and optional `layout_test_source`.
The caller writes the returned text. The `output` filename determines the
import name used by layout tests, defaulting to the header stem when omitted.

For typed error handling, leave ABI warnings enabled and call
`require_abi(result.abi_diagnostics)`. It raises `ABIError` for the first
issue. Strict generation instead raises a generation error before returning
a result.

If you already have a `Unit`, call
`generate_from_unit(unit, layout_module_name=String("bindings"))`.
Omit `layout_module_name` to skip layout tests. The
[installed-package test](../packaging/conda/test_import.mojo) exercises
both entry points. See [the pipeline](architecture.md) for the distinction
between parsed and normalized units.
