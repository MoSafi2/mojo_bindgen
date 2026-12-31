"""Relocatable runtime discovery for the distributed executable."""
from std.ffi import external_call, c_int
from std.os import getenv
from std.pathlib import Path
from std.sys import CompilationTarget


def _executable_path() -> String:
    var buffer = List[UInt8](length=4097, fill=0)
    comptime if CompilationTarget.is_macos():
        # The path may contain symlinks, realpath resolves them like Linux's /proc/self/exe.
        var raw = List[UInt8](length=4097, fill=0)
        var size = UInt32(4096)
        if external_call["_NSGetExecutablePath", c_int](raw.unsafe_ptr(), Pointer(to=size)) != 0:
            return ""
        if not external_call["realpath", Int](raw.unsafe_ptr(), buffer.unsafe_ptr()):
            return ""
    else:
        var link = String("/proc/self/exe\0")
        var count = external_call["readlink", Int](link.unsafe_ptr(), buffer.unsafe_ptr(), 4096)
        if count <= 0 or count >= 4096:
            return ""
    return String(unsafe_from_utf8_ptr=buffer.unsafe_ptr())


def installation_root() -> String:
    var executable = _executable_path()
    if not executable:
        return ""
    var directory = String(executable[byte = 0 : executable.rfind("/").value()])
    return String(directory[byte = 0 : directory.rfind("/").value()])


def _set_environment(name: String, value: String) raises:
    var key = name + "\0"
    var text = value + "\0"
    if external_call["setenv", c_int](key.unsafe_ptr(), text.unsafe_ptr(), c_int(1)) != 0:
        raise Error("unable to configure packaged runtime: " + name)


def configure_installation() raises:
    var root = installation_root()
    if not root:
        return
    comptime suffix = ".dylib" if CompilationTarget.is_macos() else ".so"
    var library = root + "/lib/libclang" + suffix
    if not getenv("MOJO_BINDGEN_CLANG_LIBRARY_PATH") and Path(library).is_file():
        _set_environment("MOJO_BINDGEN_CLANG_LIBRARY_PATH", library)
    var resources = root + "/lib/clang/18"
    if not getenv("MOJO_BINDGEN_CLANG_RESOURCE_DIR") and Path(resources + "/include").is_dir():
        _set_environment("MOJO_BINDGEN_CLANG_RESOURCE_DIR", resources)
