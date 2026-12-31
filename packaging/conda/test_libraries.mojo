from std.testing import TestSuite, assert_true

from sqlite_api import sqlite3_libversion_number
from z_api import compressBound


def test_installed_libraries() raises:
    assert_true(compressBound(1024) >= 1024)
    assert_true(sqlite3_libversion_number() >= 3000000)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
