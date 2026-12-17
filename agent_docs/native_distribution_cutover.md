# Native distribution

The supported interfaces are the Mojo executable and the compiled Mojo library.
Both use the compiler version pinned in the root workspace and Conda recipe.
The development build writes to `mojo/build/prefix`. The package build uses
the same script with the Conda host prefix and sets an executable-relative
library search path. The CLI resolves Clang and its headers from that prefix.

The release workflow verifies the tag, builds and tests the Conda package,
then installs it in a fresh Pixi project using the generated manifest.
The install check substitutes a local URL for the unpublished package and
retains its checksum. Only the tested artifacts go to GitHub Releases.
See [contributing](../CONTRIBUTING.md) for reproduction steps.
