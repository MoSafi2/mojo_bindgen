# Contributing

For the full suite, use Linux x86-64-v3 with Pixi 0.87.0 or newer, Bash, GCC, Clang, binutils
and the standard GNU command-line tools. CI runs the header-sensitive checks
on Ubuntu 26.04.
Differences in system C headers can change the parsed declarations.

```bash
pixi install --locked --all
pixi install --locked --manifest-path examples/pixi.toml
pixi run format-check
pixi run test-light
pixi run test
```

On Apple Silicon macOS, install the Xcode command line tools and Pixi 0.87.0
or newer. The macOS CI job runs these checks from the repository root.

```bash
pixi install --locked
pixi run --locked test-light
pixi run --locked bash scripts/test_native_calls.sh
```

The native call tests exercise C callbacks through direct and dynamic linking
at O0 and O3 and check ARM64 by-value restrictions on all three hosts.
The full frozen fixture suite targets Linux x86-64.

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
| [docs/](docs/) | [API](docs/api.md), [ABI support](docs/abi.md) and [generator architecture](docs/architecture.md) |
| [scripts/](scripts/) | Build, test and packaging automation |
| `build/` | Ignored development binaries, compiler cache and test reports |
| `dist/release/` | Ignored release artifacts |

Use `-I src` to compile against the library directly from a checkout.
Installed consumers can follow the [API guide](docs/api.md).

## Package and release checks

Build the Conda package and install it in a fresh Pixi project.

```bash
pixi run --locked -e package package-build
bash scripts/test_package.sh
```

The [installation check](scripts/test_package.sh) substitutes a local URL for
the unpublished package and retains its checksum. It exercises the installed
CLI and compiles a consumer against the public module.

Keep the versions in `pixi.toml`, `src/mojo_bindgen/_version.mojo` and
`packaging/conda/recipe.yaml` aligned. Update the lockfile after dependency
changes. Open a same-repository `release/vX.Y.Z` PR into main. Merging authorizes
final checks, tagging, publication to Forge and GitHub, and fresh installs on
all three platforms. Rerun a failed release workflow to resume. Never replace
an existing asset with different bytes.

Daily checks look for stable Mojo releases across all three platforms.
A `release/mojo-X.Y.Z` PR adds a version to `.github/compilers.json`.
Review the native checks, especially the dependency consumer, before merging.
If source changes are needed, bump the package version as well. A compatible
new compiler can add builds to an unchanged release. Keep the 1.3.0 lock
for development. Nightly failures are advisory.

Apply the `snooze` label to pause reminders, or close the proposal to skip
that compiler. Reminders start after three days and repeat weekly.
Run `python3 scripts/test_solver.py` to check Pixi selection with synthetic
compiler records. After a single native package build, `python3 scripts/compare_cli.py`
compares three fresh environments per installation method using Pixi's shared
cache. Archive bytes measure dependency size, independent of cache hits.

## Continuous integration

The [CI workflow](.github/workflows/ci.yml) runs for PRs targeting `main`
or `master` and pushes to either branch or `integration/**`. Run individual
suites locally first. To check a specific branch on GitHub, use
`gh workflow run ci.yml --ref BRANCH` or **Run workflow** in GitHub Actions.

## Local performance checks

After building and installing the example workspace, use
`pixi run --locked bash scripts/benchmark.sh` to collect CSV measurements for
SQLite, Cairo, libpng, zlib and the stress corpus. Optional arguments select
the generator executable and repetition count. Compare medians on an idle
machine with identical headers. Peak RSS is sampled from Linux procfs and
can underestimate very short runs. Investigate repeatable regressions over 5%.
