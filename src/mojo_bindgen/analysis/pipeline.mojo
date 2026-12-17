"""Analysis pass ordering and per-input ownership boundaries."""
from std.memory import ArcPointer
from ..ir import *
from .cir.validate_ir import ValidateIRPass
from .cir.reachability import SignatureRecordStubPass
from .cir.cir_canonicalizer import CIRCanonicalizer
from .cir.reference_validation import ValidateReferencesPass
from .facts.context import AnalysisContext, build_analysis_context
from .mojo.mojo_emit_options import MojoEmitOptions
from .mojo.unit_mapping import MapUnitPass
from .mojo.record_policies import assign_record_policies
from ..codegen.normalize_mojo_module import normalize_mojo_module


@fieldwise_init
struct AnalysisArtifacts(Copyable, Movable):
    var raw_unit: ArcPointer[Unit]
    var validated_unit: ArcPointer[Unit]
    var normalized_unit: ArcPointer[Unit]
    var context: ArcPointer[AnalysisContext]
    var policy_light_module: MojoModule
    var mojo_module: MojoModule


@fieldwise_init
struct NormalizedAnalysis(Copyable, Movable):
    var normalized_unit: ArcPointer[Unit]
    var mojo_module: MojoModule

    def unpack(deinit self) -> Tuple[ArcPointer[Unit], MojoModule]:
        return (self.normalized_unit^, self.mojo_module^)

    def take_module(deinit self) -> MojoModule:
        return self.mojo_module^


struct AnalysisOrchestrator(Copyable, Movable):
    var options: MojoEmitOptions

    def __init__(out self, var options: MojoEmitOptions = MojoEmitOptions()):
        self.options = options^

    def normalize_cir(self, unit: Unit) raises -> Unit:
        ValidateIRPass().check(unit)
        var stubs = SignatureRecordStubPass().run(unit)
        var canonical = CIRCanonicalizer().canonicalize(stubs.unit)
        ValidateIRPass().check(canonical)
        ValidateReferencesPass().check(canonical)
        return canonical^

    def map_normalized(
        self, unit: ArcPointer[Unit], var context: Optional[ArcPointer[AnalysisContext]] = {}
    ) raises -> MojoModule:
        return MapUnitPass(self.options.copy(), context^).run(unit)

    def finalize(self, module: MojoModule) raises -> MojoModule:
        return normalize_mojo_module(assign_record_policies(module))

    def analyze_pipeline(self, unit: Unit) raises -> AnalysisArtifacts:
        var raw = ArcPointer(unit.copy())
        var normalized = ArcPointer(self.normalize_cir(unit))
        # Validation is read-only. Only the debug API needs an independent snapshot.
        var validated = ArcPointer(unit.copy())
        var context = ArcPointer(build_analysis_context(normalized))
        var mapped = self.map_normalized(normalized, context.copy())
        var final = self.finalize(mapped)
        return AnalysisArtifacts(raw^, validated^, normalized^, context^, mapped^, final^)

    def analyze(self, unit: Unit) raises -> MojoModule:
        var result = self.analyze_normalized(unit)
        return result^.take_module()

    def analyze_normalized(self, unit: Unit) raises -> NormalizedAnalysis:
        var normalized = ArcPointer(self.normalize_cir(unit))
        var mapped = self.map_normalized(normalized)
        var final = self.finalize(mapped)
        return NormalizedAnalysis(normalized^, final^)
