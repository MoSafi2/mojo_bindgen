# How a header becomes a Mojo module

The [CLI](../src/mojo_bindgen/cli.mojo) and [library](api.md) share
[the same orchestration code](../src/mojo_bindgen/orchestrator.mojo).
Start with the first stage where a declaration looks wrong.

| Symptom | Inspect |
| --- | --- |
| Missing headers or incorrect macro values | `--print-clang-args` and `--dump-preprocessed` |
| Missing declarations, unexpected qualifiers or sizes | `--dump-cir` |
| Unexpected storage, stub or linking strategy | `--dump-mojo-ir` and `--report` |
| Correct target types but invalid Mojo syntax | [Source printer](../src/mojo_bindgen/codegen/mojo_ir_printer.mojo) |

Run these commands from a checkout. The first prints a JSON array and exits.
The second writes the intermediate representations (IR) without generating files
for bindings or layout tests.

```bash
pixi run mojo-bindgen packaging/conda/native_smoke.h --print-clang-args
pixi run mojo-bindgen packaging/conda/native_smoke.h --check \
  --dump-preprocessed build/sample.i --dump-cir build/sample.cir.json \
  --dump-mojo-ir build/sample.mojo.json --report build/report.json
```

## 1. Parse and select declarations

[ClangFrontend](../src/mojo_bindgen/parsing/frontend.mojo) builds compiler
arguments and combines multiple entry headers in an umbrella header.
Explicit targets, sysroots and disabled standard includes affect host header
discovery. The [ABI probe](../src/mojo_bindgen/parsing/target_abi.mojo)
uses the compiler flags to determine the C target's geometry.

[ClangParser](../src/mojo_bindgen/parsing/parser.mojo) collects diagnostics
and lowers declarations and macros into a `Unit`. For redeclarations it
prefers an explicit function prototype. The [record registry](../src/mojo_bindgen/parsing/registry.mojo)
tracks declared, building and completed records. A pointer can refer to a record
by ID while its definition is still being built.

[Selection](../src/mojo_bindgen/analysis/selection.mojo) filters roots by source
file and C name, follows type and constant references, then restores source
order. `--dump-cir` and `BindgenResult.unit` expose this selected input
before normalization.

## 2. Validate and normalize C IR

[AnalysisOrchestrator](../src/mojo_bindgen/analysis/pipeline.mojo) runs
the [C IR passes](../src/mojo_bindgen/analysis/cir/) in this order.

1. `ValidateIRPass` checks the source structure.
2. `SignatureRecordStubPass` supplies missing record declarations needed by signatures.
3. `CIRCanonicalizer` reconciles declarations and rewrites references.
4. `ValidateIRPass` checks the result, then `ValidateReferencesPass` checks its references.

The [IR schema](../src/mojo_bindgen/ir.mojo) uses separate recursive families
for C types and expressions (`CType`, `CConstExpr`) and their Mojo equivalents
(`MojoType`, `MojoConstExpr`). Treat published `ArcPointer` children as immutable.
Shared subtrees and nominal recursion through declaration IDs are valid.
A structural cycle in a type tree is invalid.

## 3. Map types and declarations

The [analysis context](../src/mojo_bindgen/analysis/facts/context.mojo)
belongs to one normalized unit. It holds declaration indexes, dependencies,
alias classifications, target queries and record layout and storage facts.
[MapUnitPass](../src/mojo_bindgen/analysis/mojo/unit_mapping.mojo) reuses the
context only for that same unit.

- [Type mapping](../src/mojo_bindgen/analysis/mojo/type_mapping.mojo)
  maps C types recursively. Function and callback parameters undergo
  [C parameter adjustment](../src/mojo_bindgen/analysis/facts/parameter_types.mojo).
  An array field retains its shape while an array parameter decays to a pointer.
- [Expression mapping](../src/mojo_bindgen/analysis/mojo/const_expr_mapping.mojo)
  translates supported constants and casts. `sizeof` uses the C layout.
- [Declaration mapping](../src/mojo_bindgen/analysis/mojo/decl_mapping.mojo)
  can emit multiple declarations for one input. It applies the
  [ABI checks](abi.md) before choosing a wrapper, external declaration or stub.

## 4. Finalize and print

[Record policies](../src/mojo_bindgen/analysis/mojo/record_policies.mojo)
determine transfer and passability traits. [Normalization](../src/mojo_bindgen/codegen/normalize_mojo_module.mojo)
resolves physical padding, names and dependencies.
[Final validation](../src/mojo_bindgen/analysis/mojo/validate_finalized.mojo)
checks emitted types, references and call signatures. The printer and
[layout tests](../src/mojo_bindgen/layout_tests/generator.mojo) use the
same finalized member list.

`--dump-mojo-ir` exposes the finalized module. For intermediate snapshots
use `AnalysisOrchestrator().analyze_pipeline(unit)` in a test. Production
generation keeps only the normalized C unit and final Mojo module from analysis.

## Debug data

[mojo_bindgen.serde](../src/mojo_bindgen/serde.mojo) provides
`dumps_cir` / `loads_cir` and `dumps_mojo_ir` / `loads_mojo_ir`.
The JSON representation is unversioned. Node envelopes carry `kind` and
`fields`. Decoders reject unknown fields and payloads from the wrong IR family.
When changing the schema, review the [reference fixtures](../tests/fixtures/README.md)
and test round trips. For automation that needs counts and diagnostics, use
`--report` instead of depending on internal IR fields.
