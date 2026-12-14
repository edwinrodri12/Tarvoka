import unittest
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
WORKFLOW=ROOT/".github/workflows/godot43-api36-release-lab.yml"


class ReleaseWorkflowContract(unittest.TestCase):
    def setUp(self):
        self.s=WORKFLOW.read_text()

    def test_armed_only_by_exact_native_input(self):
        block=self.s.split("on:\n",1)[1].split("permissions:",1)[0]
        self.assertIn("branches: ['qa/godot43-api36-release-manifest-hardening-20261213']",block)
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

    def test_profileable_removal_and_packaged_check_required(self):
        self.assertLess(self.s.index("python3 tools/harden_android_profileable.py --manifest"),self.s.index("--export-release Android"))
        self.assertIn("--profile release-lab --out",self.s)
        self.assertIn("res/xml/godot_provider_paths.xml",self.s)
        self.assertIn("tools/test_harden_android_profileable.py",self.s)

    def test_signed_payload_and_actual_package_checks(self):
        for token in ("tools/audit_android_release_bundle.py","VerifyAabUploadSignature.java","zipalign",
                      "apksigner","--require-credits","audit_android_campaign_package.py","if: always()"):
            self.assertIn(token,self.s)
        self.assertIn("rm -f \"$RUNNER_TEMP/api36-release-qa.jks\"",self.s)
        self.assertNotIn("install -",self.s)

if __name__=="__main__":
    unittest.main(verbosity=2)
