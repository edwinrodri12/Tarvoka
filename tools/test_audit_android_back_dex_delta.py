import copy
import unittest
from audit_android_back_dex_delta import compare, APP, CALLBACK, CREATE, FIELD, ACCESS, CTOR, HANDLE, IDS, DECL

def fixture():
    unrelated=(b"Lother;",b"do",(b"V",()))
    old={k:set() for k in IDS}
    old.update(classes={APP:(1,b"LGodot;",(),None)},field_defs={},method_defs={CREATE:1},code={CREATE:("old",)})
    new=copy.deepcopy(old)
    new["classes"][CALLBACK]=(0,b"Landroidx/activity/OnBackPressedCallback;",(),None)
    new["field_defs"][FIELD]=4112
    new["method_defs"].update({ACCESS:4104,CTOR:65536,HANDLE:1})
    new["code"].update({CREATE:("new",),ACCESS:("super",),CTOR:("init",),HANDLE:("callback",)})
    new["strings"].add(b"committed")
    a,b=copy.deepcopy(old),copy.deepcopy(new)
    for r in (a,b):
        r["classes"][b"Lother;"]=(1,None,(),None)
        r["method_defs"][unrelated]=1;r["code"][unrelated]=("same",)
    return a,b,old,new,unrelated

class BackDeltaTests(unittest.TestCase):
    def test_exact(self):
        a,b,c,d,_=fixture()
        r=compare(a,b,c,d)
        self.assertEqual(r["unchanged_existing_code_items"],1)
        self.assertTrue(r["launcher_code_exact_x86_reference"])
        self.assertFalse(r["runtime_certified"])
    def test_reject_unrelated_changes(self):
        for operation in ("changed","removed","added"):
            a,b,c,d,m=fixture()
            if operation=="changed":b["code"][m]=("bad",)
            elif operation=="removed":del b["code"][m]
            else:b["code"][(b"Lother;",b"new",(b"V",()))]=("new",)
            with self.assertRaisesRegex(ValueError,"ARM64 code"):compare(a,b,c,d)
    def test_reject_bridge_difference(self):
        a,b,c,d,_=fixture();b["code"][HANDLE]=("wrong",)
        with self.assertRaisesRegex(ValueError,"differs from tested x86"):compare(a,b,c,d)
    def test_reject_unexpected_id(self):
        a,b,c,d,_=fixture();b["strings"].add(b"unexpected")
        with self.assertRaisesRegex(ValueError,"ARM64 strings"):compare(a,b,c,d)
    def test_existing_id_reused(self):
        a,b,c,d,_=fixture();a["strings"].add(b"committed")
        self.assertEqual(compare(a,b,c,d)["inventory"]["strings"]["added"],0)
if __name__=="__main__":unittest.main(verbosity=2)
