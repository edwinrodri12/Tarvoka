"""Host tests for source pin and archive boundaries; not engine execution."""
import io
import tempfile
import unittest
import zipfile
from pathlib import Path

import patch_godot43_egl_surface as patch


def zipped(entries):
    out=io.BytesIO()
    with zipfile.ZipFile(out,"w") as z:
        for n,v in entries.items(): z.writestr(n,v)
    return out.getvalue()


def fixture():
    return (
        "\t\t\t\tRunnable finishDrawingRunnable = null;\n"
        "\t\t\t\t\t\t\t// Have we lost the SurfaceView surface?\n"
        "\t\t\t\tmHasSurface = true;\n\t\t\t\tmFinishedCreatingEglSurface = false;\n"
        "\t\t\t\tmHasSurface = false;\n\t\t\t\tsGLThreadManager.notifyAll();\n"
        "\t\tprivate boolean mHasSurface;\n"
    )


class PatchTests(unittest.TestCase):
    def test_exact_transform(self):
        result=patch.transform(fixture())
        self.assertEqual(result.count("++mSurfaceGeneration"),2)
        self.assertIn("observedSurfaceGeneration != mSurfaceGeneration",result)
        self.assertIn("stopEglSurfaceLocked();",result)
        self.assertIn("mSurfaceIsBad = false;",result)
        self.assertIn("mRequestRender = true;",result)
        self.assertNotIn(".wait(",result)
        self.assertNotIn("stopEglContextLocked",result)
        with self.assertRaises(ValueError): patch.transform(result)

    def test_missing_or_duplicate_context_rejected(self):
        for s in (fixture().replace("mHasSurface = false;","missing"),fixture()+fixture()):
            with self.assertRaisesRegex(ValueError,"Unexpected pinned source context"): patch.transform(s)

    def test_wrong_source_refused_before_compile(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            for name in ("source.java","android.jar","input.aar"): (root/name).write_bytes(b"wrong")
            with self.assertRaisesRegex(ValueError,"not exact Godot"): patch.patch(root/"source.java",root/"android.jar",root/"input.aar",root/"out.aar")
            self.assertFalse((root/"out.aar").exists())

    def test_zip_rewrite_only_replaces_existing(self):
        raw=zipped({"a":b"one","b":b"two"})
        self.assertEqual(patch.inventory(patch.rewrite(raw,{"a":b"new"})),{"a":b"new","b":b"two"})
        with self.assertRaisesRegex(ValueError,"add ZIP entries"): patch.rewrite(raw,{"c":b"bad"})

    def test_class_group(self):
        self.assertTrue(patch.is_gl_class(patch.PREFIX+"$GLThread.class"))
        self.assertTrue(patch.is_gl_class(patch.PREFIX+".class"))
        self.assertFalse(patch.is_gl_class(patch.PREFIX+"Other.class"))

    def test_transplant_dex_only(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);control=root/"control.apk";stock=root/"stock.apk";new=root/"new.apk";out=root/"out.apk"
            dex={"classes.dex":b"dex\nstock", "classes2.dex":b"dex\nunchanged"}
            changed=dict(dex,**{"classes.dex":b"dex\nTARVOKA_EGL_QA"})
            common={"assets/main":b"game","AndroidManifest.xml":b"manifest",
                    "lib/x86_64/libgodot_android.so":b"native","res/icon":b"art","resources.arsc":b"metadata"}
            control.write_bytes(zipped(dict(common,**dex,**{"META-INF/CERT.RSA":b"old","META-INF/MANIFEST.MF":b"old"})))
            stock.write_bytes(zipped(dex));new.write_bytes(zipped(changed))
            result=patch.transplant(control,stock,new,out)
            self.assertEqual(result["untouched_entries"],len(common))
            self.assertEqual(patch.inventory(out.read_bytes()),dict(common,**changed))
            self.assertTrue(patch.compare_apks(control,out,control)["all_nondex_entries_identical"])
            with self.assertRaisesRegex(ValueError,"existing"): patch.transplant(control,stock,new,out)

    def test_transplant_rejects_wrong_stock_and_missing_marker(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);a=root/"a";b=root/"b";c=root/"c";out=root/"out"
            a.write_bytes(zipped({"classes.dex":b"dex\nactual"}))
            b.write_bytes(zipped({"classes.dex":b"dex\nwrong"}))
            c.write_bytes(zipped({"classes.dex":b"dex\nTARVOKA_EGL_QA"}))
            with self.assertRaisesRegex(ValueError,"differs from stock"): patch.transplant(a,b,c,out)
            b.write_bytes(a.read_bytes());c.write_bytes(zipped({"classes.dex":b"dex\nchanged"}))
            with self.assertRaisesRegex(ValueError,"marker missing"): patch.transplant(a,b,c,out)
            self.assertFalse(out.exists())

    def test_control_comparison(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);a=root/"a.apk";b=root/"b.apk";h=root/"h.apk"
            common={"assets/main":b"game","AndroidManifest.xml":b"manifest",
                    "lib/x86_64/libgodot_android.so":b"native"}
            a.write_bytes(zipped(dict(common,**{"classes.dex":b"stock"})))
            h.write_bytes(a.read_bytes())
            b.write_bytes(zipped(dict(common,**{"classes.dex":b"patched"})))
            self.assertTrue(patch.compare_apks(a,b,h)["assets_identical"])
            for key,expected in (("assets/main","Game resources"),("lib/x86_64/libgodot_android.so","Native libraries"),("AndroidManifest.xml","Manifest differs"),("resources.arsc","Non-dex package content differs")):
                modified=dict(common,**{"classes.dex":b"patched"});modified[key]=b"different"
                b.write_bytes(zipped(modified))
                with self.assertRaisesRegex(ValueError,expected): patch.compare_apks(a,b,h)


if __name__=="__main__":
    unittest.main()
