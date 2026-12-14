import unittest
from audit_android_dex_delta import normalized,parse,compare,EXPECTED,OWNER,FIELD,CTOR,EXPECTED_CTOR

class DexTests(unittest.TestCase):
    def test_reference_relabel(self):
        a={"strings":[b"a",b"b"],"types":[b"LX;"],"methods":[b"old"],"fields":[b"f"]}
        b={"strings":[b"new",b"a",b"b"],"types":[b"LY;",b"LX;"],"methods":[b"new",b"old"],"fields":[b"new",b"f"]}
        x=(0x001a,1,0x001c,0,0x006e,0,0,0x0052,0,0x000e)
        y=(0x001a,2,0x001c,1,0x006e,1,0,0x0052,1,0x000e)
        self.assertEqual(normalized(x,a),normalized(y,b))
        self.assertNotEqual(normalized(x,a),normalized(y[:-1]+(0x000f,),b))
    def test_literal_and_payload_not_relabelled(self):
        self.assertNotEqual(normalized((0x13,1,0x0e),{}),normalized((0x13,2,0x0e),{}))
        self.assertNotEqual(normalized((0x100,1,0,0,1,0),{}),normalized((0x100,1,0,0,2,0),{}))
        self.assertEqual(len(normalized((0x300,1,3,0,0x1a,0x1c),{})),1)
    def test_undefined_truncation_and_bad_reference(self):
        for words in ((0x73,),(0x1a,),(0x300,1,4,0),(0x1a,2)):
            with self.subTest(words=words),self.assertRaises(ValueError):normalized(words,{"strings":[b"a"]})
        with self.assertRaises(ValueError):parse(b"dex\n035\0"+bytes(104))
    def test_generated_inventory_contract(self):
        old={k:{} if k in ("classes","field_defs","method_defs","code") else set() for k in EXPECTED}
        new={k:(dict.fromkeys(v,None) if isinstance(old[k],dict) else set(v)) for k,v in EXPECTED.items()}
        new["classes"][OWNER]=(17,b"Ljava/lang/Object;",(),None)
        new["field_defs"][FIELD]=9;new["method_defs"][CTOR]=65538;new["code"][CTOR]=EXPECTED_CTOR
        self.assertFalse(compare(old,new)["runtime_certified"])
        new["code"][CTOR]=(0,0,0,(),())
        with self.assertRaises(ValueError):compare(old,new)
    def test_unexpected_new_class(self):
        old={k:set() for k in EXPECTED};new={k:set(v) for k,v in EXPECTED.items()}
        new["classes"].add(b"Lunexpected;")
        with self.assertRaises(ValueError):compare(old,new)
if __name__=="__main__":unittest.main(verbosity=2)
