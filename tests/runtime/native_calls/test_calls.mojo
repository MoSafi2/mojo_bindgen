"""Exercise both link modes against C and check ARM64 call restrictions."""
from std.ffi import c_int
from std.testing import TestSuite, assert_equal, assert_true, assert_false
import direct_api
import dynamic_api


def increment(value: c_int) abi(.c) -> c_int:
    return value + 1


def test_direct_callback() raises:
    var node = direct_api.NativeNode(None, 40)
    var ptr = Pointer(to=node).unsafe_origin_cast[MutUntrackedOrigin]()
    assert_equal(direct_api.native_accept(ptr, increment), c_int(41))
    assert_equal(node.value, c_int(41))


def test_dynamic_callback() raises:
    assert_equal(dynamic_api.native_accept(None, increment), c_int(42))


def test_apple_by_value_stubs() raises:
    _check_stubs("apple.mojo")


def test_linux_arm64_by_value_stubs() raises:
    _check_stubs("arm_linux.mojo")


def _check_stubs(path: String) raises:
    var source: String
    with open(path, "r") as file:
        source = file.read()
    assert_true("def accept_pointer(" in source)
    for name in [
        "accept_record",
        "return_choice",
        "accept_choice",
        "return_vector",
        "accept_complex",
    ]:
        assert_true(name in source)
        assert_false("def " + name + "(" in source)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
