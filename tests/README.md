# Running tests

Install both SDK environments and the example libraries as described in
[CONTRIBUTING.md](../CONTRIBUTING.md). Use `pixi run test-light` for CLI and
compiled API smoke checks. Run `pixi run test` for all suites at O0 and O3.

```bash
pixi run test --suite unit --optimization 0
pixi run test --suite acceptance --optimization 3
pixi run test --suite runtime
pixi run test --suite compile-fail
pixi run test --suite examples
pixi run test --jobs 1 --optimization 0 tests/mojo/suites/test_frontend.mojo
```

Add `--list` to discover cases without executing them. Each run prints the path
under `mojo/build/` containing the compiled suites, reports and individual
fixture inputs and process results. See [the runner design](../agent_docs/native_testing.md)
and [runtime matrix](e2e/README.md).
