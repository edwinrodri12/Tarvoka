import unittest
from audit_api36_selected_manifest import identify, provider, PACKAGE
from audit_api36_manifest import aapt_tree

def fixture(split=None,extra="",version=1):
    base=("  E: uses-sdk (line=2)\n"
          "    A: android:minSdkVersion(0x0101020c)=(type 0x10)0x15\n"
          "    A: android:targetSdkVersion(0x01010270)=(type 0x10)0x24\n") if split is None else ""
    app="  E: application (line=3)\n"+extra
    if split is None:
        app+=("    E: provider (line=4)\n"
              '      A: android:name(0x01010003)="androidx.core.content.FileProvider"\n'
              f'      A: android:authorities(0x01010018)="{PACKAGE}.fileprovider"\n'
              "      A: android:exported(0x01010010)=(type 0x12)0x0\n"
              "      A: android:grantUriPermissions(0x0101001b)=(type 0x12)0xffffffff\n"
              "    E: activity (line=7)\n"
              '      A: android:name(0x01010003)="com.godot.game.GodotApp"\n'
              "      A: android:enableOnBackInvokedCallback(0x0101066c)=(type 0x12)0xffffffff\n")
    return ("E: manifest (line=1)\n"+f'  A: package="{PACKAGE}"\n'+
            f"  A: android:versionCode(0x0101021b)=(type 0x10)0x{version:x}\n"+
            (f'  A: split="{split}"\n' if split is not None else "")+base+app).encode()

PROVIDER=b'E: paths (line=2)\n  E: files-path (line=3)\n    A: name="exports"\n    A: path="exports/"\n'

class Tests(unittest.TestCase):
    def test_filename_variants(self):
        for name in ("base-master.apk","base-master_2.apk","unrelated-name.apk"):
            base,rows=identify({name:fixture(),"config.apk":fixture("config.es")})
            self.assertEqual(base,name)
            self.assertEqual(len(rows),2)
    def test_no_base_duplicate_id_version(self):
        for rows in ({"a":fixture("config.es")},{"a":fixture(),"b":fixture()},
                     {"a":fixture(),"b":fixture("config.es"),"c":fixture("config.es")},
                     {"a":fixture(),"b":fixture("config.es",version=2)}):
            with self.subTest(rows=rows),self.assertRaises(ValueError):identify(rows)
    def test_explicit_permissions_profile_debug(self):
        for extra in ("    E: profileable (line=5)\n",
                      "    A: android:debuggable(0x0101000f)=(type 0x12)0xffffffff\n",
                      "    A: android:testOnly(0x01010272)=(type 0x12)0xffffffff\n"):
            with self.subTest(extra=extra),self.assertRaises(ValueError):
                identify({"base":fixture(),"split":fixture("config.es",extra)})
        with self.assertRaises(ValueError):
            identify({"base":fixture()+b"  E: uses-permission (line=6)\n"})
    def test_provider_exposure_and_scope(self):
        with self.assertRaises(ValueError):
            identify({"base":fixture().replace(b"0x12)0x0",b"0x12)0xffffffff")})
        self.assertEqual(provider(PROVIDER)[0]["path"],"exports/")
        with self.assertRaises(ValueError):provider(PROVIDER.replace(b"exports/",b"/"))
    def test_distribution_namespace_only_for_install_time(self):
        raw=fixture("installTime").replace(b"  E: application (line=3)\n",
            b'  E: dist:module (line=2)\n    A: dist:type="asset-pack"\n    E: dist:fusing (line=3)\n      A: dist:include=(type 0x12)0xffffffff\n    E: dist:delivery (line=3)\n      E: dist:install-time (line=4)\n  E: application (line=3)\n')
        raw=b"N: dist=http://schemas.android.com/apk/distribution\n"+raw
        with self.assertRaises(ValueError):aapt_tree(raw)
        self.assertEqual(identify({"base":fixture(),"pack":raw})[0],"base")
        for bad in (raw.replace(b"install-time",b"on-demand"),raw.replace(b"asset-pack",b"feature"),raw.replace(b"installTime",b"config.bad")):
            with self.assertRaises(ValueError):identify({"base":fixture(),"pack":bad})

    def test_modern_back_flag_only_on_launcher(self):
        base=fixture()
        good={"base":base,"split":fixture("config.es")}
        self.assertTrue(identify(good)[1]["base"]["launcher_back_bridge"])
        self.assertFalse(identify(good)[1]["split"]["launcher_back_bridge"])
        for bad in (base.replace(b'com.godot.game.GodotApp',b'com.example.Other'),
                    base.replace(b'android:enableOnBackInvokedCallback',b'android:unknown'),
                    base.replace(b'0x0101066c)=(type 0x12)0xffffffff',b'0x0101066c)=(type 0x12)0x0'),
                    base+b'  E: activity (line=8)\n    A: android:enableOnBackInvokedCallback(0x0101066c)=(type 0x12)0xffffffff\n'):
            with self.subTest(bad=bad),self.assertRaises(ValueError):identify({**good,"base":bad})
        with self.assertRaises(ValueError):
            identify({**good,"split":fixture("config.es", "    A: android:enableOnBackInvokedCallback(0x0101066c)=(type 0x12)0xffffffff\n")})

    def test_wrong_package(self):
        with self.assertRaises(ValueError):
            identify({"base":fixture(),"split":fixture("config.es").replace(PACKAGE.encode(),b"other")})
if __name__=="__main__":unittest.main(verbosity=2)
