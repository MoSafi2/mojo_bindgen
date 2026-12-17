# E2E Bindgen Tests

This directory holds shared C headers, runtime implementations, Mojo runners and
generated-source goldens. Production assertions live in `tests/mojo/runtime/` and
run using Mojo TestSuite:

```bash
pixi run test --suite runtime
```

## Golden Runtime Corpus

`tests/e2e/fixtures` is a runtime-first golden corpus. Every case must include:

- `input.h`
- `impl.c`
- `runner_external.mojo`
- `runner_dl.mojo`
- `expect.emit.external.mojo`
- `expect.emit.owned_dl_handle.mojo`
- `expect.runtime.external.json`
- `expect.runtime.owned_dl_handle.json`
- `status.json`

`status.json` tracks expected outcomes per phase:

- `pass`
- `known_fail_bindgen`
- `known_fail_mojo`
- `known_fail_abi`
- `unsupported`
- `toolchain_variant`

## Golden Case Matrix

Each golden case has a `status.json` with per-phase status. The summary below reports the effective case status today.

| Case | What it tests | Status | Reason if failing |
| --- | --- | --- | --- |
| `functional_math` | Basic scalar function bindings (`int32`, `double`, `uint64`) and runtime calls in external + owned-dl modes. | pass | n/a |
| `functional_records` | Struct/enum by-value/by-field behavior and runtime ABI compatibility. | pass | n/a |
| `full_surface_runtime` | Broad ABI surface: unions, bitfields, packed structs, callbacks, arrays, pointers, volatile/restrict, globals. | pass | n/a |
| `incomplete_array_padding` | Flexible/incomplete array member layout and emitted struct shape (`payload[]` style headers). | pass | n/a |
| `large_alignment` | Explicit alignment attributes (`aligned(16)`), offset/alignment ABI checks via runtime helpers. | pass | n/a |
| `opaque_forward` | Forward-declared opaque `union` + `struct` pointer signatures and callability. | pass | n/a |
| `const_array_decay` | `const T arr[N]` parameter decay semantics and wrapper emission/runtime behavior. | pass | n/a |
| `ptr_to_array` | Pointer-to-array declarations (`int (*p)[N]`) from upstream bindgen edge cases. | pass | n/a |
| `fnptr_return` | Function returning function-pointer (`fn -> fnptr`) lowering and wrapper generation. | pass | n/a |
| `anon_struct_union` | Anonymous struct-inside-union nesting and field resolution. | pass | n/a |
| `atomic_types_runtime` | Atomic counter increment/decrement functional checks; includes emitted atomic global note and verifies mode-specific runtime behavior. | pass | n/a |
| `globals_consts_runtime` | Mutable and `const` scalar globals via generated `GlobalVar` / `GlobalConst`; runtime uses `LD_PRELOAD` on the built `.so` so `dlsym` can resolve symbols (Mojo link does not always emit `DT_NEEDED` for `-l`). | pass | n/a |
| `complex_types_runtime` | Complex arithmetic through `_Complex float` bindings, asserting real/imag outputs in both linking modes. | pass | n/a |
| `vector_extension_types_runtime` | Vector-extension math (`vector_size(16)`) validated through scalar wrappers while preserving vector typedef emit coverage. | pass | n/a |
