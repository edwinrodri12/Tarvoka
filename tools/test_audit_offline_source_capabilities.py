import unittest
from audit_offline_source_capabilities import findings, scope, lex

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
if __name__=="__main__":unittest.main(verbosity=2)
