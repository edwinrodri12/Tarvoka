import unittest
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
WORKFLOW=ROOT/".github/workflows/godot43-api36-release-lab.yml"


class ReleaseWorkflowContract(unittest.TestCase):
    def setUp(self):
        self.s=WORKFLOW.read_text()

    def test_armed_only_by_exact_native_input(self):
        block=self.s.split("on:\n",1)[1].split("permissions:",1)[0]
        self.assertIn("branches: ['qa/api36-release-back-composition-20261213']",block)
        self.assertIn("- 'tools/api36_release_inputs.json'",block)
        self.assertIn("- 'tools/audit_android_release_bundle.py'",block)
        self.assertNotIn("workflow_dispatch",block)
        self.assertIn('r["conclusion"]=="success"',self.s)
        self.assertIn("45e4134851dabee1576043562e40a959bcb04172",self.s)
        self.assertIn("actions/runs/49203387370/artifacts",self.s)

    def test_static_imports_precede_release_only_export(self):
        self.assertLess(self.s.index("python3 tools/audit_android_release_imports.py"),self.s.index("--export-release Android"))
        self.assertNotIn("--export-debug Android",self.s)
        self.assertNotIn("GODOT_ANDROID_KEYSTORE_RELEASE",self.s)
        self.assertIn("api36releaseqa",self.s)

    def test_exact_studio_cleanup_is_mandatory(self):
        self.assertIn("--studio-clean --out",self.s)
        self.assertIn("python3 tools/audit_android_studio_boundary.py",self.s)
        self.assertIn("python3 tools/test_audit_android_studio_boundary.py",self.s)
        self.assertIn("python3 tools/harden_api36_release.py prepare",self.s)
        self.assertIn("--profile release_lab",self.s)

    def test_exact_modern_back_bridge_before_export(self):
        self.assertLess(self.s.index("python3 tools/prepare_api36_release_back.py prepare"),self.s.index("--export-release Android"))
        self.assertIn("python3 tools/prepare_api36_release_back.py compare",self.s)
        self.assertIn("16717013273/zip",self.s)
        self.assertIn("tools/test_api36_legacy_back.py",self.s)
        self.assertIn("tools/test_prepare_api36_release_back.py",self.s)

    def test_signed_payload_and_actual_package_checks(self):
        for token in ("tools/audit_android_release_bundle.py","VerifyAabUploadSignature.java","zipalign",
                      "apksigner","--require-credits","audit_android_campaign_package.py","if: always()"):
            self.assertIn(token,self.s)
        self.assertIn("rm -f \"$RUNNER_TEMP/api36-release-qa.jks\"",self.s)
        self.assertNotIn("install -",self.s)

if __name__=="__main__":
    unittest.main(verbosity=2)
