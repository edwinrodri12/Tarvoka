import unittest
from audit_offline_source_capabilities import findings, scope, lex, preview_exclusion_review
from pathlib import Path
import tempfile

class ScanTests(unittest.TestCase):
    def test_comments_and_literal_urls(self):
        r=findings('# HTTPRequest\nvar a="https://example.invalid"\nOS.shell_open(a)\n',".gd")
        self.assertEqual([(x["kind"],x["line"]) for x in r],[("network_uri_literal",2),("external_file_or_uri_open",3)])
    def test_dynamic_name_not_direct_call(self):
        r=findings('call("shell_open", path)\n',".gd")
        self.assertEqual(r,[{"kind":"dynamic_capability_name","line":1,"evidence":"literal_reference"}])
    def test_multiline_and_escaped_quote(self):
        code,strings=lex('var s="""\nFileAccess\n"""\nvar a="quote\\"#"\nHTTPRequest.new()',True)
        self.assertEqual(code.count("\n"),4)
        self.assertEqual([(x["kind"],x["line"]) for x in findings('var s="""\nFileAccess\n"""\nvar a="quote\\"#"\nHTTPRequest.new()',".gd")],[("network",5)])
    def test_java_comments(self):
        self.assertEqual(findings('// FileProvider\n/* HTTPClient */\nFileProvider.getUriForFile(a,b,c);',".java"),
                         [{"kind":"external_file_or_uri_open","line":3,"evidence":"code_token"}])
    def test_storage_and_config(self):
        r=findings('; FileAccess\nx="user://save"\n',".cfg")
        self.assertEqual(r,[{"kind":"file_uri_literal","line":2,"evidence":"literal_reference"}])
    def test_labels(self):
        self.assertEqual(scope("tests/a.gd",[]),"development_path")
        self.assertEqual(scope("scripts/ui/Studio.gd",["scripts/ui/*Studio.gd"]),"direct_exclusion_pattern")
        self.assertEqual(scope("scripts/core/SaveStore.gd",[]),"runtime_candidate_path")
    def test_unterminated_fails(self):
        with self.assertRaises(ValueError):lex('var a="unfinished',True)
    def test_preview_refs_do_not_treat_tools_as_excluded(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            names=["scripts/Studio.gd","scripts/Frame.gd","scripts/Host.gd","tools/export.gd","tests/test.gd"]
            sources=["class_name StudioControl\nconst F=preload(\"res://scripts/Frame.gd\")",
                     "class_name StudioFrame\n",
                     "const S=preload(\"res://scripts/Studio.gd\")",
                     "var thing: StudioFrame",
                     "var thing: StudioControl"]
            for n,v in zip(names,sources):
                p=root/n;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(v)
            r=preview_exclusion_review(root,names,["scripts/Host.gd","tests/*"],tuple(names[:2]))
            self.assertTrue(r["candidates"][0]["no_unexcluded_text_reference"])
            self.assertFalse(r["candidates"][1]["no_unexcluded_text_reference"])
            self.assertEqual(r["candidates"][1]["blockers"][0]["source"],"tools/export.gd")
            self.assertFalse(r["export_exclusion_approved"])
if __name__=="__main__":unittest.main(verbosity=2)
