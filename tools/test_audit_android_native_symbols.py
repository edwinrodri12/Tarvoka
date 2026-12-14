import unittest

from audit_android_native_symbols import NAMES, differential, parse_symbols, supported


def row(name, bind="GLOBAL", vis="DEFAULT", ndx="UND"):
    return f"  1: 0000000000000000 0 FUNC {bind} {vis} {ndx} {name}"


def fixture(imports=(), exports=("fallback",), weak=()):
    return parse_symbols("\n".join(
        [row(n) for n in imports] +
        [row(n, ndx="12") for n in exports] +
        [row(n, bind="WEAK") for n in weak]))


class SymbolAuditTests(unittest.TestCase):
    def test_versions_and_visibility(self):
        data = parse_symbols("\n".join([
            row("foo@@V1", ndx="12"),
            row("foo@V0", ndx="12"),
            row("hidden", vis="HIDDEN", ndx="12"),
            row("protected", vis="PROTECTED", ndx="12"),
            row("local", bind="LOCAL", ndx="12"),
            row("need@API (2)"), row("optional", bind="WEAK")]))
        self.assertEqual(data["imports"], {("need", "API")})
        self.assertEqual(data["weak_imports"], {("optional", "")})
        for imp in [("foo", ""), ("foo", "V0"), ("foo", "V1"), ("protected", "")]:
            self.assertTrue(supported(imp, data["exports"]))
        for imp in [("foo", "V2"), ("hidden", ""), ("local", "")]:
            self.assertFalse(supported(imp, data["exports"]))

    def test_nondefault_is_not_unversioned_provider(self):
        self.assertFalse(supported(("foo", ""), fixture(exports=["foo@V0"])["exports"]))

    def test_lost_provider_and_new_external_import(self):
        a, b = NAMES
        old = {a: fixture(["foo@V1"]), b: fixture(exports=["foo@@V1"])}
        new = {a: fixture(["foo@V1", "external"]), b: fixture(exports=["foo@@V2"])}
        report = differential(old, new)
        self.assertFalse(report["no_lost_sibling_availability"])
        self.assertEqual(report["libraries"][a]["lost_sibling_availability"], ["foo@V1"])
        self.assertEqual(report["libraries"][a]["new_strong_imports_without_candidate_sibling"], ["external"])
        self.assertFalse(report["runtime_certified"])

    def test_removed_import_does_not_block(self):
        a, b = NAMES
        old = {a: fixture(["foo"]), b: fixture(exports=["foo"])}
        new = {a: fixture(weak=["foo"]), b: fixture()}
        report = differential(old, new)
        self.assertTrue(report["no_lost_sibling_availability"])
        self.assertEqual(report["libraries"][a]["removed_strong_imports"], ["foo"])
        self.assertEqual(report["libraries"][a]["new_weak_import_count"], 1)

    def test_reverse_dependency_detected(self):
        a, b = NAMES
        old = {a: fixture(exports=["foo"]), b: fixture(["foo"])}
        new = {a: fixture(), b: fixture(["foo"])}
        self.assertEqual(differential(old, new)["libraries"][b]["lost_sibling_availability"], ["foo"])

    def test_new_import_provided_by_sibling(self):
        a, b = NAMES
        old = {a: fixture(), b: fixture()}
        new = {a: fixture(["foo"]), b: fixture(exports=["foo"])}
        r = differential(old, new)
        self.assertTrue(r["no_lost_sibling_availability"])
        self.assertEqual(r["libraries"][a]["candidate_strong_imports_available_from_sibling"], 1)
        self.assertEqual(r["libraries"][a]["new_strong_imports_without_candidate_sibling"], [])

    def test_empty_inventory_rejected(self):
        with self.assertRaisesRegex(ValueError, "Missing"):
            parse_symbols("not a dynamic symbol table")
        with self.assertRaisesRegex(ValueError, "Missing"):
            parse_symbols(row("import"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
