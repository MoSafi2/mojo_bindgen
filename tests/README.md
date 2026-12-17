# Running tests

Install the SDK environments and example libraries using the
[contributor instructions](../CONTRIBUTING.md). Use `pixi run test-light`
for CLI and compiled API smoke tests. Run `pixi run test` for the full suite
at O0 and O3.

| Suite | Coverage |
| --- | --- |
| `unit` | Parser, IR, mapping, CLI and code generation |
| `acceptance` | Frontend and backend operations, exact source output and stress headers |
| `runtime` | Generated bindings exercised against compiled C libraries |
| `compile-fail` | Intentional compiler rejections and expected diagnostics |
| `examples` | SQLite, Cairo, libpng and zlib integrations |

```bash
pixi run test --suite unit --optimization 0
pixi run test --suite runtime --optimization 3
pixi run test --jobs 1 --optimization 0 tests/suites/test_frontend.mojo
```

Add `--list` to discover cases without executing them. Each run prints a
`build/tests.*` directory. Look under the optimization level and suite name
for the compiled test, `report` and individual case directories. Inspect a
case's `plan.json` and `processes.json` to compare its command arguments,
exit status, stdout and stderr.

## How a case runs

[The shell runner](../scripts/native_test.sh) compiles Mojo TestSuite
entry points with assertions enabled and warnings as errors. It checks case
names against the [inventory](fixtures/inventory.json) for fixture-backed
suites and rejects empty suites, failures and unexpected skips.

The suite's `--prepare` step uses [reference.mojo](support/reference.mojo)
to run IR operations and write a process plan. The runner executes the plan,
using the isolated `stable-tests` environment for generated Mojo. The suite
checks the recorded results against its reference data.

See [fixture maintenance](fixtures/README.md) before updating expectations.
For a slow header, follow the [benchmark instructions](../CONTRIBUTING.md#local-performance-checks).
