"""Native header CLI; debug JSON is optional output, never a runtime dependency."""
from std.os import path
from std.pathlib import Path
from std.memory import ArcPointer
from std.ffi import external_call, c_int
from .orchestrator import BindgenOptions, BindgenOrchestrator
from .parsing.frontend import ClangOptions
from .ir import LinkMode, Unit, IRDiagnostic
from .serde import dumps_cir, dumps_mojo_ir
from ._debug_json import JSON, dump_json
from ._numbers import IntegerValue
from ._installation import installation_root
from ._version import VERSION
from .cli_options import option_catalog, parse_option, help_text, paint, use_color


def stderr(text: String):
    _ = external_call["write", Int](c_int(2), text.unsafe_ptr(), text.byte_length())


def _diagnostic_json(d: IRDiagnostic, stage: String) -> JSON:
    var fields = Dict[String, ArcPointer[JSON]]()
    fields["stage"] = ArcPointer(JSON.string(stage.copy()))
    fields["severity"] = ArcPointer(JSON.string(d.severity.copy()))
    fields["message"] = ArcPointer(JSON.string(d.message.copy()))
    fields["file"] = ArcPointer(JSON.string(d.file.value()) if d.file else _null())
    fields["line"] = ArcPointer(JSON.integer(IntegerValue(d.line.value())) if d.line else _null())
    fields["col"] = ArcPointer(JSON.integer(IntegerValue(d.col.value())) if d.col else _null())
    fields["decl_id"] = ArcPointer(JSON.string(d.decl_id.value()) if d.decl_id else _null())
    return JSON.object(fields^)


def diagnostic_rows(unit: Unit, issues: List[IRDiagnostic]) -> JSON:
    var rows = List[ArcPointer[JSON]]()
    for d in unit.diagnostics:
        rows.append(ArcPointer(_diagnostic_json(d, "frontend")))
    for d in issues:
        rows.append(ArcPointer(_diagnostic_json(d, "abi")))
    return JSON.array(rows^)


def diagnostic_text(unit: Unit, mode: String, issues: List[IRDiagnostic], color: Bool) -> String:
    if mode == "json":
        return dump_json(diagnostic_rows(unit, issues))
    var result = String()
    for d in unit.diagnostics:
        if result:
            result += "\n"
        result += (
            (d.file.value() if d.file else String("<unknown>"))
            + ":"
            + String(d.line.value() if d.line else 0)
            + ":"
            + String(d.col.value() if d.col else 0)
            + ": "
            + paint(d.severity, "33" if d.severity == "warning" else "31", color)
            + ": "
            + d.message
        )
    for issue in issues:
        if result:
            result += "\n"
        result += paint("ABI warning:", "33", color) + " " + issue.message
    return result^


def _path_key(name: String) raises -> String:
    if Path(name).exists():
        return path.realpath(name)
    var parent = path.dirname(name)
    if not parent:
        parent = "."
    if Path(parent).is_dir():
        return path.realpath(parent) + "/" + Path(name).name()
    return name.copy()


def run_cli(args: List[String]) -> Int:
    var catalog = option_catalog()
    var options = BindgenOptions("")
    var clang = ClangOptions()
    var diagnostics = String("text")
    var diagnostics_output = Optional[String]()
    var report = Optional[String]()
    var strict = False
    var cir = Optional[String]()
    var mojo_ir = Optional[String]()
    var preprocessed = Optional[String]()
    var warnings_as_errors = False
    var print_args = False
    var check = False
    var color = String("auto")
    var info = String("--help") if len(args) == 1 else String()
    var i = 1
    try:
        while i < len(args):
            if args[i] == "--":
                for j in range(i + 1, len(args)):
                    clang.raw_args.append(args[j].copy())
                break
            if not args[i].startswith("-"):
                if options.header:
                    raise Error(
                        "unexpected header '"
                        + args[i]
                        + "'\n\n  tip: use --header to include another file"
                    )
                options.header = args[i].copy()
                i += 1
                continue
            var item = parse_option(catalog, args, i)
            ref flag = item[0]
            var value = item[1].copy()
            if (
                flag == "--help"
                or flag == "--help-dev"
                or flag == "--version"
                or flag == "--print-mojo-path"
            ):
                info = flag.copy()
            elif flag == "--color":
                color = value^
            elif flag == "--check":
                check = True
            elif flag == "--warnings-as-errors":
                warnings_as_errors = True
            elif flag == "--no-doc-comments":
                options.emit_options.emit_doc_comments = False
            elif flag == "--print-clang-args":
                print_args = True
            elif flag == "--abi":
                strict = value == "strict"
                options.emit_options.warn_abi = value != "silent"
            elif flag == "--header":
                options.include_headers.append(value^)
            elif flag == "--scope":
                options.public_only = value == "public"
            elif flag == "--allow":
                options.allowlist.append(value^)
            elif flag == "--block":
                options.blocklist.append(value^)
            elif flag == "--include":
                clang.raw_args.append("-I" + value)
            elif flag == "--define":
                clang.raw_args.append("-D" + value)
            elif flag == "--undefine":
                clang.raw_args.append("-U" + value)
            elif flag == "--std":
                clang.std = value^
            elif flag == "--target":
                clang.target = value^
            elif flag == "--sysroot":
                clang.sysroot = value^
            elif flag == "--library":
                options.library = value^
            elif flag == "--link-name":
                options.link_name = value^
            elif flag == "--library-path":
                options.emit_options.library_path_hint = value^
            elif flag == "--link":
                options.emit_options.linking = (
                    LinkMode.OWNED_DL_HANDLE if value == "dynamic" else LinkMode.EXTERNAL_CALL
                )
            elif flag == "--output":
                options.output = value^
            elif flag == "--layout-tests":
                options.layout_tests = True
                options.layout_test_output = value^
            elif flag == "--diagnostics":
                diagnostics = value^
            elif flag == "--report":
                report = value^
            elif flag == "--diagnostics-output":
                diagnostics_output = value^
            elif flag == "--dump-cir":
                cir = value^
            elif flag == "--dump-mojo-ir":
                mojo_ir = value^
            elif flag == "--dump-preprocessed":
                preprocessed = value^
            else:
                raise Error("unhandled option " + flag)
        if info:
            if info == "--version":
                print("mojo-bindgen " + String(VERSION))
            elif info == "--print-mojo-path":
                print(installation_root() + "/lib/mojo")
            else:
                print(help_text(catalog, info == "--help-dev", use_color(color, 1)), end="")
            return 0
        if not options.header:
            raise Error("missing HEADER")
        if check and (options.output or options.layout_tests):
            var conflict = String("--output") if options.output else String("--layout-tests")
            raise Error(
                "'--check' cannot be used with '"
                + conflict
                + "'\n\n  tip: remove '--check' to generate bindings"
            )
        if options.output and options.output.value() == "-":
            options.output = None
        if (
            options.emit_options.library_path_hint
            and options.emit_options.linking == LinkMode.EXTERNAL_CALL
        ):
            raise Error("'--library-path' requires '--link=dynamic'")
        if diagnostics_output and diagnostics == "silent":
            raise Error("--diagnostics-output requires --diagnostics text or json")
        var outputs = List[String]()
        for output in [
            options.output.copy(),
            options.layout_test_output.copy(),
            diagnostics_output.copy(),
            report.copy(),
            cir.copy(),
            mojo_ir.copy(),
            preprocessed.copy(),
        ]:
            if output:
                var key = _path_key(output.value())
                if key == _path_key(options.header):
                    raise Error("output would overwrite input '" + output.value() + "'")
                for header in options.include_headers:
                    if key == _path_key(header):
                        raise Error("output would overwrite input '" + output.value() + "'")
                if key in outputs:
                    raise Error(
                        "multiple outputs use '" + output.value() + "'. Choose separate files"
                    )
                outputs.append(key^)
        if print_args and len(outputs):
            raise Error("--print-clang-args cannot be combined with file outputs")
    except e:
        stderr(
            paint("error:", "31", use_color(color, 2))
            + " "
            + String(e)
            + "\n\nFor more information, try '--help'.\n"
        )
        return 2
    options.clang_options = clang^
    try:
        # Collect every finding before applying CLI output policy.
        var warn = options.emit_options.warn_abi
        options.emit_options.warn_abi = warn or strict or Bool(report)
        var orchestrator = BindgenOrchestrator(options.copy())
        if print_args:
            var values = List[ArcPointer[JSON]]()
            for arg in orchestrator.normalized_clang_args():
                values.append(ArcPointer(JSON.string(arg.copy())))
            print(dump_json(JSON.array(values^)))
            return 0
        var result = orchestrator.run()
        # libclang owns diagnostics. A second clang -E warning would corrupt JSON stderr.
        var preprocessed_text = Optional[String]()
        if preprocessed:
            preprocessed_text = orchestrator.dump_preprocessed(quiet=True)
        if report:
            var fields = Dict[String, ArcPointer[JSON]]()
            fields["declarations"] = ArcPointer(
                JSON.integer(IntegerValue(len(result.mojo_module.decls)))
            )
            fields["abi_issues"] = ArcPointer(
                JSON.integer(IntegerValue(len(result.abi_diagnostics)))
            )
            fields["diagnostics"] = ArcPointer(diagnostic_rows(result.unit, result.abi_diagnostics))
            Path(report.value()).write_text(dump_json(JSON.object(fields^)) + "\n")
        if not warn and not strict:
            result.abi_diagnostics.clear()
        if diagnostics != "silent" and (
            Bool(result.unit.diagnostics)
            or Bool(result.abi_diagnostics)
            or Bool(diagnostics_output)
        ):
            var text = (
                diagnostic_text(
                    result.unit,
                    diagnostics,
                    result.abi_diagnostics,
                    use_color(color, 2) and (not diagnostics_output or color == "always"),
                )
                + "\n"
            )
            if diagnostics_output:
                Path(diagnostics_output.value()).write_text(text)
            else:
                stderr(text)
        if preprocessed:
            Path(preprocessed.value()).write_text(preprocessed_text.value())
        if cir:
            Path(cir.value()).write_text(dumps_cir(result.unit))
        if mojo_ir:
            Path(mojo_ir.value()).write_text(dumps_mojo_ir(result.mojo_module))
        if strict and result.abi_diagnostics:
            return 1
        if options.output:
            Path(options.output.value()).write_text(result.bindings_source)
        elif not check:
            print(result.bindings_source, end="")
        if options.layout_test_output and result.layout_test_source:
            Path(options.layout_test_output.value()).write_text(result.layout_test_source.value())
        if warnings_as_errors:
            if result.abi_diagnostics:
                return 1
            for d in result.unit.diagnostics:
                if d.severity == "warning":
                    return 1
        return 0
    except e:
        if diagnostics == "silent":
            return 1
        var text: String
        if diagnostics == "json":
            var issue = IRDiagnostic("error", String(e), options.header.copy())
            text = "[" + dump_json(_diagnostic_json(issue, "generation")) + "]\n"
        else:
            var colored = use_color(color, 2) and (not diagnostics_output or color == "always")
            text = (
                paint("error:", "31", colored)
                + " "
                + String(e)
                + "\nprimary header: "
                + options.header
                + "\n"
            )
        if diagnostics_output:
            try:
                Path(diagnostics_output.value()).write_text(text)
                return 1
            except:
                # The diagnostic destination itself may be unwritable.
                pass
        stderr(text)
        return 1


def _null() -> JSON:
    return JSON.null()
