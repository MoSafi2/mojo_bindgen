"""Public and developer CLI contracts shared by the parser and help renderer."""
from std.ffi import external_call, c_int
from std.os import getenv
from ._version import VERSION


@fieldwise_init
struct Choice(Copyable, Movable):
    var name: String
    var description: String


struct Option(Copyable, Movable):
    var name: String
    var description: String
    var metavar: String
    var short: String
    var choices: List[Choice]

    def __init__(
        out self,
        var name: String,
        var description: String,
        var metavar: String = "",
        var short: String = "",
        var choices: List[Choice] = [],
    ):
        self.name = name^
        self.description = description^
        self.metavar = metavar^
        self.short = short^
        self.choices = choices^


struct Group(Copyable, Movable):
    var name: String
    var options: List[Option]
    var developer: Bool

    def __init__(out self, var name: String, var options: List[Option], developer: Bool = False):
        self.name = name^
        self.options = options^
        self.developer = developer


def option_catalog() -> List[Group]:
    return [
        Group(
            "Output",
            [
                Option("--output", "Write Mojo bindings to a file [default: stdout]", "FILE", "-o"),
                Option(
                    "--layout-tests",
                    "Generate Mojo tests for C type sizes, alignment and field offsets",
                    "FILE",
                ),
                Option("--check", "Validate bindings without writing generated source files"),
                Option("--no-doc-comments", "Omit documentation comments from generated bindings"),
            ],
        ),
        Group(
            "Declaration selection",
            [
                Option("--header", "Include an additional public header [repeatable]", "FILE"),
                Option(
                    "--scope",
                    "Select declarations to include [default: all]",
                    "SCOPE",
                    choices=[
                        Choice("all", "Include declarations from all parsed headers"),
                        Choice("public", "Include public declarations and required dependencies"),
                    ],
                ),
                Option("--allow", "Include a C name and its dependencies [repeatable]", "NAME"),
                Option("--block", "Exclude a C name unless required [repeatable]", "NAME"),
            ],
        ),
        Group(
            "Clang",
            [
                Option("--include", "Add a header search directory [repeatable]", "DIR", "-I"),
                Option(
                    "--define", "Define a preprocessor macro [repeatable]", "NAME[=VALUE]", "-D"
                ),
                Option("--undefine", "Undefine a preprocessor macro [repeatable]", "NAME", "-U"),
                Option(
                    "--std",
                    "Set the C language standard [default: gnu11]",
                    "STANDARD",
                    choices=[
                        Choice("c89", "ISO C 1989"),
                        Choice("c90", "ISO C 1990"),
                        Choice("c99", "ISO C 1999"),
                        Choice("c11", "ISO C 2011"),
                        Choice("c17", "ISO C 2017"),
                        Choice("c23", "ISO C 2023"),
                        Choice("gnu89", "C89 with GNU extensions"),
                        Choice("gnu90", "C90 with GNU extensions"),
                        Choice("gnu99", "C99 with GNU extensions"),
                        Choice("gnu11", "C11 with GNU extensions"),
                        Choice("gnu17", "C17 with GNU extensions"),
                        Choice("gnu23", "C23 with GNU extensions"),
                    ],
                ),
                Option("--target", "Set the Clang target triple [default: host]", "TRIPLE"),
                Option("--sysroot", "Set the target system root", "DIR"),
            ],
        ),
        Group(
            "Linking",
            [
                Option(
                    "--link",
                    "Select the linking strategy [default: direct]",
                    "MODE",
                    choices=[
                        Choice("direct", "Resolve symbols at link time"),
                        Choice("dynamic", "Load shared libraries at runtime"),
                    ],
                ),
                Option("--library", "Set the library name [default: header filename stem]", "NAME"),
                Option("--link-name", "Override the linker name [default: library name]", "NAME"),
                Option("--library-path", "Set the shared library path for dynamic loading", "PATH"),
            ],
        ),
        Group(
            "ABI",
            [
                Option(
                    "--abi",
                    "Handle unsupported ABI declarations [default: warn]",
                    "POLICY",
                    choices=[
                        Choice("warn", "Generate supported bindings and emit warnings"),
                        Choice("strict", "Fail on unsupported ABI declarations"),
                        Choice("silent", "Generate supported bindings without ABI warnings"),
                    ],
                ),
            ],
        ),
        Group(
            "Diagnostics",
            [
                Option(
                    "--diagnostics",
                    "Select the diagnostic output format [default: text]",
                    "FORMAT",
                    choices=[
                        Choice("text", "Human-readable diagnostics"),
                        Choice("json", "Machine-readable JSON diagnostics"),
                        Choice("silent", "Suppress diagnostic output"),
                    ],
                ),
                Option(
                    "--diagnostics-output", "Write diagnostics to a file [default: stderr]", "FILE"
                ),
                Option(
                    "--report",
                    "Write declaration counts, ABI issues and diagnostics as JSON",
                    "FILE",
                ),
                Option("--warnings-as-errors", "Treat warnings as errors", short="-Werror"),
                Option(
                    "--color",
                    "Control terminal colors [default: auto]",
                    "WHEN",
                    choices=[
                        Choice("auto", "Detect terminal capabilities and respect NO_COLOR"),
                        Choice("always", "Always enable colors"),
                        Choice("never", "Disable colors"),
                    ],
                ),
            ],
        ),
        Group(
            "General",
            [
                Option("--print-mojo-path", "Print the installed Mojo package directory and exit"),
                Option("--help", "Print help information", short="-h"),
                Option("--help-dev", "Print developer and debugging options"),
                Option("--version", "Print version information", short="-V"),
            ],
        ),
        Group(
            "Frontend",
            [
                Option("--print-clang-args", "Print resolved Clang arguments as JSON and exit"),
                Option("--dump-preprocessed", "Write preprocessed C source to a file", "FILE"),
            ],
            developer=True,
        ),
        Group(
            "Intermediate representations",
            [
                Option("--dump-cir", "Write the C intermediate representation as JSON", "FILE"),
                Option(
                    "--dump-mojo-ir", "Write the Mojo intermediate representation as JSON", "FILE"
                ),
            ],
            developer=True,
        ),
    ]


def use_color(mode: String, fd: Int) -> Bool:
    return mode == "always" or (
        mode == "auto" and not getenv("NO_COLOR") and external_call["isatty", c_int](c_int(fd)) != 0
    )


def paint(text: String, code: String, enabled: Bool) -> String:
    if enabled:
        return "\x1b[" + code + "m" + text + "\x1b[0m"
    return text.copy()


def help_text(catalog: List[Group], developer: Bool, color: Bool) -> String:
    var result = paint("mojo-bindgen " + String(VERSION), "1", color) + "\n"
    if developer:
        result += "Developer and debugging options.\n"
    else:
        result += "Generate Mojo bindings from C headers.\n"
    result += (
        "\n"
        + paint("Usage:", "1", color)
        + " mojo-bindgen [OPTIONS] <HEADER> [-- <CLANG_ARGS>...]\n"
    )
    if developer:
        result += "\nInternal formats may change between releases.\n"
    else:
        result += "\n" + paint("Arguments:", "1", color) + "\n"
        result += "  <HEADER>          Primary C header\n  [CLANG_ARGS]...   Arguments passed directly to Clang after --\n"
    for group in catalog:
        if group.developer != developer:
            continue
        result += "\n" + paint(group.name + ":", "1", color) + "\n"
        for idx in range(len(group.options)):
            ref opt = group.options[idx]
            if idx:
                result += "\n"
            var label = opt.short + ", " if opt.short else String("    ")
            label += opt.name
            if opt.metavar:
                label += " <" + opt.metavar + ">"
            result += "  " + paint(label, "36", color) + "\n          " + opt.description + "\n"
            if len(opt.choices):
                result += "\n          Possible values:\n"
                for choice in opt.choices:
                    var key = choice.name.copy()
                    while key.byte_length() < 10:
                        key += " "
                    result += "            " + key + choice.description + "\n"
    result += "\n" + paint("Examples:", "1", color) + "\n"
    var examples: List[String]
    if developer:
        examples = [
            "api.h -Iinclude --print-clang-args",
            "api.h --dump-preprocessed api.i --check",
            "api.h --dump-cir api.cir.json --check",
            "api.h --dump-mojo-ir api.mojo-ir.json --check",
            "api.h -o api.mojo --dump-cir c.json --dump-mojo-ir mojo.json",
        ]
    else:
        examples = [
            "sqlite3.h -o sqlite3.mojo",
            "api.h -Iinclude -DFEATURE=1 --std=c17",
            "api.h --header extra.h --scope=public -o api.mojo",
            "api.h --link=dynamic --library=foo -o foo.mojo",
            "api.h -o api.mojo --layout-tests test_api.mojo",
            "api.h --check --abi=strict",
            "api.h -- -fms-extensions -fshort-enums",
        ]
    for example in examples:
        result += "  " + paint("mojo-bindgen " + example, "32", color) + "\n"
    if developer:
        result += "\nRun 'mojo-bindgen --help' for general options.\n"
    else:
        result += "\n" + paint("Exit status:", "1", color) + "\n"
        result += "  0    Success\n  1    Generation, validation or diagnostic policy failure\n  2    Invalid command-line arguments\n"
    return result^


def _distance(left: String, right: String) -> Int:
    var row = List[Int]()
    for j in range(right.byte_length() + 1):
        row.append(j)
    for i in range(left.byte_length()):
        var prev = row[0]
        row[0] = i + 1
        for j in range(right.byte_length()):
            var cost = 0 if left.as_bytes()[i] == right.as_bytes()[j] else 1
            var best = min(row[j] + 1, row[j + 1] + 1, prev + cost)
            prev = row[j + 1]
            row[j + 1] = best
    return row[right.byte_length()]


def _tip(value: String, candidates: List[String]) -> String:
    if value.byte_length() > 32:
        return ""
    var best = 3
    var suggestion = String()
    for candidate in candidates:
        var distance = _distance(value, candidate)
        if distance < best:
            best = distance
            suggestion = candidate.copy()
        elif distance == best:
            suggestion = ""
    if suggestion:
        return "\n\n  tip: did you mean '" + suggestion + "'?"
    return ""


def parse_option(
    catalog: List[Group], args: List[String], mut i: Int
) raises -> Tuple[String, String]:
    var flag = args[i].copy()
    i += 1
    var attached = Optional[String]()
    if (
        flag.startswith("-I")
        or flag.startswith("-D")
        or flag.startswith("-U")
        or flag.startswith("-o")
    ) and flag.byte_length() > 2:
        attached = String(flag[byte=2:])
        var head = String(flag[byte=0:2])
        flag = head^
    elif case .some(eq) = flag.find("="):
        attached = String(flag[byte = eq + 1 :])
        var head = String(flag[byte=0:eq])
        flag = head^
    for group in catalog:
        for opt in group.options:
            if flag != opt.name and flag != opt.short:
                continue
            if not opt.metavar:
                if attached:
                    raise Error(flag + " does not take a value")
                return (opt.name.copy(), String())
            var value = String()
            if attached:
                value = attached.value()
            elif i < len(args) and (not args[i].startswith("-") or args[i] == "-"):
                value = args[i].copy()
                i += 1
            if not value:
                raise Error("missing value for " + flag + " (expected " + opt.metavar + ")")
            if len(opt.choices):
                var valid = List[String]()
                var names = String()
                for choice in opt.choices:
                    if value == choice.name:
                        return (opt.name.copy(), value^)
                    valid.append(choice.name.copy())
                    if names:
                        names += ", "
                    names += choice.name
                raise Error(
                    "invalid value '"
                    + value
                    + "' for '"
                    + flag
                    + "'\n\n  possible values: "
                    + names
                    + _tip(value, valid)
                )
            return (opt.name.copy(), value^)
    var candidates = List[String]()
    for group in catalog:
        for opt in group.options:
            candidates.append(opt.name.copy())
    raise Error("unknown option '" + flag + "'" + _tip(flag, candidates))
