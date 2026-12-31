# Maintaining test fixtures

[The inventory](inventory.json) connects each fixture-backed test to its
suite, function and input under `acceptance/`. Cases include independent C
runtime checks and frozen results from the earlier Python implementation.
The current [test runner](../README.md) uses Mojo, Bash and jq.

In `test_type_vectors/2e950a668626.json.gz`, the 50 callback cases for each ARM64 target
use the frozen Linux x86-64 results for the same input types.
These cover 40 typed or nested mappings and 10 rejected calling conventions.
The original Python implementation treated these ARM64 callbacks as opaque.

From the repository root, inspect a compressed case with

```bash
gzip -dc tests/fixtures/acceptance/test_stress_emit/4b788d03feee.json.gz | jq 'keys'
```

Use `jq` directly for plain JSON. `@ROOT@` expands to the checkout and
`@WORK@` to the isolated case directory. Review input headers, process
arguments and expected results separately. Preserve numeric tolerances and
expected compiler diagnostics. When changing [IR schemas](../../docs/architecture.md#debug-data),
review the affected fields and verify round trips before accepting new output.

## Choosing a fixture

- [Header corpus](../corpus/) exercises C parsing and declaration lowering.
- [Surface fixtures](../surface/) capture exact generated source, including
  alignment policies.
- [Stress headers](../stress/fixtures/) cover recursive declarations, complex
  macros, bitfields, packed records and flexible tails. Check the affected
  structure and diagnostics. Some declarations deliberately trigger ABI warnings.
- [End-to-end fixtures](../e2e/fixtures/) exercise direct and dynamic calls
  against C implementations. Compare the generated source and runtime results
  with the corresponding case in the inventory.

## End-to-end case files

Each case pairs `input.h` and `impl.c` with `runner_external.mojo` and
`runner_dl.mojo`. The filenames use `external` for direct linking and
`owned_dl_handle` for dynamic linking. Keep `expect.emit.*.mojo`,
`expect.runtime.*.json` and `status.json` aligned with the C behavior.
The status file records results by phase, so a generation failure stays
distinct from a compiler or ABI failure.

For an example, inspect [functional_math](../e2e/fixtures/functional_math/).
For globals resolved through `dlsym`, the shared library may need
`LD_PRELOAD` to keep symbols visible even if the linker drops an unused library.
