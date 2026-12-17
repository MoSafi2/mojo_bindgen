# Mojo API

From the repository root, run `pixi run build` and then `pixi shell`. The
following commands compile and exercise a consumer outside the source package.

```bash
export MOJO_BINDGEN_CLANG_LIBRARY_PATH="$CONDA_PREFIX/lib/libclang.so"
imports=$(build/prefix/bin/mojo-bindgen --print-mojo-path)
cd packaging/conda
mojo build --Werror -I "$imports" test_import.mojo -o /tmp/bindgen-consumer
/tmp/bindgen-consumer
```

With a native release installed, use `mojo-bindgen --print-mojo-path` instead.
The CLI locates Clang relative to the installed executable. Library consumers
can also set `MOJO_BINDGEN_CLANG_RESOURCE_DIR` to `$CONDA_PREFIX/lib/clang/18`.

Call `bindgen(BindgenOptions("input.h"))` to parse a header and emit source.
The result exposes `unit`, `mojo_module` and `bindings_source`.
Use `generate_from_unit` to start with an existing C IR unit. See
[the consumer test](../packaging/conda/test_import.mojo) and
[the exported API](../src/mojo_bindgen/__init__.mojo).
