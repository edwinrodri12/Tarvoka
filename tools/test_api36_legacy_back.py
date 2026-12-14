import unittest
from prepare_android_api36_x86 import bridge_manifest, bridge_activity, verify_back_tree

XML=b'''<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  <application>
    <activity
        android:name=".GodotApp"
        android:exported="true"/>
  </application>
</manifest>'''
TREE='''E: manifest (line=1)
  E: application (line=2)
    E: activity (line=3)
      A: android:name(0x01010003)="com.godot.game.GodotApp"
      A: android:enableOnBackInvokedCallback(0x0101066c)=(type 0x12)0xffffffff
      E: intent-filter (line=4)
'''

class BackCompatibilityTests(unittest.TestCase):
    def test_exact_activity(self):
        p=bridge_manifest(XML)
        self.assertIn(b'android:enableOnBackInvokedCallback="true"',p)
        self.assertIn(b'android:exported="true"',p)
    def test_drift_rejected(self):
        for bad in (XML.replace(b".GodotApp",b".Other"),bridge_manifest(XML)):
            with self.assertRaises(ValueError):bridge_manifest(bad)
    def test_activity_bridge_is_lifecycle_bound(self):
        original=b"import android.os.Bundle;\nclass GodotApp {\n void onCreate(Bundle savedInstanceState) {\n  super.onCreate(savedInstanceState);\n }\n}\n"
        patched=bridge_activity(original)
        self.assertIn(b"Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU",patched)
        self.assertIn(b"getOnBackPressedDispatcher().addCallback(this,",patched)
        self.assertEqual(patched.count(b"GodotApp.super.onBackPressed();"),1)
        self.assertEqual(patched.count(b"super.onCreate(savedInstanceState);"),1)
        self.assertEqual(patched.count(b"public void onWindowFocusChanged(boolean hasFocus)"),1)
        self.assertEqual(patched.count(b"super.onWindowFocusChanged(hasFocus);"),1)
        self.assertIn(b"hasFocus && Build.VERSION.SDK_INT >= 36",patched)
        self.assertIn(b"!hasWindowFocus() || isFinishing() || isDestroyed()",patched)
        self.assertEqual(patched.count(b"controller.hide(android.view.WindowInsets.Type.statusBars());"),1)
        self.assertEqual(patched.count(b"controller.show(android.view.WindowInsets.Type.navigationBars());"),1)
        self.assertNotIn(b"postDelayed",patched)
        self.assertEqual(patched.count(b"addOnGlobalLayoutListener(labLayout)"),1)
        self.assertEqual(patched.count(b"removeOnGlobalLayoutListener(labLayout)"),1)
        self.assertEqual(patched.count(b"super.onDestroy();"),1)
        self.assertIn(b"getRootWindowInsets()",patched)
        self.assertIn(b"getCurrentWindowMetrics().getBounds()",patched)
        self.assertIn(b"Type.systemBars() | android.view.WindowInsets.Type.displayCutout()",patched)
        self.assertIn(b"labRoot.setPadding(left,top,right,bottom)",patched)
        self.assertIn(b"Math.max(labBottom,",patched)
        self.assertNotIn(b"setOnApplyWindowInsetsListener",patched)
        self.assertNotIn(b"CONSUMED",patched)
        for bad in (patched,original.replace(b"super.onCreate(savedInstanceState);",b"other();")):
            with self.assertRaises(ValueError):bridge_activity(bad)
    def test_packaged_tree(self):
        self.assertTrue(verify_back_tree(TREE))
        for bad in (TREE.replace("0x12)0xffffffff","0x12)0x0"),TREE.replace("GodotApp","Other"),
                    TREE.replace("E: activity","E: service"),TREE.replace("android:enableOnBackInvokedCallback","android:other")):
            with self.assertRaises(ValueError):verify_back_tree(bad)
if __name__=="__main__":unittest.main(verbosity=2)
