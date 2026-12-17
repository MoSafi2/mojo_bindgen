"""The help text and parser must agree on every public and developer option."""
from std.testing import TestSuite, assert_equal, assert_true, assert_false, assert_raises
from mojo_bindgen.cli_options import option_catalog, help_text, parse_option


def test_option_contract() raises:
    var catalog = option_catalog()
    var public = help_text(catalog, False, False)
    var dev = help_text(catalog, True, False)
    assert_false("--emit" in public or "--emit" in dev)
    assert_false("\x1b" in public or "\x1b" in dev)
    assert_true("\x1b[36m" in help_text(catalog, False, True))
    for group in catalog:
        for opt in group.options:
            if group.developer:
                assert_true(opt.name in dev)
                assert_false(opt.name in public)
            else:
                assert_true(opt.name in public)
            for choice in opt.choices:
                assert_true(choice.name in public)
                var i = 0
                var args: List[String] = [opt.name + "=" + choice.name]
                var parsed = parse_option(catalog, args, i)
                assert_equal(parsed[0], opt.name)
                assert_equal(parsed[1], choice.name)
                assert_equal(i, 1)
            var args: List[String] = [opt.name.copy()]
            if opt.metavar:
                var i = 0
                with assert_raises():
                    _ = parse_option(catalog, args, i)
            else:
                var i = 0
                assert_equal(parse_option(catalog, args, i)[0], opt.name)


def test_cli_rejects_bad_options() raises:
    var catalog = option_catalog()
    for flag in [
        String("--emit"),
        String("--link=dynamc"),
        String("--check=yes"),
        String("--std=c12"),
    ]:
        var args: List[String] = [flag.copy()]
        var i = 0
        with assert_raises():
            _ = parse_option(catalog, args, i)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
