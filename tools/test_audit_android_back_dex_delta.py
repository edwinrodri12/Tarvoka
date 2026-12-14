import copy
import unittest
from audit_android_back_dex_delta import compare, create_flow, APP, CALLBACK, CREATE, FIELD, ACCESS, CTOR, HANDLE, IDS, DECL, X86_OLD_MARKER, X86_ONLY_STRINGS

def create_fixture(reg=5):
    # Independent explicit observed instruction tuples, with symbolic operands.
    activity=b"Lorg/godotengine/godot/GodotActivity;"
    splash=(b"Landroidx/core/splashscreen/SplashScreen;",b"installSplashScreen",(b"Landroidx/core/splashscreen/SplashScreen;",(b"Landroid/app/Activity;",)))
    super_create=(activity,b"onCreate",(b"V",(b"Landroid/os/Bundle;",)))
    get=(APP,b"getOnBackPressedDispatcher",(b"Landroidx/activity/OnBackPressedDispatcher;",()))
    add=(b"Landroidx/activity/OnBackPressedDispatcher;",b"addCallback",(b"V",(b"Landroidx/lifecycle/LifecycleOwner;",b"Landroidx/activity/OnBackPressedCallback;")))
    sdk=("fields",(b"Landroid/os/Build$VERSION;",b"SDK_INT",b"I"))
    if reg==5:
        rows=((0x1071,("methods",splash),3),(0x206f,("methods",super_create),67),(0x60,sdk),
              (0x113,33),(0x1034,15),(0x106e,("methods",get),3),(0xc,),
              (0x122,("types",CALLBACK)),(0x1212,),(0x3070,("methods",CTOR),561),
              (0x306e,("methods",add),304),(0xe,))
    else:
        rows=((0x1071,("methods",splash),2),(0x206f,("methods",super_create),50),(0x360,sdk),
              (0x13,33),(0x334,15),(0x106e,("methods",get),2),(0x30c,),
              (0x22,("types",CALLBACK)),(0x1112,),(0x3070,("methods",CTOR),288),
              (0x306e,("methods",add),35),(0xe,))
    return reg,2,3,rows,()


def fixture():
    unrelated=(b"Lother;",b"do",(b"V",()))
    old={k:set() for k in IDS}
    old.update(classes={APP:(1,b"LGodot;",(),None)},field_defs={},method_defs={CREATE:1},code={CREATE:("old",)})
    new=copy.deepcopy(old)
    new["classes"][CALLBACK]=(0,b"Landroidx/activity/OnBackPressedCallback;",(),None)
    new["field_defs"][FIELD]=4112
    new["method_defs"].update({ACCESS:4104,CTOR:65536,HANDLE:1})
    new["code"].update({CREATE:create_fixture(5),ACCESS:("super",),CTOR:("init",),HANDLE:("callback",)})
    new["strings"].add(b"committed")
    a,b=copy.deepcopy(old),copy.deepcopy(new)
    b['code'][CREATE]=create_fixture(4)
    for r in (a,b):
        r["classes"][b"Lother;"]=(1,None,(),None)
        r["method_defs"][unrelated]=1;r["code"][unrelated]=("same",)
    old['strings'].add(X86_OLD_MARKER)
    new['strings'].update(X86_ONLY_STRINGS)
    return a,b,old,new,unrelated

class BackDeltaTests(unittest.TestCase):
    def test_exact(self):
        a,b,c,d,_=fixture()
        r=compare(a,b,c,d)
        self.assertEqual(r["unchanged_existing_code_items"],1)
        self.assertTrue(r["callback_code_exact_x86_reference"])
        self.assertEqual(r["onCreate_register_allocation"],{"arm64":4,"x86":5})
        self.assertFalse(r["runtime_certified"])
    def test_reject_branch_or_register_mutation(self):
        for reg in (4,5):
            original=create_fixture(reg)
            for index in (3,4,6,9,10):
                rows=list(original[3]); row=list(rows[index]);row[-1]=row[-1]+1 if isinstance(row[-1],int) else ("methods","wrong");rows[index]=tuple(row)
                with self.assertRaises(ValueError):create_flow((*original[:3],tuple(rows),original[4]))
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
    def test_only_exact_debug_strings_exempt(self):
        a,b,c,d,_=fixture()
        d["strings"].add(b"another-debug-name")
        with self.assertRaisesRegex(ValueError,"ARM64 strings"):compare(a,b,c,d)
        a,b,c,d,_=fixture()
        d["strings"].remove(b"arg0")
        with self.assertRaisesRegex(ValueError,"compiler/debug"):compare(a,b,c,d)
        a,b,c,d,_=fixture()
        b["strings"].add(b"x0")
        with self.assertRaisesRegex(ValueError,"compiler/debug"):compare(a,b,c,d)
    def test_existing_id_reused(self):
        a,b,c,d,_=fixture();a["strings"].add(b"committed")
        self.assertEqual(compare(a,b,c,d)["inventory"]["strings"]["added"],0)
if __name__=="__main__":unittest.main(verbosity=2)
