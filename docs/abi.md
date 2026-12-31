# C ABI support

The generator checks three separate questions. Can Mojo represent a C value?
Can it preserve the bytes and alignment in memory? Can it pass the value
through a C call? A record with the correct size can still be unsafe to pass
by value.

The generator supports two little-endian call profiles with eight-byte pointers.
Linux x86-64 supports the by-value cases described below. Linux and macOS ARM64 support
integer, floating-point, enum, pointer and compatible callback signatures.
On ARM64, pass records by pointer. Functions that pass or return structs,
unions, vectors or complex values by value become stubs.

`--target` selects the Clang target and the corresponding call profile.
CI exercises ARM64 on Linux and macOS. Other Apple operating systems are untested.

## Reading generated bindings

| C declaration | Generated behavior |
| --- | --- |
| Scalars, typedefs and pointers | Use target geometry, signedness and pointee qualifiers. Incomplete types can serve as pointer targets. |
| Arrays | Preserve fixed arrays in records. Apply C array-to-pointer adjustment to function and callback parameters. |
| Records and bitfields | Use typed fields, explicit padding, or storage fields with bitfield accessors where the layout is representable. Difficult layouts can fall back to aligned opaque storage. |
| Unions | Use `UnsafeUnion` when size and alignment match. Otherwise preserve representable storage. Incomplete unions get a nominal placeholder. |
| Extended floats | Preserve unsupported formats such as x87 `long double` as aligned storage. Numeric operations and by-value calls require compatible formats. |
| Vectors, complex numbers and atomics | Use `SIMD`, `ComplexSIMD` and `Atomic` where supported. Atomic globals remain stubs. |
| Globals | Supported variables expose `load()` and mutable variables also expose `store()`. Verify that the symbol is visible to the loader. |
| Macros | Supported object-like constants become `comptime` values. Function-like macros and unsupported expressions may appear as comments. |

## Calls and callbacks

- **Prototypes.** Prefer explicit declarations such as `int f(void)` for a
  zero-argument function. When Clang reports no prototype, the generator
  omits the callable wrapper. Unsupported callback signatures become opaque
  addresses. Inline functions may lack an exported symbol.
- **Direct linking.** Ordinary wrappers use `external_call`. Eligible
  fixed-array record returns use `@extern` with `abi(.c)`. Direct fixed
  signatures can also pass and return a naturally aligned four-byte union
  containing exactly an `int` followed by a `float`. Other by-value union
  shapes remain unsupported.
- **Dynamic linking.** Calls use `OwnedDLHandle` and require register-passable
  returns. Dynamic variadic and by-value union calls remain stubs.
- **Variadic arguments.** Direct wrappers require the declared fixed argument
  types. In the variadic tail, Mojo promotes `Bool` and 8- and 16-bit integers
  to C `int` and `Float32` to `double`. Pass C string pointers and keep the
  underlying storage alive for the call.

## Check before using a binding

```bash
mojo-bindgen api.h --check --abi strict --report report.json
```

The default `--abi warn` reports unsupported functions, callback aliases
and globals. `--abi strict` returns status 1 before writing bindings on these
issues. `--abi silent` hides ABI warnings while an explicit report still
includes them. Inline directive stubs are exempt from strict ABI checks.
Use `--diagnostics silent` to suppress messages independently of exit status.

Inspect the report's `abi_issues` count and `diagnostics` entries. The
`stage` and `decl_id` fields help locate an omitted declaration. If a
signature cannot cross the ABI safely, consider a C wrapper that accepts
pointers or exposes supported scalar values.

Run [layout tests](../README.md#try-it-from-source) with the same compiler
flags and headers as the library. Then exercise the real C functions.
The [aggregate checks](../scripts/check_aggregates.sh) cover padded structs,
large returns, register exhaustion and unions. The
[ABI queries](../src/mojo_bindgen/analysis/facts/c_abi.mojo) contain the
eligibility rules.
