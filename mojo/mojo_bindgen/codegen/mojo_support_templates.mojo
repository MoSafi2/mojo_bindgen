"""Shared binding support source."""
from ..ir import LinkMode, MojoModule

comptime _DYNAMIC_LIBRARY_LOADER = """
def _bindgen_env_path(name: String) -> String:
    var value = getenv(name)
    if value:
        return value
    return ""

def _bindgen_append_dylib_candidate(mut paths: List[Path], path: String):
    if path != "":
        paths.append(Path(path))

def _bindgen_dylib_candidates() -> List[Path]:
    var paths = List[Path]()
    _bindgen_append_dylib_candidate(paths, _bindgen_env_path(_BINDGEN_LIB_PATH_ENV))
    _bindgen_append_dylib_candidate(paths, _bindgen_env_path(_BINDGEN_GENERIC_LIB_PATH_ENV))
    _bindgen_append_dylib_candidate(paths, _BINDGEN_LIB_PATH_CANDIDATE)
    comptime suffix = platform_map["shared library suffix", linux=".so", macos=".dylib"]()
    var filename = "lib" + String(_BINDGEN_LINK_NAME) + String(suffix)
    var prefix = _bindgen_env_path("CONDA_PREFIX")
    if prefix:
        paths.append(Path(prefix + "/lib/" + filename))
        paths.append(Path(prefix + "/bin/" + filename))
    var project_root = _bindgen_env_path("PIXI_PROJECT_ROOT")
    var env_name = _bindgen_env_path("PIXI_ENVIRONMENT_NAME")
    if project_root and env_name:
        paths.append(Path(project_root + "/.pixi/envs/" + env_name + "/lib/" + filename))
    paths.append(Path(String(_BINDGEN_LINK_NAME)))
    paths.append(Path(filename))
    comptime if CompilationTarget.is_linux():
        paths.append(Path(filename + ".1"))
    elif CompilationTarget.is_macos():
        paths.append(Path("/usr/local/lib/" + filename))
        paths.append(Path("/opt/homebrew/lib/" + filename))
    return paths^

def _bindgen_init_dylib() -> OwnedDLHandle:
    var paths = _bindgen_dylib_candidates()
    for path in paths:
        try:
            return OwnedDLHandle(path)
        except:
            pass
    abort(t"bindgen: failed to load dynamic library '{_BINDGEN_LIB_NAME}' from {paths}")
"""
comptime _CACHED_DL_HELPERS = """# The cached owner lives until process teardown; do not close it.
def _bindgen_dylib() -> Pointer[OwnedDLHandle, MutUntrackedOrigin]:
    try:
        return _BINDGEN_DYLIB.get_or_create_ptr()
    except e:
        abort(t"bindgen: failed to initialize dynamic library '{_BINDGEN_LIB_NAME}': {e}")"""
comptime _GLOBAL_SYMBOL_HELPERS = """struct GlobalVar[T: Copyable & Deinitable, //, link: StaticString]:
    @staticmethod
    def _raw() -> Pointer[Self.T, MutUntrackedOrigin]:
        var owner = _bindgen_dylib()
        if case .some(ptr) = owner[].get_symbol[Self.T](StringSpan(Self.link)):
            return ptr
        abort(t"bindgen: missing C global symbol '{Self.link}' in dynamic library '{_BINDGEN_LIB_NAME}'")

    @staticmethod
    def ptr() -> Pointer[Self.T, MutUntrackedOrigin]:
        return Self._raw()

    @staticmethod
    def load() -> Self.T:
        return Self._raw()[].copy()

    @staticmethod
    def store(value: Self.T):
        var p = Self._raw()
        p[] = value.copy()

struct GlobalConst[T: Copyable & Deinitable, //, link: StaticString]:
    @staticmethod
    def _raw() -> Pointer[Self.T, ImmUntrackedOrigin]:
        var owner = _bindgen_dylib().as_imm()
        if case .some(ptr) = owner[].get_symbol[Self.T](StringSpan(Self.link)):
            return ptr
        abort(t"bindgen: missing C global symbol '{Self.link}' in dynamic library '{_BINDGEN_LIB_NAME}'")

    @staticmethod
    def ptr() -> Pointer[Self.T, ImmUntrackedOrigin]:
        return Self._raw()

    @staticmethod
    def load() -> Self.T:
        return Self._raw()[].copy()"""
comptime _VARIADIC_HELPERS = """def _bindgen_check_vararg[T: AnyType]():
    # Derive the address-space spelling from this SDK's generic pointer.
    comptime name = reflect[T].name[qualified_builtins=True]()
    comptime sample = reflect[Pointer[Int, MutUntrackedOrigin]].name[qualified_builtins=True]()
    comptime prefix = sample[byte = :sample.find("[").value()+1]
    comptime suffix = sample[byte = sample.rfind(",").value():]
    comptime optional = reflect[Optional[Int]].name[qualified_builtins=True]()
    comptime maybe = optional[byte = :optional.find("[").value()+1]
    comptime pointer = name.startswith(prefix) and name.endswith(suffix)
    comptime nullable_pointer = name.startswith(String(maybe)+String(prefix)) and name.endswith(String(suffix)+"]")
    comptime assert (
        T == c_int or T == c_uint or T == c_long or T == c_ulong
        or T == c_long_long or T == c_ulong_long or T == c_double
        or T == Bool or T == Int8 or T == UInt8 or T == Int16 or T == UInt16 or T == Float32
        or ((pointer or nullable_pointer) and conforms_to(T, RegisterPassable))
    ), "C vararg must be a C scalar, a type promoted by C, or a generic pointer; convert strings with as_c_string_span"
"""


def escape_mojo_string(value: String) -> String:
    return (
        value.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\r", "\\r")
        .replace("\t", "\\t")
        .replace("\0", "\\0")
    )


def _library_path_env_var(name: String) -> String:
    var token = String()
    var pending = False
    for cp in name.codepoints():
        if cp.is_ascii() and (cp.is_ascii_lower() or cp.is_ascii_upper() or cp.is_ascii_digit()):
            if pending and token:
                token += "_"
            token += String(cp).upper()
            pending = False
        else:
            pending = True
    return "MOJO_BINDGEN_" + (token if token else String("LIBRARY")) + "_LIBRARY_PATH"


def render_dl_handle_helpers(module: MojoModule) -> String:
    var library = escape_mojo_string(module.library)
    var header = (
        'comptime _BINDGEN_LIB_NAME = "'
        + library
        + '"\ncomptime _BINDGEN_LINK_NAME = "'
        + escape_mojo_string(module.link_name)
        + '"\n'
    )
    var loader: String
    if module.link_mode == LinkMode.EXTERNAL_CALL:
        loader = '\ndef _bindgen_init_dylib() -> OwnedDLHandle:\n    try:\n        return OwnedDLHandle()\n    except e:\n        abort(t"bindgen: failed to open process dynamic symbol table: {e}")\n'
    else:
        header += (
            'comptime _BINDGEN_LIB_PATH_CANDIDATE: String = "'
            + escape_mojo_string(
                module.library_path_hint.value() if module.library_path_hint else String()
            )
            + '"\ncomptime _BINDGEN_LIB_PATH_ENV = "'
            + _library_path_env_var(module.link_name)
            + '"\ncomptime _BINDGEN_GENERIC_LIB_PATH_ENV = "MOJO_BINDGEN_LIBRARY_PATH"\n'
        )
        loader = _DYNAMIC_LIBRARY_LOADER
    return (
        header
        + loader
        + '\n# Private storage adapter: keep the owner alive for existing free-function bindings.\ncomptime _BINDGEN_DYLIB = _Global["mojo_bindgen/'
        + library
        + '", _bindgen_init_dylib]\n\n'
        + _CACHED_DL_HELPERS
    )


def render_global_symbol_helpers() -> String:
    return _GLOBAL_SYMBOL_HELPERS


def render_variadic_helpers() -> String:
    return _VARIADIC_HELPERS
