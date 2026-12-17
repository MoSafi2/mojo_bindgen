# Native test runner

`scripts/native_test.sh` builds the Mojo TestSuite entry points in
`tests/mojo/unit` and `tests/mojo/suites` with assertions enabled and warnings
as errors. Each suite has an isolated work directory and a bounded runtime.
The runner compares discovered names to the checked-in inventory and rejects
empty suites, failures and unexpected skips.

For each acceptance case the runner expands the fixture files and invokes the
suite's `--prepare` mode. `tests/mojo/support/reference.mojo` executes the IR
operations and writes a JSON plan. The runner passes argument arrays to the
compiler, native CLI, C compiler or executable and records process results.
The separate stable-tests environment compiles emitted bindings. Mojo verifies
output, diagnostics and expected failures against frozen reference data.

See [test commands](../tests/README.md) and [fixture policy](../tests/mojo/fixtures/README.md).
