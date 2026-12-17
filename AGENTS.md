# Repository guidelines

Use the root Pixi workspace and stable Mojo 1.3.0. Follow [CONTRIBUTING.md](CONTRIBUTING.md)
for build, formatting, test and package checks.

- Keep production logic in `mojo/mojo_bindgen/` and the executable entry point in `mojo/main.mojo`.
- Keep parsing and C lowering in `parsing/`, validation and mapping in `analysis/`,
  recursive schemas in `ir.mojo` and emission in `codegen/`.
- Use four spaces, snake_case functions, PascalCase types and concise docstrings.
- Put assertions in Mojo TestSuite. Limit shell scripts to automation.
- Review frozen fixture changes independently. Preserve the C headers and runtime oracles.
- Use concise imperative commits. Include test evidence and update user documentation
  when changing the CLI, API or generated bindings.
