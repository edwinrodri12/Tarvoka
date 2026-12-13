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

    def test_control_comparison(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);a=root/"a.apk";b=root/"b.apk";h=root/"h.apk"
            common={"assets/main":b"game","AndroidManifest.xml":b"manifest",
                    "lib/x86_64/libgodot_android.so":b"native"}
            a.write_bytes(zipped(dict(common,**{"classes.dex":b"stock"})))
            h.write_bytes(a.read_bytes())
            b.write_bytes(zipped(dict(common,**{"classes.dex":b"patched"})))
            self.assertTrue(patch.compare_apks(a,b,h)["assets_identical"])
            for key,expected in (("assets/main","Game resources"),("lib/x86_64/libgodot_android.so","Native libraries"),("AndroidManifest.xml","Manifest differs")):
                modified=dict(common,**{"classes.dex":b"patched"});modified[key]=b"different"
                b.write_bytes(zipped(modified))
                with self.assertRaisesRegex(ValueError,expected): patch.compare_apks(a,b,h)


if __name__=="__main__":
    unittest.main()
