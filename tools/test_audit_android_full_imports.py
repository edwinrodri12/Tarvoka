import unittest

from audit_android_full_imports import dynamic_imports, resolve

def row(name, binding="GLOBAL"):
    return "1: 0 0 FUNC "+binding+" DEFAULT UND "+name

class FullImportTests(unittest.TestCase):
    def test_unversioned_and_versioned(self):
        imports = dynamic_imports(row("a")+"\n"+row("b@LIBC (2)")+"\n"+row("c","WEAK"),
                                  {2:("libc.so","LIBC")}, ["libc.so","libm.so"])
        providers = {"libc.so":{("b","LIBC",True)}, "libm.so":{("a","",True)}}
        rows = resolve(imports,list(providers),providers,23)
        self.assertEqual([r["available_providers"] for r in rows],[["libm.so"],["libc.so"],[]])
        self.assertEqual(rows[-1]["binding"],"WEAK")
    def test_version_provider_not_other_library(self):
        imports=dynamic_imports(row("a@LIBC (2)"),{2:("libc.so","LIBC")},["libc.so","libm.so"])
        p={"libc.so":{("a","OTHER",True)},"libm.so":{("a","LIBC",True)}}
        self.assertEqual(resolve(imports,list(p),p,23)[0]["available_providers"],[])
        self.assertEqual(resolve(imports,list(p),p,21)[0]["available_providers"],["libc.so"])
    def test_default_required_for_unversioned(self):
        imports=dynamic_imports(row("a"),{},["libc.so"])
        p={"libc.so":{("a","LIBC",False)}}
        self.assertEqual(resolve(imports,list(p),p,23)[0]["available_providers"],[])
    def test_invalid_version_rows(self):
        for name in ("a@LIBC","a@LIBC (3)","a@OTHER (2)","a (2)"):
            with self.subTest(name=name),self.assertRaises(ValueError):
                dynamic_imports(row(name),{2:("libc.so","LIBC")},["libc.so"])
    def test_duplicate_import(self):
        with self.assertRaises(ValueError):
            dynamic_imports(row("a")+"\n"+row("a"),{},["libc.so"])
    def test_provider_inventory_must_match(self):
        with self.assertRaises(ValueError):
            resolve({},["libc.so"],{},23)

if __name__=="__main__":
    unittest.main(verbosity=2)
