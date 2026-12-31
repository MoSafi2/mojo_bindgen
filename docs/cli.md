# Generate bindings for your library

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

## Choose how symbols resolve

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
may have no exported symbol. See the [ABI reference](abi.md) for
differences between link modes.

## Check a header in CI

```bash
mojo-bindgen include/api.h -Iinclude --check --abi strict \
  --report report.json --diagnostics json --diagnostics-output diagnostics.json
```

`--check` runs generation without writing bindings or layout tests. It does
not compile the output or load the library. `--abi strict` fails on unsupported
callable bindings. `-Werror` also fails on warnings. Exit codes are `0` for
success, `1` for generation or policy failure and `2` for invalid arguments.

Use `--help` for the full option list and `--help-dev` for
[debugging the generator](architecture.md). Diagnostics default to
stderr. Automatic colors respect `NO_COLOR` and redirected output.
