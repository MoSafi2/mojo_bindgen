# Contributing

Use Linux x86-64-v3 with Pixi, Bash, GCC, Clang, binutils and the standard GNU
command-line tools. CI runs the header-sensitive checks on Ubuntu 26.04.
Differences in system C headers can change the parsed declarations.

```bash
pixi install --locked --all
pixi install --locked --manifest-path examples/pixi.toml
pixi run format-check
pixi run test-light
pixi run test --suite unit --optimization 0
pixi run test
pixi run -e package package-build
bash scripts/test_package.sh
```

Use `pixi run format` to format Mojo. For selected tests and debugging, see
[the test guide](tests/README.md). Run examples with `pixi run example-zlib`,
`example-cairo`, `example-sqlite` or `example-libpng`.

Keep changes focused. Add Mojo tests for behavioral changes and review generated
source diffs against the C ABI. Document changes affecting consumers.

## Repository layout

| Path | Contents |
| --- | --- |
| [src/main.mojo](src/main.mojo) | Command-line entry point |
| [src/mojo_bindgen/](src/mojo_bindgen/) | Importable library, parser, analysis and code generation |
| [tests/](tests/README.md) | Mojo suites, C fixtures and test drivers |
| [packaging/conda/](packaging/conda/) | Conda recipe and installed-package checks |
| [examples/](examples/) | Consumers built against real C libraries |
| [docs/](docs/) | API, design and testing guides |
| [docs/history/](docs/history/) | Historical migration plans and results |
| [scripts/](scripts/) | Build, test and packaging automation |
| `build/` | Ignored development binaries, compiler cache and test reports |
| `dist/release/` | Ignored release artifacts |

Use `-I src` to compile against the library directly from a checkout.
Installed consumers can follow the [API guide](docs/api.md).

## Releases

Keep the versions in `pixi.toml`, `src/mojo_bindgen/_version.mojo` and
`packaging/conda/recipe.yaml` aligned. Update the lockfile after dependency
changes. A matching version tag triggers CI and publishes the tested Linux
Conda package, Pixi manifest and SHA256SUMS to GitHub Releases. The release
job uses the artifact built by CI from the tag.

The CI workflow runs on PRs into main and pushes to `integration/**`. To run
the full matrix on a selected branch after the workflow lands on main, use
`gh workflow run ci.yml --ref BRANCH` or Run workflow in GitHub Actions.

## Local performance checks

After building and installing the example workspace, use
`pixi run --locked bash scripts/benchmark.sh` to collect CSV measurements for
SQLite, Cairo, libpng, zlib and the stress corpus. Optional arguments select
the generator executable and repetition count. Compare medians on an idle
machine with identical headers. Peak RSS is sampled from Linux procfs and
can underestimate very short runs. Investigate repeatable regressions over 5%.
